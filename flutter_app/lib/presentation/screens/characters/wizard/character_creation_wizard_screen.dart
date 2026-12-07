import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../application/character_creation/ability_score_method.dart';
import '../../../../application/character_creation/ability_score_validator.dart';
import '../../../../application/character_creation/character_draft.dart';
import '../../../../application/character_creation/character_draft_notifier.dart';
import '../../../../application/character_creation/origin_constants.dart';
import '../../../../application/character_creation/weapon_mastery_resolver.dart';
import '../../../../application/character_creation/wizard_options.dart';
import '../../../../application/providers/campaign_provider.dart';
import '../../../../application/providers/character_provider.dart';
import '../../../../application/providers/entity_provider.dart'
    show worldSchemaProvider;
import '../../../../application/providers/free_character_provider.dart';
import '../../../../data/database/database_provider.dart';
import '../../../../application/providers/package_provider.dart';
import '../../../../application/providers/role_provider.dart';
import '../../../../application/providers/rule_config_provider.dart';
import '../../../../application/providers/template_provider.dart';
import '../../../../application/services/srd_core_package_bootstrap.dart'
    show isBuiltinPackageName;
import '../../../../application/services/builtin_srd_entities.dart';
import '../../../../domain/entities/character.dart';
import '../../../../domain/entities/entity.dart';
import '../../../../domain/services/character_resolver.dart';
import '../../../../domain/services/entity_ref.dart';
import '../../../../domain/services/free_template.dart' show isFreeTemplate;
import '../../../../domain/entities/schema/dnd5e_constants.dart'
    show kDnd5eSkills, kDnd5eSavingThrows;
import '../../../../domain/entities/schema/entity_category_schema.dart';
import '../../../../domain/entities/schema/rule_config.dart';
import '../../../../domain/entities/schema/world_schema.dart';
import '../../../theme/dm_tool_colors.dart';
import '../../../dialogs/entity_preview_dialog.dart';
import '../../../widgets/expandable_markdown.dart';
import '../../../widgets/source_badge.dart';
import '../../../widgets/stepper_scroll.dart';
import '../../../widgets/perf/image_cache_size.dart';
import '../../../../application/character_creation/caster_progression.dart';
import '../../../../application/character_creation/level_up_planner.dart';
import '../../../../application/character_creation/pending_choices.dart';
import 'steps/equipment_step.dart';
import 'steps/feats_step.dart';
import 'steps/personality_step.dart';
import 'steps/proficiencies_step.dart';
import 'steps/spells_step.dart';
import 'steps/subclass_step.dart';
import '../../../l10n/app_localizations.dart';
import '../../../widgets/srd_text.dart';
import '../../../../application/providers/content_translator_provider.dart';

/// Multi-step D&D 5e character creation wizard. Authors a [CharacterDraft]
/// across six steps then commits via `characterListProvider.create`,
/// seeding the player entity's fields with the wizard's collected
/// answers.
///
/// Launched from the Characters hub tab. Closes by routing to the new
/// character's editor on finish, or popping on cancel.
class CharacterCreationWizardScreen extends ConsumerStatefulWidget {
  const CharacterCreationWizardScreen({super.key});

  @override
  ConsumerState<CharacterCreationWizardScreen> createState() =>
      _CharacterCreationWizardScreenState();
}

class _CharacterCreationWizardScreenState
    extends ConsumerState<CharacterCreationWizardScreen> {
  int _currentStep = 0;
  bool _committing = false;
  bool _activatingWorld = false;
  String? _lastActivatedWorld;

  /// True once user explicitly chose a value in the World / Package picker —
  /// including the empty "Built-in SRD" sentinel. Without this flag,
  /// `draft.worldName == ''` is ambiguous: it could mean "never picked" OR
  /// "user picked built-in". Both `_pickActiveWorldIfAny` and the commit
  /// fallback would then silently rebind the character to the active world.
  bool _userPickedWorld = false;

  final _stepperScroll = StepperScroll(_stepCount);

  @override
  void dispose() {
    _stepperScroll.dispose();
    super.dispose();
  }

  /// Adım değişikliklerinin tek girişi: yeni adımın başlığı en üste kayar.
  void _goToStep(int to) {
    final from = _currentStep;
    setState(() => _currentStep = to);
    _stepperScroll.reveal(from, to);
  }

  @override
  void initState() {
    super.initState();
    // Force-refresh the world list providers on mount. Cold-start + auto-open
    // flows otherwise let the wizard render against a stale snapshot that
    // includes worlds the user deleted in a prior session (file legacy +
    // DB-merged source). Re-entering the wizard used to fix it because
    // some other surface had invalidated in the meantime — invalidating
    // here makes the behavior deterministic.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.invalidate(campaignInfoListProvider);
      _pickActiveWorldIfAny();
    });
  }

  /// Taslağa açık dünyanın id'sini yazar. Kullanıcı elle bir dünya
  /// seçtiyse dokunmaz.
  void _pickActiveWorldIfAny() {
    if (_userPickedWorld) return;
    final draft = ref.read(characterDraftProvider);
    if (draft.worldId.isNotEmpty) return;
    final activeWorld = ref.read(activeCampaignProvider);
    if (activeWorld == null || activeWorld.isEmpty) return;
    // A free template world takes no wizard character.
    if (isFreeTemplate(ref.read(worldSchemaProvider))) return;
    ref.read(characterDraftProvider.notifier).setWorld(activeWorld);
  }

  /// A free world or template takes no wizard (docs/free-template DESIGN
  /// §10.2): a blank character opens on its own sheet instead.
  Future<void> _startFree({String? worldId, WorldSchema? template}) async {
    final l10n = L10n.of(context)!;
    // Say why the wizard ends here before leaving it.
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.freeNoWizardTitle),
        content: Text(l10n.freeNoWizardBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.btnCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.btnContinue),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;
    final schema =
        template ??
        await readWorldSchema(ref.read(appDatabaseProvider), worldId!);
    if (schema == null || !mounted) return;
    final name = ref.read(characterDraftProvider).name.trim();
    final c = await createFreeCharacter(
      ref.read(characterListProvider.notifier),
      schema: schema,
      name: name.isEmpty ? l10n.freeNewCharacterName : name,
      worldId: worldId,
    );
    if (mounted) context.pushReplacement('/character/${c.id}');
  }

  /// Entity source the wizard reads from. Active campaign's entities when
  /// the user picked a world, otherwise the bundled SRD map so race /
  /// class / background pickers stay populated without any DB write.
  Map<String, Entity> _wizardEntities() => ref.read(wizardEntitiesProvider);

  Future<void> _activateWorld(String worldId) async {
    if (_lastActivatedWorld == worldId) return;
    final current = ref.read(activeCampaignProvider);
    if (current == worldId) {
      _lastActivatedWorld = worldId;
      return;
    }
    setState(() => _activatingWorld = true);
    try {
      await ref.read(activeCampaignProvider.notifier).load(worldId);
      _lastActivatedWorld = worldId;
    } finally {
      if (mounted) setState(() => _activatingWorld = false);
    }
  }

  static const _alignments = [
    'Lawful Good', 'Neutral Good', 'Chaotic Good',
    'Lawful Neutral', 'True Neutral', 'Chaotic Neutral',
    'Lawful Evil', 'Neutral Evil', 'Chaotic Evil',
    'Unaligned',
  ];

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final draft = ref.watch(characterDraftProvider);
    final notifier = ref.read(characterDraftProvider.notifier);
    final templatesAsync = ref.watch(allTemplatesProvider);
    final campaignsAsync = ref.watch(campaignInfoListProvider);
    // Cold-open race: activeCampaignProvider may arrive after initState's
    // postFrame. Re-pick whenever it settles, as long as the user hasn't
    // explicitly picked a world yet.
    ref.listen<String?>(activeCampaignProvider, (_, _) {
      if (mounted) _pickActiveWorldIfAny();
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(L10n.of(context)!.wizardTitle),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: _committing ? null : () => context.pop(),
        ),
      ),
      backgroundColor: palette.srdParchment,
      body: templatesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(L10n.of(context)!.wizardTemplateLoadError('$e'))),
        data: (templates) {
          final playerTemplates = templates
              .where((t) => findPlayerCategory(t) != null)
              .toList();
          if (playerTemplates.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  L10n.of(context)!.wizardNoPlayerTemplate,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: palette.sidebarLabelSecondary),
                ),
              ),
            );
          }
          return campaignsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text(L10n.of(context)!.wizardWorldLoadError('$e'))),
            data: (worlds) => SingleChildScrollView(
              controller: _stepperScroll.controller,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Stepper(
                    type: StepperType.vertical,
                    // Kaydırma dıştaki SingleChildScrollView'da (bkz. StepperScroll).
                    physics: const NeverScrollableScrollPhysics(),
                    currentStep: _currentStep,
                    onStepTapped: (i) {
                      final firstError = _firstErrorBefore(i, draft);
                      if (firstError != null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(firstError)),
                        );
                        return;
                      }
                      _goToStep(i);
                    },
                    onStepContinue: () {
                      final err = _validateStep(_currentStep, draft);
                      if (err != null) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(err)));
                        return;
                      }
                      if (_currentStep == _stepCount - 1) {
                        _commit(draft, playerTemplates);
                      } else {
                        _goToStep(_currentStep + 1);
                      }
                    },
                    onStepCancel: () {
                      if (_currentStep == 0) {
                        context.pop();
                      } else {
                        _goToStep(_currentStep - 1);
                      }
                    },
                    controlsBuilder: (ctx, details) {
                      final isLast = _currentStep == _stepCount - 1;
                      return Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Row(
                          children: [
                            FilledButton(
                              onPressed:
                                  _committing ? null : details.onStepContinue,
                              child: _committing && isLast
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : Text(isLast ? L10n.of(context)!.btnCreate : L10n.of(context)!.btnContinue),
                            ),
                            const SizedBox(width: 8),
                            TextButton(
                              onPressed:
                                  _committing ? null : details.onStepCancel,
                              child: Text(_currentStep == 0 ? L10n.of(context)!.btnCancel : L10n.of(context)!.btnBack),
                            ),
                          ],
                        ),
                      );
                    },
                    steps: [
                      Step(
                        title: Text(L10n.of(context)!.wizardStepIdentity),
                        isActive: _currentStep >= 0,
                        state: _stateFor(0, draft),
                        content: _StepBody(
                          key: _stepperScroll.bodyKeys[0],
                          active: _currentStep == 0,
                          child: _IdentityStep(
                            draft: draft,
                            notifier: notifier,
                            worlds: worlds,
                            templates: playerTemplates,
                            freeTemplates: [
                              ...?ref.watch(userTemplatesProvider).valueOrNull,
                            ],
                            onFreePicked: _startFree,
                            alignments: _alignments,
                            activatingWorld: _activatingWorld,
                            onWorldPicked: _activateWorld,
                            onUserPickedWorld: () {
                              if (!_userPickedWorld) {
                                setState(() => _userPickedWorld = true);
                              }
                            },
                          ),
                        ),
                      ),
                      Step(
                        title: Text(L10n.of(context)!.wizardStepSpecies),
                        isActive: _currentStep >= 1,
                        state: _stateFor(1, draft),
                        content: _StepBody(
                          key: _stepperScroll.bodyKeys[1],
                          active: _currentStep == 1,
                          child: _RaceStep(draft: draft, notifier: notifier),
                        ),
                      ),
                      Step(
                        title: Text(L10n.of(context)!.wizardStepClass),
                        isActive: _currentStep >= 2,
                        state: _stateFor(2, draft),
                        content: _StepBody(
                          key: _stepperScroll.bodyKeys[2],
                          active: _currentStep == 2,
                          child: _EntityPickStep(
                            title: L10n.of(context)!.wizardStepClass,
                            slugs: const ['class'],
                            selectedId: draft.classId,
                            onChanged: notifier.setClass,
                          ),
                        ),
                      ),
                      Step(
                        title: Text(L10n.of(context)!.wizardStepSubclass),
                        isActive: _currentStep >= 3,
                        state: _stateFor(3, draft),
                        content: _StepBody(
                          key: _stepperScroll.bodyKeys[3],
                          active: _currentStep == 3,
                          child:
                              SubclassStep(draft: draft, notifier: notifier),
                        ),
                      ),
                      Step(
                        title: Text(L10n.of(context)!.wizardStepBackground),
                        isActive: _currentStep >= 4,
                        state: _stateFor(4, draft),
                        content: _StepBody(
                          key: _stepperScroll.bodyKeys[4],
                          active: _currentStep == 4,
                          child: _EntityPickStep(
                            title: L10n.of(context)!.wizardStepBackground,
                            slugs: const ['background'],
                            selectedId: draft.backgroundId,
                            onChanged: notifier.setBackground,
                            optional: true,
                          ),
                        ),
                      ),
                      Step(
                        title: Text(L10n.of(context)!.wizardStepAbilities),
                        isActive: _currentStep >= 5,
                        state: _stateFor(5, draft),
                        content: _StepBody(
                          key: _stepperScroll.bodyKeys[5],
                          active: _currentStep == 5,
                          child:
                              _AbilitiesStep(draft: draft, notifier: notifier),
                        ),
                      ),
                      Step(
                        title: Text(L10n.of(context)!.wizardStepFeats),
                        isActive: _currentStep >= 6,
                        state: _stateFor(6, draft),
                        content: _StepBody(
                          key: _stepperScroll.bodyKeys[6],
                          active: _currentStep == 6,
                          child: FeatsStep(draft: draft, notifier: notifier),
                        ),
                      ),
                      Step(
                        title: Text(L10n.of(context)!.wizardStepProficiencies),
                        isActive: _currentStep >= 7,
                        state: _stateFor(7, draft),
                        content: _StepBody(
                          key: _stepperScroll.bodyKeys[7],
                          active: _currentStep == 7,
                          child: ProficienciesStep(
                              draft: draft, notifier: notifier),
                        ),
                      ),
                      Step(
                        title: Text(L10n.of(context)!.wizardStepSpells),
                        isActive: _currentStep >= 8,
                        state: _stateFor(8, draft),
                        content: _StepBody(
                          key: _stepperScroll.bodyKeys[8],
                          active: _currentStep == 8,
                          child:
                              SpellsStep(draft: draft, notifier: notifier),
                        ),
                      ),
                      Step(
                        title: Text(L10n.of(context)!.wizardStepEquipment),
                        isActive: _currentStep >= 9,
                        state: _stateFor(9, draft),
                        content: _StepBody(
                          key: _stepperScroll.bodyKeys[9],
                          active: _currentStep == 9,
                          child:
                              EquipmentStep(draft: draft, notifier: notifier),
                        ),
                      ),
                      Step(
                        title: Text(L10n.of(context)!.wizardStepPersonality),
                        isActive: _currentStep >= 10,
                        state: _stateFor(10, draft),
                        content: _StepBody(
                          key: _stepperScroll.bodyKeys[10],
                          active: _currentStep == 10,
                          child: PersonalityStep(
                              draft: draft, notifier: notifier),
                        ),
                      ),
                      Step(
                        title: Text(L10n.of(context)!.wizardStepReview),
                        isActive: _currentStep >= 11,
                        state: _stateFor(11, draft),
                        content: _StepBody(
                          key: _stepperScroll.bodyKeys[11],
                          active: _currentStep == 11,
                          child: _ReviewStep(draft: draft),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static const _stepCount = 12;

  StepState _stateFor(int index, CharacterDraft draft) {
    if (_currentStep == index) return StepState.editing;
    if (_validateStep(index, draft) == null) return StepState.complete;
    return StepState.indexed;
  }

  String? _firstErrorBefore(int target, CharacterDraft draft) {
    for (var i = 0; i < target; i++) {
      final err = _validateStep(i, draft);
      if (err != null) return L10n.of(context)!.wizardStepError('${i + 1}', err);
    }
    return null;
  }

  String? _validateStep(int index, CharacterDraft draft) {
    return switch (index) {
      0 => _validateIdentity(draft),
      1 => draft.raceId == null ? L10n.of(context)!.wizardPickRace : null,
      2 => draft.classId == null ? L10n.of(context)!.wizardPickClass : null,
      3 => null,
      4 => null,
      5 => AbilityScoreValidator.validate(
              method: draft.abilityMethod,
              scores: draft.baseAbilities,
            ) ??
            AbilityScoreValidator.validateBackgroundAsi(draft.racialBonuses),
      6 => validateFeatsStep(draft, _wizardEntities()),
      7 => _validateProficiencies(draft),
      8 => _validateSpells(draft),
      9 => null,
      10 => null, // personality is optional
      11 => null,
      _ => null,
    };
  }

  /// Spell-pick caps check. Mirrors the Spells step's own derivation so
  /// the wizard can flag an incomplete picker. Empty spell catalogs in
  /// the active campaign suppress the check — no fail on missing data.
  String? _validateSpells(CharacterDraft draft) {
    final entities = _wizardEntities();
    final classEntity =
        draft.classId == null ? null : entities[draft.classId];
    if (classEntity == null) return null;
    final kind = effectiveCasterKind(classEntity,
        draft.subclassId == null ? null : entities[draft.subclassId]);
    if (kind == CasterKind.none) return null;

    final cantripCap = levelTableValue(
            classEntity.fields['cantrips_known_by_level'], draft.level) ??
        defaultCantripsKnown(kind, draft.level);
    final preparedCap = levelTableValue(
            classEntity.fields['prepared_spells_by_level'], draft.level) ??
        defaultPreparedSpells(kind, draft.level);

    // Adımın kendi yüklemiyle aynı olmalı: sadece `class_refs`'e bakan eski
    // sayım, paket büyülerinde (hepsinde `class_refs` boş) 0 döndürüp
    // kontrolü tamamen susturuyordu.
    final spellCount = entities.values
        .where((e) =>
            e.categorySlug == 'spell' &&
            spellMatchesClass(e, classEntity, entities))
        .length;
    if (spellCount == 0) return null;

    // Spell slots are no longer required to be filled — players may leave
    // them empty and pick remaining spells in the editor later. Only fail
    // when the draft somehow holds *more* than the SRD cap.
    if (cantripCap > 0 && draft.cantripIds.length > cantripCap) {
      return L10n.of(context)!.wizardMaxCantrips('$cantripCap');
    }
    if (preparedCap > 0 && draft.preparedSpellIds.length > preparedCap) {
      return L10n.of(context)!.wizardMaxSpells('$preparedCap');
    }
    return null;
  }

  /// Caps check for the Proficiencies & Languages step. We can only know
  /// the caps when the class and background entities are already loaded,
  /// so look them up here rather than relying on draft-only data. Empty
  /// option lists in the active campaign suppress the cap — the wizard
  /// shouldn't block when the world author hasn't seeded the lookup yet.
  String? _validateProficiencies(CharacterDraft draft) {
    final entities = _wizardEntities();
    int intField(Entity? e, String key) {
      final v = e?.fields[key];
      if (v is int) return v;
      if (v is String) return int.tryParse(v) ?? 0;
      return 0;
    }

    List<String> listField(Entity? e, String key) {
      final v = e?.fields[key];
      if (v is List) return v.whereType<String>().toList();
      return const [];
    }

    final classEntity =
        draft.classId == null ? null : entities[draft.classId];
    final skillCap = intField(classEntity, 'skill_proficiency_choice_count');
    final toolCap = intField(classEntity, 'tool_proficiency_count');
    const languageCap = OriginConstants.standardLanguageChoiceCount;
    final skillOptionsCount =
        listField(classEntity, 'skill_proficiency_options').length;
    final toolOptionsCount =
        listField(classEntity, 'tool_proficiency_options').length;
    final languageOptionsCount =
        entities.values.where((e) => e.categorySlug == 'language').length;

    // Caps are upper bounds only — players may leave some slots empty and
    // pick remaining proficiencies in the editor later. Only fail when the
    // draft exceeds the SRD cap.
    if (skillCap > 0 &&
        skillOptionsCount > 0 &&
        draft.skillChoiceIds.length > skillCap) {
      return L10n.of(context)!.wizardMaxSkills('$skillCap');
    }
    if (toolCap > 0 &&
        toolOptionsCount > 0 &&
        draft.toolChoiceIds.length > toolCap) {
      return L10n.of(context)!.wizardMaxTools('$toolCap');
    }
    if (languageOptionsCount > 0 &&
        draft.languageChoiceIds.length > languageCap) {
      return L10n.of(context)!.wizardMaxLanguages('$languageCap');
    }
    // Weapon Mastery cap at L1 — computed from auto-granted class feats.
    if (classEntity != null) {
      final subclassEntity =
          draft.subclassId == null ? null : entities[draft.subclassId];
      final masteryCap = resolveWeaponMasteryCountAt(
        classEntity: classEntity,
        subclassEntity: subclassEntity,
        level: draft.level,
        entities: entities,
      );
      if (masteryCap > 0 &&
          draft.weaponMasteryChoiceIds.length > masteryCap) {
        return L10n.of(context)!.wizardMaxMasteries(masteryCap);
      }
    }
    return null;
  }

  String? _validateIdentity(CharacterDraft d) {
    if (d.name.trim().isEmpty) return L10n.of(context)!.wizardNameRequiredErr;
    if (d.templateId.isEmpty) return L10n.of(context)!.wizardTemplateRequiredErr;
    // World is optional — when left blank the commit step falls back to
    // the auto-provisioned SRD 5.2.1 default world.
    if (d.level < 1 || d.level > 20) return L10n.of(context)!.wizardLevelRangeErr;
    return null;
  }

  Future<void> _commit(
    CharacterDraft draft,
    List<WorldSchema> templates,
  ) async {
    final template = templates
        .where((t) => t.schemaId == draft.templateId)
        .firstOrNull;
    if (template == null) {
      _snack('Selected template no longer available.');
      return;
    }
    final playerCat = findPlayerCategory(template);
    if (playerCat == null) {
      _snack('Template has no Player category.');
      return;
    }
    setState(() => _committing = true);
    try {
      // Empty world is intentional — the character runs against the
      // bundled SRD entity map. Editor falls back to
      // [builtinSrdEntitiesProvider] when worldId is null.
      String? resolvedWorldId =
          draft.worldId.isEmpty ? null : draft.worldId;
      // Cold-open fallback: draft.worldId may still be empty if the user
      // hit Create before activeCampaignProvider populated. Use the
      // canonical id directly so the new char binds to the open world
      // instead of becoming orphan. Skip when the user explicitly picked
      // "Built-in SRD" — empty worldId then is a deliberate choice.
      if (!_userPickedWorld) {
        resolvedWorldId ??= ref.read(activeCampaignIdProvider).valueOrNull;
      }
      final entities = _wizardEntities();
      Entity? lookup(String? id) =>
          id == null ? null : entities[id];

      final featContributions =
          deriveFeatChoiceContributions(draft, entities);
      final seed = buildSeedFields(
        config: ref.read(ruleConfigProvider),
        draft: draft,
        playerCat: playerCat,
        race: lookup(draft.raceId),
        characterClass: lookup(draft.classId),
        background: lookup(draft.backgroundId),
        featContributions: featContributions,
        entities: entities,
      );
      // Stamp the chosen standalone packages so the editor can re-resolve
      // species/class/spell refs that live outside the built-in pack. Stamped
      // even when the char binds to a world: the cold-open fallback above can
      // bind one the user never picked, and the campaign map doesn't
      // necessarily carry the packages the wizard resolved against.
      if (draft.sourcePackages.isNotEmpty) {
        seed['source_packages'] = List<String>.from(draft.sourcePackages);
      }

      final created =
          await ref.read(characterListProvider.notifier).create(
                name: draft.name.trim(),
                template: template,
                worldId: resolvedWorldId,
                description: draft.description.trim(),
                tags: draft.tags,
                portraitPath: draft.portraitPath,
                seedFields: seed,
              );
      if (!mounted) return;
      context.pushReplacement('/character/${created.id}');
    } catch (e) {
      if (mounted) _snack('Failed to create character: $e');
    } finally {
      if (mounted) setState(() => _committing = false);
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

/// Flatten a grant list to plain entity ids.
///
/// Most grant fields are relation lists of resolved id strings, but
/// `granted_senses` rows are `{sense_ref, range_ft}` maps so a card can state
/// "Darkvision 60 ft". The PC's own `senses` field is a plain relation list, so
/// the range is dropped here and the resolved sheet carries it instead
/// (`EffectiveCharacter.senseRanges`).
List<String> _grantIds(List<dynamic> raw, Map<String, Entity> byId) {
  final out = <String>[];
  for (final row in raw) {
    if (row is String) {
      if (row.isNotEmpty) out.add(row);
    } else if (row is Map) {
      // `{sense_ref|ref: ...}` wrapper rows first, then the bare envelope.
      // Both inner values can still be a `{_ref|slug|_lookup, name}` map —
      // blueprint-authored content carries names, not ids, so accepting only
      // `String` dropped every packaged grant on the floor (audit U1).
      final inner = row['sense_ref'] ?? row['ref'];
      final id = (inner is String && inner.isNotEmpty)
          ? inner
          : resolveEntityRef(inner ?? row, byId);
      if (id != null && id.isNotEmpty) out.add(id);
    }
  }
  return out;
}

/// Builds the entity.fields map seed: ability scores, level, alignment,
/// race/class/background relations, derived combat stats. Pure; no UI.
///
/// Field keys vary across templates (v2 builtin uses `species_ref` /
/// `class_refs` / `background_ref` / `alignment_ref`; legacy default uses
/// `race` / `class_` / `background` / `alignment`). Each conceptual seed
/// resolves to whichever key the [playerCat] actually exposes, so the
/// wizard works on both schemas without forking.
Map<String, dynamic> buildSeedFields({
  required CharacterDraft draft,
  required EntityCategorySchema playerCat,
  required Entity? race,
  required Entity? characterClass,
  required Entity? background,
  FeatChoiceContributions? featContributions,
  Map<String, Entity> entities = const {},
  RuleConfig config = RuleConfig.dnd5eDefaults,
}) {
  final featBumps = featContributions?.abilityBumps ?? const <String, int>{};
  // SRD 2024 p.83: background ASIs (`draft.racialBonuses`) flow through the
  // separate `background_asi` field so [CharacterResolver] can gate them by
  // `background.ability_score_options` and surface the source on the sheet.
  // `base_abilities` stays the raw allocation (point buy / standard array /
  // random) plus feat choice-group ability picks (which the wizard resolves
  // pre-save because the resolver does not currently walk feat choice groups).
  // `stat_block` keeps the fully summed view so the editor stat chips render
  // without re-running the resolver.
  final rawWithFeat = <String, int>{
    for (final k in kAbilityKeys)
      k: (draft.baseAbilities[k] ?? 10) + (featBumps[k] ?? 0),
  };
  final stat = <String, int>{
    for (final k in kAbilityKeys)
      k: rawWithFeat[k]! + (draft.racialBonuses[k] ?? 0),
  };
  final backgroundAsi = <String, int>{
    for (final k in kAbilityKeys)
      if ((draft.racialBonuses[k] ?? 0) != 0) k: draft.racialBonuses[k]!,
  };
  final conMod = abilityModifier(stat['CON'] ?? 10);
  final dexMod = abilityModifier(stat['DEX'] ?? 10);

  final hitDie = _parseHitDie(characterClass?.fields['hit_die']);
  final maxHp = hitDie + conMod +
      (draft.level - 1) * (_hpPerLevel(config, hitDie) + conMod);
  final profBonus = config.proficiencyBonusFor(draft.level < 1 ? 1 : draft.level);

  final fieldsByKey = {for (final f in playerCat.fields) f.fieldKey: f};

  void writeRelation(
    Map<String, dynamic> out,
    List<String> candidateKeys,
    String? entityId,
  ) {
    if (entityId == null) return;
    for (final key in candidateKeys) {
      final f = fieldsByKey[key];
      if (f == null) continue;
      out[key] = f.isList ? [entityId] : entityId;
      return;
    }
  }

  void writeScalar(
    Map<String, dynamic> out,
    List<String> candidateKeys,
    Object value,
  ) {
    for (final key in candidateKeys) {
      if (!fieldsByKey.containsKey(key)) continue;
      out[key] = value;
      return;
    }
  }

  final out = <String, dynamic>{};
  if (fieldsByKey.containsKey('stat_block')) {
    out['stat_block'] = stat;
  }
  writeScalar(out, const ['level'], draft.level);
  if (draft.alignment.isNotEmpty) {
    writeScalar(out, const ['alignment_ref', 'alignment'], draft.alignment);
  }
  writeRelation(out, const ['species_ref', 'race'], race?.id);
  writeRelation(out, const ['class_refs', 'class_'], characterClass?.id);
  writeRelation(out, const ['background_ref', 'background'], background?.id);
  // Subclass, like the other origin relations, has to land on the schema's
  // own relation field. Writing only the resolver-side `subclass_id` left
  // `subclass_refs` at its `[]` default, so the sheet showed no subclass and
  // the level-up planner re-asked for one at L3.
  writeRelation(out, const ['subclass_refs'], draft.subclassId);
  writeScalar(out, const ['proficiency_bonus'], profBonus);
  // Species drives Walk speed & size — fall back to SRD medium humanoid
  // defaults when the species entity hasn't been populated yet.
  final speedFt = race?.fields['speed_ft'] is int
      ? race!.fields['speed_ft'] as int
      : 30;
  final sizeRef = race?.fields['size_ref'] is String
      ? race!.fields['size_ref'] as String
      : null;
  if (fieldsByKey.containsKey('combat_stats')) {
    out['combat_stats'] = {
      'hp': maxHp,
      'max_hp': maxHp,
      'ac': 10 + dexMod,
      'speed': '$speedFt ft',
      'level': draft.level,
      'initiative': dexMod >= 0 ? '+$dexMod' : '$dexMod',
      'cr': '',
      'xp': 0,
    };
  }
  if (fieldsByKey.containsKey('extra_hp')) {
    out['extra_hp'] = 0;
  }
  if (fieldsByKey.containsKey('speed_walk_ft')) {
    out['speed_walk_ft'] = speedFt;
  }
  for (final extra in const [
    'speed_burrow_ft',
    'speed_climb_ft',
    'speed_fly_ft',
    'speed_swim_ft',
  ]) {
    if (!fieldsByKey.containsKey(extra)) continue;
    final v = race?.fields[extra];
    if (v is int && v > 0) out[extra] = v;
  }
  if (sizeRef != null && fieldsByKey.containsKey('size_ref')) {
    out['size_ref'] = sizeRef;
  }
  if (fieldsByKey.containsKey('xp')) out['xp'] = 0;
  if (fieldsByKey.containsKey('initiative_modifier')) {
    out['initiative_modifier'] = dexMod;
  }

  // Class levels — v2 schema's class_levels levelTable expects
  // {classSlug: level}. Seed if class chosen.
  if (characterClass != null && fieldsByKey.containsKey('class_levels')) {
    out['class_levels'] = {characterClass.id: draft.level};
  }

  // Resolver inputs — these keys are read by CharacterResolver. They live
  // outside the player-category schema (template-agnostic) so we always
  // write them regardless of fieldsByKey.
  out['race_id'] = draft.raceId ?? '';
  out['subspecies_id'] = draft.subspeciesId ?? '';
  out['background_id'] = draft.backgroundId ?? '';
  out['subclass_id'] = draft.subclassId ?? '';
  // Origin feat: built-in stores a resolved id, packaged stores a softRef
  // `{slug, name}` — resolve both so packaged backgrounds grant their feat.
  final originFeatId =
      resolveEntityRef(background?.fields['origin_feat_ref'], entities);
  out['feat_ids'] = [
    ?originFeatId,
    // Cleric Divine Order / Druid Primal Order are stored as feats so the
    // resolver's proficiency_grant pass applies the weapon/armor bonuses.
    if (draft.l1OrderChoiceId != null && draft.l1OrderChoiceId!.isNotEmpty)
      draft.l1OrderChoiceId!,
    ...draft.featIds,
  ];
  // Mirror onto the visible `feats` relation list so the card renders them.
  if (fieldsByKey.containsKey('feats')) {
    final featIds = (out['feat_ids'] as List).whereType<String>().toList();
    out['feats'] = featIds;
  }
  out['equipment_choices'] = Map<String, String>.from(draft.equipmentChoices);
  out['feat_choices'] = Map<String, String>.from(draft.originFeatChoices);
  out['base_abilities'] = rawWithFeat;
  out['background_asi'] = backgroundAsi;
  // Class skill/tool picks + background language picks. Mirrored to the PC
  // category's matching ref lists when present so the editor renders them
  // without further work.
  final featSkillIds = featContributions?.skillIds ?? const <String>[];
  final featToolIds = featContributions?.toolIds ?? const <String>[];
  final featCantripIds = featContributions?.cantripIds ?? const <String>[];
  final featPreparedIds = featContributions?.preparedSpellIds ?? const <String>[];
  out['skill_choice_ids'] = [
    ...draft.skillChoiceIds,
    for (final id in featSkillIds)
      if (!draft.skillChoiceIds.contains(id)) id,
  ];
  out['tool_choice_ids'] = [
    ...draft.toolChoiceIds,
    for (final id in featToolIds)
      if (!draft.toolChoiceIds.contains(id)) id,
  ];
  out['language_choice_ids'] = List<String>.from(draft.languageChoiceIds);

  void appendIds(List<String> targetKeys, Iterable<String> ids) {
    if (ids.isEmpty) return;
    for (final to in targetKeys) {
      if (!fieldsByKey.containsKey(to)) continue;
      final existing = (out[to] is List)
          ? List<String>.from(out[to] as List)
          : <String>[];
      for (final id in ids) {
        if (id.isEmpty) continue;
        if (!existing.contains(id)) existing.add(id);
      }
      out[to] = existing;
      return;
    }
  }

  // Skill / save proficiency-table population. The flat `skill_proficiencies`
  // and `saving_throw_proficiencies` ref fields no longer exist on the PC
  // schema — the `skills` and `saving_throws` proficiency tables are the
  // single source of truth, so flip their per-row `proficient` flags
  // directly. Skill IDs from the draft resolve to entity names; class
  // `saving_throw_refs` give the save-row names.
  final skillEntityIdSet = <String>{
    ...draft.skillChoiceIds,
    for (final id in featSkillIds)
      if (!draft.skillChoiceIds.contains(id)) id,
    ...resolveEntityRefList(background?.fields['granted_skill_refs'], entities),
    ...resolveEntityRefList(
        race?.fields['granted_skill_proficiencies'], entities),
  };
  final skillNames = <String>{
    for (final id in skillEntityIdSet)
      if (entities[id] != null) entities[id]!.name,
  };
  if (fieldsByKey.containsKey('skills')) {
    out['skills'] = {
      'rows': [
        for (final p in kDnd5eSkills)
          {
            'name': p.name,
            'ability': p.ability,
            'proficient': skillNames.contains(p.name),
            'expertise': false,
            'misc': 0,
          },
      ],
    };
  }
  if (fieldsByKey.containsKey('saving_throws')) {
    final saveNames = <String>{};
    final raw = characterClass?.fields['saving_throw_refs'];
    if (raw is List) {
      for (final r in raw) {
        if (r is Map && r['name'] is String) {
          saveNames.add(r['name'] as String);
        } else if (r is String) {
          final e = entities[r];
          if (e != null) saveNames.add(e.name);
        }
      }
    }
    out['saving_throws'] = {
      'rows': [
        for (final p in kDnd5eSavingThrows)
          {
            'name': p.name,
            'ability': p.ability,
            'proficient': saveNames.contains(p.name),
            'expertise': false,
            'misc': 0,
          },
      ],
    };
  }
  appendIds(
    const ['tool_proficiencies'],
    [
      ...draft.toolChoiceIds,
      for (final id in featToolIds)
        if (!draft.toolChoiceIds.contains(id)) id,
      // Class-granted tools (Druid Herbalism Kit, Rogue Thieves' Tools) and
      // background-granted tools (Acolyte Calligrapher's Supplies). Refs may be
      // plain ids or softRef maps — resolve both.
      ...resolveEntityRefList(
          characterClass?.fields['granted_tool_refs'], entities),
      ...resolveEntityRefList(background?.fields['granted_tool_refs'], entities),
      // Soldier-style background variant pick (e.g. one Gaming Set type).
      if (draft.backgroundToolVariantId != null &&
          draft.backgroundToolVariantId!.isNotEmpty)
        draft.backgroundToolVariantId!,
    ],
  );
  appendIds(
    const ['language_refs', 'languages'],
    [
      ...draft.languageChoiceIds,
      ...draft.bonusLanguageChoiceIds,
    ],
  );
  // Weapon Mastery picks — `weapon_masteries` is consumed by the editor + the
  // attack pipeline. Wizard didn't populate it before, so masteries had to be
  // resolved post-creation via the pending dialog. Now writes inline picks.
  if (draft.weaponMasteryChoiceIds.isNotEmpty) {
    appendIds(const ['weapon_masteries'], draft.weaponMasteryChoiceIds);
    // Also mirror onto the resolver-input side so editor can read without
    // going through the player category.
    final existing = (out['weapon_masteries'] is List)
        ? List<String>.from(out['weapon_masteries'] as List)
        : <String>[];
    for (final id in draft.weaponMasteryChoiceIds) {
      if (!existing.contains(id)) existing.add(id);
    }
    out['weapon_masteries'] = existing;
  }
  // Class-derived proficiency lists (weapon categories + armor trainings).
  // Mirrors CharacterResolver Pass 8's read-time merge so the PC entity carries
  // the lists too — opening the card in the editor shows them without needing
  // to re-run the resolver. Resolver still merges at runtime as a safety net.
  if (characterClass != null) {
    final orderFeatEntity = (draft.l1OrderChoiceId != null &&
            draft.l1OrderChoiceId!.isNotEmpty)
        ? entities[draft.l1OrderChoiceId]
        : null;
    List<String> stringList(Object? v) =>
        v is List ? v.whereType<String>().toList() : const <String>[];
    final weaponCats = ProficienciesStep.mergeProficiencyRefs(
      base: stringList(characterClass.fields['weapon_proficiency_categories']),
      featFields: orderFeatEntity?.fields,
      grantKey: 'granted_weapon_proficiencies',
    );
    final armorCats = ProficienciesStep.mergeProficiencyRefs(
      base: stringList(characterClass.fields['armor_training_refs']),
      featFields: orderFeatEntity?.fields,
      grantKey: 'granted_armor_proficiencies',
    );
    if (weaponCats.isNotEmpty) {
      appendIds(const ['weapon_proficiency_categories'], weaponCats);
    }
    if (armorCats.isNotEmpty) {
      appendIds(const ['armor_trainings'], armorCats);
    }
  }
  // PC schema's spell list is `spells_known` with hasEquip-style per-row
  // "prepared" flag. Cantrips have no slot cost so we flag them prepared by
  // default; chosen prepared spells get the same. The widget parses both
  // flat-id and `{id, equipped}` shapes — write the richer shape so the
  // prepared flag survives the round-trip.
  if (fieldsByKey.containsKey('spells_known')) {
    final existing = (out['spells_known'] is List)
        ? List<Map<String, dynamic>>.from(
            (out['spells_known'] as List).whereType<Map>().map(
                  (m) => Map<String, dynamic>.from(m),
                ),
          )
        : <Map<String, dynamic>>[];
    final seen = {
      for (final r in existing) r['id']?.toString(): true,
    };
    void add(Iterable<String> ids, {required bool prepared}) {
      for (final id in ids) {
        if (id.isEmpty || seen.containsKey(id)) continue;
        existing.add({'id': id, 'equipped': prepared, 'source': 'auto'});
        seen[id] = true;
      }
    }

    add(draft.cantripIds, prepared: true);
    add(featCantripIds, prepared: true);
    add(draft.preparedSpellIds, prepared: true);
    add(featPreparedIds, prepared: true);
    out['spells_known'] = existing;
  }
  out['cantrip_ids'] = [
    ...draft.cantripIds,
    for (final id in featCantripIds)
      if (!draft.cantripIds.contains(id)) id,
  ];
  out['prepared_spell_ids'] = [
    ...draft.preparedSpellIds,
    for (final id in featPreparedIds)
      if (!draft.preparedSpellIds.contains(id)) id,
  ];

  // Personality / flavor — write to dedicated PC fields when the
  // template declares them; otherwise stash under a single
  // `personality` map so editor can surface them later.
  void writeText(List<String> candidateKeys, String value) {
    if (value.isEmpty) return;
    for (final key in candidateKeys) {
      if (!fieldsByKey.containsKey(key)) continue;
      out[key] = value;
      return;
    }
  }

  writeText(const ['personality_traits'], draft.personalityTraits);
  writeText(const ['ideals'], draft.ideals);
  writeText(const ['bonds'], draft.bonds);
  writeText(const ['flaws'], draft.flaws);
  writeText(const ['backstory'], draft.backstory);
  writeText(const ['trinket'], draft.trinket);
  // Mirror unconditionally on the resolver-input side so future editor
  // features can read these without going through the player category.
  out['personality_traits'] = draft.personalityTraits;
  out['ideals'] = draft.ideals;
  out['bonds'] = draft.bonds;
  out['flaws'] = draft.flaws;
  out['backstory'] = draft.backstory;
  out['trinket'] = draft.trinket;
  // Background `granted_skill_refs` is already folded into [skillEntityIdSet]
  // above and reflected in the populated `skills` proficiency table.

  // Materialise the equipment-choice selection. For each picked
  // {group_id: option_id} pair, walk the source entity's
  // `equipment_choice_groups` list, find the chosen option, then append
  // its `items[].ref` entity IDs to the PC's inventory and sum
  // `gold_gp` into the gp purse.
  final equipmentItemIds = <String>[];
  var goldGain = 0;
  void absorbFrom(Entity? src) {
    if (src == null) return;
    // Unconditional kit (`default_inventory_refs`) — resolver already lists
    // it on the sheet summary; the PC inventory needs it too.
    equipmentItemIds
        .addAll(resolveEntityRefList(src.fields['default_inventory_refs'], entities));
    final raw = src.fields['equipment_choice_groups'];
    if (raw is! List) return;
    for (final g in raw) {
      if (g is! Map) continue;
      final groupId = g['group_id']?.toString() ?? '';
      // Storage key is scoped by source entity id so class + background
      // picks don't collide on identical group_ids (e.g. both 'A').
      final options = g['options'];
      if (options is! List) continue;
      // No pick made → default to the first option (SRD kit "A") so skipping
      // the equipment step doesn't leave the sheet empty. Recorded so the
      // resolver sees the same choice.
      var optionId = draft.equipmentChoices['${src.id}:$groupId'];
      if (optionId == null || optionId.isEmpty) {
        final first = options.whereType<Map>().firstOrNull;
        optionId = first?['option_id']?.toString();
        if (optionId == null || optionId.isEmpty) continue;
        (out['equipment_choices'] as Map<String, String>)['${src.id}:$groupId'] =
            optionId;
      }
      for (final o in options) {
        if (o is! Map) continue;
        if (o['option_id']?.toString() != optionId) continue;
        final items = o['items'];
        if (items is List) {
          for (final i in items) {
            if (i is! Map) continue;
            final qty = i['quantity'] is int ? i['quantity'] as int : 1;
            // Audit **B6**: `ref` is a plain id only for in-pack items. A
            // packaged background links the built-in catalog by softRef Map,
            // which `ref is String` silently dropped — the wizard listed the
            // item and the sheet never got it.
            final id = resolveEntityRef(i['ref'], entities);
            if (id != null) {
              for (var n = 0; n < qty; n++) {
                equipmentItemIds.add(id);
              }
            }
          }
        }
        final gold = o['gold_gp'];
        if (gold is int) goldGain += gold;
      }
    }
  }

  absorbFrom(characterClass);
  absorbFrom(background);

  if (equipmentItemIds.isNotEmpty) {
    // Inventory keeps duplicates — 2× handaxe is two list entries, not
    // one. We deliberately don't dedupe like appendIds does.
    for (final key in const ['inventory', 'equipment_refs']) {
      if (!fieldsByKey.containsKey(key)) continue;
      final existing = (out[key] is List)
          ? List<String>.from(out[key] as List)
          : <String>[];
      existing.addAll(equipmentItemIds);
      out[key] = existing;
      break;
    }
  }
  if (goldGain > 0 && fieldsByKey.containsKey('gp')) {
    final existing = (out['gp'] is int) ? out['gp'] as int : 0;
    out['gp'] = existing + goldGain;
  }
  // SRD §1 "Starting at Higher Levels" — auto-add the GP bundle the table
  // specifies (1d10 resolved to the average roll = 6). Magic items stay
  // advisory because rarity-picked items require DM curation; the panel on
  // the Identity step lists what's recommended.
  if (draft.level > 1 && fieldsByKey.containsKey('gp')) {
    int bonusGp = 0;
    if (draft.level >= 17) {
      bonusGp = 20000 + 6 * 250;
    } else if (draft.level >= 11) {
      bonusGp = 5000 + 6 * 250;
    } else if (draft.level >= 5) {
      bonusGp = 500 + 6 * 25;
    }
    if (bonusGp > 0) {
      final existing = (out['gp'] is int) ? out['gp'] as int : 0;
      out['gp'] = existing + bonusGp;
    }
  }

  // Inherit granted refs from each source entity (race / class / subclass)
  // onto the PC. Source keys (`granted_*`) come from the producer schemas;
  // PC sink keys differ per category (e.g. `resistance_refs` not
  // `granted_damage_resistances`), so we map per pair and write into the
  // first sink key that the PC schema actually exposes.
  void copyListFrom(
    Entity src,
    String fromKey,
    List<String> toKeys,
  ) {
    final raw = src.fields[fromKey];
    if (raw is! List) return;
    final ids = _grantIds(raw, entities);
    if (ids.isEmpty) return;
    for (final to in toKeys) {
      if (!fieldsByKey.containsKey(to)) continue;
      final existing = (out[to] is List)
          ? List<String>.from(out[to] as List)
          : <String>[];
      for (final id in ids) {
        if (!existing.contains(id)) existing.add(id);
      }
      out[to] = existing;
      return;
    }
  }

  void absorbGrants(Entity? src) {
    if (src == null) return;
    copyListFrom(src, 'trait_refs', const ['trait_refs']);
    copyListFrom(src, 'action_refs', const ['action_refs']);
    copyListFrom(src, 'bonus_action_refs', const ['bonus_action_refs']);
    copyListFrom(src, 'reaction_refs', const ['reaction_refs']);
    copyListFrom(src, 'granted_action_refs', const ['action_refs']);
    copyListFrom(src, 'granted_bonus_action_refs', const ['bonus_action_refs']);
    copyListFrom(src, 'granted_reaction_refs', const ['reaction_refs']);
    copyListFrom(src, 'granted_languages', const ['language_refs', 'languages']);
    copyListFrom(src, 'granted_senses', const ['senses']);
    copyListFrom(src, 'granted_damage_resistances',
        const ['resistance_refs', 'damage_resistances']);
    copyListFrom(src, 'granted_damage_immunities',
        const ['damage_immunity_refs', 'damage_immunities']);
    copyListFrom(src, 'granted_damage_vulnerabilities',
        const ['vulnerability_refs', 'damage_vulnerabilities']);
    copyListFrom(src, 'granted_condition_immunities',
        const ['condition_immunity_refs', 'condition_immunities']);
    // `granted_skill_proficiencies` is folded into the `skills` table above.
  }

  // Race first so its grants land before class/subclass — order is cosmetic
  // (lists dedupe), but keeps trait_refs in a predictable layer.
  absorbGrants(race);
  absorbGrants(characterClass);
  final subclassEntity =
      draft.subclassId == null ? null : entities[draft.subclassId];
  absorbGrants(subclassEntity);

  // Subspecies / ancestry — `subspecies_id` carries the picked subspecies
  // entity id (new model) or, for legacy data, the option name. Resolve the
  // first-class `subspecies` entity (mirroring CharacterResolver) and absorb
  // its grants; else fall back to a nested `subspecies_options` row.
  if (draft.subspeciesId != null && draft.subspeciesId!.isNotEmpty && race != null) {
    final key = draft.subspeciesId!;
    Entity? sub = entities[key];
    if (sub == null || sub.categorySlug != 'subspecies') {
      sub = null;
      for (final e in subspeciesForSpecies(race.id, entities)) {
        if (e.name == key ||
            e.fields['legacy_subspecies_key']?.toString() == key) {
          sub = e;
          break;
        }
      }
    }
    if (sub != null) {
      absorbGrants(sub);
    } else {
      final raw = race.fields['subspecies_options'];
      if (raw is List) {
        for (final row in raw) {
          if (row is! Map) continue;
          if (row['name']?.toString() != key) continue;
          // Wrap the row in a synthetic Entity so absorbGrants can reuse the
          // same `copyListFrom(src, fromKey, toKeys)` walker.
          final syntheticFields = <String, dynamic>{
            for (final entry in row.entries) entry.key.toString(): entry.value,
          };
          absorbGrants(Entity(
            id: '__subspecies__',
            name: row['name']?.toString() ?? '',
            categorySlug: 'species',
            fields: syntheticFields,
          ));
          break;
        }
      }
    }
  }

  // Per-level class & subclass feature grants. `features` rows are
  // narrative-only by schema, but custom content can attach
  // `granted_modifiers` / `granted_*` ref lists on a row; absorb those
  // for rows whose level ≤ the draft level. Feature-row `effects` flow
  // through the resolver at read time; we only mirror ref-list grants
  // onto the PC entity here so the editor surface picks them up.
  void absorbFeatureRows(Entity? src) {
    if (src == null) return;
    final rows = src.fields['features'];
    if (rows is! List) return;
    for (final row in rows) {
      if (row is! Map) continue;
      final lvl = row['level'];
      if (lvl is! int || lvl > draft.level) continue;
      void copyRow(String fromKey, List<String> toKeys) {
        final raw = row[fromKey];
        if (raw is! List) return;
        final ids = _grantIds(raw, entities);
        if (ids.isEmpty) return;
        for (final to in toKeys) {
          if (!fieldsByKey.containsKey(to)) continue;
          final existing = (out[to] is List)
              ? List<String>.from(out[to] as List)
              : <String>[];
          for (final id in ids) {
            if (!existing.contains(id)) existing.add(id);
          }
          out[to] = existing;
          return;
        }
      }

      copyRow('granted_damage_resistances',
          const ['resistance_refs', 'damage_resistances']);
      copyRow('granted_damage_immunities',
          const ['damage_immunity_refs', 'damage_immunities']);
      copyRow('granted_damage_vulnerabilities',
          const ['vulnerability_refs', 'damage_vulnerabilities']);
      copyRow('granted_condition_immunities',
          const ['condition_immunity_refs', 'condition_immunities']);
      copyRow('granted_senses', const ['senses']);
      copyRow('granted_languages', const ['language_refs', 'languages']);
      copyRow('granted_feat_refs', const ['feats']);
      copyRow('granted_trait_refs', const ['trait_refs']);
      copyRow('granted_action_refs', const ['action_refs']);
      copyRow('granted_bonus_action_refs', const ['bonus_action_refs']);
      copyRow('granted_reaction_refs', const ['reaction_refs']);
    }
  }

  absorbFeatureRows(characterClass);
  absorbFeatureRows(subclassEntity);

  // Seed pending choices from class+level progression. Mirrors the level-up
  // dialog's emission so a freshly-created Cleric (Divine Order at L1) or any
  // other class flagged for a mandatory pick lands in the editor with a
  // resolvable `!` badge. From-level 0 captures every grant at or below the
  // draft level.
  //
  // Wizard steps don't gate progression on filling caps — the player may
  // skip cantrip/spell/feat picks and finalize anyway. Anything still
  // unresolved at finalize is persisted as a pending choice so the level-up
  // dialog and the editor's pending-choices panel can surface it later.
  final seededPending = <Map<String, dynamic>>[];

  if (characterClass != null) {
    final creationPlan = planLevelUp(
      fromLevel: 0,
      toLevel: draft.level,
      classEntity: characterClass,
      subclassEntity: subclassEntity,
      entities: entities,
      abilities: stat,
      classLevels: {characterClass.id: draft.level},
      config: config,
    );
    final pending = pendingChoicesFromPlan(
      plan: creationPlan,
      classId: characterClass.id,
      classLabel: characterClass.name,
      hasSubclass: subclassEntity != null,
    );
    // Caps the wizard validated against — used to compute remaining picks
    // for cantrip/spell pending choices.
    final kind = effectiveCasterKind(characterClass, subclassEntity);
    final cantripCap = kind == CasterKind.none
        ? 0
        : (levelTableValue(
                characterClass.fields['cantrips_known_by_level'], draft.level) ??
            defaultCantripsKnown(kind, draft.level));
    final preparedCap = kind == CasterKind.none
        ? 0
        : (levelTableValue(
                characterClass.fields['prepared_spells_by_level'], draft.level) ??
            defaultPreparedSpells(kind, draft.level));
    final cantripRemaining =
        (cantripCap - draft.cantripIds.length).clamp(0, cantripCap);
    final spellRemaining =
        (preparedCap - draft.preparedSpellIds.length).clamp(0, preparedCap);

    for (final p in pending) {
      switch (p.kind) {
        case PendingChoiceKind.subclass:
          // Wizard's subclass step resolves it inline when the user picks
          // one; only persist if the user skipped it.
          if (subclassEntity == null) seededPending.add(p.toMap());
        case PendingChoiceKind.cantrips:
          if (cantripRemaining > 0) {
            seededPending.add(
              newPendingChoice(
                kind: p.kind,
                level: p.level,
                classId: p.classId,
                classLabel: p.classLabel,
                count: cantripRemaining,
              ).toMap(),
            );
          }
        case PendingChoiceKind.spells:
          if (spellRemaining > 0) {
            seededPending.add(
              newPendingChoice(
                kind: p.kind,
                level: p.level,
                classId: p.classId,
                classLabel: p.classLabel,
                count: spellRemaining,
                maxSpellLevel: p.maxSpellLevel,
              ).toMap(),
            );
          }
        case PendingChoiceKind.weaponMastery:
          // Wizard's proficiencies step resolves masteries inline. Persist
          // only the unfilled remainder so the editor's pending panel can
          // pick up the slack when the player skipped the picker.
          final remaining =
              (p.count - draft.weaponMasteryChoiceIds.length).clamp(0, p.count);
          if (remaining > 0) {
            seededPending.add(
              newPendingChoice(
                kind: p.kind,
                level: p.level,
                classId: p.classId,
                classLabel: p.classLabel,
                count: remaining,
              ).toMap(),
            );
          }
        case PendingChoiceKind.divineOrder:
          // Wizard resolves the L1 Order pick (Cleric/Druid) inline. Skip
          // the pending entry when the user picked one.
          if (draft.l1OrderChoiceId == null ||
              draft.l1OrderChoiceId!.isEmpty) {
            seededPending.add(p.toMap());
          }
        case PendingChoiceKind.asiOrFeat:
        case PendingChoiceKind.fightingStyle:
        case PendingChoiceKind.featureOption:
        case PendingChoiceKind.skillProficiency:
        case PendingChoiceKind.toolProficiency:
        case PendingChoiceKind.languages:
        case PendingChoiceKind.expertise:
        case PendingChoiceKind.featAsi:
        case PendingChoiceKind.featChoice:
          // Wizard has no inline resolver for these — always persist so the
          // pending panel + level-up dialog can surface them.
          seededPending.add(p.toMap());
      }
    }
  }

  // Skipped wizard-step picks (Skills / Tools / Languages) — anything the
  // player left unselected in the Proficiencies step gets surfaced as a
  // pending upgrade on the character card, mirroring the spell-skip path
  // above. Field-key lookups are done with local helpers to mirror the
  // existing `_validateProficiencies` logic.
  int intOf(Object? v) {
    if (v is int) return v;
    if (v is String) return int.tryParse(v) ?? 0;
    return 0;
  }
  List<String> listOf(Object? v) {
    if (v is! List) return const [];
    return v.whereType<String>().toList();
  }

  if (characterClass != null) {
    final skillCap = intOf(characterClass.fields['skill_proficiency_choice_count']);
    final skillOptions =
        listOf(characterClass.fields['skill_proficiency_options']).length;
    if (skillCap > 0 && skillOptions > 0) {
      final remaining =
          (skillCap - draft.skillChoiceIds.length).clamp(0, skillCap);
      if (remaining > 0) {
        seededPending.add(newPendingChoice(
          kind: PendingChoiceKind.skillProficiency,
          level: draft.level,
          classId: characterClass.id,
          classLabel: characterClass.name,
          count: remaining,
        ).toMap());
      }
    }
    final toolCap = intOf(characterClass.fields['tool_proficiency_count']);
    final toolOptions =
        listOf(characterClass.fields['tool_proficiency_options']).length;
    if (toolCap > 0 && toolOptions > 0) {
      final remaining =
          (toolCap - draft.toolChoiceIds.length).clamp(0, toolCap);
      if (remaining > 0) {
        seededPending.add(newPendingChoice(
          kind: PendingChoiceKind.toolProficiency,
          level: draft.level,
          classId: characterClass.id,
          classLabel: characterClass.name,
          count: remaining,
        ).toMap());
      }
    }
  }
  // Subclass-driven bonus skill picks (e.g. Bard College of Lore L3 grants
  // 3 free skill picks via `bonus_skill_pick_count`). Mirrors the editor's
  // level-up subclass resolution; here it covers higher-level start chars
  // that pick a subclass through the wizard.
  if (subclassEntity != null) {
    final subSkillCount =
        intOf(subclassEntity.fields['bonus_skill_pick_count']);
    if (subSkillCount > 0) {
      seededPending.add(newPendingChoice(
        kind: PendingChoiceKind.skillProficiency,
        level: intOf(subclassEntity.fields['granted_at_level']) > 0
            ? intOf(subclassEntity.fields['granted_at_level'])
            : draft.level,
        classId: characterClass?.id,
        classLabel: subclassEntity.name,
        count: subSkillCount,
      ).toMap());
    }
    final subExpertiseCount =
        intOf(subclassEntity.fields['bonus_expertise_pick_count']);
    if (subExpertiseCount > 0) {
      seededPending.add(newPendingChoice(
        kind: PendingChoiceKind.expertise,
        level: intOf(subclassEntity.fields['granted_at_level']) > 0
            ? intOf(subclassEntity.fields['granted_at_level'])
            : draft.level,
        classId: characterClass?.id,
        classLabel: subclassEntity.name,
        count: subExpertiseCount,
      ).toMap());
    }
  }
  // Origin-side language picks (SRD 2024 p. 19): every character picks 2
  // languages from the Standard list. Unfilled slots get persisted as a
  // pending entry so the editor can resolve later.
  {
    const languageCap = OriginConstants.standardLanguageChoiceCount;
    final languageOptions =
        entities.values.where((e) => e.categorySlug == 'language').length;
    if (languageOptions > 0) {
      final remaining =
          (languageCap - draft.languageChoiceIds.length).clamp(0, languageCap);
      if (remaining > 0) {
        seededPending.add(newPendingChoice(
          kind: PendingChoiceKind.languages,
          level: draft.level,
          classLabel: 'Origin',
          count: remaining,
        ).toMap());
      }
    }
  }
  // Class-bonus language picks (e.g. Rogue's Thieves' Cant feature grants
  // +1 language of choice from any tier).
  if (characterClass != null) {
    final bonusCap = _classBonusLanguageCap(characterClass);
    if (bonusCap > 0) {
      final remaining = (bonusCap - draft.bonusLanguageChoiceIds.length)
          .clamp(0, bonusCap);
      if (remaining > 0) {
        seededPending.add(newPendingChoice(
          kind: PendingChoiceKind.languages,
          level: draft.level,
          classId: characterClass.id,
          classLabel: characterClass.name,
          count: remaining,
        ).toMap());
      }
    }
  }
  // Background-style variant tool pick (e.g. Soldier Gaming Set type). When
  // declared on the background but unfilled, surface as a tool-proficiency
  // pending entry so the editor's resolver can prompt.
  if (background != null) {
    final variantGroup =
        background.fields['granted_tool_variant_group']?.toString() ?? '';
    if (variantGroup.isNotEmpty &&
        (draft.backgroundToolVariantId == null ||
            draft.backgroundToolVariantId!.isEmpty)) {
      seededPending.add(newPendingChoice(
        kind: PendingChoiceKind.toolProficiency,
        level: draft.level,
        classId: background.id,
        classLabel: background.name,
        count: 1,
      ).toMap());
    }
  }

  // Underfilled feat choice groups (e.g. Magic Initiate: picked the list but
  // skipped some/all cantrip + L1 spell picks). One pending entry per group,
  // keyed by feat_id (`sourceEntityId`) + group label (`featureName`); the
  // resolver dialog re-reads the group definition off the feat entity.
  {
    final activeFeatIds = <String>[];
    // Resolve the origin feat (plain id for built-in, softRef Map for packaged).
    final bgOriginId =
        resolveEntityRef(background?.fields['origin_feat_ref'], entities);
    if (bgOriginId != null) {
      activeFeatIds.add(bgOriginId);
    }
    for (final id in draft.featIds) {
      if (!activeFeatIds.contains(id)) activeFeatIds.add(id);
    }
    final activeFeats = <Entity>[
      for (final id in activeFeatIds) ?entities[id],
    ];
    for (final p in seedFeatChoicePendings(
      feats: activeFeats,
      existingFeatChoices: draft.originFeatChoices,
      level: draft.level,
    )) {
      seededPending.add(p.toMap());
    }
  }

  if (seededPending.isNotEmpty) {
    final existing = out['pending_choices'];
    final list = existing is List ? List<dynamic>.from(existing) : <dynamic>[];
    list.addAll(seededPending);
    out['pending_choices'] = list;
  }

  // Spell slots — derive from class caster_kind + level so a fresh
  // character spawns with the correct slot maxes without the user touching
  // the level-up dialog. Stored on the `spell_slots` field as
  // `{max: {spellLevel: count}, remaining: {spellLevel: count}}`. The
  // `_SpellSlotGridFieldWidget` renders one row per spell level with
  // tappable pips for remaining slots.
  if (characterClass != null) {
    final slots = spellSlotsForClass(characterClass, draft.level,
        subclass: subclassEntity);
    if (slots.isNotEmpty) {
      final maxOut = <String, dynamic>{};
      final remainingOut = <String, dynamic>{};
      for (final entry in slots.entries) {
        final k = entry.key.toString();
        maxOut[k] = entry.value;
        remainingOut[k] = entry.value;
      }
      out['spell_slots'] = {'max': maxOut, 'remaining': remainingOut};
    }
  }

  // Tough, Dwarven Toughness, Draconic Resilience: the resolver's HP grants
  // belong in the stored max HP that the HP bar and combat read (RAPOR-5 #10).
  final bonus = hpGrantBonus(
    CharacterResolver.resolve(
      Character(
        id: 'draft',
        templateId: '',
        templateName: '',
        createdAt: '',
        updatedAt: '',
        entity: Entity(id: 'draft', categorySlug: 'player', fields: out),
      ),
      entities,
      config: config,
    ),
    draft.level,
  );
  if (bonus != 0 && out['combat_stats'] is Map) {
    final combat = Map<String, dynamic>.from(out['combat_stats'] as Map);
    combat['hp'] = (combat['hp'] as int) + bonus;
    combat['max_hp'] = (combat['max_hp'] as int) + bonus;
    out['combat_stats'] = combat;
  }
  return out;
}

/// SRD 5.2.1 class-granted bonus language count at L1. Rogue's Thieves' Cant
/// feature grants +1 language of choice from any tier; other classes don't
/// grant a creation-time pick. Druid's Druidic is auto-applied via
/// `granted_languages` on the class entity (no pick required), so it
/// returns 0 here.
int _classBonusLanguageCap(Entity classEntity) {
  if (classEntity.name == 'Rogue') return 1;
  return 0;
}

/// Parse hit die spec like "d8", "1d10", "8" → integer faces. Defaults to 8.
int _parseHitDie(dynamic raw) {
  final n = hitDieFaces(raw);
  return n == 0 ? 8 : n;
}

/// Fixed HP gained per level above 1st for a die with [faces] sides, from
/// the campaign's [RuleConfig] table; dice absent from the table (exotic
/// homebrew sizes) fall back to the 5e average formula.
int _hpPerLevel(RuleConfig config, int faces) {
  final fixed = config.hpPerLevelFor('d$faces');
  return fixed > 0 ? fixed : (faces ~/ 2) + 1;
}

// ── Step widgets ──────────────────────────────────────────────────────────

class _IdentityStep extends StatelessWidget {
  final CharacterDraft draft;
  final CharacterDraftNotifier notifier;
  final List<CampaignInfo> worlds;
  final List<WorldSchema> templates;

  /// The user's free templates: picking one (or a free world) leaves the
  /// wizard through [onFreePicked].
  final List<WorldSchema> freeTemplates;
  final Future<void> Function({String? worldId, WorldSchema? template})
  onFreePicked;
  final List<String> alignments;
  final bool activatingWorld;
  final Future<void> Function(String) onWorldPicked;
  final VoidCallback onUserPickedWorld;

  const _IdentityStep({
    required this.draft,
    required this.notifier,
    required this.worlds,
    required this.templates,
    required this.freeTemplates,
    required this.onFreePicked,
    required this.alignments,
    required this.activatingWorld,
    required this.onWorldPicked,
    required this.onUserPickedWorld,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;

    // Auto-pick template/world if user has only one option.
    if (draft.templateId.isEmpty && templates.length == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        notifier.setTemplate(
          id: templates.first.schemaId,
          name: templates.first.name,
        );
      });
    }
    if (draft.worldId.isNotEmpty) {
      // Make sure the picked world's entities are loaded so race/class/
      // background steps see them. Idempotent — `_activateWorld` no-ops
      // when already active. Empty `worldId` is the SRD-default mode
      // and intentionally activates no campaign.
      WidgetsBinding.instance
          .addPostFrameCallback((_) => onWorldPicked(draft.worldId));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DebouncedTextField(
          initialValue: draft.name,
          decoration: InputDecoration(
            labelText: L10n.of(context)!.wizardNameRequired,
          ),
          onChangedDebounced: notifier.setName,
        ),
        const SizedBox(height: 12),
        _DebouncedTextField(
          initialValue: draft.description,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: L10n.of(context)!.wizardShortDescription,
            hintText: L10n.of(context)!.wizardShortDescriptionHint,
          ),
          onChangedDebounced: notifier.setDescription,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue:
                    draft.templateId.isEmpty ? null : draft.templateId,
                isExpanded: true,
                decoration: InputDecoration(labelText: L10n.of(context)!.wizardTemplateRequired),
                items: [...templates, ...freeTemplates]
                    .map((t) => DropdownMenuItem(
                          value: t.schemaId,
                          child: Text(
                            t.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  final free =
                      freeTemplates.where((t) => t.schemaId == v).firstOrNull;
                  if (free != null) {
                    onFreePicked(template: free);
                    return;
                  }
                  final tpl = templates.firstWhere((t) => t.schemaId == v);
                  notifier.setTemplate(id: tpl.schemaId, name: tpl.name);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Builder(builder: (_) {
                // Değer id, etiket ad: aynı adı taşıyan iki dünya artık
                // mümkün ve DropdownButton değerin tam olarak bir kez
                // eşleşmesini şart koşuyor. Boş string "Built-in SRD"
                // sentinel'i — varsayılan bu.
                final pickerValue = draft.worldId.isNotEmpty &&
                        worlds.any((w) => w.id == draft.worldId)
                    ? draft.worldId
                    : '';
                return DropdownButtonFormField<String>(
                  initialValue: pickerValue,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: L10n.of(context)!.charCreateWorldLabel,
                    suffixIcon: activatingWorld
                        ? const Padding(
                            padding: EdgeInsets.all(8),
                            child: SizedBox(
                              width: 14,
                              height: 14,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : null,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text(
                        L10n.of(context)!.wizardBuiltinSrdDefault,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ...worlds.map(
                      (w) => DropdownMenuItem(
                        value: w.id,
                        child: Text(
                          w.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: activatingWorld
                      ? null
                      : (v) {
                          if (v == null) return;
                          if (worlds.any((w) => w.id == v && w.isFree)) {
                            onFreePicked(worldId: v);
                            return;
                          }
                          onUserPickedWorld();
                          notifier.setWorld(v);
                          if (v.isNotEmpty) onWorldPicked(v);
                        },
                );
              }),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _SourcePackagePicker(draft: draft, notifier: notifier),
        const SizedBox(height: 12),
        Row(
          children: [
            SizedBox(
              width: 120,
              child: DropdownButtonFormField<int>(
                initialValue: draft.level,
                decoration: InputDecoration(labelText: L10n.of(context)!.wizardLevelRequired),
                items: List.generate(20, (i) => i + 1)
                    .map((n) =>
                        DropdownMenuItem(value: n, child: Text('$n')))
                    .toList(),
                onChanged: (v) {
                  if (v != null) notifier.setLevel(v);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue:
                    draft.alignment.isEmpty ? null : draft.alignment,
                decoration: InputDecoration(labelText: L10n.of(context)!.wizardAlignment),
                items: alignments
                    .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) notifier.setAlignment(v);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _PortraitTile(
              path: draft.portraitPath,
              onPick: () async {
                final result = await FilePicker.platform.pickFiles(
                  type: FileType.image,
                  allowMultiple: false,
                );
                final path = result?.files.firstOrNull?.path;
                if (path != null) notifier.setPortrait(path);
              },
              onClear:
                  draft.portraitPath.isEmpty ? null : () => notifier.setPortrait(''),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                L10n.of(context)!.wizardPortraitHint,
                style: TextStyle(
                  fontSize: 12,
                  color: palette.sidebarLabelSecondary,
                ),
              ),
            ),
          ],
        ),
        if (draft.level > 1) _HigherLevelStartPanel(level: draft.level),
      ],
    );
  }
}

/// Content-source picker shown on the Identity step. The built-in SRD pack
/// is always active (rendered as a locked chip); the player may additionally
/// tick any installed standalone packages as extra entity sources. Picking a
/// World above clears these (and vice-versa) — see [CharacterDraftNotifier].
class _SourcePackagePicker extends ConsumerWidget {
  final CharacterDraft draft;
  final CharacterDraftNotifier notifier;

  const _SourcePackagePicker({required this.draft, required this.notifier});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    // A world overrides package sources — disable the picker while one is set.
    final worldActive = draft.worldId.isNotEmpty;
    final packagesAsync = ref.watch(packageListProvider);
    final selected = draft.sourcePackages.toSet();

    final addonNames = packagesAsync.maybeWhen(
      data: (list) => list
          .map((p) => p.name)
          .where((n) => !isBuiltinPackageName(n))
          .toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())),
      orElse: () => const <String>[],
    );

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.featureCardBg,
        borderRadius: palette.cbr,
        border: Border.all(color: palette.featureCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.inventory_2_outlined,
                  size: 14, color: palette.tabActiveText),
              const SizedBox(width: 6),
              Text(
                L10n.of(context)!.wizardContentSources,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: palette.tabActiveText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            worldActive
                ? 'A world is selected above — its content is used. Clear the '
                    'world (pick "Built-in SRD") to add packages instead.'
                : 'Built-in SRD is always available. Tick extra packages to '
                    'add their species, classes, spells and more.',
            style: TextStyle(
              fontSize: 11,
              color: palette.sidebarLabelSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              // Built-in pack — always on, not togglable.
              FilterChip(
                label: Text(L10n.of(context)!.wizardBuiltinSrd),
                selected: true,
                onSelected: null,
                avatar: const Icon(Icons.lock, size: 14),
              ),
              ...addonNames.map((name) {
                final isOn = selected.contains(name);
                return FilterChip(
                  label: Text(name),
                  selected: isOn,
                  onSelected: worldActive
                      ? null
                      : (on) {
                          final next = {...selected};
                          if (on) {
                            next.add(name);
                          } else {
                            next.remove(name);
                          }
                          notifier.setSourcePackages(next.toList());
                        },
                );
              }),
            ],
          ),
          if (!worldActive && addonNames.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                L10n.of(context)!.wizardNoExtraPackages,
                style: TextStyle(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: palette.sidebarLabelSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Read-only advisory shown on the Identity step when starting level > 1.
/// Lists the SRD §1 "Starting at Higher Levels" bundle (extra GP + magic
/// items) so the player and DM can stock the character accordingly — the
/// wizard does not auto-grant these items yet (follow-up: A11 commit).
class _HigherLevelStartPanel extends StatelessWidget {
  final int level;
  const _HigherLevelStartPanel({required this.level});

  ({String money, String items}) _bundle(int lvl) {
    if (lvl <= 4) {
      return (money: 'Normal starting equipment.', items: '1 Common');
    }
    if (lvl <= 10) {
      return (
        money: '500 GP plus 1d10 × 25 GP plus normal starting equipment.',
        items: '1 Common, 1 Uncommon',
      );
    }
    if (lvl <= 16) {
      return (
        money:
            '5,000 GP plus 1d10 × 250 GP plus normal starting equipment.',
        items: '2 Common, 3 Uncommon, 1 Rare',
      );
    }
    return (
      money:
          '20,000 GP plus 1d10 × 250 GP plus normal starting equipment.',
      items: '2 Common, 4 Uncommon, 3 Rare, 1 Very Rare',
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final bundle = _bundle(level);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.featureCardBg,
        borderRadius: palette.cbr,
        border: Border.all(color: palette.featureCardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome, size: 14, color: palette.tabActiveText),
              const SizedBox(width: 6),
              Text(
                L10n.of(context)!.wizardHigherLevels('$level'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: palette.tabActiveText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            L10n.of(context)!.wizardHigherLevelsIntro,
            style: TextStyle(
              fontSize: 11,
              color: palette.sidebarLabelSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            L10n.of(context)!.wizardBundleMoney(bundle.money),
            style: TextStyle(fontSize: 11, color: palette.tabActiveText),
          ),
          Text(
            L10n.of(context)!.wizardBundleItems(bundle.items),
            style: TextStyle(fontSize: 11, color: palette.tabActiveText),
          ),
          const SizedBox(height: 4),
          Text(
            L10n.of(context)!.wizardBundleNote,
            style: TextStyle(
              fontSize: 10,
              fontStyle: FontStyle.italic,
              color: palette.sidebarLabelSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _PortraitTile extends StatelessWidget {
  final String path;
  final VoidCallback onPick;
  final VoidCallback? onClear;

  const _PortraitTile({
    required this.path,
    required this.onPick,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    // Drop synchronous `File.existsSync()` from build path — matches the
    // editor pattern: lean on `Image.file` errorBuilder to handle missing
    // files without blocking the frame.
    final hasImagePath = path.isNotEmpty;
    final placeholder = Icon(Icons.add_a_photo_outlined,
        color: palette.sidebarLabelSecondary);
    return Stack(
      children: [
        InkWell(
          onTap: onPick,
          child: Container(
            width: 96,
            height: 96,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: palette.featureCardBg,
              border: Border.all(color: palette.featureCardBorder),
              borderRadius: palette.cbr,
            ),
            child: hasImagePath
                ? Image.file(
                    File(path),
                    fit: BoxFit.cover,
                    cacheWidth: cachePxFromLogical(context, 96),
                    cacheHeight: cachePxFromLogical(context, 96),
                    errorBuilder: (_, _, _) => placeholder,
                  )
                : placeholder,
          ),
        ),
        if (onClear != null)
          Positioned(
            top: 0,
            right: 0,
            child: IconButton(
              icon: const Icon(Icons.close, size: 16),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
              onPressed: onClear,
            ),
          ),
      ],
    );
  }
}

/// Race / Species picker. Composes the standard entity picker with a
/// second-tier subspecies (lineage / ancestry / legacy) picker that
/// appears when the chosen species declares `subspecies_options`.
class _RaceStep extends ConsumerWidget {
  final CharacterDraft draft;
  final CharacterDraftNotifier notifier;

  const _RaceStep({required this.draft, required this.notifier});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entities = ref.watch(wizardEntitiesProvider);
    final raceEntity =
        draft.raceId == null ? null : entities[draft.raceId];
    final choices = _subspeciesChoices(raceEntity, entities);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _EntityPickStep(
          title: L10n.of(context)!.wizardRace,
          slugs: const ['species', 'race'],
          selectedId: draft.raceId,
          onChanged: notifier.setRace,
        ),
        if (choices.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            _subspeciesPickerLabel(raceEntity),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          for (final c in choices)
            _maybePreviewable(
              // Legacy `subspecies_options` rows key on the option name, not an
              // entity id — those stay preview-less, there is no card to open.
              entities[c.id],
              entities,
              RadioListTile<String?>(
                value: c.id,
                // ignore: deprecated_member_use
                groupValue: draft.subspeciesId,
                // ignore: deprecated_member_use
                onChanged: notifier.setSubspecies,
                dense: true,
                // SRD içerik çevirisi: kart satırı kendi kategorisinde,
                // eski `subspecies_options` satırı `species` kapsamında.
                title: Text(srdText(
                    context, entities[c.id]?.categorySlug ?? 'species', c.title)),
                subtitle: c.description.isEmpty
                    ? null
                    : ExpandableMarkdown(
                        data: srdText(
                            context,
                            entities[c.id]?.categorySlug ?? 'species',
                            c.description)),
              ),
            ),
        ],
      ],
    );
  }

  static Widget _maybePreviewable(
          Entity? e, Map<String, Entity> entities, Widget child) =>
      e == null
          ? child
          : EntityPreviewLongPress(
              entity: e, entities: entities, child: child);

  /// Subspecies choices for [species]: first-class `subspecies` entities linked
  /// via `parent_species_ref` (the new model — value is the entity id), plus any
  /// legacy nested `subspecies_options` rows not already represented (value is
  /// the option name). Sorted by display name.
  static List<({String id, String title, String description})> _subspeciesChoices(
      Entity? species, Map<String, Entity> entities) {
    if (species == null) return const [];
    final out = <({String id, String title, String description})>[];
    final seen = <String>{};
    for (final e in subspeciesForSpecies(species.id, entities)) {
      out.add((id: e.id, title: e.name, description: e.description));
      seen.add(e.name);
    }
    final raw = species.fields['subspecies_options'];
    if (raw is List) {
      for (final r in raw) {
        if (r is! Map) continue;
        final name = r['name']?.toString() ?? '';
        if (name.isEmpty || seen.contains(name)) continue;
        out.add((
          id: name,
          title: name,
          description: r['description']?.toString() ?? '',
        ));
      }
    }
    out.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return out;
  }

  static String _subspeciesPickerLabel(Entity? e) {
    if (e == null) return 'Lineage';
    switch (e.name) {
      case 'Dragonborn':
        return 'Draconic Ancestry';
      case 'Goliath':
        return 'Giant Ancestry';
      case 'Tiefling':
        return 'Fiendish Legacy';
      default:
        return 'Lineage';
    }
  }
}

class _EntityPickStep extends ConsumerWidget {
  final String title;
  final List<String> slugs;
  final String? selectedId;
  final ValueChanged<String?> onChanged;
  final bool optional;

  const _EntityPickStep({
    required this.title,
    required this.slugs,
    required this.selectedId,
    required this.onChanged,
    this.optional = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final entities = ref.watch(wizardEntitiesProvider);
    // SRD içerik çevirisi — liste gösterilen ada göre sıralanır.
    ref.watch(contentTranslatorProvider);
    final candidates = entities.values
        .where((e) => slugs.contains(e.categorySlug))
        .toList()
      ..sort((a, b) => srdName(context, a)
          .toLowerCase()
          .compareTo(srdName(context, b).toLowerCase()));

    if (candidates.isEmpty) {
      final slugLabel = slugs.join(' / ');
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          optional
              ? 'No "$slugLabel" entities available. You can add one later in the editor.'
              : 'No "$slugLabel" entities available. Create one in the Database tab first.',
          style: TextStyle(color: palette.sidebarLabelSecondary),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (optional)
          RadioListTile<String?>(
            value: null,
            // ignore: deprecated_member_use
            groupValue: selectedId,
            // ignore: deprecated_member_use
            onChanged: onChanged,
            dense: true,
            title: Text(L10n.of(context)!.lblNone),
          ),
        ...candidates.map((e) => EntityPreviewLongPress(
              entity: e,
              entities: entities,
              child: RadioListTile<String?>(
                value: e.id,
                // ignore: deprecated_member_use
                groupValue: selectedId,
                // ignore: deprecated_member_use
                onChanged: onChanged,
                dense: true,
                title: Row(
                  children: [
                    Flexible(child: Text(srdName(context, e))),
                    const SizedBox(width: 6),
                    Flexible(child: SourceBadge(e.source)),
                  ],
                ),
                subtitle: e.description.isEmpty
                    ? null
                    : ExpandableMarkdown(data: srdDescription(context, e)),
              ),
            )),
      ],
    );
  }
}

class _AbilitiesStep extends StatelessWidget {
  final CharacterDraft draft;
  final CharacterDraftNotifier notifier;

  const _AbilitiesStep({required this.draft, required this.notifier});

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final asiTotal = _asiTotal(draft);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: AbilityScoreMethod.values
              .map((m) => ChoiceChip(
                    label: Text(m.label),
                    selected: draft.abilityMethod == m,
                    onSelected: (_) => notifier.setAbilityMethod(m),
                  ))
              .toList(),
        ),
        const SizedBox(height: 12),
        if (draft.abilityMethod == AbilityScoreMethod.pointBuy)
          _PointBuyHeader(draft: draft, palette: palette),
        if (draft.abilityMethod == AbilityScoreMethod.standardArray)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              L10n.of(context)!.wizardStandardArrayHint,
              style: TextStyle(
                fontSize: 12,
                color: palette.sidebarLabelSecondary,
              ),
            ),
          ),
        if (draft.abilityMethod == AbilityScoreMethod.random)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.casino, size: 16),
                  label: Text(L10n.of(context)!.wizardRoll4d6),
                  onPressed: notifier.rollRandomAbilities,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    L10n.of(context)!.wizardRerollHint,
                    style: TextStyle(
                      fontSize: 12,
                      color: palette.sidebarLabelSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ...kAbilityKeys.map((k) => _AbilityRow(
              abilityKey: k,
              base: draft.baseAbilities[k] ?? 10,
              racial: draft.racialBonuses[k] ?? 0,
              asiTotal: asiTotal,
              method: draft.abilityMethod,
              onBase: (v) =>
                  draft.abilityMethod == AbilityScoreMethod.standardArray
                      ? notifier.swapAbility(k, v)
                      : notifier.setAbility(k, v),
              onRacial: (v) => notifier.setRacialBonus(k, v),
            )),
        const SizedBox(height: 8),
        _BackgroundAsiHeader(
          total: asiTotal,
          palette: palette,
          onClear: () {
            for (final k in kAbilityKeys) {
              notifier.setRacialBonus(k, 0);
            }
          },
        ),
      ],
    );
  }

  static int _asiTotal(CharacterDraft d) {
    var t = 0;
    for (final k in kAbilityKeys) {
      t += d.racialBonuses[k] ?? 0;
    }
    return t;
  }

}

class _PointBuyHeader extends StatelessWidget {
  final CharacterDraft draft;
  final DmToolColors palette;
  const _PointBuyHeader({required this.draft, required this.palette});

  @override
  Widget build(BuildContext context) {
    final spent = AbilityScoreValidator.pointBuyCost(draft.baseAbilities);
    final overspent = spent < 0 || spent > kPointBuyBudget;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(
            overspent ? Icons.warning_amber : Icons.check_circle,
            color: overspent ? palette.dangerBtnBg : palette.successBtnBg,
            size: 16,
          ),
          const SizedBox(width: 6),
          Text(
            L10n.of(context)!.wizardPointsSpent('${spent < 0 ? '—' : spent}', '$kPointBuyBudget'),
            style: TextStyle(
              fontSize: 12,
              color: overspent
                  ? palette.dangerBtnBg
                  : palette.tabActiveText,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            L10n.of(context)!.wizardPointBuyRange,
            style: TextStyle(
              fontSize: 11,
              color: palette.sidebarLabelSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _BackgroundAsiHeader extends StatelessWidget {
  final int total;
  final DmToolColors palette;
  final VoidCallback onClear;

  const _BackgroundAsiHeader({
    required this.total,
    required this.palette,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.info_outline, size: 16, color: palette.sidebarLabelSecondary),
        const SizedBox(width: 6),
        Text(
          L10n.of(context)!.wizardBackgroundAsi('$total'),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: palette.tabActiveText,
          ),
        ),
        const Spacer(),
        if (total > 0)
          TextButton.icon(
            icon: const Icon(Icons.clear, size: 14),
            label: Text(L10n.of(context)!.btnReset),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
              minimumSize: const Size(0, 28),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onClear,
          ),
      ],
    );
  }
}

class _AbilityRow extends StatelessWidget {
  final String abilityKey;
  final int base;
  final int racial;
  final int asiTotal;
  final AbilityScoreMethod method;
  final ValueChanged<int> onBase;
  final ValueChanged<int> onRacial;

  const _AbilityRow({
    required this.abilityKey,
    required this.base,
    required this.racial,
    required this.asiTotal,
    required this.method,
    required this.onBase,
    required this.onRacial,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final total = base + racial;
    final mod = abilityModifier(total);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: Text(
              abilityKey,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          SizedBox(width: 110, child: _baseEditor(context)),
          const SizedBox(width: 8),
          SizedBox(
            width: 90,
            child: DropdownButtonFormField<int>(
              initialValue: racial,
              decoration: const InputDecoration(labelText: 'ASI'),
              items: const [0, 1, 2].map((v) {
                final enabled = _asiOptionEnabled(v);
                return DropdownMenuItem(
                  value: v,
                  enabled: enabled,
                  child: Text(
                    '+$v',
                    style: TextStyle(
                      color: enabled ? null : palette.sidebarLabelSecondary,
                    ),
                  ),
                );
              }).toList(),
              onChanged: (v) {
                if (v != null) onRacial(v);
              },
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                '= $total (${mod >= 0 ? '+' : ''}$mod)',
                maxLines: 1,
                style: TextStyle(
                  color: palette.tabActiveText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _baseEditor(BuildContext context) {
    return switch (method) {
      AbilityScoreMethod.standardArray => DropdownButtonFormField<int>(
          initialValue:
              kStandardArray.contains(base) ? base : kStandardArray.first,
          decoration: InputDecoration(labelText: L10n.of(context)!.soundpadIntensityBase),
          // Every array value stays selectable: picking one already held by
          // another ability swaps the two (see swapAbility).
          items: kStandardArray
              .map((v) => DropdownMenuItem(value: v, child: Text('$v')))
              .toList(),
          onChanged: (v) {
            if (v != null) onBase(v);
          },
        ),
      AbilityScoreMethod.pointBuy => DropdownButtonFormField<int>(
          initialValue: base.clamp(8, 15),
          decoration: InputDecoration(labelText: L10n.of(context)!.soundpadIntensityBase),
          // W10: items are state-independent — promoted to a static const
          // list so the wizard doesn't reallocate 8 DropdownMenuItems per
          // rebuild of every ability row.
          items: _kPointBuyDropdownItems,
          onChanged: (v) {
            if (v != null) onBase(v);
          },
        ),
      AbilityScoreMethod.random ||
      AbilityScoreMethod.manual =>
        TextFormField(
          // Manual: stable key so typing (which updates `base`) doesn't
          // rebuild the field and drop keyboard focus. Random: key tracks
          // `base` so a reroll re-seeds the field (button press already
          // dismisses the keyboard, so no focus loss).
          key: method == AbilityScoreMethod.manual
              ? ValueKey('manual_$abilityKey')
              : ValueKey('random_$abilityKey-$base'),
          initialValue: '$base',
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: L10n.of(context)!.soundpadIntensityBase),
          onChanged: (v) {
            final parsed = int.tryParse(v);
            if (parsed != null) onBase(parsed);
          },
        ),
    };
  }

  /// Soft cap: each ability ≤ +2, total ≤ +3. Patterns +2/+1, +1/+1,
  /// +1/+1/+1 all reachable.
  bool _asiOptionEnabled(int candidate) {
    final othersTotal = asiTotal - racial;
    if (othersTotal + candidate > 3) return false;
    if (candidate > 2) return false;
    return true;
  }
}

class _ReviewStep extends ConsumerWidget {
  final CharacterDraft draft;
  const _ReviewStep({required this.draft});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final entities = ref.watch(wizardEntitiesProvider);
    final worldLabel = (ref.watch(campaignInfoListProvider).valueOrNull ??
                const <CampaignInfo>[])
            .where((w) => w.id == draft.worldId)
            .firstOrNull
            ?.name ??
        '—';
    String nameOf(String? id) =>
        id == null ? '—' : (entities[id]?.name ?? '—');
    String namesOf(Iterable<String> ids) {
      final names = ids
          .map((id) => entities[id]?.name ?? id)
          .where((n) => n.isNotEmpty)
          .toList();
      return names.isEmpty ? '—' : names.join(', ');
    }

    final stat = <String, int>{
      for (final k in kAbilityKeys)
        k: (draft.baseAbilities[k] ?? 10) + (draft.racialBonuses[k] ?? 0),
    };
    final conMod = abilityModifier(stat['CON'] ?? 10);
    final dexMod = abilityModifier(stat['DEX'] ?? 10);
    final wisMod = abilityModifier(stat['WIS'] ?? 10);
    final classEntity =
        draft.classId == null ? null : entities[draft.classId];
    final race = draft.raceId == null ? null : entities[draft.raceId];
    // Same formulas as [buildSeedFields] — the review must predict exactly
    // what Create will write, including campaign RuleConfig overrides.
    final config = ref.watch(ruleConfigProvider);
    final hitDie = _parseHitDie(classEntity?.fields['hit_die']);
    final maxHp = hitDie +
        conMod +
        (draft.level - 1) * (_hpPerLevel(config, hitDie) + conMod);
    final profBonus =
        config.proficiencyBonusFor(draft.level < 1 ? 1 : draft.level);
    final speedFt = race?.fields['speed_ft'] is int
        ? race!.fields['speed_ft'] as int
        : 30;

    // Spellcasting summary — null when caster_kind = None.
    final casterKind = effectiveCasterKind(classEntity,
        draft.subclassId == null ? null : entities[draft.subclassId]);
    int? castingMod;
    if (classEntity != null && casterKind != CasterKind.none) {
      final ref = classEntity.fields['casting_ability_ref'];
      if (ref is String) {
        final abilityEntity = entities[ref];
        final key = abilityEntity?.name.substring(0, 3).toUpperCase();
        if (key != null && kAbilityKeys.contains(key)) {
          castingMod = abilityModifier(stat[key] ?? 10);
        }
      }
    }

    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              SizedBox(
                width: 130,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: palette.sidebarLabelSecondary,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 13,
                    color: palette.tabActiveText,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        );

    Widget heading(String t) => Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Text(
            t,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: palette.tabActiveText,
            ),
          ),
        );

    Widget chip(String t) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: palette.featureCardBg,
            borderRadius: palette.chr,
            border: Border.all(color: palette.featureCardBorder),
          ),
          child: Text(t, style: const TextStyle(fontSize: 12)),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading('Identity'),
        row('Name', draft.name),
        row('World', worldLabel),
        row('Template', draft.templateName),
        row('Level', '${draft.level}'),
        row('Alignment', draft.alignment.isEmpty ? '—' : draft.alignment),
        row('Race', nameOf(draft.raceId)),
        row('Class', nameOf(draft.classId)),
        row('Subclass', nameOf(draft.subclassId)),
        row('Background', nameOf(draft.backgroundId)),
        heading('Ability Scores'),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: kAbilityKeys.map((k) {
            final v = stat[k] ?? 10;
            final mod = abilityModifier(v);
            return chip('$k $v (${mod >= 0 ? '+' : ''}$mod)');
          }).toList(),
        ),
        heading('Derived Stats'),
        row('Hit Points', '$maxHp'),
        row('Armor Class', '${10 + dexMod} (unarmored)'),
        row('Initiative', dexMod >= 0 ? '+$dexMod' : '$dexMod'),
        row('Speed', '$speedFt ft'),
        row('Proficiency Bonus', '+$profBonus'),
        row('Passive Perception', '${10 + wisMod}'),
        if (castingMod != null) ...[
          row(
            'Spell Save DC',
            '${8 + profBonus + castingMod}',
          ),
          row(
            'Spell Attack Bonus',
            '+${profBonus + castingMod}',
          ),
        ],
        heading('Proficiencies & Languages'),
        row('Skills', namesOf(draft.skillChoiceIds)),
        row('Tools', namesOf(draft.toolChoiceIds)),
        row('Languages', namesOf(draft.languageChoiceIds)),
        if (draft.cantripIds.isNotEmpty ||
            draft.preparedSpellIds.isNotEmpty) ...[
          heading('Spells'),
          row('Cantrips', namesOf(draft.cantripIds)),
          row(
            'Prepared / Known',
            namesOf(draft.preparedSpellIds),
          ),
        ],
        if (draft.equipmentChoices.isNotEmpty) ...[
          heading('Equipment'),
          row(
            'Picks',
            '${draft.equipmentChoices.length} option(s) selected',
          ),
        ],
        if (draft.personalityTraits.isNotEmpty ||
            draft.ideals.isNotEmpty ||
            draft.bonds.isNotEmpty ||
            draft.flaws.isNotEmpty ||
            draft.backstory.isNotEmpty ||
            draft.trinket.isNotEmpty) ...[
          heading('Personality & Flavor'),
          if (draft.personalityTraits.isNotEmpty)
            row('Traits', draft.personalityTraits),
          if (draft.ideals.isNotEmpty) row('Ideals', draft.ideals),
          if (draft.bonds.isNotEmpty) row('Bonds', draft.bonds),
          if (draft.flaws.isNotEmpty) row('Flaws', draft.flaws),
          if (draft.backstory.isNotEmpty)
            row('Backstory', draft.backstory),
          if (draft.trinket.isNotEmpty) row('Trinket', draft.trinket),
        ],
      ],
    );
  }
}

/// W2: collapses Stepper bodies for non-active steps. Material `Stepper`
/// builds every `Step.content` widget on every screen rebuild — that
/// means typing into the Identity step would re-run `build()` on 11
/// other step widgets even though only one is visible. Wrapping each
/// content in `_StepBody` short-circuits to `SizedBox.shrink` when the
/// step is not the current one. The inner widget is still constructed
/// (cheap allocation) but its build tree is never walked.
class _StepBody extends StatelessWidget {
  final bool active;
  final Widget child;
  const _StepBody({super.key, required this.active, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!active) return const SizedBox.shrink();
    return child;
  }
}

/// W10: stable list of `DropdownMenuItem<int>` for point-buy base scores
/// (8–15). Used by every ability row's `_baseEditor`; promoting it to a
/// top-level const avoids rebuilding 8 widgets × 6 abilities per frame.
final List<DropdownMenuItem<int>> _kPointBuyDropdownItems = [
  for (var v = 8; v <= 15; v++)
    DropdownMenuItem<int>(value: v, child: Text('$v')),
];

/// W3: TextFormField wrapper that debounces 250 ms before pushing the
/// new value into the notifier. Keeps per-keystroke fanout off the
/// CharacterDraft graph. Wizard Next-button validators read the notifier
/// state — 250 ms is below the inter-action latency budget, so the
/// buffered write reliably flushes before validation runs.
class _DebouncedTextField extends StatefulWidget {
  final String initialValue;
  final InputDecoration decoration;
  final ValueChanged<String> onChangedDebounced;
  final int minLines;
  final int maxLines;

  const _DebouncedTextField({
    required this.initialValue,
    required this.decoration,
    required this.onChangedDebounced,
    this.minLines = 1,
    this.maxLines = 1,
  });

  @override
  State<_DebouncedTextField> createState() => _DebouncedTextFieldState();
}

class _DebouncedTextFieldState extends State<_DebouncedTextField> {
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      widget.onChangedDebounced(v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: widget.initialValue,
      minLines: widget.minLines,
      maxLines: widget.maxLines,
      decoration: widget.decoration,
      onChanged: _onChanged,
    );
  }
}

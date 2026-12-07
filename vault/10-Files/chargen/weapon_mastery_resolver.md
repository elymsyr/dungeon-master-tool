---
type: file-note
domain: chargen
path: flutter_app/lib/application/character_creation/weapon_mastery_resolver.dart
layer: application
language: dart
status: stable
updated: 2026-12-07
tags: [file]
---

# `weapon_mastery_resolver.dart`

> [!abstract] Primary Purpose
> Pure resolver `resolveWeaponMasteryCountAt(...)` for the `weapon_mastery_count` grant field on auto-granted class feats. Each feat declares an integer cap; the runtime takes the **maximum** across grants at or below a level (SRD §1.7: Fighter 3 at L1, others 2; Fighter bumps at L4/L10/L16).

## Inputs / Outputs
**Inputs**
- Providers watched / constructor deps: none — single top-level function.
- Reads: `Entity? classEntity`, `Entity? subclassEntity`, `int level`, `Map<String,Entity> entities`.
- Supabase / CDC / events / triggers: none.

**Outputs**
- Public API: `int resolveWeaponMasteryCountAt({...})`. Returns 0 when no class, `level < 1`, empty entities, or no matching feat.

## Dependencies & Links
- Depends on: `entity.dart`.
- Used by: [[level_up_planner]] (`prevWeaponMasteryCount`/`newWeaponMasteryCount` → `weaponMasteryCountDelta` queues a weapon-mastery pending choice).
- Domain map: [[Character-System]]
- System flow: [[Grant-Resolution]]
- Spec / reference: [[SRD-5.2.1]] §1.7

## Key Logic / Variables
- Identical structure to [[extra_attack_resolver]]: call the shared [[auto_granted_feats]] `autoGrantedFeatsAt(...)` for the class/subclass level table, then keep `best = max` of the returned feats' `weapon_mastery_count` values.
- The Barbarian L4/L10 and Fighter L4/L10/L16 bump feats are now in the SRD data (`Weapon Mastery (II–IV)` card rows). The sheet reader (CharacterResolver) also takes the max (RAPOR-5 #7).

## Notes
- Initial creation weapon-mastery picks (CharacterDraft `weaponMasteryChoiceIds`, cap Barb 2 / Fighter 3 / Paladin/Ranger/Rogue 2) are stored on the draft separately; this resolver computes the running cap for level-up deltas.

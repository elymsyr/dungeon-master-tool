---
type: moc
domain: architecture
updated: 2026-12-03
tags: [moc, architecture]
---

# Architecture Overview — Master Map

> [!summary] The whole system in one note
> Flutter client (clean architecture, **local-first**) + Supabase (auth, membership, marketplace, DM'in paylaşım kanalı) + Cloudflare R2 worker (media/catalog). Content is built offline from Open5e by a Dart pipeline and shipped as packages. Multi-platform: desktop / mobile / web + a second-screen projection target.
>
> Yerel Drift kaynak-doğru. Cihazdan cihaza taşıma "Online yap" denen dünya/paket için bulut aynasının ([[cloud_push_service]] / [[cloud_pull_service]]), hesapsız ve internetsiz ise `.dmtz` dosya aktarımının işi; oyuncuya giden yalnızca DM'in bilinçli paylaşımları. LAN sync Faz 6'da (2026-09-24) silindi.
>
> **Dünyanın kimliği `worldId`** (2026-09-21): isim salt etiket. Repository, aktif dünya provider'ı, medya klasörü (`worlds/<id>/`) ve UI durumu id ile anahtarlı — aynı dünya iki cihazda aynı kimliği taşısın diye. Bkz. [[World-and-Content]]. Paketler hâlâ adla anahtarlı.

## Clean-architecture layers
The Flutter app (`flutter_app/lib/`) is layered; dependencies point inward.

| Layer | Dir | Holds |
|---|---|---|
| **presentation** | `lib/presentation/` | screens, widgets, theme, router, dialogs |
| **application** | `lib/application/` | Riverpod providers, services (orchestration), character_creation |
| **domain** | `lib/domain/` | entities, schema, pure services ([[character_resolver]]), repositories (interfaces) |
| **data** | `lib/data/` | Drift database (DAOs/tables), repositories (impl), datasources, network |
| **core** | `lib/core/` | logging, perf probes, shared utils |

Backend lives outside `lib/`: `supabase/` (SQL migrations, RLS, RPC, edge fns) and `cloudflare/` (TS worker). Offline tooling in `flutter_app/tool/`. Built-in content in `lib/domain/entities/schema/builtin/`.

## Domain index
See [[Home]] for the full table. The 11 domains and their lead notes:
[[Sync-and-Realtime]] · [[Character-System]] · [[Combat-and-VTT]] · [[Projection-Second-Screen]] · [[World-and-Content]] · [[Multiplayer-and-Online]] · [[Media-and-Assets]] · [[Backend-Infra]] · [[Content-Pipeline]] · [[Data-Layer]] · [[Deployment-and-Ops]]

## The connection map

> [!note] Link rules (how this vault is wired)
> 1. **Vertical** — every file note ⇄ its domain MoC.
> 2. **Lateral** — file note → direct deps & callers.
> 3. **System** — `20-Systems/` deep-dives ⇄ every participating file note.
> 4. **Cross-domain** — MoCs link to adjacent MoCs.
> 5. **Reference** — spec-implementing notes → `40-Reference/`.
> 6. **Docs bridge** — notes → matching `flutter_app/docs/*`.

**Cross-domain adjacency (the high-traffic edges):**
```
Character-System ──uses──> Data-Layer ──mirrors──> Backend-Infra
       │                       ▲                        │
       │                       │                        ▼
   Combat-and-VTT          Sync-and-Realtime ─shares─> Multiplayer-and-Online
       │                       │                        │
       ▼                       ▼                        ▼
 Projection-Second-Screen   World-and-Content       Media-and-Assets
                                │
                                ▼
                          Content-Pipeline ──builds──> packages ──install──> World-and-Content
```

- **Sync-and-Realtime** has three independent arms: bulut aynası ([[cloud_push_service]] / [[cloud_pull_service]]), `.dmtz` dosya aktarımı ([[content_archive]] — hesapsız, internetsiz, [[content_codec]]) ve DM'in paylaşım yayını (Supabase Realtime üzerinden [[Backend-Infra]]'ya, oradan [[Multiplayer-and-Online]]'a).
- **Content-Pipeline** builds packages offline ([[Pack-Build-Two-Pass-Refgraph]]) that [[World-and-Content]] installs; [[Character-System]] resolves them at read-time via [[Grant-Resolution]]. Packages may [[Package-Links|link]] each other instead of duplicating content.
- **Projection** snapshots state from [[Combat-and-VTT]] and [[World-and-Content]], applying [[Fog-of-War-and-Visibility]] before output.
- **Two template kinds** (2026-10-28, `docs/free-template/`): the built-in D&D 5e template stays read-only and rule-driven ([[Grant-Resolution]]); a user's **free template** ([[template_provider]], [[user_templates_dao]] side table, [[free_template]]) is edited in [[free_template_editor]] and has no rules engine — its sheet, level system ([[free_grants]], [[free_srd_levels]]), rests and encounter ([[free_encounter]]) are separate branches behind `isFreeTemplate(schema)`. Free worlds and packages carry their own schema copy, update through [[template_update_dialog]], and never go online. The free SRD package's cards hold the free shapes ([[free_srd_pack]] converts the SRD pack; since SRD-FREE-ALANLAR A10, 2026-11-26, screens read stored values and nothing converts SRD data at read time). [[Template-System]] (2026-06-10) is superseded.
- **SRD content translation** ([[content_translator]]) is display-only: data, refs and the rules engine stay English; each device renders SRD text in its own SRD language setting (independent of the UI language) from `assets/srd_l10n/<lang>/`, and projection payloads carry English plus scopes so the receiver translates.

## Key cross-cutting flows
- [[Share-Broadcast-Flow]] — DM'in paylaştığı → oyuncuda canlı. Yedi tablo, doğrudan yazma. İki ters yön: oyuncunun kendi turunda token oynatması ([[turn_control_provider]], migration 105, yolu 107) — izni DM yazar, oyuncu yalnız sunucuda doğrulanan bir RPC ile pozisyon + yürüdüğü ara noktaları yazar, DM'in izi `BattleMapSnapshot.trail` ile herkese yayılır; oyuncunun zar atışı DM'in oturum günlüğüne ([[dice_log]], migration 106, `log_dice_roll` — satırı yalnız DM okur).
- Ortak Soundpad — DM'in dünyaya eklediği sesler oyuncuda aynı komutla çalar; ses akmaz, dosya önceden iner, canlıda tek `world_soundpad` satırı gider (migration 133, ayrı kanal; [[world_soundpad]]).
- Moderasyon — şikâyet, engelleme, uygunsuz kelime süzgeci; admin panelinde Complaints sekmesi (migration 135; [[migrations-moderation]]).
- Dünyaya katılma — davet kodu üye yapmaz, `world_join_requests`'e istek yazar; DM dünya ayarlarındaki Waiting listesinden kabul eder (migration 109, [[world_join_service]]). Dünya başına en fazla 10 bekleyen istek. `world_members` / `conversation_members`'a doğrudan self-insert politikası yok — üyelik yalnız SECURITY DEFINER RPC'lerden.
- Bulut aynası — LAN eşlemesinin yerine (LAN `online-again` Faz 6'da silindi) tam online: bulut şeması 094 ile kuruldu ([[migrations-cloud-mirror]]), istemcinin giden yolu Faz 4a–4b'de bağlandı ([[cloud_push_service]]: Drift **v13** + watermark taraması; dünya, karakter ve paket kapsamları), dünyanın geri okuması Faz 5a'da ([[cloud_pull_service]], migration 096), canlı sinyal ve sunucu tarafı "son düzenleyen kazanır" Faz 5b'de (migration 097), ikinci cihazın ilk senkronu ve paket pull'u Faz 5c'de (migration 098), dünya medyası Faz 5d'de (099), paket medyası ve paketin arka plan uzlaştırması Faz 5e'de (100), karakterin kendi kapsamı — sahip sayacı, sinyal, tek yazma yolu, medyası — Faz 5g'de (101), oyuncunun paylaşılan kartları — yerelde, damga listesiyle doğrulanıyor — Faz 5.5b'de (102).
- [[Grant-Resolution]] — descriptive content → typed EffectiveCharacter.
- [[Media-Storage-Tiers]] — free (Supabase) vs dünya medyası (R2 `worlds/{worldId}/`, multiplayer dünyanın tamamı — Faz 5d; online paketin tamamı `packages/{packageId}/` — Faz 5e; online karakterinki `characters/{characterId}/` — Faz 5g; kişi başı 1 GB, tek sayı; satır silinince R2 objesi saniyeler içinde gider — 104, `pg_net` → worker sweep, saatlik cron yedek) vs pinned (R2 `pub/`, refcount); `worlds/` + `packages/` + `characters/` + `pub/` tek 9 GB tavan. Sayılan katman emekli (Phase D), transient kalktı (5d).
- [[Interface-Layouts]] — three look settings (structure × palette × corners) on one set of providers; Klasik stays as it was.
- [[Package-Links]] — one package borrows another's content; links follow it into worlds and downloads.
- Destekçi rozetleri — Patreon üyeliği rozete kendiliğinden yansır: Patreon webhook'u → worker [[patreon]] → `patreon_sync_member` (migration 120/121, [[migrations-security]]). Rozet bağlı Patreon kimliğine, yoksa onaylı aynı email'e gider; elle verilen (`source='manual'`) rozet ezilmez. Kullanıcı Ayarlar'dan Patreon'u bağlar/kaldırır. 122'den beri bir kullanıcıda birden çok rozet olur (PK `(user_id, tier)`); GitHub repo webhook'u → [[github]] → `stargazer` (yıldız), `pathfinder` (fork, 123) ve `contributor` (≥2 completed issue), bağlı GitHub kimliğine. Bültene abone olan `herald` rozetini alır: uygulamadan hesabıyla ya da web'den onaylı hesap e-postasıyla (130/131, trigger'la; çıkınca gider). Ayarlar'da tek bir Bağlantılar bölümü Google/GitHub/Patreon'u bağlar/kaldırır (kayıt hesabı kilitli) ve Rozetler bölümünde kullanıcı hangi rozetlerinin görüneceğini seçer (124, yeni rozet otomatik seçili; 125'ten beri gizlenen rozeti yalnız sahibi ve admin okur). Admin Badges sekmesi her rozetin kaynağını (elle/Patreon/GitHub/bülten) gösterir, tek tek verir/alır.
- Güven sınırları (güvenlik denetimi 2026-12, migration 113/114/115/125/127/128/129, [[migrations-security]]) — moderasyon ve görülme verisi `profiles_private`'ta, client'a kapalı (127); DM üye ekleyemez, yalnız çıkarır, dünyanın ve karakterin sahipliği doğrudan yazımla devredilemez, medya kotası rezervasyonu yapana yazılır (128); bulut aynası kullanıcı başı 500 MB'la sınırlı (`cloud_usage`), onaylanan medya R2'de doğrulanmadan havuza sayılmaz ([[worker]] cron'u) (129); `public`'te yeni fonksiyon kimseye açık doğmaz: anon'un çağıracağı her RPC açık `GRANT ... TO anon` ister (bugün yalnız `list_notifications`). Kullanıcı kendi profilinde yalnız istemcinin yazdığı kolonları günceller (moderasyon bayrakları admin'in); dünya medyasının listesini yalnız DM görür; marketplace payload'ını başkası yalnız listing yayındayken okur; ban Auth seviyesinde (`banned_until`). İstemci başkasından gelebilen linkleri (kart açıklaması, paket, bildirim) yalnız http/https/mailto ise açar — `presentation/utils/external_link.dart`. Bulut push'u yalnız uygulamanın medya klasörlerindeki dosyayı yükler ([[content_ref_index]] — `.dmtz`'den gelen `~/.ssh/...` ya da `db/dmt.sqlite` yolu buluta çıkmaz) ve sır listesini gönderilen dünyanın kendi şemasından hesaplar ([[cloud_push_provider]]); savaş haritası anlık görüntüsü GM katmanını, gizli token'ı ve canavarın HP'sini oyuncuya göndermez ([[battle_map_snapshot_builder]]). `.dmtz` içe aktarma arşivle gelmeyen yerel dosya yolunu düşürür ve medyayı manifestin bildirdiği boyutta keser ([[content_codec]], [[content_archive]]).

## Source docs (design history)
- `flutter_app/docs/`: `open5e_import_roadmap.md`, `security_media_supabase_r2_audit_may21.md`, `email_confirmation_setup.md`.
- `docs/content-audit/`: `entity_audit_log.md` + `system_mechanics_roadmap.md` — Jun 2026 full-pack audit (19 packs, 20 712 cards).
- `docs/free-template/`: `DESIGN.md` (decisions D1–D42, assumptions V1–V33) + `ROADMAP.md` (Faz 0–10) — free templates.
- `docs/new_system/`: `master-roadmap.md`, `the-template-system.md`, `content-convert.md` — [[Template-System]] initiative (approved 2026-06-10).
- `docs/TEMPLATE_RELEASE_NOTE.md` — release note style guide.

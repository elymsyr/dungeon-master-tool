---
type: file-note
domain: backend
path: supabase/migrations/135_reports_blocks_filter.sql
layer: backend
language: sql
status: active
updated: 2027-01-01
tags: [file]
---

# Moderation (migration 135)

> [!abstract] Primary Purpose
> Şikâyet, kullanıcı engelleme ve uygunsuz kelime süzgeci (Apple UGC kuralı 1.2).

## Inputs / Outputs
**Inputs** — `report_content`, `user_blocks` yazımı, UGC tablolarına insert/update.
**Outputs** — `my_blocked_ids`, `is_blocked_with`, `admin_list_reports`, `admin_resolve_report`, `objectionable_content` hatası.

## Dependencies & Links
- Domain map: [[Backend-Infra]]
- İstemci: `moderation_remote_ds.dart`, `moderation_provider.dart`, `widgets/moderation_menu.dart`, `widgets/content_source_row.dart`, `screens/admin/complaints_tab.dart`

## Key Logic / Variables
- `content_reports`'a istemci erişimi yok; yalnız RPC. Günde 30 şikâyet, aynı hedefe tek açık kayıt. Metin anlık görüntüsü saklanır; listing silinmişse `p_owner`/`p_title` ile yine şikâyet edilir.
- Ekler: özel `report-attachments` bucket'ı (`{uid}/x.png`, 5 MB, şikâyet başına 3, günde 90); yalnız yükleyen ve admin okur. İstemci yeniden çizer (`report_image.dart`, EXIF atılır); yapıştırma `pasteboard` ile. Aynı hedefe ikinci şikâyet açık kaydı günceller.
- Engel: RESTRICTIVE select politikaları (post, listing, oyun ilanı, başvuru, mesaj) + DM/follow/başvuru insert engeli; takipler silinir. Misafir (anon) etkilenmez.
- Süzgeç: `moderation_terms(term, prefix)` tablosu; sertliği satır ekleyip silerek değiştir. Özel mesajlar, görseller ve dünya/paket içeriği taranmaz.
- İndirilmiş kopyanın yükleyeni: `MarketplaceSource.ownerId` (eski indirmelerde listing id / kullanıcı adından çözülür, `contentOwnerProvider`).

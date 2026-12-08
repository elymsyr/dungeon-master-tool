# Patreon rozet otomasyonu — devir notu (2026-12-02)

Amaç: Patreon destekçi rozetlerini (`supporter_badges`: `mystery` = $15, `ultra` = $25; $3 rozetsiz)
admin panelinden elle vermek yerine Patreon üyeliğine göre otomatik verip almak.

Branch: `fix/audit-followups`. Hiçbir şey commit edilmedi.

## 1. Şu an çalışan kısım (fizibilite tamam)

Kullanıcı uygulamada Patreon hesabını kendi hesabına **bağlayabiliyor** (Supabase identity linking):

- Supabase'de custom OAuth sağlayıcısı `custom:patreon` (dashboard'dan oluşturuldu):
  - Authorization `https://www.patreon.com/oauth2/authorize`
  - Token `https://www.patreon.com/api/oauth2/token`
  - **UserInfo `https://dmt-assets.dungeon-master-tool.workers.dev/patreon/userinfo`** (worker köprüsü, aşağıda)
  - Scopes `identity, identity[email]`; "Allow users without email" açık; Auth ayarlarında "Allow manual linking" açık.
  - Issuer URL formda zorunluydu, `https://www.patreon.com` yazıldı; tip OAuth2 olarak çalışıyor.
- Doğrulandı: `auth.identities` içinde `provider = 'custom:patreon'` satırı oluştu; `provider_id` = Patreon user id
  (ör. `88403948`), `identity_data` = `{sub, name, email, email_verified}`.

### Neden worker köprüsü var

Supabase custom OAuth2 userinfo cevabında en üst seviyede `sub` arıyor; Patreon JSON:API dönüyor (`data.id`).
Supabase'in `attribute_mapping`'i yalnız düz alan adı yeniden adlandırıyor (kaynak:
`supabase/auth` → `internal/api/provider/custom_oauth.go` `applyAttributeMapping`), iç içe yol okuyamıyor.
Hata buydu: `error missing provider id`. Çözüm: worker'daki `/patreon/userinfo` token'ı Patreon'a iletip
cevabı düzleştiriyor. Sır tutmuyor.

### Commit edilmemiş değişiklikler

| Dosya | Ne |
|---|---|
| `cloudflare/src/patreon.ts` (yeni) | `flattenPatreonIdentity` + `handlePatreonUserinfo` |
| `cloudflare/patreon.check.mjs` (yeni) | dönüşüm testi, `npm run check`'e bağlı, geçiyor |
| `cloudflare/src/worker.ts` | `/patreon/userinfo` route'u |
| `cloudflare/package.json` | check script'ine patreon eklendi |
| `flutter_app/lib/application/providers/auth_provider.dart` | `signInWithOAuth(provider, {link})` → link'te `getLinkIdentityUrl`; **ayrıca hata düzeltmesi**: masaüstünde callback'te `code` yoksa artık `error_description` döner (önceden sessizce başarı sayıyordu — Google/GitHub girişini de etkileyen eski bir hata) |
| `flutter_app/lib/presentation/screens/profile/profile_screen.dart` | **geçici** "Link Patreon (test)" butonu, l10n'suz, `shortcut:` yorumlu |

Worker deploy edildi (kullanıcı yaptı). `npm run typecheck` (tsc) RAM yüzünden ajan tarafından çalıştırılmadı — önce çalıştır.

## 2. Yapılacaklar (sırayla)

### Adım 0 — Kullanıcıdan alınacak bilgi
- Patreon **campaign id** ve **tier id'leri** ($15 → `mystery`, $25 → `ultra`).
  Yol: Patreon geliştirici portalındaki Creator Access Token ile
  `GET https://www.patreon.com/api/oauth2/v2/campaigns?include=tiers&fields%5Btier%5D=title,amount_cents`
  (token'ı kullanıcı kendi terminalinde kullanır; ajan token görmez).

### Adım 1 — Migration `120_patreon_badges.sql`
- `supporter_badges`'a `source text not null default 'manual' check (source in ('manual','patreon'))`.
  Otomasyon **yalnız** `source='patreon'` satırlara dokunur; elle verilmiş rozet asla silinmez/ezilmez.
- Tablo `patreon_memberships(patreon_user_id text pk, tier text null check in ('mystery','ultra'), updated_at)` —
  Patreon tarafının son bilinen durumu; kullanıcı henüz bağlamamış olsa da tutulur.
- `patreon_apply(p_patreon_user_id)` (security definer): `auth.identities`'ten
  (`provider='custom:patreon' and provider_id = p_patreon_user_id`) kullanıcıyı bulur, `patreon_memberships.tier`'a
  göre `source='patreon'` rozeti upsert/delete eder. Manuel rozeti olan kullanıcıda hiçbir şey yapmaz.
- `patreon_sync_member(p_patreon_user_id, p_tier)`: membership upsert + `patreon_apply`. **Yalnız service_role**
  (`revoke ... from public, anon, authenticated; grant ... to service_role`).
- `auth.identities` üzerinde AFTER INSERT trigger (`provider='custom:patreon'`) → `patreon_apply(new.provider_id)`;
  böylece kullanıcı *sonradan* bağlarsa daha önce gelen webhook durumu anında uygulanır.
  Unlink (AFTER DELETE) → patreon kaynaklı rozeti sil.
- Admin RPC `admin_set_supporter_badge` elle verirken `source='manual'` yazmalı (mevcut fonksiyon güncellenir).
- Yerelde doğrula: docker postgres + Supabase stub ile 001→120 (bkz. memory `local-migration-verify`).
  Deploy'u kullanıcı onaylar.

### Adım 2 — Worker `/patreon/webhook` (`cloudflare/src/patreon.ts`)
- İmza: `X-Patreon-Signature` = ham gövdenin `PATREON_WEBHOOK_SECRET` ile **HMAC-MD5 hex**'i. WebCrypto MD5
  desteklemez → küçük bir MD5/HMAC implementasyonu ya da `node:crypto` (`nodejs_compat` açık mı kontrol et).
  Sabit zamanlı karşılaştırma. `newsletter.ts`'teki Svix doğrulama kalıbını izle; check dosyasına imza testi ekle.
- Olay: `X-Patreon-Event` = `members:create|update|delete` (pledge olayları gerekmez).
- Payload (JSON:API): `data.relationships.user.data.id` = Patreon user id;
  `data.attributes.patron_status` (`active_patron` dışı → tier yok);
  `data.relationships.currently_entitled_tiers.data[].id` → tier eşlemesi (en yüksek kazanır: ultra > mystery).
  `members:delete` → tier null.
- `patreon_sync_member` RPC'sini `SUPABASE_SERVICE_ROLE_KEY` ile çağır (env zaten newsletter için var).
- Yeni secret'lar (kullanıcı `wrangler secret put` ile girer): `PATREON_WEBHOOK_SECRET`; tier id'leri var/secret.
- Patreon portalında webhook URL'i: `https://dmt-assets.dungeon-master-tool.workers.dev/patreon/webhook`.

### Adım 3 — Mevcut patronlar (backfill)
Webhook sadece değişimde gelir. Bugünkü patronlar için tek seferlik: Creator token ile
`GET /api/oauth2/v2/campaigns/{id}/members?include=user,currently_entitled_tiers&fields%5Bmember%5D=patron_status`
(sayfalı) → her biri için `patreon_sync_member`. Bir admin-gated worker route (`/admin/patreon-backfill`,
`ADMIN_TOKEN` ile, mevcut `/admin/*` kalıbı) ya da kullanıcının çalıştıracağı tek seferlik script.

### Adım 4 — Uygulama
- Geçici butonu profil başlığından kaldır; ayarlar/hesap ekranına "Patreon'u bağla / bağlantıyı kaldır"
  (bağlıysa `unlinkIdentity`). Bağlı olup olmadığı: `currentUser.identities` içinde `custom:patreon`.
- Yeni metinler 4 `.arb` dosyasına (en, tr, de, fr) → `flutter gen-l10n`.
- Admin supporter badges sekmesinde rozetin `source`'unu göster; patreon kaynaklıyı elle silmeye izin verme ya da uyar.
- `supporter_badges_remote_ds.dart` `source`'u okur.

### Adım 5 — Vault + doğrulama
- Vault: `cloudflare/src/patreon.ts` için `vault/10-Files/...` notu, migration 120 için migrations notu, ilgili MoC ve
  `_Architecture-Overview.md`; `vault/90-Meta/Vault-Changelog.md`'ye satır.
- Uçtan uca test: Patreon portalındaki "send test webhook" → worker log → `supporter_badges`.

## 3. Kurallar (bu repo/makine)
- ram-guard: her test/build/analyze/npm öncesi `free -m`; sadece ilgili test dosyaları `--concurrency=1`.
- Flutter: `~/flutter-3.47/bin/flutter`. Var olan dosyalarda `dart format` yok. CRLF dosyalarda satır sonunu koru.
- Commit/push yalnız istenirse. Patreon Client Secret, Creator token, webhook secret, service role key'i
  ajan görmez/istemez — kullanıcı dashboard/`wrangler secret put` ile kendisi girer.

## 4. Yeni sohbete not

Kullanıcı bu işi yeni bir sohbette sürdürüyor. **Her adımı kullanıcıya daha açık anlat:** neyi neden yaptığını,
kullanıcının hangi ekranda neye tıklayacağını / hangi komutu nerede çalıştıracağını tek tek, sırayla yaz;
kullanıcının yapacağı işleri numaralı adımlar halinde ver ve her adımın sonunda neyin görüneceğini (beklenen sonuç)
söyle. Bir adımı bitirmeden sonrakine geçme; kullanıcıdan sonucu iste, sonra doğrula (Supabase MCP ile).

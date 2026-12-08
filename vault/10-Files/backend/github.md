---
type: file-note
domain: backend
path: cloudflare/src/github.ts
layer: backend
language: typescript
status: active
updated: 2026-12-02
tags: [file]
---

# `github.ts`

> [!abstract] Primary Purpose
> GitHub repo webhook'unu doğrulayıp topluluk rozetlerinin ham durumunu veritabanına yazan worker modülü. Rozetin hangi DMT kullanıcısına gideceğine SQL karar verir ([[migrations-security]] 122/123): `auth.identities` (`provider='github'`, `provider_id` = GitHub numeric id).

## Inputs / Outputs
**Inputs**
- `POST /github/webhook` — repo webhook'u (application/json, olaylar: Stars + Forks + Issues; Watches seçilmez — unstar'da olay gelmez); `X-GitHub-Event`, `X-Hub-Signature-256` (`sha256=` + gövdenin HMAC-SHA256'sı, `GITHUB_WEBHOOK_SECRET`).
- Env: `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `GITHUB_WEBHOOK_SECRET`, opsiyonel `GITHUB_TOKEN` (izinsiz token; `/user/{id}` için token'sız 60/saat IP limiti).

**Outputs**
- `star` created/deleted → RPC `github_sync_star(p_github_user_id, p_login, p_starred)`.
- `fork` → RPC `github_sync_fork(p_github_user_id, p_login)` (sender = fork'u yapan).
- `issues` closed → RPC `github_issue_completed(p_issue_number, p_author_id, p_author_login)`.
- Her olayda önce `fetchGithubEmail(subjectOf(a))` → RPC `github_set_email` (migration 126; en iyi çaba, başarısızsa atlanır).
- İlgisiz olay / `ping` 200 ile yutulur; kötü imza 401, secret yoksa 503, RPC hatası 502 (GitHub otomatik yeniden denemez; panelden "Redeliver").

## Dependencies & Links
- Depends on: `node-crypto.d.ts`, [[wrangler_config]]
- Used by: [[worker]] (route dispatch), `cloudflare/github-backfill.mjs` (tek seferlik; `githubAction` + `callGithubRpc`'yi yeniden kullanır)
- Domain map: [[Backend-Infra]]
- Spec / reference: [[migrations-security]] (122_multi_badges_github), [[patreon]] (aynı kalıp), [[remote-datasources-index]]

## Key Logic / Variables
- `githubAction(event, body)` — tek kural yeri. Issue sayılır ancak: `state_reason === 'completed'`, PR değil, `sender.id === repository.owner.id` (repo sahibi kapattı), açan sahip değil ve `type !== 'Bot'`. Repo bir org'a taşınırsa owner org olur ve kural bozulur.
- SQL tarafı: `pathfinder` fork'lamış (kalıcı — fork silinince ana repoya olay gelmez). `stargazer` yıldız varken; yıldız geri alınınca silinir. `contributor` ≥2 farklı completed issue; issue sonradan açılsa da kalır (`github_completed_issues` issue_number PK → tekrar teslim sayılmaz).
- Kontrol: `npm run check` → `github.check.mjs`.
- Backfill: `node --no-warnings --experimental-transform-types github-backfill.mjs [--apply]` — stargazers + forks (fork sahibi) + kapalı issue'lar (closed_by için issue tek tek okunur); varsayılan dry-run. `GITHUB_TOKEN` şart (stargazers token'sız 401): `GITHUB_TOKEN=$(gh auth token)`.

## Notes
- 2026-12-02 — İlk sürüm. Aynı gün fork rozeti `pathfinder` (migration 123) eklendi; görseller `tool/badge_github.py` ile fantastik RPG + GitHub temasında yeniden çizildi: astrolab madalyonu (stargazer), fork glifi oyulmuş run taşı (pathfinder), kapanmış-issue mühürlü hanedan kalkanı (contributor). Uygulama: Ayarlar → GitHub bağla/kaldır (`AuthNotifier.linkedIdentity` / `unlinkProvider`); GitHub ile giriş yapanlar zaten bağlı.
- 2026-12-02 — Rozet görselleri kullanıcının verdiği resimlerle değişti (run taşı, ahşap kalkan, tek sarı yıldız); `tool/badge_github.py` artık kullanılmıyor, çalıştırılırsa bu görsellerin üzerine yazar.
- 2026-12-02 — E-posta eşleşmesi (migration 126): GitHub'a bağlı olmayan hesap, GitHub'daki herkese açık e-postası onaylı DMT e-postasıyla aynıysa rozet alır. Backfill de e-postaları yazar.

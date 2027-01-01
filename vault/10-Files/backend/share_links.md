---
type: file
domain: backend
updated: 2027-01-01
tags: [file]
---

# share_links — dünyayı linkle paylaşma

`https://dungeon-master-tool.com/w/<code>`

- **DB** `supabase/migrations/132_share_links.sql`: (sahip, tür, yerel id) → güncel listing. `upsert_share_link` (sahibi), `resolve_share_link` (anon). Tabloya doğrudan erişim yok.
- **Yalnız link** (`134_unlisted_listings.sql`): link mağazada yayında olan item'a ya da online dünyaya verilir. Yayında olmayan online dünya için her paylaşımda `unlisted` bir listing yüklenir (eskisi silinir); mağazada ve başkasının profilinde görünmez, `get_shared_listing(code)` ile alınır. Sahibi profilinde görür, silince link kapanır. Offline ve yayınsız dünya link alamaz.
- **Web** `cloudflare/share/src/worker.js` (Worker `dmt-share`, `dmt-assets`'ten ayrı): `/w/<code>` sayfası (OG kapak, 18+ kapak gizli), `/w/<code>/cover.png`, `/.well-known/assetlinks.json`. CI deploy etmiyor: `wrangler deploy`. Test: `node --test cloudflare/share/test/*.mjs`.
- **Görünüm**: sitenin `style.css` renkleri/fontları. `/w/_/<ad>` yalnız `ASSETS` listesindekileri aktarır: Türkçe latin-ext fontlar (Google Fonts) ve uygulama simgesi (repodan sabit commit; repo gizlenirse simge kırılır). "İndir" düğmesi sitenin `/#download` bölümüne gider.
- **Uygulama** `core/config/share_link.dart` (URL ↔ kod), `dialogs/share_link_dialog.dart` (`shareItemLink`), `widgets/share_link_listener.dart` (linkten listing önizlemesi; açılış ekranındaysa bekler), `core/config/url_scheme_registration.dart` (Windows/Linux şema kaydı).
- **Tuzak:** açılış linkini `uriLinkStream` yalnız ilk dinleyiciye verir (supabase_flutter); `getInitialLink()` de gerekiyor.
- iOS Universal Links yok (Apple Team ID gerekli); iPhone'da sayfadaki düğme özel şemayla açar. Play App Signing açılınca parmak izi Worker'a eklenecek.

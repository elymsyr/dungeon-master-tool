// Paylaşım linki sayfası: dungeon-master-tool.com/w/<code> ve Android App
// Links doğrulaması. dmt-assets'ten ayrı bir Worker: yüklü sürümlerin
// kullandığı asset yolu bu yüzden hiç değişmiyor.

const APP_SCHEME = 'com.elymsyr.dungeonmastertool';
const ANDROID_PACKAGE = 'com.elymsyr.dungeon_master_tool';
// Release keystore'unun sertifikası. Play App Signing açılınca Play'in
// parmak izi de eklenecek.
const ANDROID_CERT_SHA256 =
  'AB:12:1F:83:F5:94:97:7B:14:2C:E2:80:C2:27:CC:03:C4:19:58:1F:7F:59:E8:8F:57:B7:C3:E2:A7:0A:4D:89';
const SITE = 'https://dungeon-master-tool.com';
const DOWNLOAD_URL = `${SITE}/#download`;
// Sayfanın kendi origin'inden vermediğimiz dosyalar: sitenin fontlarında
// olmayan Türkçe harfler (latin-ext) ve yeni uygulama simgesi (sitede henüz yok).
const ASSETS = {
  'icon.png': ['image/png', 'https://raw.githubusercontent.com/elymsyr/dungeon-master-tool/858a15085dedc20e90807154db00f9552a94dfe3/flutter_app/assets/app_icon_transparent.png'],
  'lora-ext.woff2': ['font/woff2', 'https://fonts.gstatic.com/s/lora/v37/0QIvMX1D_JOuMwT7I-NP.woff2'],
  'marcellus-ext.woff2': ['font/woff2', 'https://fonts.gstatic.com/s/marcellus/v14/wEO_EBrOk8hQLDvIAF81WPoK7Es.woff2'],
};
export const CODE_RE = /^[0-9a-f]{12}$/;

const TEXT = {
  en: {
    open: 'Open in Behind Goblin',
    about: 'What is Behind Goblin?',
    addWorld: 'Add this world',
    get: 'Download the app',
    hint: "Don't have the app yet? Install it, then tap this link again.",
    goneTitle: 'This link is no longer available',
    gone: 'The owner removed it, or the address is wrong.',
    errorTitle: 'Something went wrong',
    error: 'Please try again in a moment.',
    by: 'Shared by',
    kinds: { world: 'World', package: 'Package', template: 'Template', character: 'Character' },
  },
  tr: {
    open: "Behind Goblin'de aç",
    about: 'Behind Goblin nedir?',
    addWorld: 'Bu dünyayı kendine ekle',
    get: 'Uygulamayı indir',
    hint: 'Uygulama yüklü değil mi? Kurduktan sonra bu linke tekrar dokun.',
    goneTitle: 'Bu link artık kullanılamıyor',
    gone: 'Sahibi kaldırmış ya da adres yanlış.',
    errorTitle: 'Bir şeyler ters gitti',
    error: 'Biraz sonra tekrar dene.',
    by: 'Paylaşan',
    kinds: { world: 'Dünya', package: 'Paket', template: 'Şablon', character: 'Karakter' },
  },
};

export function escapeHtml(s) {
  return String(s ?? '').replace(/[&<>"']/g, (c) =>
    ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
}

const LATIN_EXT = 'U+0100-02BA,U+02BD-02C5,U+02C7-02CC,U+1E00-1E9F,U+20A0-20C0';
const face = (name, latin, ext, weight = '400') => `
@font-face{font-family:${name};font-weight:${weight};font-display:swap;src:url(/fonts/${latin}) format('woff2')}
@font-face{font-family:${name};font-weight:${weight};font-display:swap;src:url(/w/_/${ext}) format('woff2');unicode-range:${LATIN_EXT}}`;

// Renkler ve düğmeler sitenin style.css'indeki değerler.
const CSS = `${face('Marcellus', 'marcellus-latin.woff2', 'marcellus-ext.woff2')}
${face('Lora', 'lora-latin.woff2', 'lora-ext.woff2', '400 600')}
*{margin:0;padding:0;box-sizing:border-box}
body{min-height:100vh;display:flex;flex-direction:column;background:#16110b radial-gradient(ellipse at 50% 0,rgba(217,169,107,.16),transparent 60%) fixed;color:#ecdfc9;font:16px/1.65 Lora,Georgia,serif;-webkit-font-smoothing:antialiased}
a{color:inherit;text-decoration:none}
.backdrop{position:fixed;inset:-40px;z-index:-1;background:center/cover no-repeat;filter:blur(28px) saturate(.8);opacity:.22}
header,footer{display:flex;justify-content:center;align-items:center;gap:.6rem;padding:1.1rem}
header{border-bottom:1px solid #34281b;font:1.25rem Marcellus,serif;letter-spacing:.03em}
header img{width:34px;height:34px;border-radius:8px}
footer{font-size:.85rem;color:#b3a184}
footer a{border-bottom:1px solid #55432c}
main{flex:1;display:flex;align-items:center;justify-content:center;padding:2rem 1rem}
.card{width:100%;max-width:460px;background:linear-gradient(180deg,#221a12,#1a140e);border:1px solid #55432c;border-radius:6px;box-shadow:0 30px 60px -12px rgba(0,0,0,.7),inset 0 0 0 1px rgba(237,199,138,.08);overflow:hidden;text-align:center}
.cover{display:block;width:100%;aspect-ratio:3/2;object-fit:cover;border-bottom:1px solid #55432c}
.body{padding:1.5rem 1.5rem 1.75rem}
.kicker{font-size:.8rem;letter-spacing:.08em;color:#b3a184}
h1{font:400 clamp(1.7rem,1.3rem + 2vw,2.4rem)/1.2 Marcellus,serif;margin-top:.4rem;text-wrap:balance;overflow-wrap:anywhere}
.rule{width:74px;height:10px;margin:.9rem auto;background:linear-gradient(#d9a96b,#d9a96b) left/29px 1px no-repeat,linear-gradient(#d9a96b,#d9a96b) right/29px 1px no-repeat;position:relative}
.rule::after{content:'';position:absolute;left:33px;top:1px;width:8px;height:8px;background:#d9a96b;transform:rotate(45deg)}
.desc{color:#b3a184;white-space:pre-line;overflow-wrap:anywhere;display:-webkit-box;-webkit-line-clamp:8;-webkit-box-orient:vertical;overflow:hidden;margin-bottom:1.4rem}
.btn{display:block;margin-top:.75rem;padding:.95rem 1rem;border:1px solid #55432c;border-radius:2px;font:.85rem Marcellus,serif;letter-spacing:.09em;text-transform:uppercase;color:#edc78a}
.btn:hover{border-color:#d9a96b}
.btn.primary{background:linear-gradient(180deg,#b0473a,#a23b2e 55%,#8e3226);border-color:rgba(0,0,0,.25);color:#f6ead2;box-shadow:4px 4px 0 rgba(0,0,0,.55)}
.hint{margin-top:1.1rem;font-size:.85rem;color:#b3a184}
@media(min-width:860px){.card{max-width:620px}}`;

function page({ lang, status, title, description = '', image, kicker = '', actions = '', maxAge = 60 }) {
  const t = escapeHtml(title);
  const d = escapeHtml(description.slice(0, 300));
  const img = image ? escapeHtml(image) : '';
  return new Response(`<!doctype html>
<html lang="${lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<meta name="theme-color" content="#16110b">
<title>${t} · Behind Goblin</title>
<link rel="icon" type="image/png" href="/w/_/icon.png">
<meta property="og:site_name" content="Behind Goblin">
<meta property="og:type" content="website">
<meta property="og:title" content="${t}">
<meta property="og:description" content="${d}">
${img ? `<meta property="og:image" content="${img}">
<meta name="twitter:card" content="summary_large_image">` : ''}
<style>${CSS}</style>
</head>
<body>
${img ? `<div class="backdrop" style="background-image:url('${img}')"></div>` : ''}
<header><img src="/w/_/icon.png" alt="">Behind Goblin</header>
<main><article class="card">
${img ? `<img class="cover" src="${img}" alt="">` : ''}
<div class="body">
${kicker ? `<p class="kicker">${kicker}</p>` : ''}
<h1>${t}</h1>
<div class="rule"></div>
${description ? `<p class="desc">${escapeHtml(description)}</p>` : ''}
${actions}
</div>
</article></main>
<footer><a href="${SITE}/">${TEXT[lang].about}</a></footer>
</body>
</html>`, {
    status,
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'cache-control': status === 200 ? `public, max-age=${maxAge}` : 'no-store',
      'content-security-policy':
        "default-src 'none'; img-src 'self'; font-src 'self'; style-src 'unsafe-inline'; base-uri 'none'",
      'x-content-type-options': 'nosniff',
      'referrer-policy': 'no-referrer',
    },
  });
}

async function resolve(env, code) {
  const res = await fetch(`${env.SUPABASE_URL}/rest/v1/rpc/resolve_share_link`, {
    method: 'POST',
    headers: {
      apikey: env.SUPABASE_ANON_KEY,
      authorization: `Bearer ${env.SUPABASE_ANON_KEY}`,
      'content-type': 'application/json',
    },
    body: JSON.stringify({ p_code: code }),
  });
  if (!res.ok) throw new Error(`resolve ${res.status}`);
  return (await res.json())[0] ?? null;
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      return new Response('Method not allowed', { status: 405 });
    }
    if (url.pathname === '/.well-known/assetlinks.json') {
      return Response.json([{
        relation: ['delegate_permission/common.handle_all_urls'],
        target: {
          namespace: 'android_app',
          package_name: ANDROID_PACKAGE,
          sha256_cert_fingerprints: [ANDROID_CERT_SHA256],
        },
      }]);
    }

    if (url.pathname.startsWith('/w/_/')) {
      const name = url.pathname.slice('/w/_/'.length);
      if (!Object.hasOwn(ASSETS, name)) return new Response('Not found', { status: 404 });
      const [type, source] = ASSETS[name];
      const res = await fetch(source, { cf: { cacheEverything: true, cacheTtl: 86400 } });
      if (!res.ok) return new Response('Not found', { status: 502 });
      return new Response(res.body, {
        headers: { 'content-type': type, 'cache-control': 'public, max-age=604800' },
      });
    }

    const lang = (request.headers.get('accept-language') ?? '').trim().toLowerCase()
      .startsWith('tr') ? 'tr' : 'en';
    const t = TEXT[lang];
    const notFound = () => page({
      lang, status: 404, title: t.goneTitle, description: t.gone,
    });

    const [, root, code, extra, rest] = url.pathname.split('/');
    if (root !== 'w' || !CODE_RE.test(code ?? '') || rest !== undefined) return notFound();
    const wantsCover = extra === 'cover.png';
    if (extra && !wantsCover) return notFound();

    let item;
    try {
      item = await resolve(env, code);
    } catch (e) {
      console.error(e.message);
      return page({
        lang, status: 502, title: t.errorTitle, description: t.error,
      });
    }
    if (!item) return notFound();

    // 18+ kapak web'de ve link önizlemesinde gösterilmez.
    const hasCover = !!item.cover_image_b64 && item.content_rating !== 'mature';
    if (wantsCover) {
      if (!hasCover) return new Response('Not found', { status: 404 });
      const bytes = Uint8Array.from(atob(item.cover_image_b64), (c) => c.charCodeAt(0));
      return new Response(bytes, {
        headers: {
          'content-type': 'image/png',
          'cache-control': 'public, max-age=300',
          'x-content-type-options': 'nosniff',
        },
      });
    }

    const image = hasCover
      ? `${url.origin}/w/${code}/cover.png?v=${item.listing_id}` : null;
    const kind = t.kinds[item.item_type] ?? '';
    const by = item.owner_username ? ` · ${t.by} @${escapeHtml(item.owner_username)}` : '';
    return page({
      lang,
      status: 200,
      title: item.title,
      description: item.description ?? '',
      image,
      kicker: `${kind}${by}${item.content_rating === 'mature' ? ' · 18+' : ''}`,
      actions: `<a class="btn primary" href="${APP_SCHEME}://w/${code}">${item.item_type === 'world'
        ? t.addWorld
        : t.open.replace('Behind Goblin', '<span lang="en">$&</span>')}</a>
<a class="btn" href="${DOWNLOAD_URL}">${t.get}</a>
<p class="hint">${t.hint}</p>`,
    });
  },
};

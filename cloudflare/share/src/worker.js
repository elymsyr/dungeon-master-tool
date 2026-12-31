// Paylaşım linki sayfası: dungeon-master-tool.com/w/<code> ve Android App
// Links doğrulaması. dmt-assets'ten ayrı bir Worker: yüklü sürümlerin
// kullandığı asset yolu bu yüzden hiç değişmiyor.

const APP_SCHEME = 'com.elymsyr.dungeonmastertool';
const ANDROID_PACKAGE = 'com.elymsyr.dungeon_master_tool';
// Release keystore'unun sertifikası. Play App Signing açılınca Play'in
// parmak izi de eklenecek.
const ANDROID_CERT_SHA256 =
  'AB:12:1F:83:F5:94:97:7B:14:2C:E2:80:C2:27:CC:03:C4:19:58:1F:7F:59:E8:8F:57:B7:C3:E2:A7:0A:4D:89';
const DOWNLOAD_URL = 'https://github.com/elymsyr/dungeon-master-tool/releases/latest';
export const CODE_RE = /^[0-9a-f]{12}$/;

const TEXT = {
  en: {
    open: 'Open in Behind Goblin',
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

function page({ lang, status, title, description = '', image, body, maxAge = 60 }) {
  const t = escapeHtml(title);
  const d = escapeHtml(description.slice(0, 300));
  const img = image ? `<meta property="og:image" content="${escapeHtml(image)}">
<meta name="twitter:card" content="summary_large_image">` : '';
  return new Response(`<!doctype html>
<html lang="${lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>${t} · Behind Goblin</title>
<meta property="og:site_name" content="Behind Goblin">
<meta property="og:type" content="website">
<meta property="og:title" content="${t}">
<meta property="og:description" content="${d}">
${img}
<style>
body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#1a1814;color:#e8e0d0;font:16px/1.5 system-ui,sans-serif}
main{width:min(92vw,440px);padding:24px 0;text-align:center}
img{display:block;width:100%;border-radius:12px;margin-bottom:16px}
h1{font-size:24px;margin:4px 0}
small,.hint{color:#a89f8c}
p{white-space:pre-line;overflow-wrap:anywhere}
a.btn{display:block;margin:10px 0;padding:14px;border-radius:10px;text-decoration:none;font-weight:600;border:1px solid #c8a24b;color:#c8a24b}
a.btn.primary{background:#c8a24b;color:#1a1814}
</style>
</head>
<body><main>${body}</main></body>
</html>`, {
    status,
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'cache-control': status === 200 ? `public, max-age=${maxAge}` : 'no-store',
      'content-security-policy':
        "default-src 'none'; img-src 'self'; style-src 'unsafe-inline'; base-uri 'none'",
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

    const lang = (request.headers.get('accept-language') ?? '').trim().toLowerCase()
      .startsWith('tr') ? 'tr' : 'en';
    const t = TEXT[lang];
    const notFound = () => page({
      lang, status: 404, title: t.goneTitle, description: t.gone,
      body: `<h1>${t.goneTitle}</h1><p>${t.gone}</p>`,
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
        body: `<h1>${t.errorTitle}</h1><p>${t.error}</p>`,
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
      body: `${image ? `<img src="${escapeHtml(image)}" alt="">` : ''}
<small>${kind}${by}${item.content_rating === 'mature' ? ' · 18+' : ''}</small>
<h1>${escapeHtml(item.title)}</h1>
<p>${escapeHtml(item.description ?? '')}</p>
<a class="btn primary" href="${APP_SCHEME}://w/${code}">${t.open}</a>
<a class="btn" href="${DOWNLOAD_URL}">${t.get}</a>
<p class="hint">${t.hint}</p>`,
    });
  },
};

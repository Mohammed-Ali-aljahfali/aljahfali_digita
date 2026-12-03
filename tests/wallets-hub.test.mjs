import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { JSDOM, VirtualConsole } from 'jsdom';
import { PGlite } from '@electric-sql/pglite';

const root = process.cwd();

const NEW_FILES = [
  'wallets-hub.html',
  'wallets-directory.html',
  'wallet.html',
  's/index.html',
  'pay.html',
  'wallets-dashboard.html',
  'assets/css/wallets-hub.css',
  'assets/js/wallets-qr.js',
  'assets/js/wallets-catalog.js',
  'assets/js/wallets-store.js',
  'assets/js/wallets-launcher.js',
  'assets/js/wallets-landing.js',
  'assets/js/wallets-directory.js',
  'assets/js/wallets-detail.js',
  'assets/js/wallets-pay.js',
  'assets/js/wallets-dashboard.js',
  'supabase/migrations/202612030001_wallet_hub.sql',
  'supabase/migrations/202612030002_wallet_logo.sql'
];

async function openWalletPage(t, filename, { query = '', storage = {} } = {}) {
  const errors = [];
  const network = [];
  const virtualConsole = new VirtualConsole();
  virtualConsole.on('jsdomError', err => errors.push(err));
  const dom = new JSDOM(fs.readFileSync(path.join(root, filename), 'utf8'), {
    url: `https://aljahfalidigital.test/${filename}${query}`,
    runScripts: 'outside-only',
    virtualConsole
  });
  const { window } = dom;
  window.addEventListener('error', e => errors.push(e.error || e.message));
  window.addEventListener('unhandledrejection', e => errors.push(e.reason));
  window.fetch = async (...args) => { network.push(args); throw new Error('Network disabled'); };
  Object.entries(storage).forEach(([k, v]) => {
    window.localStorage.setItem(k, typeof v === 'string' ? v : JSON.stringify(v));
  });
  t.after(() => {
    window.close();
    assert.deepEqual(network, [], `${filename} made an unexpected network call`);
    assert.deepEqual(errors.map(e => String(e?.message || e)), [], `${filename} had runtime errors`);
  });

  for (const script of window.document.querySelectorAll('script[src]')) {
    const src = script.getAttribute('src');
    assert(!/^https?:|^\/\//.test(src), `External script not allowed: ${src}`);
    window.eval(fs.readFileSync(path.join(root, src), 'utf8') + `\n//# sourceURL=${src}`);
    if (src.endsWith('/store-config.js')) {
      window.ALJAHFALI_CONFIG = Object.freeze({
        supabaseUrl: 'https://isolated.test',
        supabasePublishableKey: '',
        auth: { googleEnabled: false },
        requestTimeoutMs: 1000
      });
    }
  }
  await new Promise(resolve => setTimeout(resolve, 20));
  return { window, document: window.document, get: id => window.document.getElementById(id) };
}

test('zero emojis across all Wallet Hub files', () => {
  const emojiRegex = /[\u{10000}-\u{10ffff}\u2600-\u27bf\u2300-\u23ff\u2b50\u2b55\u200d\ufe0f]/u;
  for (const rel of NEW_FILES) {
    const content = fs.readFileSync(path.join(root, rel), 'utf8');
    const match = content.match(emojiRegex);
    assert.equal(match, null, `Found forbidden emoji in ${rel}: ${match?.[0]}`);
  }
});

test('pure-JS QR encoder produces valid ISO/IEC 18004 matrices for short and long URLs', async t => {
  const { window } = await openWalletPage(t, 'wallets-hub.html');
  const qr = window.AlJahfaliQR;

  const shortQr = qr.encode('https://aljahfalidigital.com/pay.html?s=aljahfali');
  assert(shortQr.version >= 2 && shortQr.version <= 6);
  assert.equal(shortQr.size, shortQr.version * 4 + 17);
  // Check top-left finder pattern outer 7x7 ring and dark module
  assert.equal(shortQr.modules[0][0], true);
  assert.equal(shortQr.modules[1][1], false);
  assert.equal(shortQr.modules[3][3], true);
  assert.equal(shortQr.modules[shortQr.size - 8][8], true);

  const longUrl = 'https://aljahfalidigital.com/pay.html?s=demo&d=' + 'A'.repeat(280);
  const longQr = qr.encode(longUrl);
  assert(longQr.version >= 10 && longQr.version <= 20);
  const svg = qr.toSVG(longUrl, { size: 220 });
  assert(svg.startsWith('<svg') && svg.includes('<path d="M'));
});

test('wallets catalog has 19 Yemeni wallets with verified local HD icon files and portable codec roundtrip', async t => {
  const { window } = await openWalletPage(t, 'wallets-hub.html');
  const cat = window.AlJahfaliWalletsCatalog;
  const store = window.AlJahfaliWalletsStore;

  assert.equal(cat.WALLETS.length, 19);
  for (const w of cat.WALLETS) {
    assert(fs.existsSync(path.join(root, w.icon)), `Missing local icon file: ${w.icon}`);
    const html = cat.renderWalletIcon(w.id, 48);
    assert(html.startsWith('<img') && html.includes(w.icon));
  }

  const demo = cat.createOfficialDemoPage();
  assert.equal(demo.whatsapp, '967782611415');
  assert(demo.wallets.length >= 8);

  const token = store.encodePortablePage(demo);
  const decoded = store.decodePortablePage(token);
  assert.equal(decoded.title, demo.title);
  assert.equal(decoded.slug, demo.slug);
  assert.equal(decoded.wallets.length, demo.wallets.length);
  assert.equal(decoded.wallets[0].accounts[0].number, '782611415');

  // Verify slug & XSS sanitization
  assert.equal(store.sanitizeSlug('  My Store!! 2026  '), 'my-store-2026');
  assert.equal(store.escapeHtml('<script>alert(1)</script>'), '&lt;script&gt;alert(1)&lt;/script&gt;');
});

test('wallets-hub.html landing renders interactive phone preview, marquee, and theme toggle', async t => {
  const h = await openWalletPage(t, 'wallets-hub.html');
  assert.equal(h.document.querySelectorAll('#heroPhoneWallets .pw-card').length, 3);
  h.get('heroAddWalletBtn').click();
  assert.equal(h.document.querySelectorAll('#heroPhoneWallets .pw-card').length, 4);

  h.document.querySelector('[data-preview-theme="dark"]').click();
  assert.equal(h.get('heroPhoneScreen').getAttribute('data-phone-theme'), 'dark');
  h.document.querySelector('[data-preview-layout="two"]').click();
  assert(h.get('heroPhoneWallets').classList.contains('two-col'));

  // Dual-track marquee has 19 wallets duplicated across 2 tracks = 38 tiles
  assert.equal(h.document.querySelectorAll('.wallet-tile').length, 38);
  // Step 3 QR SVG rendered
  assert(h.get('stepDemoQr').innerHTML.includes('<svg'));

  // Global dark theme toggle
  h.document.querySelector('[data-theme-toggle]').click();
  assert.equal(h.document.documentElement.getAttribute('data-theme'), 'dark');
});

test('wallets-directory.html lists all 19 wallets, searches, filters, and links to dedicated wallet.html pages', async t => {
  const h = await openWalletPage(t, 'wallets-directory.html');
  assert.equal(h.document.querySelectorAll('.dir-card').length, 19);

  h.get('dirSearch').value = 'سبأ كاش';
  h.get('dirSearch').dispatchEvent(new h.window.Event('input', { bubbles: true }));
  assert.equal(h.document.querySelectorAll('.dir-card').length, 1);

  h.get('dirSearch').value = 'الكريمي';
  h.get('dirSearch').dispatchEvent(new h.window.Event('input', { bubbles: true }));
  assert.equal(h.document.querySelectorAll('.dir-card').length, 3);

  h.get('dirSearch').value = '';
  h.get('dirSearch').dispatchEvent(new h.window.Event('input', { bubbles: true }));
  h.document.querySelector('[data-dir-filter="bank"]').click();
  assert.equal(h.document.querySelectorAll('.dir-card').length, 3);

  const detailLink = h.document.querySelector('.dir-card a[href^="wallet.html?id="]');
  assert(detailLink, 'Expected direct link to dedicated wallet.html page instead of modal');

  // Verify dedicated wallet.html page renders full wallet guide + store download links
  const detailPage = await openWalletPage(t, 'wallet.html', { query: '?id=floosak&num=782611415' });
  assert.match(detailPage.get('wdHeroCard').textContent, /فلوسك/);
  assert(detailPage.get('wdHeroCard').innerHTML.includes('play.google.com/store/apps/details?id=co.ysys.floosak'));
  assert(detailPage.get('wdHeroCard').innerHTML.includes('apps.apple.com/ye/app/floosak'));
});

test('pay.html renders official Al-Jahfali page, currency filters, multi-branch modal, direct launcher without blocking modal, and QR modal', async t => {
  const h = await openWalletPage(t, 'pay.html', { query: '?s=aljahfali' });
  assert.equal(h.get('payContent').hidden, false);
  assert.match(h.get('payMerchantTitle').textContent, /الجحفلي/);
  assert(h.document.querySelectorAll('.pay-wallet-card').length >= 8);

  // Filter by SAR currency
  const sarBtn = h.document.querySelector('[data-pay-currency="SAR"]');
  assert(sarBtn, 'Expected SAR currency filter button');
  sarBtn.click();
  const sarCount = h.document.querySelectorAll('.pay-wallet-card').length;
  assert(sarCount >= 2 && sarCount < 8);

  // Verify EVERY wallet card has clean "التفاصيل" button and ZERO download icon buttons
  assert.equal(h.document.querySelectorAll('.pay-dl-icon-btn').length, 0, 'No download icon buttons should appear on pay.html cards');
  assert.equal(h.document.querySelectorAll('.pay-details-btn').length, h.document.querySelectorAll('.pay-wallet-card').length);

  // Reset to ALL and open branch modal on a multi-branch wallet
  h.document.querySelector('[data-pay-currency="ALL"]').click();
  const branchBtn = h.document.querySelector('[data-open-branches]');
  assert(branchBtn, 'Expected multi-branch button');
  branchBtn.click();
  assert.equal(h.get('branchModal').hidden, false);
  assert(h.document.querySelectorAll('.radio-account-card').length >= 2);
  h.get('branchModalClose').click();

  // Click primary "نسخ الرقم وفتح المحفظة" button -> NEVER opens blocking modal, shows compact toast with wallet.html link
  const firstCopyBtn = h.document.querySelector('[data-copy-entry]');
  assert(firstCopyBtn, 'Expected primary copy+open button');
  firstCopyBtn.click();
  await new Promise(resolve => setTimeout(resolve, 20));
  assert.equal(h.get('walletLaunchSheet'), null, 'Blocking download modal must not appear on click');
  assert.equal(h.get('whToast').hidden, false);
  assert(h.get('whToast').innerHTML.includes('wallet.html?id=jaib'));

  // Verify smart launcher plans for Android & iOS
  const launcher = h.window.AlJahfaliWalletLauncher;
  const cat = h.window.AlJahfaliWalletsCatalog;
  const jawaliAndroid = launcher.buildLaunchPlan(cat.getWallet('jawali'), 'android');
  assert.equal(jawaliAndroid.canDirectLaunch, true);
  assert(jawaliAndroid.launchUrl.startsWith('intent://#Intent;scheme=jawali;package=com.ama.wecashmobileapp;'));
  const floosakIos = launcher.buildLaunchPlan(cat.getWallet('floosak'), 'ios');
  assert.equal(floosakIos.canDirectLaunch, true);
  assert.equal(floosakIos.launchUrl, 'branchsters://');
  const jaibIos = launcher.buildLaunchPlan(cat.getWallet('jaib'), 'ios');
  assert.equal(jaibIos.canDirectLaunch, false);
  assert.equal(jaibIos.primaryStoreUrl, 'https://apps.apple.com/ye/app/jaib-digital-wallet/id6472856710');

  // Open QR poster modal
  h.get('payQrBtn').click();
  assert.equal(h.get('payQrModal').hidden, false);
  assert(h.get('payQrSvgBox').innerHTML.includes('<svg'));
});

test('wallets-dashboard.html builds custom page, generates ultra-short share URL (s/?slug), and renders crisp QR', async t => {
  const h = await openWalletPage(t, 'wallets-dashboard.html');
  assert.match(h.get('pageSlug').value, /^j-[a-f0-9]{10}$/, 'Default slug must be clean short j-xxxxxxxxxx format');

  h.get('pageTitle').value = 'متجر صنعاء للإلكترونيات';
  h.get('pageTitle').dispatchEvent(new h.window.Event('input', { bubbles: true }));
  assert.equal(h.get('livePreviewTitle').textContent, 'متجر صنعاء للإلكترونيات');

  h.get('pageSlug').value = 'sanaa-shop';
  h.get('pageSlug').dispatchEvent(new h.window.Event('input', { bubbles: true }));

  h.get('savePageBtn').click();
  await new Promise(resolve => setTimeout(resolve, 20));
  const saved = JSON.parse(h.window.localStorage.getItem('aljahfali_wallet_hub_page_v1'));
  assert.equal(saved.slug, 'sanaa-shop');
  assert.equal(saved.title, 'متجر صنعاء للإلكترونيات');

  // Open QR tab and verify short share URL (NO long ?d= token!) & sharp SVG QR
  h.document.querySelector('[data-dash-tab="qr"]').click();
  const shareUrl = h.get('shareUrlInput').value;
  assert.equal(shareUrl, 'https://aljahfalidigital.test/s/?sanaa-shop');
  assert(!shareUrl.includes('&d='), 'Share URL must stay ultra-short without base64 bloat');
  assert(h.get('dashQrSvgBox').innerHTML.includes('<svg'));
});

test('PostgreSQL RLS migration 202612030001_wallet_hub.sql installs cleanly and enforces strict security', async () => {
  const db = new PGlite();
  try {
    const baseMigration = fs.readFileSync(path.join(root, 'supabase/migrations/202611250001_secure_store.sql'), 'utf8');
    const walletMigration = fs.readFileSync(path.join(root, 'supabase/migrations/202612030001_wallet_hub.sql'), 'utf8');
    const logoMigration = fs.readFileSync(path.join(root, 'supabase/migrations/202612030002_wallet_logo.sql'), 'utf8');

    const alice = '00000000-0000-4000-a000-000000000012';
    const bob = '00000000-0000-4000-a000-000000000013';

    await db.exec(`
      CREATE ROLE anon NOLOGIN; CREATE ROLE authenticated NOLOGIN; CREATE ROLE service_role NOLOGIN BYPASSRLS;
      CREATE SCHEMA auth; CREATE SCHEMA storage;
      CREATE TABLE auth.users(id uuid PRIMARY KEY, email text, raw_user_meta_data jsonb DEFAULT '{}');
      CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
      GRANT USAGE ON SCHEMA public, auth, storage TO anon, authenticated, service_role;
      GRANT EXECUTE ON FUNCTION auth.uid() TO anon, authenticated;
      CREATE TABLE storage.buckets(id text PRIMARY KEY, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
      CREATE TABLE storage.objects(id uuid PRIMARY KEY DEFAULT gen_random_uuid(), bucket_id text, name text, owner_id text, metadata jsonb, UNIQUE(bucket_id,name));
      ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
      GRANT SELECT, INSERT, UPDATE, DELETE ON storage.objects TO anon, authenticated;
    `);
    await db.exec(baseMigration);
    await db.exec(walletMigration);
    await db.exec(logoMigration);
    // Re-run migrations to confirm idempotency
    await db.exec(walletMigration);
    await db.exec(logoMigration);

    await db.query('INSERT INTO auth.users(id, email) VALUES($1, $2), ($3, $4)', [alice, 'alice@test.ye', bob, 'bob@test.ye']);

    // Act as Alice: create her wallet page and save entries
    await db.query("SELECT set_config('request.jwt.claim.sub', $1, false)", [alice]);
    await db.exec('SET ROLE authenticated');

    const sampleLogo = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';
    const ins = await db.query(`
      INSERT INTO public.wallet_pages(user_id, slug, title, beneficiary, logo_url, whatsapp)
      VALUES($1, 'alice-shop', 'متجر أليس', 'أليس اليماني', $2, '967771234567')
      RETURNING id
    `, [alice, sampleLogo]);
    const pageId = ins.rows[0].id;

    const savedCount = await db.query(
      'SELECT public.save_wallet_entries($1::uuid, $2::jsonb) AS n',
      [pageId, JSON.stringify([
        { wallet_id: 'jaib', beneficiary: 'أليس', is_enabled: true, accounts: [{ type: 'point', branch: 'الفرع الرئيسي', currency: 'YER', number: '000101', note: '' }] },
        { wallet_id: 'floosak', beneficiary: 'أليس', is_enabled: false, accounts: [{ type: 'subscriber', branch: 'خاص', currency: 'YER', number: '771234567', note: '' }] }
      ])]
    );
    assert.equal(savedCount.rows[0].n, 2);

    // Act as Bob: CANNOT read Alice's wallet_pages, CANNOT overwrite her entries, CANNOT read her stats
    await db.exec('RESET ROLE');
    await db.query("SELECT set_config('request.jwt.claim.sub', $1, false)", [bob]);
    await db.exec('SET ROLE authenticated');
    const bobRead = await db.query('SELECT * FROM public.wallet_pages');
    assert.equal(bobRead.rows.length, 0);
    await assert.rejects(() => db.query('SELECT public.save_wallet_entries($1::uuid, $2::jsonb)', [pageId, '[]']), /FORBIDDEN/);
    await assert.rejects(() => db.query('SELECT public.get_wallet_page_stats($1::uuid)', [pageId]), /FORBIDDEN/);

    // Act as Anon: CANNOT select raw table (protects user_id), CAN fetch public page via RPC (only enabled entries, no user_id!)
    await db.exec('RESET ROLE');
    await db.query("SELECT set_config('request.jwt.claim.sub', '', false)");
    await db.exec('SET ROLE anon');
    await assert.rejects(() => db.query('SELECT * FROM public.wallet_pages'), /permission denied/);

    const pub = (await db.query("SELECT public.get_public_wallet_page('alice-shop') AS data")).rows[0].data;
    assert.equal(pub.slug, 'alice-shop');
    assert.equal(pub.title, 'متجر أليس');
    assert.equal(pub.logo_url, sampleLogo);
    assert.equal(pub.user_id, undefined, 'user_id must never be leaked publicly');
    assert.equal(pub.entries.length, 1, 'Disabled wallet entries must not be exposed publicly');
    assert.equal(pub.entries[0].wallet_id, 'jaib');

    // Anon records visit and copy events safely
    assert.equal((await db.query("SELECT public.record_wallet_event($1::uuid, 'visit', NULL) AS ok", [pageId])).rows[0].ok, true);
    assert.equal((await db.query("SELECT public.record_wallet_event($1::uuid, 'copy', 'jaib') AS ok", [pageId])).rows[0].ok, true);

    // Act as Alice again: reads her aggregated stats
    await db.exec('RESET ROLE');
    await db.query("SELECT set_config('request.jwt.claim.sub', $1, false)", [alice]);
    await db.exec('SET ROLE authenticated');
    const stats = (await db.query('SELECT public.get_wallet_page_stats($1::uuid) AS stats', [pageId])).rows[0].stats;
    assert.equal(stats.visits, 1);
    assert.equal(stats.copies, 1);
    assert.equal(stats.by_wallet.jaib, 1);
  } finally {
    await db.close();
  }
});

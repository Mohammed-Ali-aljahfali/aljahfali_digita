import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { JSDOM, VirtualConsole } from 'jsdom';

const root = process.cwd();
const catalog = JSON.parse(fs.readFileSync('assets/data/products.json', 'utf8'));

async function openPage(t, filename, { query = '' } = {}) {
  const errors = [];
  const network = [];
  const virtualConsole = new VirtualConsole();
  virtualConsole.on('jsdomError', error => errors.push(error));

  const dom = new JSDOM(fs.readFileSync(path.join(root, filename), 'utf8'), {
    url: `https://isolated-site.test/${filename}${query}`,
    runScripts: 'outside-only',
    virtualConsole
  });
  const { window } = dom;
  window.addEventListener('error', event => errors.push(event.error || event.message));
  window.addEventListener('unhandledrejection', event => errors.push(event.reason));
  window.fetch = async (...args) => { network.push(args); throw new Error('Network disabled'); };
  window.XMLHttpRequest = class { open(...args) { network.push(args); throw new Error('XHR disabled'); } };
  window.HTMLElement.prototype.scrollIntoView = function () {};
  window.HTMLDialogElement.prototype.showModal = function () { this.open = true; };
  window.HTMLDialogElement.prototype.close = function () { this.open = false; };
  window.IntersectionObserver = class {
    observe() {}
    unobserve() {}
    disconnect() {}
  };

  t.after(() => {
    window.close();
    assert.deepEqual(network, [], `${filename} must not make external network requests`);
    assert.deepEqual(errors.map(e => String(e?.message || e)), [], `${filename} had runtime errors`);
  });

  for (const script of window.document.querySelectorAll('script[src]')) {
    const src = script.getAttribute('src');
    assert(!/^https?:|^\/\//.test(src), `Local script expected: ${src}`);
    window.eval(fs.readFileSync(path.join(root, src), 'utf8') + `\n//# sourceURL=${src}`);
  }

  await new Promise(resolve => setImmediate(resolve));
  return {
    window,
    document: window.document,
    get: id => window.document.getElementById(id),
    input(id, value, type = 'input') {
      const el = window.document.getElementById(id);
      el.value = value;
      el.dispatchEvent(new window.Event(type, { bubbles: true }));
    }
  };
}

test('subscriptions.html renders dual-track marquee, price-free cards, WhatsApp links, and filters', async t => {
  const h = await openPage(t, 'subscriptions.html');

  // Dual-track ticker marquee populated with duplicated catalog tracks
  const topTiles = h.document.querySelectorAll('#subMarqueeTop .sub-ticker-tile');
  const bottomTiles = h.document.querySelectorAll('#subMarqueeBottom .sub-ticker-tile');
  assert.equal(topTiles.length + bottomTiles.length, catalog.length * 2);

  // Price-free UI checks
  assert.equal(h.get('storeCurrency'), null, 'no currency dropdown');
  assert.equal(h.get('minPrice'), null, 'no price filter');
  assert.equal(h.get('cartBadge'), null, 'no cart badge');
  assert.equal(h.document.querySelector('.price-value'), null, 'no price values rendered');

  // Cards & WhatsApp CTA — zero prices, zero "مضمون" or "ضمان كامل"
  assert.equal(h.document.querySelectorAll('.product-card').length, 12);
  assert.doesNotMatch(h.get('productsGrid').textContent, /مضمون|ضمان كامل/);
  const waLinks = [...h.document.querySelectorAll('.product-card .btn-whatsapp')];
  assert.equal(waLinks.length, 12);
  waLinks.forEach(link => {
    assert.match(link.getAttribute('href'), /^https:\/\/wa\.me\/967782611415\?text=/);
    assert.equal(link.getAttribute('rel'), 'noopener noreferrer');
  });

  // Floating dock: WhatsApp + icon-only AI assistant replacing Telegram
  assert.equal(h.document.querySelector('.floating-btn.tg'), null, 'no floating Telegram button');
  const dockedAssistant = h.document.querySelector('.floating-actions .sa-launch.sa-launch-docked');
  assert.ok(dockedAssistant, 'AI assistant docked inside .floating-actions');
  assert.equal(dockedAssistant.textContent.trim(), '');

  // Search in English & Arabic
  h.input('searchInput', 'ChatGPT');
  assert.equal(h.document.querySelectorAll('.product-card').length, 4);
  h.input('searchInput', 'شات جي بي تي');
  assert.equal(h.document.querySelectorAll('.product-card').length, 4);
  h.input('searchInput', 'nonexistent-query-xyz');
  assert.equal(h.document.querySelectorAll('.product-card').length, 0);
  h.document.querySelector('[data-action="reset-filters"]').click();
  assert.equal(h.document.querySelectorAll('.product-card').length, 12);

  // Load more loads all 34 packages
  h.get('loadMore').click();
  h.get('loadMore').click();
  assert.equal(h.document.querySelectorAll('.product-card').length, catalog.length);
  assert.equal(h.get('loadMoreWrap').hidden, true);

  // Category filter
  h.document.querySelector('[data-category="security"]').click();
  assert.equal(h.document.querySelectorAll('.product-card').length, catalog.filter(p => p.category === 'security').length);

  // Icon-only AI assistant button mounted cleanly
  const assistantBtn = h.document.querySelector('.sa-launch');
  assert.ok(assistantBtn);
  assert.equal(assistantBtn.textContent.trim(), '');
});

test('product.html renders full descriptive details and WhatsApp CTA with zero prices', async t => {
  const item = catalog[0];
  const h = await openPage(t, 'product.html', { query: '?id=' + encodeURIComponent(item.id) });

  assert.equal(h.document.querySelector('#productContent h1').textContent, item.title);
  assert.ok(h.get('productContent').textContent.includes(item.modal_data.features[0]));
  assert.equal(h.document.querySelector('.price-value'), null);

  const waBtn = h.get('productWhatsappBtn');
  assert.ok(waBtn);
  assert.match(waBtn.getAttribute('href'), /^https:\/\/wa\.me\/967782611415\?text=/);
  assert.equal(waBtn.getAttribute('rel'), 'noopener noreferrer');

  const schema = JSON.parse(h.get('productStructuredData').textContent);
  assert.equal(schema.offers, undefined, 'structured data must not publish price offers');
  assert.ok(h.document.querySelectorAll('#relatedGrid .product-card').length > 0);
});

test('index.html has zero wallets/Telegram floating buttons, populates homepage marquee, and docks icon-only assistant', async t => {
  const h = await openPage(t, 'index.html');
  assert.equal(h.document.querySelector('a[href*="wallets"]'), null);
  assert.equal(h.document.querySelector('.floating-btn.tg'), null);
  const topTiles = h.document.querySelectorAll('#homeSubMarqueeTop .home-ticker-tile');
  const bottomTiles = h.document.querySelectorAll('#homeSubMarqueeBottom .home-ticker-tile');
  assert.equal(topTiles.length + bottomTiles.length, catalog.length * 2);

  const assistantBtn = h.document.querySelector('.floating-actions .sa-launch.sa-launch-docked');
  assert.ok(assistantBtn);
  assert.equal(assistantBtn.textContent.trim(), '');
});

test('policy.html renders all policies statically with zero database calls', async t => {
  for (const slug of ['terms', 'privacy', 'refunds', 'warranty', 'payment-delivery']) {
    const h = await openPage(t, 'policy.html', { query: '?slug=' + slug });
    assert.equal(h.get('policyBody').hidden, false);
    assert.ok(h.get('policyBody').textContent.length > 80);
  }
});

test('untrusted product data cannot inject scripts, event handlers, or bad URLs', async t => {
  const h = await openPage(t, 'subscriptions.html');
  h.window.PRODUCTS_CATALOG = [{
    id: 'xss-test',
    title: '<img src=x onerror=alert(1)>',
    brand_label: '<script>window.pwned=1</script>',
    brand_color: '#000;background:url(javascript:alert(1))',
    category: 'ai',
    card_desc: '<svg onload=alert(1)>',
    icon: 'javascript:alert(1)',
    duration: 'شهر',
    modal_data: { features: ['<b>Safe</b>'] }
  }];
  // Re-run storefront script with tainted catalog
  h.window.eval(fs.readFileSync(path.join(root, 'assets/js/storefront.js'), 'utf8'));
  assert.equal(h.document.querySelectorAll('#productsGrid script, #productsGrid [onerror], #productsGrid [onload]').length, 0);
  assert.equal(h.document.querySelector('#productsGrid .product-logo').getAttribute('src'), 'assets/logo.png');
  assert.equal(h.window.pwned, undefined);
});

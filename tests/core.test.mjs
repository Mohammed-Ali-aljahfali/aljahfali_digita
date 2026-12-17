import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';

const values = new Map();
const context = {
  URL,
  Intl,
  console,
  setTimeout,
  clearTimeout,
  ALJAHFALI_CONFIG: { supportPhone: '967782611415' },
  localStorage: {
    getItem: k => values.has(k) ? values.get(k) : null,
    setItem: (k, v) => values.set(k, v)
  },
  location: { href: 'https://aljahfalidigital.com/subscriptions.html' }
};
vm.createContext(context);
vm.runInContext(fs.readFileSync('assets/js/store-core.js', 'utf8'), context);
const core = context.StoreCore;

test('HTML and URL controls prevent executable XSS payloads and unsafe protocols', () => {
  assert.equal(
    core.escapeHTML('<img src=x onerror="alert(1)">'),
    '&lt;img src=x onerror=&quot;alert(1)&quot;&gt;'
  );
  for (const url of [
    'javascript:alert(1)',
    'data:text/html,<script>alert(1)</script>',
    'https://u:p@example.com',
    'http://remote.example/x',
    'java\nscript:alert(1)'
  ]) {
    assert.equal(core.safeURL(url, 'fallback'), 'fallback');
  }
  assert.equal(core.safeURL('assets/logo.png'), 'assets/logo.png');
  assert.equal(core.safeURL('https://aljahfalidigital.com/assets/logo.png'), 'https://aljahfalidigital.com/assets/logo.png');
});

test('safeHexColor blocks CSS injection attempts', () => {
  assert.equal(core.safeHexColor('#10A37F'), '#10A37F');
  assert.equal(core.safeHexColor('#06f'), '#06f');
  assert.equal(core.safeHexColor('#000; background:url(javascript:alert(1))', '#0070F0'), '#0070F0');
  assert.equal(core.safeHexColor('expression(alert(1))', '#0070F0'), '#0070F0');
});

test('whatsappURL constructs safe encoded wa.me links', () => {
  const url = core.whatsappURL('طلب باقة ChatGPT Plus');
  assert.match(url, /^https:\/\/wa\.me\/967782611415\?text=/);
  assert(decodeURIComponent(url).includes('ChatGPT Plus'));
  assert.equal(core.whatsappURL('', 'invalid'), 'https://wa.me/967782611415');
});

test('normalizeArabicSearch normalizes diacritics and Arabic letter variants', () => {
  assert.equal(core.normalizeArabicSearch('إِشْتِرَاك شات جِي بِي تِي'), 'اشتراك شات جي بي تي');
  assert.equal(core.normalizeArabicSearch('باقة رائعة'), core.normalizeArabicSearch('باقه رايعه'));
});

test('malformed or blocked storage fails safely', () => {
  values.set('pref', '{broken');
  assert.deepEqual(core.readStorage('pref', []), []);
  const original = context.localStorage;
  context.localStorage = {
    getItem() { throw Error('denied'); },
    setItem() { throw Error('quota'); }
  };
  assert.equal(core.readStorage('pref', null), null);
  assert.equal(core.writeStorage('pref', {}), false);
  context.localStorage = original;
});

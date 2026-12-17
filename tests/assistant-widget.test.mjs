import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { JSDOM, VirtualConsole } from 'jsdom';

const source = fs.readFileSync(new URL('../assets/js/assistant.js', import.meta.url), 'utf8');
const knowledgeSource = fs.readFileSync(new URL('../assets/js/assistant-knowledge.js', import.meta.url), 'utf8');
const catalog = JSON.parse(fs.readFileSync(new URL('../assets/data/products.json', import.meta.url), 'utf8'));

function harness(t, options = {}) {
  const errors = [];
  const network = [];
  const virtualConsole = new VirtualConsole();
  virtualConsole.on('jsdomError', error => errors.push(error.message));

  const dom = new JSDOM('<!doctype html><html lang="ar" dir="rtl"><body><button id="before">الموقع</button></body></html>', {
    url: options.url || 'https://isolated-site.test/subscriptions.html',
    runScripts: 'outside-only',
    virtualConsole
  });
  const { window } = dom;
  window.HTMLDialogElement.prototype.showModal = function () { this.open = true; };
  window.HTMLDialogElement.prototype.close = function () { this.open = false; };
  window.ALJAHFALI_CONFIG = { supportPhone: '967782611415', assistant: { enabled: options.enabled !== false } };
  window.PRODUCTS_CATALOG = catalog;
  window.fetch = (...args) => { network.push(args); throw Error('No network allowed in local assistant'); };
  window.addEventListener('error', event => errors.push(event.message));

  if (options.customKnowledge) {
    window.StoreAssistantKnowledge = options.customKnowledge;
  } else {
    window.eval(knowledgeSource);
  }
  window.eval(source);

  const get = selector => window.document.querySelector(selector);
  const h = {
    window,
    get,
    button(label) {
      return [...window.document.querySelectorAll('button')]
        .find(button => button.textContent === label || button.getAttribute('aria-label') === label);
    },
    send(message) {
      get('.sa-input').value = message;
      get('.sa-form').dispatchEvent(new window.Event('submit', { bubbles: true, cancelable: true }));
    },
    lastReply() {
      return [...window.document.querySelectorAll('.sa-message-assistant .sa-message-text')].at(-1)?.textContent;
    }
  };

  t.after(() => {
    window.close();
    assert.deepEqual(network, [], 'local assistant must never call network');
    assert.deepEqual(errors, [], 'assistant must have zero runtime errors');
  });

  return h;
}

test('floating assistant button is strictly icon-only with zero visible text', t => {
  const h = harness(t);
  const launcher = h.get('.sa-launch');
  assert.ok(launcher, 'launcher button exists');
  assert.equal(launcher.textContent.trim(), '', 'launcher must contain NO visible text');
  assert.equal(launcher.querySelector('.sa-launch-copy'), null, 'no text label wrapper');
  assert.ok(launcher.querySelector('svg'), 'launcher contains icon SVG');
  assert.equal(launcher.getAttribute('aria-label'), 'فتح مساعد الجحفلي');
});

test('assistant opens accessible dialog, traps focus, and restores focus on Escape', t => {
  const h = harness(t);
  const launcher = h.button('فتح مساعد الجحفلي');
  launcher.focus();
  launcher.click();

  const dialog = h.get('dialog');
  assert.equal(dialog.open, true);
  assert.equal(launcher.getAttribute('aria-expanded'), 'true');
  assert.equal(h.window.document.activeElement, h.get('.sa-input'));

  h.get('.sa-help').focus();
  dialog.dispatchEvent(new h.window.KeyboardEvent('keydown', { key: 'Tab', bubbles: true, cancelable: true }));
  assert.equal(h.window.document.activeElement, h.button('إغلاق المساعد'));

  dialog.dispatchEvent(new h.window.KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true }));
  assert.equal(dialog.open, false);
  assert.equal(h.window.document.activeElement, launcher);
  assert.equal(h.window.document.body.classList.contains('sa-dialog-open'), false);
});

test('assistant answers product queries locally with zero prices and zero storage writes', t => {
  const h = harness(t);
  h.send('كم سعر شات جي بي تي بلس؟');
  const reply = h.lastReply();
  assert.match(reply, /ChatGPT Plus/);
  assert.match(reply, /واتساب/);
  assert.doesNotMatch(reply, /\$|USD|SAR|دولار|ريال/);
  assert.equal(h.get('.sa-source').getAttribute('href'), 'https://isolated-site.test/product.html?id=prod_chatgpt_plus');
  assert.equal(h.window.localStorage.length, 0);
});

test('malicious reply text and unsafe source URLs cannot inject HTML or navigate externally', t => {
  const h = harness(t, {
    customKnowledge: {
      answer: () => ({
        mode: 'guide',
        answer: '<img src=x onerror=alert(1)> إجابة آمنة',
        sources: [
          { title: '<script>bad</script>', url: 'product.html?id=prod_chatgpt_plus' },
          { title: 'bad1', url: 'javascript:alert(1)' },
          { title: 'bad2', url: 'https://evil.example/steal' },
          { title: 'bad3', url: '/admin.html' },
          { title: 'bad4', url: '/wallets-hub.html' }
        ]
      })
    }
  });
  h.send('سؤال اختبار');
  assert.equal(h.get('.sa-message img'), null);
  assert.equal(h.get('.sa-message script'), null);
  assert.equal(h.window.document.querySelectorAll('.sa-source').length, 1);
  assert.equal(h.get('.sa-source').textContent, '<script>bad</script>');
});

test('sensitive credentials are blocked locally before reaching history', t => {
  const h = harness(t);
  for (const secret of [
    'gsk_abcdefghijklmnopqrstuvwxyz',
    'password: mysecretpassword',
    'رمز التحقق: 123456',
    '4111 1111 1111 1111'
  ]) {
    h.send(secret);
    assert.equal(h.get('.sa-input').value, '');
    assert.equal(h.window.document.querySelectorAll('.sa-message-user').length, 0);
    assert.match(h.get('.sa-status').textContent, /بيانات حساسة/);
  }
});

test('new conversation button clears chat and restores welcome chips', t => {
  const h = harness(t);
  h.button('طريقة الطلب').click();
  assert.equal(h.get('.sa-welcome').hidden, true);
  assert.equal(h.window.document.querySelectorAll('.sa-message-user').length, 1);

  h.button('محادثة جديدة').click();
  assert.equal(h.get('.sa-welcome').hidden, false);
  assert.equal(h.window.document.querySelectorAll('.sa-message-user').length, 0);
});

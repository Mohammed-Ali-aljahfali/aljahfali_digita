import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const knowledge = require('../assets/js/assistant-knowledge.js');
const products = JSON.parse(fs.readFileSync('assets/data/products.json', 'utf8'));
const payload = (message, extra = {}) => ({ message, context: {}, ...extra });
const records = { products };

test('knowledge answers Arabic and English product queries without exposing any prices', () => {
  for (const message of ['كم سعر ChatGPT Plus؟', 'تفاصيل شات جي بي تي بلس']) {
    const result = knowledge.answer(payload(message), records);
    assert.equal(result.mode, 'guide');
    assert.equal(result.sources[0].url, 'product.html?id=prod_chatgpt_plus');
    assert.match(result.answer, /ChatGPT Plus/);
    assert.match(result.answer, /واتساب/);
    assert.match(result.answer, /782611415/);
    assert.doesNotMatch(result.answer, /ريال|دولار|\$|USD|SAR/);
  }
});

test('general price inquiry redirects cleanly to WhatsApp without inventing prices', () => {
  const result = knowledge.answer(payload('كم الأسعار عندكم؟'), records);
  assert.match(result.answer, /واتساب/);
  assert.match(result.answer, /782611415/);
  assert.doesNotMatch(result.answer, /\$|USD|SAR/);
});

test('untrusted product HTML and private fields never enter public docs', () => {
  const docs = knowledge.buildDocuments({
    products: [{
      id: 'p&x',
      title: '<img src=x onerror=alert(1)>Product',
      admin_note: 'SECRET_ADMIN',
      modal_data: { features: ['<b>Safe Feature</b>'] }
    }]
  });
  const serialized = JSON.stringify(docs);
  assert.doesNotMatch(serialized, /SECRET_ADMIN|onerror|<img|<b>/);
  assert.equal(docs.find(d => d.kind === 'product').url, 'product.html?id=p%26x');
});

test('greetings, WhatsApp order steps, warranty, services, and support return descriptive guidance', () => {
  assert.match(knowledge.answer(payload('السلام عليكم'), records).answer, /أهلاً بك/);
  assert.match(knowledge.answer(payload('كيف أطلب باقة؟'), records).answer, /واتساب/);
  assert.match(knowledge.answer(payload('ما سياسة الضمان؟'), records).answer, /ضمان/);
  assert.match(knowledge.answer(payload('هل تقدمون تصميم مواقع وتطبيقات؟'), records).answer, /تطبيقات الجوال/);
  assert.match(knowledge.answer(payload('كيف أتواصل مع الدعم؟'), records).answer, /782611415/);
});

test('product context resolves follow-up questions cleanly', () => {
  const result = knowledge.answer({
    message: 'ما هي مميزات هذه الباقة؟',
    context: { productId: 'prod_canva_pro' }
  }, records);
  assert.equal(result.sources[0].url, 'product.html?id=prod_canva_pro');
  assert.match(result.answer, /كانفا|Canva/);
});

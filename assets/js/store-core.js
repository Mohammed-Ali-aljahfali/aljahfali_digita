/* Shared, dependency-free security and formatting helpers for Aljahfali Digital Solutions. */
(function (root) {
  'use strict';

  function escapeHTML(value) {
    return String(value == null ? '' : value).replace(/[&<>"']/g, c => ({
      '&': '&amp;',
      '<': '&lt;',
      '>': '&gt;',
      '"': '&quot;',
      "'": '&#39;'
    })[c]);
  }

  function safeURL(value, fallback = '') {
    if (typeof value !== 'string' || !value.trim() || /[\u0000-\u001f\u007f]/.test(value)) return fallback;
    try {
      const url = new URL(value, root.location?.href || 'https://aljahfalidigital.com/');
      if (!['https:', 'http:'].includes(url.protocol) || url.username || url.password) return fallback;
      if (url.protocol === 'http:' && !['localhost', '127.0.0.1', '[::1]'].includes(url.hostname)) return fallback;
      return value;
    } catch {
      return fallback;
    }
  }

  function safeHexColor(value, fallback = '#0070F0') {
    return typeof value === 'string' && /^#[0-9a-fA-F]{3,8}$/.test(value.trim()) ? value.trim() : fallback;
  }

  function whatsappURL(message = '', phoneOverride = '') {
    const raw = String(phoneOverride || root.ALJAHFALI_CONFIG?.supportPhone || '967782611415').replace(/[^\d]/g, '');
    const digits = /^\d{8,15}$/.test(raw) ? raw : '967782611415';
    const text = String(message || '').trim();
    return text ? `https://wa.me/${digits}?text=${encodeURIComponent(text)}` : `https://wa.me/${digits}`;
  }

  function normalizeArabicSearch(text) {
    return String(text || '')
      .normalize('NFKD')
      .toLowerCase()
      .replace(/[\u064B-\u065F\u0670\u0640]/g, '')
      .replace(/[أإآٱ]/g, 'ا')
      .replace(/ى/g, 'ي')
      .replace(/ة/g, 'ه')
      .trim();
  }

  function readStorage(key, fallback = null) {
    try {
      const raw = root.localStorage.getItem(key);
      return raw === null ? fallback : JSON.parse(raw);
    } catch {
      return fallback;
    }
  }

  function writeStorage(key, value) {
    try {
      root.localStorage.setItem(key, JSON.stringify(value));
      return true;
    } catch {
      return false;
    }
  }

  function notify(message, kind = 'info') {
    if (!root.document) return;
    let el = root.document.getElementById('globalNotice');
    if (!el) {
      el = root.document.createElement('div');
      el.id = 'globalNotice';
      el.className = 'global-notice';
      el.setAttribute('role', 'status');
      root.document.body.append(el);
    }
    el.textContent = String(message || '');
    el.dataset.kind = kind;
    el.hidden = false;
    clearTimeout(notify.timer);
    notify.timer = setTimeout(() => { el.hidden = true; }, 5500);
  }

  root.StoreCore = Object.freeze({
    escapeHTML,
    safeURL,
    safeHexColor,
    whatsappURL,
    normalizeArabicSearch,
    readStorage,
    writeStorage,
    notify
  });

  if (typeof module !== 'undefined' && module.exports) module.exports = root.StoreCore;
})(typeof window !== 'undefined' ? window : globalThis);

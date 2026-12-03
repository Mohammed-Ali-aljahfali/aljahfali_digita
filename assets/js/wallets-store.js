/* Dual-engine Wallet Hub Store (Local immediate persistence + Portable QR links + Supabase sync)
 * Also manages light/dark theme across all Wallet Hub pages and strict XSS/data sanitization.
 */
(function (window) {
  'use strict';

  const STORAGE_PAGE_KEY = 'aljahfali_wallet_hub_page_v1';
  const STORAGE_STATS_KEY = 'aljahfali_wallet_hub_stats_v1';
  const STORAGE_THEME_KEY = 'aljahfali_wallets_theme';
  const VALID_TYPES = new Set(['subscriber', 'point', 'account', 'transfer']);
  const VALID_CURRENCIES = new Set(['YER', 'SAR', 'USD']);

  function catalog() {
    return window.AlJahfaliWalletsCatalog;
  }

  function escapeHtml(value) {
    return String(value == null ? '' : value)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function sanitizeSlug(raw) {
    return String(raw || '')
      .trim()
      .toLowerCase()
      .replace(/[^a-z0-9-]+/g, '-')
      .replace(/^-+|-+$/g, '')
      .replace(/-{2,}/g, '-')
      .slice(0, 48);
  }

  function sanitizeNumber(raw) {
    return String(raw || '')
      .replace(/[^\d+\s-]/g, '')
      .trim()
      .slice(0, 40);
  }

  function sanitizePhone(raw) {
    const digits = String(raw || '').replace(/[^\d]/g, '');
    if (!digits) return '';
    if (digits.length === 9 && digits.startsWith('7')) return '967' + digits;
    return digits.slice(0, 18);
  }

  function uid(prefix) {
    return `${prefix}_${Math.random().toString(36).slice(2, 8)}${Date.now().toString(36).slice(-4)}`;
  }

  function generateShortSlug() {
    let hex = '';
    try {
      if (window.crypto?.getRandomValues) {
        const arr = new Uint8Array(5);
        window.crypto.getRandomValues(arr);
        hex = Array.from(arr, b => b.toString(16).padStart(2, '0')).join('');
      }
    } catch (_) {}
    if (!hex) hex = (Math.random().toString(16).slice(2) + Date.now().toString(16)).slice(0, 10);
    return 'j-' + hex;
  }

  function sanitizeAccount(acc) {
    const a = acc && typeof acc === 'object' ? acc : {};
    return {
      id: String(a.id || uid('acc')).slice(0, 48),
      type: VALID_TYPES.has(a.type) ? a.type : 'subscriber',
      branch: String(a.branch || 'الفرع الرئيسي').trim().slice(0, 60),
      currency: VALID_CURRENCIES.has(a.currency) ? a.currency : 'YER',
      number: sanitizeNumber(a.number),
      note: String(a.note || '').trim().slice(0, 140)
    };
  }

  function sanitizeWalletEntry(entry) {
    const e = entry && typeof entry === 'object' ? entry : {};
    const cat = catalog();
    const walletId = cat && cat.WALLET_MAP[e.wallet_id] ? e.wallet_id : 'jawali';
    const rawAccounts = Array.isArray(e.accounts) && e.accounts.length ? e.accounts : [{ type: 'subscriber', branch: 'الفرع الرئيسي', currency: 'YER', number: '' }];
    return {
      id: String(e.id || uid('ent')).slice(0, 48),
      wallet_id: walletId,
      enabled: e.enabled !== false,
      beneficiary: String(e.beneficiary || '').trim().slice(0, 80),
      accounts: rawAccounts.slice(0, 10).map(sanitizeAccount)
    };
  }

  function sanitizeLogoUrl(raw) {
    const val = String(raw || '').trim();
    if (!val || val.length > 115000) return '';
    if (/^data:image\/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$/.test(val)) return val;
    if (/^assets\/[A-Za-z0-9_./-]+\.(png|jpg|jpeg|webp)$/i.test(val)) return val;
    return '';
  }

  function sanitizePage(raw) {
    const p = raw && typeof raw === 'object' ? raw : {};
    const slug = sanitizeSlug(p.slug) || 'my-store';
    const wallets = Array.isArray(p.wallets) ? p.wallets.slice(0, 24).map(sanitizeWalletEntry) : [];
    return {
      id: p.id ? String(p.id).slice(0, 64) : null,
      slug,
      title: String(p.title || 'متجري').trim().slice(0, 80) || 'متجري',
      subtitle: String(p.subtitle || 'اختر المحفظة المناسبة للتحويل المباشر').trim().slice(0, 120),
      beneficiary: String(p.beneficiary || '').trim().slice(0, 80),
      logo_url: sanitizeLogoUrl(p.logo_url),
      whatsapp: sanitizePhone(p.whatsapp),
      notice: String(p.notice || 'تأكد من مطابقة اسم المستفيد قبل إتمام التحويل').trim().slice(0, 140),
      theme: p.theme === 'dark' ? 'dark' : 'light',
      layout: p.layout === 'two' ? 'two' : 'one',
      is_published: p.is_published !== false,
      wallets
    };
  }

  // Base64URL UTF-8 helpers for portable zero-backend share links (?d=...)
  function encodeBase64Url(str) {
    const bytes = typeof TextEncoder !== 'undefined'
      ? new TextEncoder().encode(str)
      : Uint8Array.from(unescape(encodeURIComponent(str)), c => c.charCodeAt(0));
    let bin = '';
    for (let i = 0; i < bytes.length; i++) bin += String.fromCharCode(bytes[i]);
    return window.btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  }

  function decodeBase64Url(token) {
    const norm = String(token || '').replace(/-/g, '+').replace(/_/g, '/');
    const pad = norm.length % 4 ? '='.repeat(4 - (norm.length % 4)) : '';
    const bin = window.atob(norm + pad);
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    if (typeof TextDecoder !== 'undefined') return new TextDecoder().decode(bytes);
    return decodeURIComponent(escape(bin));
  }

  const DEFAULT_SUBTITLE = 'اختر المحفظة المناسبة للتحويل المباشر';
  const DEFAULT_NOTICE = 'تأكد من مطابقة اسم المستفيد قبل إتمام التحويل';
  const DEFAULT_BRANCH = 'الفرع الرئيسي';
  const TYPE_SHORT = { subscriber: 's', point: 'p', account: 'a', transfer: 't' };
  const TYPE_LONG = { s: 'subscriber', p: 'point', a: 'account', t: 'transfer' };

  function encodePortablePage(page) {
    const clean = sanitizePage(page);
    const cat = catalog();
    const walletIndex = id => {
      const idx = cat ? cat.WALLETS.findIndex(w => w.id === id) : -1;
      return idx >= 0 ? idx : id;
    };
    const compact = { v: 2, s: clean.slug, t: clean.title };
    if (clean.subtitle && clean.subtitle !== DEFAULT_SUBTITLE) compact.u = clean.subtitle;
    if (clean.beneficiary) compact.b = clean.beneficiary;
    if (clean.whatsapp) compact.w = clean.whatsapp;
    if (clean.notice && clean.notice !== DEFAULT_NOTICE) compact.n = clean.notice;
    if (clean.theme === 'dark') compact.m = 1;
    if (clean.layout === 'two') compact.l = 2;
    compact.e = clean.wallets.filter(x => x.enabled !== false).map(x => {
      const accs = x.accounts.filter(a => a.number).map(a => {
        const arr = [a.number];
        const t = TYPE_SHORT[a.type] || 's';
        const br = a.branch === DEFAULT_BRANCH ? '' : a.branch;
        const cur = a.currency === 'YER' ? '' : a.currency;
        const nt = a.note || '';
        if (t !== 's' || br || cur || nt) arr.push(t);
        if (br || cur || nt) arr.push(br);
        if (cur || nt) arr.push(cur);
        if (nt) arr.push(nt);
        return arr;
      });
      if (!accs.length) return null;
      const benef = x.beneficiary && x.beneficiary !== clean.beneficiary ? x.beneficiary : '';
      return benef ? [walletIndex(x.wallet_id), accs, benef] : [walletIndex(x.wallet_id), accs];
    }).filter(Boolean);
    return encodeBase64Url(JSON.stringify(compact));
  }

  function decodePortablePage(token) {
    try {
      if (!token || token.length > 6000) return null;
      const obj = JSON.parse(decodeBase64Url(token));
      if (!obj || (obj.v !== 1 && obj.v !== 2) || !Array.isArray(obj.e)) return null;
      const cat = catalog();
      const resolveWalletId = val => {
        if (typeof val === 'number' && cat && cat.WALLETS[val]) return cat.WALLETS[val].id;
        return String(val || 'jawali');
      };
      return sanitizePage({
        slug: obj.s || 'shared',
        title: obj.t,
        subtitle: obj.u !== undefined ? obj.u : DEFAULT_SUBTITLE,
        beneficiary: obj.b || '',
        whatsapp: obj.w || '',
        notice: obj.n !== undefined ? obj.n : DEFAULT_NOTICE,
        theme: obj.m === 1 ? 'dark' : 'light',
        layout: obj.l === 2 ? 'two' : 'one',
        is_published: true,
        wallets: obj.e.map((row, idx) => {
          if (obj.v === 2) {
            const wId = resolveWalletId(row[0]);
            const accs = Array.isArray(row[1]) ? row[1] : [];
            const benef = row[2] || '';
            return {
              id: 'p_' + idx,
              wallet_id: wId,
              enabled: true,
              beneficiary: benef,
              accounts: accs.map((a, aIdx) => ({
                id: `p_${idx}_${aIdx}`,
                number: a[0] || '',
                type: TYPE_LONG[a[1]] || 'subscriber',
                branch: a[2] || DEFAULT_BRANCH,
                currency: a[3] || 'YER',
                note: a[4] || ''
              }))
            };
          }
          return {
            id: 'p_' + idx,
            wallet_id: row[0],
            enabled: true,
            beneficiary: row[1] || '',
            accounts: Array.isArray(row[2]) ? row[2].map((a, aIdx) => ({
              id: `p_${idx}_${aIdx}`,
              type: TYPE_LONG[a[0]] || 'subscriber',
              branch: a[1] || DEFAULT_BRANCH,
              currency: a[2] || 'YER',
              number: a[3] || '',
              note: a[4] || ''
            })) : []
          };
        })
      });
    } catch (_) {
      return null;
    }
  }

  // Local storage read/write
  function readJson(key, fallback) {
    try {
      const raw = window.localStorage.getItem(key);
      return raw ? JSON.parse(raw) : fallback;
    } catch (_) {
      return fallback;
    }
  }

  function writeJson(key, value) {
    try {
      window.localStorage.setItem(key, JSON.stringify(value));
      return true;
    } catch (_) {
      return false;
    }
  }

  function getLocalPage() {
    const saved = readJson(STORAGE_PAGE_KEY, null);
    return saved ? sanitizePage(saved) : null;
  }

  function saveLocalPage(page) {
    const clean = sanitizePage(page);
    writeJson(STORAGE_PAGE_KEY, clean);
    return clean;
  }

  function getLocalStats(slug) {
    const all = readJson(STORAGE_STATS_KEY, {});
    const key = sanitizeSlug(slug) || 'my-store';
    const entry = all[key] || { visits: 0, copies: 0, by_wallet: {} };
    return {
      visits: Number(entry.visits) || 0,
      copies: Number(entry.copies) || 0,
      by_wallet: entry.by_wallet && typeof entry.by_wallet === 'object' ? entry.by_wallet : {}
    };
  }

  function recordLocalEvent(slug, eventType, walletId) {
    const all = readJson(STORAGE_STATS_KEY, {});
    const key = sanitizeSlug(slug) || 'my-store';
    const entry = all[key] || { visits: 0, copies: 0, by_wallet: {} };
    if (eventType === 'visit') entry.visits = (Number(entry.visits) || 0) + 1;
    if (eventType === 'copy') {
      entry.copies = (Number(entry.copies) || 0) + 1;
      if (walletId) {
        entry.by_wallet = entry.by_wallet || {};
        entry.by_wallet[walletId] = (Number(entry.by_wallet[walletId]) || 0) + 1;
      }
    }
    all[key] = entry;
    writeJson(STORAGE_STATS_KEY, all);
  }

  // Supabase helpers (graceful fallback if unconfigured or tables not yet migrated)
  function getSupabaseClient() {
    const cloud = window.AlJahfaliCloud;
    if (!cloud || !cloud.config?.isConfigured()) return null;
    return cloud.getClient ? cloud.getClient() : null;
  }

  async function getCloudUser() {
    const cloud = window.AlJahfaliCloud;
    if (!cloud || !cloud.config?.isConfigured()) return null;
    try {
      return await cloud.getCurrentUser();
    } catch (_) {
      return null;
    }
  }

  async function loadMyPage() {
    const local = getLocalPage();
    const client = getSupabaseClient();
    const user = client ? await getCloudUser() : null;

    if (client && user) {
      try {
        const pageRes = await client
          .from('wallet_pages')
          .select('*')
          .eq('user_id', user.id)
          .maybeSingle();
        if (!pageRes.error && pageRes.data) {
          const p = pageRes.data;
          const entRes = await client
            .from('wallet_entries')
            .select('*')
            .eq('page_id', p.id)
            .order('sort_order', { ascending: true });
          const wallets = !entRes.error && Array.isArray(entRes.data)
            ? entRes.data.map(row => sanitizeWalletEntry({
              id: row.id,
              wallet_id: row.wallet_id,
              enabled: row.is_enabled,
              beneficiary: row.beneficiary,
              accounts: row.accounts
            }))
            : [];
          const cloudPage = sanitizePage({
            id: p.id,
            slug: p.slug,
            title: p.title,
            subtitle: p.subtitle,
            beneficiary: p.beneficiary,
            logo_url: p.logo_url || '',
            whatsapp: p.whatsapp,
            notice: p.notice,
            theme: p.default_theme,
            layout: p.default_layout,
            is_published: p.is_published,
            wallets
          });
          saveLocalPage(cloudPage);
          return { page: cloudPage, source: 'cloud', user };
        }
      } catch (_) {
        // Fall through cleanly to local mode
      }
    }

    if (local) {
      return { page: local, source: user ? 'local_unsynced' : 'local', user };
    }

    // First-time builder starter template with clean short slug (e.g. j-d5a1a7094b)
    const starter = sanitizePage({
      slug: generateShortSlug(),
      title: 'متجري الرقمي',
      subtitle: 'اختر المحفظة المناسبة للتحويل المباشر',
      beneficiary: 'محمد الجحفلي',
      whatsapp: '967782611415',
      notice: 'تأكد من مطابقة اسم المستفيد قبل إتمام التحويل',
      theme: 'light',
      layout: 'one',
      is_published: true,
      wallets: [
        {
          id: 'ent_start_1',
          wallet_id: 'jawali',
          enabled: true,
          beneficiary: 'محمد الجحفلي',
          accounts: [{ id: 'a1', type: 'subscriber', branch: 'الفرع الرئيسي', currency: 'YER', number: '782611415', note: '' }]
        },
        {
          id: 'ent_start_2',
          wallet_id: 'kuraimi',
          enabled: true,
          beneficiary: 'محمد الجحفلي',
          accounts: [
            { id: 'a2', type: 'account', branch: 'حساب ريال يمني', currency: 'YER', number: '782611415', note: '' },
            { id: 'a3', type: 'account', branch: 'حساب ريال سعودي', currency: 'SAR', number: '782611415', note: '' }
          ]
        },
        {
          id: 'ent_start_3',
          wallet_id: 'floosak',
          enabled: true,
          beneficiary: 'محمد الجحفلي',
          accounts: [{ id: 'a4', type: 'subscriber', branch: 'الفرع الرئيسي', currency: 'YER', number: '782611415', note: '' }]
        }
      ]
    });
    return { page: starter, source: 'starter', user };
  }

  async function saveMyPage(rawPage) {
    const clean = saveLocalPage(rawPage);
    const client = getSupabaseClient();
    const user = client ? await getCloudUser() : null;

    if (!client || !user) {
      return {
        page: clean,
        synced: false,
        mode: 'local',
        message: 'تم الحفظ على جهازك بنجاح! رابط المشاركة والباركود جاهزان للعمل فوراً.'
      };
    }

    try {
      const payload = {
        user_id: user.id,
        slug: clean.slug,
        title: clean.title,
        subtitle: clean.subtitle,
        beneficiary: clean.beneficiary,
        logo_url: clean.logo_url || '',
        whatsapp: clean.whatsapp,
        notice: clean.notice,
        default_theme: clean.theme,
        default_layout: clean.layout,
        is_published: clean.is_published,
        updated_at: new Date().toISOString()
      };
      const upsertRes = await client
        .from('wallet_pages')
        .upsert(payload, { onConflict: 'user_id' })
        .select('*')
        .single();
      if (upsertRes.error) throw upsertRes.error;
      const savedPageId = upsertRes.data.id;
      clean.id = savedPageId;

      // Replace entries atomically via RPC if available, else clean delete+insert
      const entriesPayload = clean.wallets.map((w, idx) => ({
        wallet_id: w.wallet_id,
        beneficiary: w.beneficiary,
        is_enabled: w.enabled !== false,
        sort_order: idx,
        accounts: w.accounts
      }));
      const rpcRes = await client.rpc('save_wallet_entries', {
        p_page_id: savedPageId,
        p_entries: entriesPayload
      });
      if (rpcRes.error) throw rpcRes.error;

      saveLocalPage(clean);
      return {
        page: clean,
        synced: true,
        mode: 'cloud',
        message: 'تم حفظ ومزامنة صفحتك سحابياً على حسابك بنجاح.'
      };
    } catch (err) {
      const msg = String(err?.message || '');
      const duplicateSlug = /slug|unique|23505/i.test(msg);
      return {
        page: clean,
        synced: false,
        mode: 'local_fallback',
        warning: duplicateSlug
          ? 'هذا الرابط المختصر مستخدم مسبقاً من حساب آخر؛ اختر رابطاً مختلفاً. تم الحفظ محلياً مؤقتاً.'
          : 'تم الحفظ محلياً على جهازك. لم تكتمل المزامنة السحابية بعد (تأكد من تشغيل ترحيل SQL للمحافظ).'
      };
    }
  }

  async function loadPublicPage(options) {
    const opts = options || {};
    const cat = catalog();
    if (opts.portableToken) {
      const decoded = decodePortablePage(opts.portableToken);
      if (decoded) return { page: decoded, source: 'portable' };
    }

    const slug = sanitizeSlug(opts.slug);
    if (!slug || slug === 'aljahfali' || slug === 'demo') {
      return { page: cat.createOfficialDemoPage(), source: 'official' };
    }

    // Try Supabase public RPC first if configured
    const client = getSupabaseClient();
    if (client) {
      try {
        const res = await client.rpc('get_public_wallet_page', { p_slug: slug });
        if (!res.error && res.data && res.data.slug) {
          const d = res.data;
          return {
            page: sanitizePage({
              id: d.id,
              slug: d.slug,
              title: d.title,
              subtitle: d.subtitle,
              beneficiary: d.beneficiary,
              logo_url: d.logo_url || '',
              whatsapp: d.whatsapp,
              notice: d.notice,
              theme: d.default_theme,
              layout: d.default_layout,
              is_published: true,
              wallets: Array.isArray(d.entries) ? d.entries.map(r => ({
                id: r.id,
                wallet_id: r.wallet_id,
                enabled: r.is_enabled !== false,
                beneficiary: r.beneficiary,
                accounts: r.accounts
              })) : []
            }),
            source: 'cloud'
          };
        }
      } catch (_) {
        // Fallback to local
      }
    }

    // Try local saved page matching slug
    const local = getLocalPage();
    if (local && local.slug === slug) {
      return { page: local, source: 'local' };
    }

    return { page: null, source: 'not_found' };
  }

  async function recordEvent(page, eventType, walletId) {
    if (!page) return;
    recordLocalEvent(page.slug, eventType, walletId || null);
    const client = getSupabaseClient();
    if (client && page.id && /^[0-9a-f-]{36}$/i.test(page.id)) {
      try {
        await client.rpc('record_wallet_event', {
          p_page_id: page.id,
          p_event_type: eventType,
          p_wallet_id: walletId || null
        });
      } catch (_) {
        // Analytics never block user copy action
      }
    }
  }

  async function loadStats(page) {
    const fallback = getLocalStats(page?.slug || 'my-store');
    const client = getSupabaseClient();
    const user = client ? await getCloudUser() : null;
    if (client && user && page?.id && /^[0-9a-f-]{36}$/i.test(page.id)) {
      try {
        const res = await client.rpc('get_wallet_page_stats', { p_page_id: page.id });
        if (!res.error && res.data) {
          return {
            visits: Number(res.data.visits) || 0,
            copies: Number(res.data.copies) || 0,
            by_wallet: res.data.by_wallet || {},
            source: 'cloud'
          };
        }
      } catch (_) {
        // fallback to local
      }
    }
    return Object.assign({ source: 'local' }, fallback);
  }

  function buildShareUrl(page) {
    const slug = sanitizeSlug(page?.slug) || 'aljahfali';
    const base = new URL('s/', window.location.href);
    base.search = '?' + encodeURIComponent(slug);
    return base.href;
  }

  // Theme management across all Wallet Hub pages
  function getTheme() {
    try {
      const saved = window.localStorage.getItem(STORAGE_THEME_KEY);
      if (saved === 'dark' || saved === 'light') return saved;
    } catch (_) {}
    return 'light';
  }

  function applyTheme(theme) {
    const next = theme === 'dark' ? 'dark' : 'light';
    window.document.documentElement.setAttribute('data-theme', next);
    try {
      window.localStorage.setItem(STORAGE_THEME_KEY, next);
    } catch (_) {}
    window.document.querySelectorAll('[data-theme-toggle]').forEach(btn => {
      const isDark = next === 'dark';
      btn.setAttribute('aria-pressed', String(isDark));
      const label = btn.querySelector('.theme-label');
      if (label) label.textContent = isDark ? 'فاتح' : 'داكن';
      const sun = btn.querySelector('.icon-sun');
      const moon = btn.querySelector('.icon-moon');
      if (sun) sun.toggleAttribute('hidden', !isDark);
      if (moon) moon.toggleAttribute('hidden', isDark);
    });
    return next;
  }

  function initTheme(defaultTheme) {
    const saved = (function () {
      try { return window.localStorage.getItem(STORAGE_THEME_KEY); } catch (_) { return null; }
    })();
    const active = saved === 'dark' || saved === 'light' ? saved : (defaultTheme === 'dark' ? 'dark' : 'light');
    applyTheme(active);
    window.document.querySelectorAll('[data-theme-toggle]').forEach(btn => {
      if (btn.dataset.themeBound) return;
      btn.dataset.themeBound = '1';
      btn.addEventListener('click', () => {
        const current = window.document.documentElement.getAttribute('data-theme');
        applyTheme(current === 'dark' ? 'light' : 'dark');
      });
    });
    return active;
  }

  async function copyText(text) {
    const str = String(text || '');
    if (!str) return false;
    try {
      if (window.navigator?.clipboard?.writeText) {
        await window.navigator.clipboard.writeText(str);
        return true;
      }
    } catch (_) {}
    try {
      const ta = window.document.createElement('textarea');
      ta.value = str;
      ta.setAttribute('readonly', '');
      ta.style.position = 'fixed';
      ta.style.opacity = '0';
      window.document.body.appendChild(ta);
      ta.select();
      const ok = window.document.execCommand('copy');
      window.document.body.removeChild(ta);
      return ok;
    } catch (_) {
      return false;
    }
  }

  window.AlJahfaliWalletsStore = Object.freeze({
    escapeHtml,
    sanitizeSlug,
    sanitizeNumber,
    sanitizePhone,
    sanitizeLogoUrl,
    sanitizePage,
    uid,
    generateShortSlug,
    encodePortablePage,
    decodePortablePage,
    getLocalPage,
    saveLocalPage,
    loadMyPage,
    saveMyPage,
    loadPublicPage,
    recordEvent,
    loadStats,
    buildShareUrl,
    getTheme,
    applyTheme,
    initTheme,
    copyText,
    getCloudUser
  });
})(window);

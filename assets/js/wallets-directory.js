/* Logic for wallets-directory.html (searchable 18 Yemeni wallets directory + guide modal) */
(function (window) {
  'use strict';

  const cat = window.AlJahfaliWalletsCatalog;
  const store = window.AlJahfaliWalletsStore;
  const launcher = window.AlJahfaliWalletLauncher;

  let activeFilter = 'all';
  let searchQuery = '';

  function openWalletModal(walletId) {
    const w = cat.getWallet(walletId);
    const modal = window.document.getElementById('walletGuideModal');
    const title = window.document.getElementById('guideModalTitle');
    const body = window.document.getElementById('guideModalBody');
    if (!modal || !title || !body) return;

    title.textContent = `${w.name} (${w.en})`;
    const currencyLabels = w.currencies.map(c => cat.CURRENCIES[c]?.label || c).join(' · ');
    const plan = launcher ? launcher.buildLaunchPlan(w) : { canDirectLaunch: false };
    const hasStore = Boolean(w.playStoreUrl || w.appStoreUrl);

    const launchBtnHtml = plan.canDirectLaunch ? `
      <button type="button" class="pay-primary-btn btn-full" id="dirLaunchWalletBtn" style="background:${w.color};color:${w.btnInk || '#ffffff'};margin-bottom:10px;">
        <span>فتح تطبيق ${store.escapeHtml(w.name)} مباشرة</span>
      </button>` : '';

    const storeBtns = [];
    if (w.playStoreUrl) {
      storeBtns.push(`
        <a class="store-dl-btn ${plan.platform === 'android' ? 'primary-store' : ''}" href="${store.escapeHtml(w.playStoreUrl)}" target="_blank" rel="noopener noreferrer">
          <svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polygon points="5 3 19 12 5 21 5 3"/></svg>
          <span><strong>Google Play</strong><small>تحميل للأندرويد</small></span>
        </a>`);
    }
    if (w.appStoreUrl) {
      storeBtns.push(`
        <a class="store-dl-btn ${plan.platform === 'ios' ? 'primary-store' : ''}" href="${store.escapeHtml(w.appStoreUrl)}" target="_blank" rel="noopener noreferrer">
          <svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="5" y="2" width="14" height="20" rx="3"/><line x1="12" y1="18" x2="12.01" y2="18"/></svg>
          <span><strong>App Store</strong><small>تحميل للآيفون</small></span>
        </a>`);
    }

    const linksHtml = hasStore
      ? `<div class="store-dl-label">روابط التحميل الرسمية:</div><div class="store-dl-grid" style="margin-bottom:10px;">${storeBtns.join('')}</div>`
      : '';

    const webHtml = w.websiteUrl
      ? `<a class="btn btn-outline btn-sm btn-full" style="margin-bottom:10px;" href="${store.escapeHtml(w.websiteUrl)}" target="_blank" rel="noopener noreferrer">الموقع الرسمي لـ ${store.escapeHtml(w.name)}</a>`
      : '';

    body.innerHTML = `
      <div class="wh-modal-sub">
        ${cat.renderWalletIcon(w.id, 48)}
        <div>
          <strong style="display:block;color:var(--text);font-size:15px;">${store.escapeHtml(w.shortDesc)}</strong>
        </div>
      </div>
      <div class="modal-beneficiary-box" style="text-align:right;">
        <div style="margin-bottom:6px;color:var(--text);">طريقة التحويل الموصى بها:</div>
        <div style="font-weight:500;">${store.escapeHtml(w.guide)}</div>
      </div>
      <div style="display:flex;flex-wrap:wrap;gap:8px;margin-bottom:14px;">
        <span class="tag-chip">العملات: ${store.escapeHtml(currencyLabels)}</span>
        <span class="tag-chip">${w.supportsPoint ? 'يدعم رقم نقطة ومشترك' : 'يدعم الحسابات والحوالات'}</span>
      </div>
      ${launchBtnHtml}
      ${linksHtml}
      ${webHtml}
      <a class="btn btn-amber btn-full" href="wallets-dashboard.html?add=${encodeURIComponent(w.id)}">إضافة ${store.escapeHtml(w.name)} إلى صفحتي</a>
    `;

    const launchBtn = body.querySelector('#dirLaunchWalletBtn');
    if (launchBtn && launcher) {
      launchBtn.addEventListener('click', () => {
        closeModal();
        launcher.copyAndOpenWallet({ wallet: w, number: '' });
      });
    }

    modal.hidden = false;
  }

  function closeModal() {
    const modal = window.document.getElementById('walletGuideModal');
    if (modal) modal.hidden = true;
  }

  function renderGrid() {
    const grid = window.document.getElementById('dirGrid');
    if (!grid) return;

    const q = searchQuery.trim().toLowerCase();
    const filtered = cat.WALLETS.filter(w => {
      if (activeFilter !== 'all' && w.category !== activeFilter) return false;
      if (!q) return true;
      return (
        w.name.toLowerCase().includes(q) ||
        w.en.toLowerCase().includes(q) ||
        w.shortDesc.toLowerCase().includes(q)
      );
    });

    if (!filtered.length) {
      grid.innerHTML = `<div class="dash-panel" style="grid-column:1/-1;text-align:center;"><h3>لا توجد نتائج مطابقة</h3><p class="dash-panel-sub" style="margin-bottom:0;">جرّب البحث باسم آخر أو عرض جميع المحافظ.</p></div>`;
      return;
    }

    grid.innerHTML = filtered.map(w => `
      <article class="dir-card" id="${store.escapeHtml(w.id)}">
        <div class="dir-card-head">
          ${cat.renderWalletIcon(w.id, 48)}
          <div>
            <h2>${store.escapeHtml(w.name)}</h2>
            <small>${store.escapeHtml(w.en)}</small>
          </div>
        </div>
        <p>${store.escapeHtml(w.shortDesc)}</p>
        <div class="dir-tags">
          ${w.currencies.map(c => `<span class="tag-chip">${store.escapeHtml(cat.CURRENCIES[c]?.short || c)}</span>`).join('')}
          ${w.supportsPoint ? '<span class="tag-chip">نقطة + مشترك</span>' : '<span class="tag-chip">تحويل مباشر</span>'}
        </div>
        <div class="dir-card-actions">
          <button type="button" class="btn btn-outline btn-sm" data-guide-wallet="${store.escapeHtml(w.id)}">التفاصيل</button>
          <a class="btn btn-dark btn-sm" href="wallets-dashboard.html?add=${encodeURIComponent(w.id)}">إضافة لصفحتي</a>
        </div>
      </article>
    `).join('');
  }

  function init() {
    store.initTheme('light');

    const menuBtn = window.document.getElementById('whMenuToggle');
    const nav = window.document.getElementById('whNav');
    if (menuBtn && nav) {
      menuBtn.addEventListener('click', () => {
        const open = nav.classList.toggle('open');
        menuBtn.setAttribute('aria-expanded', String(open));
      });
    }

    const search = window.document.getElementById('dirSearch');
    if (search) {
      search.addEventListener('input', () => {
        searchQuery = search.value;
        renderGrid();
      });
    }

    window.document.querySelectorAll('[data-dir-filter]').forEach(btn => {
      btn.addEventListener('click', () => {
        activeFilter = btn.getAttribute('data-dir-filter') || 'all';
        window.document.querySelectorAll('[data-dir-filter]').forEach(b => b.classList.toggle('active', b === btn));
        renderGrid();
      });
    });

    const grid = window.document.getElementById('dirGrid');
    if (grid) {
      grid.addEventListener('click', e => {
        const btn = e.target.closest('[data-guide-wallet]');
        if (!btn) return;
        openWalletModal(btn.getAttribute('data-guide-wallet'));
      });
    }

    const closeBtn = window.document.getElementById('guideModalClose');
    const modal = window.document.getElementById('walletGuideModal');
    if (closeBtn) closeBtn.addEventListener('click', closeModal);
    if (modal) {
      modal.addEventListener('click', e => {
        if (e.target === modal) closeModal();
      });
    }
    window.document.addEventListener('keydown', e => {
      if (e.key === 'Escape') closeModal();
    });

    renderGrid();

    // Open modal automatically if linked via hash (#jaib, #jawali, etc.)
    const hashId = window.location.hash.replace(/^#/, '');
    if (hashId && cat.WALLET_MAP[hashId]) {
      openWalletModal(hashId);
    }
  }

  if (window.document.readyState === 'loading') {
    window.document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})(window);

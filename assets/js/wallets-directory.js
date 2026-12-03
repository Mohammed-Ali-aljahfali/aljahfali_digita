/* Logic for wallets-directory.html (searchable 19 Yemeni wallets linking to dedicated wallet.html pages) */
(function (window) {
  'use strict';

  const cat = window.AlJahfaliWalletsCatalog;
  const store = window.AlJahfaliWalletsStore;

  let activeFilter = 'all';
  let searchQuery = '';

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
        <a class="dir-card-head" href="wallet.html?id=${encodeURIComponent(w.id)}">
          ${cat.renderWalletIcon(w.id, 52)}
          <div>
            <h2>${store.escapeHtml(w.name)}</h2>
            <small>${store.escapeHtml(w.en)}</small>
          </div>
        </a>
        <p>${store.escapeHtml(w.shortDesc)}</p>
        <div class="dir-tags">
          ${w.currencies.map(c => `<span class="tag-chip">${store.escapeHtml(cat.CURRENCIES[c]?.short || c)}</span>`).join('')}
          ${w.supportsPoint ? '<span class="tag-chip">نقطة + مشترك</span>' : '<span class="tag-chip">تحويل مباشر</span>'}
        </div>
        <div class="dir-card-actions">
          <a class="btn btn-outline btn-sm" href="wallet.html?id=${encodeURIComponent(w.id)}">التفاصيل والتحميل</a>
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

    renderGrid();
  }

  if (window.document.readyState === 'loading') {
    window.document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})(window);

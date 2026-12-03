/* Dedicated Full Wallet Page Logic (wallet.html?id=<slug>) */
(function (window) {
  'use strict';

  const cat = window.AlJahfaliWalletsCatalog;
  const store = window.AlJahfaliWalletsStore;
  const launcher = window.AlJahfaliWalletLauncher;

  let toastTimer = null;
  function showToast(msg) {
    const el = window.document.getElementById('whToast');
    if (!el) return;
    el.textContent = msg;
    el.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { el.hidden = true; }, 2400);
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

    const params = new URLSearchParams(window.location.search);
    const id = params.get('id') || 'jaib';
    const copiedNumber = params.get('num') || '';
    const w = cat.WALLET_MAP[id] || cat.WALLETS[0];

    window.document.title = `${w.name} (${w.en}) — تحميل وفتح المحفظة | الجحفلي`;
    const crumb = window.document.getElementById('wdCrumbName');
    if (crumb) crumb.textContent = w.name;

    const platform = launcher ? launcher.detectPlatform() : 'desktop';
    const plan = launcher ? launcher.buildLaunchPlan(w, platform) : { canDirectLaunch: false };
    const currencyLabels = w.currencies.map(c => cat.CURRENCIES[c]?.label || c);

    const copiedStrip = copiedNumber ? `
      <div class="wd-copied-strip">
        <div>
          <span class="wd-copied-label">الرقم الجاهز للتحويل</span>
          <strong class="wd-copied-val">${store.escapeHtml(copiedNumber)}</strong>
        </div>
        <button type="button" class="btn btn-sm btn-dark" id="wdCopyNumBtn">نسخ الرقم</button>
      </div>` : '';

    const launchBtnHtml = (plan.canDirectLaunch || w.androidPackage || w.iosScheme) ? `
      <button type="button" class="pay-primary-btn wd-open-btn" id="wdLaunchAppBtn" style="background:${w.color};color:${w.btnInk || '#ffffff'};">
        <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/><polyline points="15 3 21 3 21 9"/><line x1="10" y1="14" x2="21" y2="3"/></svg>
        <span>فتح تطبيق ${store.escapeHtml(w.name)} مباشرة</span>
      </button>` : '';

    const storeBtns = [];
    if (w.playStoreUrl) {
      storeBtns.push(`
        <a class="store-dl-btn ${platform === 'android' ? 'primary-store' : ''}" href="${store.escapeHtml(w.playStoreUrl)}" target="_blank" rel="noopener noreferrer">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polygon points="5 3 19 12 5 21 5 3"/></svg>
          <span><strong>Google Play</strong><small>تحميل تطبيق ${store.escapeHtml(w.name)} للأندرويد</small></span>
        </a>`);
    }
    if (w.appStoreUrl) {
      storeBtns.push(`
        <a class="store-dl-btn ${platform === 'ios' ? 'primary-store' : ''}" href="${store.escapeHtml(w.appStoreUrl)}" target="_blank" rel="noopener noreferrer">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="5" y="2" width="14" height="20" rx="3"/><line x1="12" y1="18" x2="12.01" y2="18"/></svg>
          <span><strong>App Store</strong><small>تحميل تطبيق ${store.escapeHtml(w.name)} للآيفون</small></span>
        </a>`);
    }

    const hero = window.document.getElementById('wdHeroCard');
    hero.innerHTML = `
      <div class="wd-head">
        ${cat.renderWalletIcon(w.id, 78)}
        <div class="wd-head-copy">
          <span class="wd-en-pill">${store.escapeHtml(w.en)}</span>
          <h1 style="color:${w.nameColor || w.color}">${store.escapeHtml(w.name)}</h1>
          <p>${store.escapeHtml(w.shortDesc)}</p>
        </div>
      </div>

      ${copiedStrip}

      <div class="wd-primary-actions">
        ${launchBtnHtml}
        <a href="wallets-dashboard.html?add=${encodeURIComponent(w.id)}" class="btn btn-amber">إضافة ${store.escapeHtml(w.name)} إلى صفحتي</a>
        ${w.websiteUrl ? `<a href="${store.escapeHtml(w.websiteUrl)}" target="_blank" rel="noopener noreferrer" class="btn btn-outline">الموقع الرسمي</a>` : ''}
      </div>

      ${storeBtns.length ? `
        <div class="wd-stores-block">
          <h2>تحميل تطبيق ${store.escapeHtml(w.name)} الرسمي</h2>
          <p>إذا لم يكن التطبيق مثبّتاً على جوالك، حمّله مباشرة من المتجر الرسمي:</p>
          <div class="store-dl-grid">${storeBtns.join('')}</div>
        </div>` : ''}

      <div class="wd-info-grid">
        <div class="wd-info-box">
          <h3>طريقة التحويل</h3>
          <p>${store.escapeHtml(w.guide)}</p>
        </div>
        <div class="wd-info-box">
          <h3>العملات والخصائص المدعومة</h3>
          <div class="dir-tags" style="margin-top:8px;">
            ${currencyLabels.map(lbl => `<span class="tag-chip">${store.escapeHtml(lbl)}</span>`).join('')}
            <span class="tag-chip">${w.supportsPoint ? 'يدعم رقم نقطة ومشترك' : 'يدعم الحسابات والحوالات'}</span>
          </div>
          ${w.androidPackage ? `<div class="wd-pkg">حزمة التطبيق (Android): <bdi>${store.escapeHtml(w.androidPackage)}</bdi></div>` : ''}
        </div>
      </div>
    `;

    const copyNumBtn = window.document.getElementById('wdCopyNumBtn');
    if (copyNumBtn && copiedNumber) {
      copyNumBtn.addEventListener('click', async () => {
        await store.copyText(copiedNumber);
        showToast(`تم نسخ الرقم: ${copiedNumber}`);
      });
    }

    const launchBtn = window.document.getElementById('wdLaunchAppBtn');
    if (launchBtn && launcher) {
      launchBtn.addEventListener('click', async () => {
        const res = await launcher.copyAndOpenWallet({
          wallet: w,
          number: copiedNumber,
          onStatus: msg => showToast(msg)
        });
        if (!res.launched) {
          showToast(w.playStoreUrl ? 'افتح الصفحة من جوالك أو استخدم روابط التحميل أدناه' : 'استخدم بيانات التحويل الموضحة');
        }
      });
    }

    // Related other wallets grid
    const otherGrid = window.document.getElementById('wdOtherGrid');
    if (otherGrid) {
      const others = cat.WALLETS.filter(x => x.id !== w.id).slice(0, 6);
      otherGrid.innerHTML = others.map(item => `
        <a class="wallet-tile wd-other-tile" href="wallet.html?id=${encodeURIComponent(item.id)}">
          ${cat.renderWalletIcon(item.id, 48)}
          <span>${store.escapeHtml(item.name)}</span>
        </a>`).join('');
    }
  }

  if (window.document.readyState === 'loading') {
    window.document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})(window);

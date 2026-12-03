/* Public Merchant Payment & Multi-Branch Modal Logic for pay.html */
(function (window) {
  'use strict';

  const cat = window.AlJahfaliWalletsCatalog;
  const store = window.AlJahfaliWalletsStore;
  const qr = window.AlJahfaliQR;
  const launcher = window.AlJahfaliWalletLauncher;

  let activePage = null;
  let activeCurrency = 'ALL';
  let activeLayout = 'one';
  let modalState = { entry: null, selectedIndex: 0 };
  let toastTimer = null;

  function showToast(msg) {
    const el = window.document.getElementById('whToast');
    if (!el) return;
    el.textContent = msg;
    el.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { el.hidden = true; }, 2400);
  }

  function activeWallets(page) {
    return (page.wallets || []).filter(w => w.enabled !== false && Array.isArray(w.accounts) && w.accounts.some(a => a.number));
  }

  function filteredAccounts(entry) {
    const valid = (entry.accounts || []).filter(a => a.number);
    if (activeCurrency === 'ALL') return valid;
    return valid.filter(a => a.currency === activeCurrency);
  }

  function renderCurrencyBar() {
    const bar = window.document.getElementById('payCurrencyBar');
    if (!bar || !activePage) return;
    const set = new Set();
    activeWallets(activePage).forEach(entry => {
      entry.accounts.forEach(a => { if (a.number && a.currency) set.add(a.currency); });
    });
    if (set.size <= 1) {
      bar.hidden = true;
      return;
    }
    const items = ['ALL', 'YER', 'SAR', 'USD'].filter(c => c === 'ALL' || set.has(c));
    bar.hidden = false;
    bar.innerHTML = items.map(code => {
      const label = code === 'ALL' ? 'كل العملات' : (cat.CURRENCIES[code]?.label || code);
      return `<button type="button" class="pill-btn ${activeCurrency === code ? 'active' : ''}" data-pay-currency="${code}">${store.escapeHtml(label)}</button>`;
    }).join('');
  }

  function renderWallets() {
    const grid = window.document.getElementById('payWalletsGrid');
    if (!grid || !activePage) return;

    grid.classList.toggle('two-col', activeLayout === 'two');
    const entries = activeWallets(activePage)
      .map(entry => ({ entry, accounts: filteredAccounts(entry) }))
      .filter(item => item.accounts.length > 0);

    if (!entries.length) {
      grid.innerHTML = `<div class="dash-panel" style="grid-column:1/-1;text-align:center;"><p class="dash-panel-sub" style="margin:0;">لا توجد حسابات بهذه العملة حالياً.</p></div>`;
      return;
    }

    grid.innerHTML = entries.map(({ entry, accounts }) => {
      const w = cat.getWallet(entry.wallet_id);
      const first = accounts[0];
      const benef = entry.beneficiary || activePage.beneficiary || '';
      const typeLabel = cat.ACCOUNT_TYPES[first.type] || 'رقم الحساب';
      const curShort = cat.CURRENCIES[first.currency]?.short || first.currency;
      const multi = accounts.length > 1;
      const hasStore = Boolean(w.playStoreUrl || w.appStoreUrl);
      const primaryText = activeLayout === 'two'
        ? (hasStore ? 'نسخ وفتح' : 'نسخ الرقم')
        : (hasStore ? 'نسخ الرقم وفتح المحفظة' : 'نسخ الرقم');
      const secondaryBtn = multi
        ? `<button type="button" class="pay-details-btn" data-open-branches="${store.escapeHtml(entry.id)}">التفاصيل</button>`
        : (hasStore ? `<button type="button" class="pay-dl-icon-btn" data-open-download="${store.escapeHtml(entry.id)}" aria-label="تحميل تطبيق ${store.escapeHtml(w.name)}" title="تحميل تطبيق ${store.escapeHtml(w.name)}"><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/></svg></button>` : '');

      return `
        <article class="pay-wallet-card" style="--wallet-name-color:${w.nameColor || w.color}">
          <div class="pay-card-head">
            ${cat.renderWalletIcon(w.id, 52)}
            <div class="pay-card-info">
              <div class="pay-card-title-row">
                <h2>${store.escapeHtml(w.name)}</h2>
                <span class="pay-branch-badge">${store.escapeHtml(typeLabel)} · ${store.escapeHtml(curShort)}</span>
                ${multi ? `<span class="pay-branch-badge">${accounts.length} خيارات</span>` : ''}
              </div>
              <div class="pay-number">${store.escapeHtml(first.number)}</div>
              ${benef ? `<div class="pay-beneficiary">المستفيد: ${store.escapeHtml(benef)}</div>` : ''}
            </div>
          </div>
          <div class="pay-card-actions">
            <button type="button" class="pay-primary-btn" style="background:${w.color};color:${w.btnInk || '#ffffff'}" data-copy-entry="${store.escapeHtml(entry.id)}">
              <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>
              <span>${primaryText}</span>
            </button>
            ${secondaryBtn}
          </div>
        </article>`;
    }).join('');
  }

  function renderBranchModal() {
    const { entry, selectedIndex } = modalState;
    if (!entry) return;
    const w = cat.getWallet(entry.wallet_id);
    const accounts = filteredAccounts(entry);
    const chosen = accounts[selectedIndex] || accounts[0];
    if (!chosen) return;

    const modal = window.document.getElementById('branchModal');
    const title = window.document.getElementById('branchModalTitle');
    const sub = window.document.getElementById('branchModalSub');
    const list = window.document.getElementById('branchRadioList');
    const benefBox = window.document.getElementById('branchBeneficiaryBox');
    const noteBox = window.document.getElementById('branchNoteBox');
    const actionBtn = window.document.getElementById('branchCopyAction');

    title.textContent = `اختر رقم ${w.name}`;
    sub.innerHTML = `${cat.renderWalletIcon(w.id, 38)}<span>اختر الفرع أو العملة التي تريد التحويل إليها</span>`;

    list.innerHTML = accounts.map((acc, idx) => {
      const selected = idx === selectedIndex;
      const typeLabel = cat.ACCOUNT_TYPES[acc.type] || 'حساب';
      const curLabel = cat.CURRENCIES[acc.currency]?.label || acc.currency;
      return `
        <button type="button" class="radio-account-card ${selected ? 'selected' : ''}" role="radio" aria-checked="${selected}" data-select-branch="${idx}" style="--accent-color:${w.color}">
          <span class="radio-account-meta">
            <strong>${store.escapeHtml(acc.branch || typeLabel)}</strong>
            <span>${store.escapeHtml(typeLabel)} · ${store.escapeHtml(curLabel)}</span>
          </span>
          <span class="radio-account-right">
            <span class="radio-account-num">${store.escapeHtml(acc.number)}</span>
            <span class="radio-circle" aria-hidden="true">
              ${selected ? '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="m5 12 4 4L19 6"/></svg>' : ''}
            </span>
          </span>
        </button>`;
    }).join('');

    const benef = entry.beneficiary || activePage.beneficiary || activePage.title;
    benefBox.textContent = `اسم المستفيد: ${benef}`;

    if (chosen.note) {
      noteBox.textContent = chosen.note;
      noteBox.hidden = false;
    } else {
      noteBox.hidden = true;
    }

    actionBtn.style.background = w.color;
    actionBtn.style.color = w.btnInk || '#ffffff';
    const hasStore = Boolean(w.playStoreUrl || w.appStoreUrl);
    const btnSpan = actionBtn.querySelector('span');
    if (btnSpan) btnSpan.textContent = hasStore ? 'نسخ الرقم وفتح المحفظة' : 'نسخ الرقم المختار';

    const dlBtn = window.document.getElementById('branchDownloadLink');
    const dlLabel = window.document.getElementById('branchDownloadLabel');
    if (dlBtn && dlLabel) {
      dlBtn.hidden = !hasStore;
      dlLabel.textContent = `لا تملك التطبيق؟ عرض روابط تحميل ${w.name}`;
    }

    modal.hidden = false;
  }

  function closeBranchModal() {
    const modal = window.document.getElementById('branchModal');
    if (modal) modal.hidden = true;
  }

  function safeQrUrl() {
    const full = window.location.href;
    try {
      qr.encode(full);
      return full;
    } catch (_) {
      return new URL('pay.html?s=' + encodeURIComponent(activePage?.slug || 'aljahfali'), window.location.href).href;
    }
  }

  function openQrModal() {
    if (!activePage || !qr) return;
    const modal = window.document.getElementById('payQrModal');
    const url = safeQrUrl();
    window.document.getElementById('qrPosterName').textContent = activePage.title;
    window.document.getElementById('payQrSvgBox').innerHTML = qr.toSVG(url, {
      size: 210,
      margin: 3,
      darkColor: '#064e83',
      lightColor: '#ffffff'
    });
    const names = activeWallets(activePage).slice(0, 6).map(e => cat.getWallet(e.wallet_id).name);
    window.document.getElementById('qrPosterWallets').innerHTML = names
      .map(n => `<span class="qr-poster-chip">${store.escapeHtml(n)}</span>`)
      .join('');
    modal.hidden = false;
  }

  function closeQrModal() {
    const modal = window.document.getElementById('payQrModal');
    if (modal) modal.hidden = true;
  }

  function triggerDownload(dataUrl, filename) {
    const a = window.document.createElement('a');
    a.href = dataUrl;
    a.download = filename;
    window.document.body.appendChild(a);
    a.click();
    window.document.body.removeChild(a);
  }

  async function renderPage(page) {
    activePage = page;
    activeLayout = page.layout === 'two' ? 'two' : 'one';
    store.initTheme(page.theme || 'light');

    window.document.title = `${page.title} — صفحة الدفع الموحد | الجحفلي`;

    const logoBox = window.document.getElementById('payMerchantLogo');
    if (page.is_demo || page.slug === 'aljahfali') {
      logoBox.innerHTML = '<img src="assets/logo.png" alt="شعار الجحفلي">';
    } else {
      logoBox.textContent = (page.title || 'م').trim().charAt(0);
    }

    window.document.getElementById('payMerchantTitle').textContent = page.title;
    window.document.getElementById('payMerchantSub').textContent = page.subtitle || '';
    const noticeWrap = window.document.getElementById('payNotice');
    const noticeText = window.document.getElementById('payNoticeText');
    if (page.notice) {
      noticeText.textContent = page.notice;
      noticeWrap.hidden = false;
    } else {
      noticeWrap.hidden = true;
    }

    const waBar = window.document.getElementById('payWaBar');
    const waLink = window.document.getElementById('payWaLink');
    if (page.whatsapp) {
      const msg = encodeURIComponent(`مرحباً ${page.title}، أرفق لكم صورة سند التحويل.`);
      waLink.href = `https://wa.me/${encodeURIComponent(page.whatsapp)}?text=${msg}`;
      waBar.hidden = false;
    } else {
      waBar.hidden = true;
    }

    const layoutBtn = window.document.getElementById('payLayoutToggle');
    if (layoutBtn) layoutBtn.setAttribute('aria-pressed', String(activeLayout === 'two'));

    window.document.getElementById('payStateBox').hidden = true;
    window.document.getElementById('payContent').hidden = false;

    renderCurrencyBar();
    renderWallets();

    store.recordEvent(page, 'visit', null);
  }

  function showNotFound(slug) {
    store.initTheme('light');
    const box = window.document.getElementById('payStateBox');
    box.hidden = false;
    window.document.getElementById('payContent').hidden = true;
    box.innerHTML = `
      <h1 style="margin:0 0 8px;font-size:24px;">الصفحة غير موجودة</h1>
      <p class="dash-panel-sub">لم نجد صفحة دفع مرتبطة بالرابط «${store.escapeHtml(slug)}».</p>
      <div style="display:flex;gap:10px;justify-content:center;flex-wrap:wrap;">
        <a href="pay.html?s=aljahfali" class="btn btn-amber">صفحة الجحفلي الرسمية</a>
        <a href="wallets-dashboard.html" class="btn btn-outline">أنشئ صفحتك الآن</a>
      </div>
    `;
  }

  function bindEvents() {
    const layoutBtn = window.document.getElementById('payLayoutToggle');
    if (layoutBtn) {
      layoutBtn.addEventListener('click', () => {
        activeLayout = activeLayout === 'two' ? 'one' : 'two';
        layoutBtn.setAttribute('aria-pressed', String(activeLayout === 'two'));
        renderWallets();
      });
    }

    const qrBtn = window.document.getElementById('payQrBtn');
    if (qrBtn) qrBtn.addEventListener('click', openQrModal);

    const shareBtn = window.document.getElementById('payShareBtn');
    if (shareBtn) {
      shareBtn.addEventListener('click', async () => {
        const url = window.location.href;
        if (window.navigator?.share && activePage) {
          try {
            await window.navigator.share({ title: activePage.title, url });
            return;
          } catch (_) {}
        }
        await store.copyText(url);
        showToast('تم نسخ رابط صفحة الدفع');
      });
    }

    const currencyBar = window.document.getElementById('payCurrencyBar');
    if (currencyBar) {
      currencyBar.addEventListener('click', e => {
        const btn = e.target.closest('[data-pay-currency]');
        if (!btn) return;
        activeCurrency = btn.getAttribute('data-pay-currency') || 'ALL';
        renderCurrencyBar();
        renderWallets();
      });
    }

    const grid = window.document.getElementById('payWalletsGrid');
    if (grid) {
      grid.addEventListener('click', async e => {
        const branchBtn = e.target.closest('[data-open-branches]');
        if (branchBtn && activePage) {
          const id = branchBtn.getAttribute('data-open-branches');
          const entry = activeWallets(activePage).find(x => x.id === id);
          if (entry) {
            modalState = { entry, selectedIndex: 0 };
            renderBranchModal();
          }
          return;
        }
        const dlBtn = e.target.closest('[data-open-download]');
        if (dlBtn && activePage && launcher) {
          const id = dlBtn.getAttribute('data-open-download');
          const entry = activeWallets(activePage).find(x => x.id === id);
          if (!entry) return;
          const acc = filteredAccounts(entry)[0];
          const w = cat.getWallet(entry.wallet_id);
          launcher.openDownloadSheet({
            wallet: w,
            number: acc ? acc.number : '',
            beneficiary: entry.beneficiary || activePage.beneficiary || activePage.title,
            branch: acc ? acc.branch : '',
            whatsapp: activePage.whatsapp,
            mode: 'download_only'
          });
          return;
        }
        const copyBtn = e.target.closest('[data-copy-entry]');
        if (copyBtn && activePage) {
          const id = copyBtn.getAttribute('data-copy-entry');
          const entry = activeWallets(activePage).find(x => x.id === id);
          if (!entry) return;
          const acc = filteredAccounts(entry)[0];
          if (!acc) return;
          const w = cat.getWallet(entry.wallet_id);
          const benef = entry.beneficiary || activePage.beneficiary || activePage.title;
          const span = copyBtn.querySelector('span');
          const old = span.textContent;
          store.recordEvent(activePage, 'copy', w.id);
          if (launcher) {
            await launcher.copyAndOpenWallet({
              wallet: w,
              number: acc.number,
              beneficiary: benef,
              branch: acc.branch,
              whatsapp: activePage.whatsapp,
              onCopied: () => {
                span.textContent = 'تم النسخ';
                showToast(`تم نسخ رقم ${w.name}: ${acc.number}`);
                setTimeout(() => { span.textContent = old; }, 1600);
              }
            });
          } else {
            await store.copyText(acc.number);
            span.textContent = 'تم النسخ';
            showToast(`تم نسخ رقم ${w.name}: ${acc.number}`);
            setTimeout(() => { span.textContent = old; }, 1600);
          }
        }
      });
    }

    const branchList = window.document.getElementById('branchRadioList');
    if (branchList) {
      branchList.addEventListener('click', e => {
        const card = e.target.closest('[data-select-branch]');
        if (!card) return;
        modalState.selectedIndex = Number(card.getAttribute('data-select-branch')) || 0;
        renderBranchModal();
      });
    }

    const branchCopy = window.document.getElementById('branchCopyAction');
    if (branchCopy) {
      branchCopy.addEventListener('click', async () => {
        const { entry, selectedIndex } = modalState;
        if (!entry || !activePage) return;
        const acc = filteredAccounts(entry)[selectedIndex];
        if (!acc) return;
        const w = cat.getWallet(entry.wallet_id);
        const benef = entry.beneficiary || activePage.beneficiary || activePage.title;
        store.recordEvent(activePage, 'copy', w.id);
        closeBranchModal();
        if (launcher) {
          await launcher.copyAndOpenWallet({
            wallet: w,
            number: acc.number,
            beneficiary: benef,
            branch: acc.branch,
            whatsapp: activePage.whatsapp,
            onCopied: () => {
              showToast(`تم نسخ رقم ${w.name} (${acc.branch}): ${acc.number}`);
            }
          });
        } else {
          await store.copyText(acc.number);
          showToast(`تم نسخ رقم ${w.name} (${acc.branch}): ${acc.number}`);
        }
      });
    }

    window.document.getElementById('branchDownloadLink')?.addEventListener('click', () => {
      const { entry, selectedIndex } = modalState;
      if (!entry || !activePage || !launcher) return;
      const acc = filteredAccounts(entry)[selectedIndex] || filteredAccounts(entry)[0];
      const w = cat.getWallet(entry.wallet_id);
      closeBranchModal();
      launcher.openDownloadSheet({
        wallet: w,
        number: acc ? acc.number : '',
        beneficiary: entry.beneficiary || activePage.beneficiary || activePage.title,
        branch: acc ? acc.branch : '',
        whatsapp: activePage.whatsapp,
        mode: 'download_only'
      });
    });

    window.document.getElementById('branchModalClose')?.addEventListener('click', closeBranchModal);
    window.document.getElementById('branchModal')?.addEventListener('click', e => {
      if (e.target.id === 'branchModal') closeBranchModal();
    });

    window.document.getElementById('payQrModalClose')?.addEventListener('click', closeQrModal);
    window.document.getElementById('payQrModal')?.addEventListener('click', e => {
      if (e.target.id === 'payQrModal') closeQrModal();
    });

    window.document.getElementById('downloadPosterPngBtn')?.addEventListener('click', () => {
      if (!activePage || !qr) return;
      const dataUrl = qr.renderPosterDataURL({
        title: activePage.title,
        subtitle: activePage.subtitle || 'امسح الباركود لعرض جميع المحافظ والحسابات',
        url: safeQrUrl(),
        walletNames: activeWallets(activePage).map(e => cat.getWallet(e.wallet_id).name),
        notice: activePage.notice
      });
      triggerDownload(dataUrl, `aljahfali-qr-${activePage.slug}.png`);
      showToast('تم تحميل بطاقة الـ QR بنجاح');
    });

    window.document.getElementById('printPosterBtn')?.addEventListener('click', () => {
      window.print();
    });

    window.document.addEventListener('keydown', e => {
      if (e.key === 'Escape') {
        closeBranchModal();
        closeQrModal();
      }
    });
  }

  async function init() {
    bindEvents();
    const params = new URLSearchParams(window.location.search);
    const slug = params.get('s') || '';
    const portableToken = params.get('d') || '';
    const result = await store.loadPublicPage({ slug, portableToken });
    if (result.page) {
      await renderPage(result.page);
    } else {
      showNotFound(slug);
    }
  }

  if (window.document.readyState === 'loading') {
    window.document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})(window);

/* Smart Yemeni Wallet App Launcher & Official Download Fallback Sheet
 * - Copies account number immediately
 * - Launches the wallet app natively on Android (intent:// with package + scheme) and iOS (custom scheme)
 * - Automatically displays official Google Play / App Store download links & quick guide if app isn't installed or on desktop
 */
(function (window) {
  'use strict';

  function detectPlatform(uaOverride) {
    const ua = String(uaOverride || window.navigator?.userAgent || '');
    if (/Android/i.test(ua)) return 'android';
    if (/iPhone|iPad|iPod/i.test(ua)) return 'ios';
    if (!uaOverride && /Macintosh/i.test(ua) && Number(window.navigator?.maxTouchPoints) > 1) return 'ios';
    return 'desktop';
  }

  function buildLaunchPlan(wallet, platformOverride) {
    const w = wallet || {};
    const platform = platformOverride || detectPlatform();
    const hasApp = Boolean(w.playStoreUrl || w.appStoreUrl || w.androidPackage);

    if (platform === 'android') {
      let launchUrl = null;
      if (w.androidPackage) {
        const parts = [];
        if (w.androidScheme) parts.push(`scheme=${w.androidScheme}`);
        parts.push(`package=${w.androidPackage}`);
        if (w.playStoreUrl) parts.push(`S.browser_fallback_url=${encodeURIComponent(w.playStoreUrl)}`);
        launchUrl = `intent://#Intent;${parts.join(';')};end`;
      } else if (w.androidScheme) {
        launchUrl = `${w.androidScheme}://`;
      }
      return {
        platform: 'android',
        canDirectLaunch: Boolean(launchUrl),
        launchUrl,
        primaryStoreUrl: w.playStoreUrl || w.websiteUrl || null,
        primaryStoreLabel: 'تحميل من Google Play',
        hasApp
      };
    }

    if (platform === 'ios') {
      const launchUrl = w.iosScheme ? `${w.iosScheme}://` : null;
      return {
        platform: 'ios',
        canDirectLaunch: Boolean(launchUrl),
        launchUrl,
        primaryStoreUrl: w.appStoreUrl || w.websiteUrl || null,
        primaryStoreLabel: 'تحميل من App Store',
        hasApp
      };
    }

    return {
      platform: 'desktop',
      canDirectLaunch: false,
      launchUrl: null,
      primaryStoreUrl: w.playStoreUrl || w.appStoreUrl || w.websiteUrl || null,
      primaryStoreLabel: 'تحميل التطبيق',
      hasApp
    };
  }

  function ensureModalElement() {
    let backdrop = window.document.getElementById('walletLaunchSheet');
    if (backdrop) return backdrop;
    backdrop = window.document.createElement('div');
    backdrop.id = 'walletLaunchSheet';
    backdrop.className = 'wh-modal-backdrop';
    backdrop.hidden = true;
    backdrop.innerHTML = `
      <div class="wh-modal launch-sheet" role="dialog" aria-modal="true" aria-labelledby="launchSheetTitle">
        <div class="wh-modal-head">
          <h3 id="launchSheetTitle">فتح وتحميل المحفظة</h3>
          <button type="button" class="wh-modal-close" id="launchSheetClose" aria-label="إغلاق">×</button>
        </div>
        <div id="launchSheetBody"></div>
      </div>
    `;
    window.document.body.appendChild(backdrop);

    const close = () => { backdrop.hidden = true; };
    backdrop.querySelector('#launchSheetClose').addEventListener('click', close);
    backdrop.addEventListener('click', e => { if (e.target === backdrop) close(); });
    window.document.addEventListener('keydown', e => { if (e.key === 'Escape' && !backdrop.hidden) close(); });
    return backdrop;
  }

  function openDownloadSheet(options) {
    const opts = options || {};
    const cat = window.AlJahfaliWalletsCatalog;
    const store = window.AlJahfaliWalletsStore;
    const qr = window.AlJahfaliQR;
    const w = opts.wallet || cat?.getWallet(opts.walletId);
    if (!w || !store) return;

    const platform = opts.platform || detectPlatform();
    const plan = buildLaunchPlan(w, platform);
    const backdrop = ensureModalElement();
    const title = backdrop.querySelector('#launchSheetTitle');
    const body = backdrop.querySelector('#launchSheetBody');

    const copiedNum = String(opts.number || '').trim();
    const benef = String(opts.beneficiary || '').trim();
    const branch = String(opts.branch || '').trim();
    const waPhone = String(opts.whatsapp || '').trim();
    const mode = opts.mode || 'fallback'; // 'copied' | 'fallback' | 'download_only'

    title.textContent = mode === 'download_only'
      ? `تحميل وفتح ${w.name}`
      : (copiedNum ? `تم نسخ رقم ${w.name}` : `فتح تطبيق ${w.name}`);

    const statusCopy = (() => {
      if (mode === 'download_only') {
        return `حمّل تطبيق ${w.name} الرسمي على جهازك أو افتحه مباشرة للتحويل بأمان.`;
      }
      if (platform === 'android' && plan.canDirectLaunch) {
        return `إذا لم يُفتح تطبيق ${w.name} تلقائياً فربما غير مثبّت على جهازك — يمكنك تحميله مباشرة من المتجر الرسمي أدناه.`;
      }
      if (platform === 'ios' && !plan.canDirectLaunch) {
        return `تم نسخ الرقم بنجاح! افتح تطبيق ${w.name} من شاشة الآيفون والصق الرقم، أو حمّله من App Store إذا لم يكن مثبّتاً.`;
      }
      if (platform === 'ios') {
        return `إذا لم يُفتح تطبيق ${w.name} تلقائياً، حمّله من App Store ثم الصق الرقم المنسوخ لإتمام التحويل.`;
      }
      return `تم نسخ الرقم إلى الحافظة! افتح تطبيق ${w.name} على جوالك أو حمّله عبر الروابط الرسمية أدناه.`;
    })();

    const numberBlock = copiedNum ? `
      <div class="launch-copied-box">
        <div class="launch-copied-head">
          <span class="launch-copied-badge">
            <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m5 12 4 4L19 6"/></svg>
            <span>الرقم جاهز للصق</span>
          </span>
          ${branch ? `<span class="launch-branch-chip">${store.escapeHtml(branch)}</span>` : ''}
        </div>
        <div class="launch-copied-row">
          <strong class="launch-copied-num">${store.escapeHtml(copiedNum)}</strong>
          <button type="button" class="btn btn-sm btn-outline" id="launchRecopyBtn">نسخ مجدداً</button>
        </div>
        ${benef ? `<div class="launch-benef">اسم المستفيد: <strong>${store.escapeHtml(benef)}</strong></div>` : ''}
      </div>` : '';

    const retryBtnHtml = plan.canDirectLaunch ? `
      <button type="button" class="pay-primary-btn btn-full" id="launchRetryAppBtn" style="background:${w.color};color:${w.btnInk || '#ffffff'};margin-bottom:10px;">
        <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/><polyline points="15 3 21 3 21 9"/><line x1="10" y1="14" x2="21" y2="3"/></svg>
        <span>فتح تطبيق ${store.escapeHtml(w.name)} الآن</span>
      </button>` : '';

    const storeButtons = [];
    if (w.playStoreUrl) {
      storeButtons.push(`
        <a class="store-dl-btn ${platform === 'android' ? 'primary-store' : ''}" href="${store.escapeHtml(w.playStoreUrl)}" target="_blank" rel="noopener noreferrer">
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polygon points="5 3 19 12 5 21 5 3"/></svg>
          <span><strong>Google Play</strong><small>تحميل للأندرويد</small></span>
        </a>`);
    }
    if (w.appStoreUrl) {
      storeButtons.push(`
        <a class="store-dl-btn ${platform === 'ios' ? 'primary-store' : ''}" href="${store.escapeHtml(w.appStoreUrl)}" target="_blank" rel="noopener noreferrer">
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="5" y="2" width="14" height="20" rx="3"/><line x1="12" y1="18" x2="12.01" y2="18"/></svg>
          <span><strong>App Store</strong><small>تحميل للآيفون</small></span>
        </a>`);
    }

    const storeGridHtml = storeButtons.length
      ? `<div class="store-dl-label">روابط التحميل الرسمية لتطبيق ${store.escapeHtml(w.name)}:</div><div class="store-dl-grid">${storeButtons.join('')}</div>`
      : '';

    const webLinkHtml = w.websiteUrl
      ? `<a class="btn btn-outline btn-sm btn-full" style="margin-top:8px;" href="${store.escapeHtml(w.websiteUrl)}" target="_blank" rel="noopener noreferrer">زيارة الموقع الرسمي لـ ${store.escapeHtml(w.name)}</a>`
      : '';

    const desktopQrHtml = (platform === 'desktop' && qr && w.playStoreUrl) ? (() => {
      try {
        const target = w.playStoreUrl;
        return `
          <div class="launch-desktop-qr">
            <div class="launch-desktop-qr-svg">${qr.toSVG(target, { size: 96, margin: 2, darkColor: '#064e83', lightColor: '#ffffff' })}</div>
            <div>
              <strong>امسح لتحميل ${store.escapeHtml(w.name)} على جوالك</strong>
              <p>وجّه كاميرا جوالك نحو الباركود لفتح صفحة التطبيق مباشرة.</p>
            </div>
          </div>`;
      } catch (_) {
        return '';
      }
    })() : '';

    const waReceiptHtml = waPhone ? `
      <a class="btn btn-dark btn-sm btn-full" style="margin-top:10px;" href="https://wa.me/${encodeURIComponent(waPhone)}?text=${encodeURIComponent(`مرحباً، تم التحويل عبر ${w.name} إلى الرقم ${copiedNum || ''} وأرفق لكم صورة السند.`)}" target="_blank" rel="noopener noreferrer">
        إرسال صورة السند عبر واتساب بعد التحويل
      </a>` : '';

    body.innerHTML = `
      <div class="wh-modal-sub">
        ${cat.renderWalletIcon(w.id, 46)}
        <div>
          <strong style="display:block;color:var(--text);font-size:15.5px;">${store.escapeHtml(w.name)} (${store.escapeHtml(w.en)})</strong>
          <span style="font-size:13px;">${store.escapeHtml(statusCopy)}</span>
        </div>
      </div>
      ${numberBlock}
      ${retryBtnHtml}
      ${storeGridHtml}
      ${webLinkHtml}
      ${desktopQrHtml}
      <div class="launch-guide-note">${store.escapeHtml(w.guide)}</div>
      ${waReceiptHtml}
    `;

    const recopy = body.querySelector('#launchRecopyBtn');
    if (recopy && copiedNum) {
      recopy.addEventListener('click', async () => {
        await store.copyText(copiedNum);
        recopy.textContent = 'تم النسخ';
        setTimeout(() => { recopy.textContent = 'نسخ مجدداً'; }, 1400);
      });
    }

    const retry = body.querySelector('#launchRetryAppBtn');
    if (retry && plan.launchUrl) {
      retry.addEventListener('click', () => {
        try {
          window.location.href = plan.launchUrl;
        } catch (_) {}
      });
    }

    backdrop.hidden = false;
  }

  let activeFallbackTimer = null;

  async function copyAndOpenWallet(options) {
    const opts = options || {};
    const cat = window.AlJahfaliWalletsCatalog;
    const store = window.AlJahfaliWalletsStore;
    const w = opts.wallet || cat?.getWallet(opts.walletId);
    if (!w || !store) return { copied: false, launched: false };

    const number = String(opts.number || '').trim();
    const copied = number ? await store.copyText(number) : false;
    if (typeof opts.onCopied === 'function') opts.onCopied({ wallet: w, number, copied });

    const platform = opts.platform || detectPlatform();
    const plan = buildLaunchPlan(w, platform);

    if (activeFallbackTimer) {
      clearTimeout(activeFallbackTimer);
      activeFallbackTimer = null;
    }

    // Mobile direct app launch with automatic fallback to official download links if app is not installed
    if ((platform === 'android' || platform === 'ios') && plan.canDirectLaunch && plan.launchUrl && opts.skipNavigation !== true) {
      let leftPage = false;
      const markLeft = () => {
        if (window.document.hidden || window.document.visibilityState === 'hidden') {
          leftPage = true;
          cleanup();
        }
      };
      const markPageHide = () => {
        leftPage = true;
        cleanup();
      };
      const cleanup = () => {
        window.document.removeEventListener('visibilitychange', markLeft);
        window.removeEventListener('pagehide', markPageHide);
        window.removeEventListener('blur', markPageHide);
        if (activeFallbackTimer) {
          clearTimeout(activeFallbackTimer);
          activeFallbackTimer = null;
        }
      };

      window.document.addEventListener('visibilitychange', markLeft);
      window.addEventListener('pagehide', markPageHide);
      window.addEventListener('blur', markPageHide);

      try {
        window.location.href = plan.launchUrl;
      } catch (_) {}

      activeFallbackTimer = setTimeout(() => {
        cleanup();
        if (!leftPage && window.document.visibilityState !== 'hidden') {
          openDownloadSheet({
            wallet: w,
            number,
            beneficiary: opts.beneficiary,
            branch: opts.branch,
            whatsapp: opts.whatsapp,
            platform,
            mode: 'fallback'
          });
        }
      }, 1400);

      return { copied, launched: true, plan };
    }

    // On Desktop, or iOS wallets without custom URI scheme, or bank transfers: open crisp copied + download sheet immediately
    openDownloadSheet({
      wallet: w,
      number,
      beneficiary: opts.beneficiary,
      branch: opts.branch,
      whatsapp: opts.whatsapp,
      platform,
      mode: 'copied'
    });

    return { copied, launched: false, plan };
  }

  window.AlJahfaliWalletLauncher = Object.freeze({
    detectPlatform,
    buildLaunchPlan,
    openDownloadSheet,
    copyAndOpenWallet
  });
})(window);

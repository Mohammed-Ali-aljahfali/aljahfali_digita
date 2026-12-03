/* Direct Native Yemeni Wallet App Launcher (No Blocking Popups)
 * - Copies account number synchronously to clipboard
 * - Android: launches exact app package directly via intent:// with Play Store fallback
 * - iOS: launches custom URI scheme directly, falling back cleanly to dedicated wallet.html / App Store
 * - Desktop: copies cleanly and shows a compact, non-blocking toast with direct link to wallet.html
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

  function buildWalletPageUrl(walletId, number) {
    const base = new URL('wallet.html', window.location.href);
    base.searchParams.set('id', walletId);
    if (number) base.searchParams.set('num', number);
    return base.href;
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
      primaryStoreLabel: 'صفحة التطبيق والتحميل',
      hasApp
    };
  }

  let toastTimer = null;
  function showCompactToast(text, actionLabel, actionHref, newTab) {
    const el = window.document.getElementById('whToast');
    if (!el) return;
    const store = window.AlJahfaliWalletsStore;
    const esc = store ? store.escapeHtml : (s => String(s || ''));
    const actionHtml = (actionLabel && actionHref)
      ? `<a class="wh-toast-action" href="${esc(actionHref)}"${newTab ? ' target="_blank" rel="noopener noreferrer"' : ''}>${esc(actionLabel)}</a>`
      : '';
    el.innerHTML = `<span class="wh-toast-check" aria-hidden="true"><svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="m5 12 4 4L19 6"/></svg></span><span>${esc(text)}</span>${actionHtml}`;
    el.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { el.hidden = true; }, 4200);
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
    const detailUrl = buildWalletPageUrl(w.id, number);

    if (activeFallbackTimer) {
      clearTimeout(activeFallbackTimer);
      activeFallbackTimer = null;
    }

    // Mobile direct package / URI scheme launch
    if ((platform === 'android' || platform === 'ios') && plan.canDirectLaunch && plan.launchUrl && opts.skipNavigation !== true) {
      let leftPage = false;
      const markLeft = () => {
        if (window.document.hidden || window.document.visibilityState === 'hidden') {
          leftPage = true;
          cleanup();
        }
      };
      const markHide = () => {
        leftPage = true;
        cleanup();
      };
      const cleanup = () => {
        window.document.removeEventListener('visibilitychange', markLeft);
        window.removeEventListener('pagehide', markHide);
        window.removeEventListener('blur', markHide);
        if (activeFallbackTimer) {
          clearTimeout(activeFallbackTimer);
          activeFallbackTimer = null;
        }
      };

      window.document.addEventListener('visibilitychange', markLeft);
      window.addEventListener('pagehide', markHide);
      window.addEventListener('blur', markHide);

      showCompactToast(
        number ? `تم نسخ رقم ${w.name} — جاري فتح التطبيق...` : `جاري فتح تطبيق ${w.name}...`,
        plan.primaryStoreUrl ? 'تحميل التطبيق' : '',
        plan.primaryStoreUrl || '',
        true
      );

      try {
        window.location.href = plan.launchUrl;
      } catch (_) {}

      activeFallbackTimer = setTimeout(() => {
        cleanup();
        if (!leftPage && window.document.visibilityState !== 'hidden') {
          if (platform === 'ios' && plan.primaryStoreUrl) {
            showCompactToast(`تم نسخ رقم ${w.name}. التطبيق غير مثبّت؟`, 'تحميل من App Store', plan.primaryStoreUrl, true);
          } else if (plan.primaryStoreUrl) {
            showCompactToast(`تم نسخ رقم ${w.name}. التطبيق غير مثبّت؟`, 'تحميل التطبيق', plan.primaryStoreUrl, true);
          }
        }
      }, 1500);

      return { copied, launched: true, plan };
    }

    // iOS wallets without custom URI scheme (e.g. Jaib, Kuraimi): compact toast + direct App Store link
    if (platform === 'ios' && plan.hasApp) {
      showCompactToast(
        number ? `تم نسخ رقم ${w.name} — افتح التطبيق من جوالك` : `افتح ${w.name} أو حمّله من App Store`,
        w.appStoreUrl ? 'تحميل من App Store' : 'التفاصيل',
        w.appStoreUrl || detailUrl,
        Boolean(w.appStoreUrl)
      );
      return { copied, launched: false, plan };
    }

    // Desktop or bank/remittance: clean compact toast with subtle link to dedicated wallet.html page (ZERO blocking modal!)
    showCompactToast(
      number ? `تم نسخ رقم ${w.name}: ${number}` : `صفحة ${w.name}`,
      plan.hasApp ? 'تحميل التطبيق' : '',
      plan.hasApp ? detailUrl : '',
      false
    );
    return { copied, launched: false, plan };
  }

  window.AlJahfaliWalletLauncher = Object.freeze({
    detectPlatform,
    buildLaunchPlan,
    buildWalletPageUrl,
    showCompactToast,
    copyAndOpenWallet
  });
})(window);

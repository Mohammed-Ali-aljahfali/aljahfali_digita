/* Interactive logic for wallets-hub.html (landing page) */
(function (window) {
  'use strict';

  const cat = window.AlJahfaliWalletsCatalog;
  const store = window.AlJahfaliWalletsStore;
  const qr = window.AlJahfaliQR;
  const launcher = window.AlJahfaliWalletLauncher;

  let toastTimer = null;
  function showToast(msg) {
    const el = window.document.getElementById('whToast');
    if (!el) return;
    el.textContent = msg;
    el.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { el.hidden = true; }, 2200);
  }

  function initHeaderMenu() {
    const btn = window.document.getElementById('whMenuToggle');
    const nav = window.document.getElementById('whNav');
    if (!btn || !nav) return;
    btn.addEventListener('click', () => {
      const open = nav.classList.toggle('open');
      btn.setAttribute('aria-expanded', String(open));
    });
    nav.querySelectorAll('a').forEach(a => a.addEventListener('click', () => {
      nav.classList.remove('open');
      btn.setAttribute('aria-expanded', 'false');
    }));
  }

  function initHeroPhonePreview() {
    const screen = window.document.getElementById('heroPhoneScreen');
    const list = window.document.getElementById('heroPhoneWallets');
    const addBtn = window.document.getElementById('heroAddWalletBtn');
    if (!screen || !list || !addBtn) return;

    const previewPool = [
      { id: 'jawali', num: '782611415' },
      { id: 'kuraimi', num: '782611415' },
      { id: 'floosak', num: '782611415' },
      { id: 'jaib', num: '782611415' },
      { id: 'onecash', num: '782611415' },
      { id: 'sabacash', num: '782611415' }
    ];
    let shownCount = 3;

    function render() {
      const items = previewPool.slice(0, shownCount);
      list.innerHTML = items.map(item => {
        const w = cat.getWallet(item.id);
        return `
          <div class="pw-card">
            <div class="pw-top">
              ${cat.renderWalletIcon(w.id, 32)}
              <div class="pw-meta">
                <div class="pw-name">${store.escapeHtml(w.name)}</div>
                <div class="pw-num">${store.escapeHtml(item.num)}</div>
              </div>
            </div>
            <button type="button" class="pw-copy-btn" data-copy-num="${store.escapeHtml(item.num)}" data-wallet-id="${store.escapeHtml(w.id)}" data-wallet-name="${store.escapeHtml(w.name)}" style="background:${w.color};color:${w.btnInk || '#ffffff'}">
              <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="9" y="9" width="13" height="13" rx="2"/><path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1"/></svg>
              <span>نسخ وفتح</span>
            </button>
          </div>`;
      }).join('');

      if (shownCount >= previewPool.length) {
        addBtn.querySelector('span').textContent = 'إعادة العرض الافتراضي';
      } else {
        addBtn.querySelector('span').textContent = 'إضافة محفظة للتجربة';
      }
    }

    list.addEventListener('click', async e => {
      const btn = e.target.closest('[data-copy-num]');
      if (!btn) return;
      const num = btn.getAttribute('data-copy-num');
      const name = btn.getAttribute('data-wallet-name');
      const wId = btn.getAttribute('data-wallet-id');
      const w = cat.getWallet(wId);
      const label = btn.querySelector('span');
      const prev = label.textContent;
      if (launcher && w) {
        await launcher.copyAndOpenWallet({
          wallet: w,
          number: num,
          beneficiary: 'محمد الجحفلي',
          whatsapp: '967782611415',
          onCopied: () => {
            label.textContent = 'تم النسخ';
            showToast(`تم نسخ رقم ${name}: ${num}`);
            setTimeout(() => { label.textContent = prev; }, 1400);
          }
        });
      } else {
        await store.copyText(num);
        label.textContent = 'تم النسخ';
        showToast(`تم نسخ رقم ${name}: ${num}`);
        setTimeout(() => { label.textContent = prev; }, 1400);
      }
    });

    addBtn.addEventListener('click', () => {
      shownCount = shownCount >= previewPool.length ? 3 : shownCount + 1;
      render();
      if (shownCount > 3) {
        const added = cat.getWallet(previewPool[shownCount - 1].id);
        showToast(`تمت إضافة محفظة ${added.name} للمعاينة`);
      }
    });

    window.document.querySelectorAll('[data-preview-theme]').forEach(btn => {
      btn.addEventListener('click', () => {
        const mode = btn.getAttribute('data-preview-theme');
        screen.setAttribute('data-phone-theme', mode);
        window.document.querySelectorAll('[data-preview-theme]').forEach(b => b.classList.toggle('active', b === btn));
      });
    });

    window.document.querySelectorAll('[data-preview-layout]').forEach(btn => {
      btn.addEventListener('click', () => {
        const layout = btn.getAttribute('data-preview-layout');
        list.classList.toggle('two-col', layout === 'two');
        window.document.querySelectorAll('[data-preview-layout]').forEach(b => b.classList.toggle('active', b === btn));
      });
    });

    render();
  }

  function initMarquee() {
    const top = window.document.getElementById('marqueeTrackTop');
    const bottom = window.document.getElementById('marqueeTrackBottom');
    const viewport = window.document.getElementById('walletMarqueeViewport');
    if (!top || !bottom || !viewport) return;

    const all = cat.WALLETS;
    const firstHalf = all.slice(0, 9);
    const secondHalf = all.slice(9);

    function tileHtml(w) {
      return `
        <a class="wallet-tile" href="wallets-directory.html#${encodeURIComponent(w.id)}" draggable="false">
          ${cat.renderWalletIcon(w.id, 50)}
          <span>${store.escapeHtml(w.name)}</span>
        </a>`;
    }

    // Duplicate tracks for seamless loop
    top.innerHTML = firstHalf.concat(firstHalf).map(tileHtml).join('');
    bottom.innerHTML = secondHalf.concat(secondHalf).map(tileHtml).join('');

    // Pointer drag-to-scroll
    let isDown = false;
    let startX = 0;
    let startScroll = 0;
    let dragged = false;

    viewport.addEventListener('pointerdown', e => {
      isDown = true;
      dragged = false;
      startX = e.clientX;
      startScroll = viewport.scrollLeft;
      viewport.classList.add('dragging');
    });
    viewport.addEventListener('pointermove', e => {
      if (!isDown) return;
      const dx = e.clientX - startX;
      if (Math.abs(dx) > 6) dragged = true;
      viewport.scrollLeft = startScroll - dx;
    });
    const endDrag = () => {
      isDown = false;
      viewport.classList.remove('dragging');
    };
    viewport.addEventListener('pointerup', endDrag);
    viewport.addEventListener('pointerleave', endDrag);
    viewport.addEventListener('click', e => {
      if (dragged) e.preventDefault();
    });
  }

  function initStepDemos() {
    const walletsBox = window.document.getElementById('stepDemoWallets');
    if (walletsBox) {
      const sample = ['jaib', 'jawali', 'kuraimi'];
      walletsBox.innerHTML = sample.map(id => {
        const w = cat.getWallet(id);
        return `
          <div class="mini-row">
            <div class="mini-row-left">
              ${cat.renderWalletIcon(w.id, 28)}
              <span>${store.escapeHtml(w.name)}</span>
            </div>
            <span class="mini-switch"></span>
          </div>`;
      }).join('');
    }

    const qrBox = window.document.getElementById('stepDemoQr');
    if (qrBox && qr) {
      const demoUrl = new URL('pay.html?s=aljahfali', window.location.href).href;
      qrBox.innerHTML = qr.toSVG(demoUrl, { size: 126, margin: 2, darkColor: '#064e83', lightColor: '#ffffff' });
    }
  }

  function initWhatsAppBubble() {
    const close = window.document.getElementById('waBubbleClose');
    const bubble = window.document.getElementById('waBubble');
    if (close && bubble) {
      close.addEventListener('click', () => { bubble.hidden = true; });
    }
  }

  function init() {
    store.initTheme('light');
    initHeaderMenu();
    initHeroPhonePreview();
    initMarquee();
    initStepDemos();
    initWhatsAppBubble();
  }

  if (window.document.readyState === 'loading') {
    window.document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})(window);

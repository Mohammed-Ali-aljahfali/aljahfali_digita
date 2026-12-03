/* Merchant Wallet Hub Builder Dashboard Logic (wallets-dashboard.html) */
(function (window) {
  'use strict';

  const cat = window.AlJahfaliWalletsCatalog;
  const store = window.AlJahfaliWalletsStore;
  const qr = window.AlJahfaliQR;

  let pageData = null;
  let cloudUser = null;
  let toastTimer = null;

  function $(id) {
    return window.document.getElementById(id);
  }

  function showToast(msg) {
    const el = $('whToast');
    if (!el) return;
    el.textContent = msg;
    el.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { el.hidden = true; }, 2400);
  }

  function showNotice(msg, kind) {
    const box = $('dashNotice');
    if (!box) return;
    box.textContent = msg;
    box.className = 'wh-notice ' + (kind || '');
    box.hidden = false;
  }

  function switchTab(tabName) {
    const map = {
      identity: 'tabIdentity',
      wallets: 'tabWallets',
      qr: 'tabQr',
      stats: 'tabStats'
    };
    Object.entries(map).forEach(([key, panelId]) => {
      const panel = $(panelId);
      if (panel) panel.hidden = key !== tabName;
    });
    window.document.querySelectorAll('[data-dash-tab]').forEach(btn => {
      const active = btn.getAttribute('data-dash-tab') === tabName;
      btn.classList.toggle('active', active);
      btn.setAttribute('aria-selected', String(active));
    });
    if (tabName === 'qr') renderQrTab();
    if (tabName === 'stats') renderStatsTab();
  }

  function syncIdentityInputsFromState() {
    $('pageTitle').value = pageData.title || '';
    $('pageBeneficiary').value = pageData.beneficiary || '';
    $('pageSubtitle').value = pageData.subtitle || '';
    $('pageSlug').value = pageData.slug || '';
    $('pageWhatsapp').value = pageData.whatsapp || '';
    $('pageNotice').value = pageData.notice || '';
    $('pageTheme').value = pageData.theme === 'dark' ? 'dark' : 'light';
    $('pageLayout').value = pageData.layout === 'two' ? 'two' : 'one';
  }

  function readIdentityInputsIntoState() {
    pageData.title = $('pageTitle').value.trim().slice(0, 80) || 'متجري';
    pageData.beneficiary = $('pageBeneficiary').value.trim().slice(0, 80);
    pageData.subtitle = $('pageSubtitle').value.trim().slice(0, 120);
    pageData.slug = store.sanitizeSlug($('pageSlug').value) || 'my-store';
    pageData.whatsapp = store.sanitizePhone($('pageWhatsapp').value);
    pageData.notice = $('pageNotice').value.trim().slice(0, 140);
    pageData.theme = $('pageTheme').value === 'dark' ? 'dark' : 'light';
    pageData.layout = $('pageLayout').value === 'two' ? 'two' : 'one';
  }

  function renderLogoUI() {
    const thumb = $('logoPreviewBox');
    const removeBtn = $('removeLogoBtn');
    const liveAvatar = $('livePreviewAvatar');
    const logoUrl = store.sanitizeLogoUrl ? store.sanitizeLogoUrl(pageData?.logo_url) : '';
    const initial = (pageData?.title || 'م').trim().charAt(0);

    if (thumb) {
      if (logoUrl) {
        thumb.innerHTML = `<img src="${store.escapeHtml(logoUrl)}" alt="شعار المتجر">`;
      } else {
        thumb.textContent = initial;
      }
    }
    if (removeBtn) removeBtn.hidden = !logoUrl;
    if (liveAvatar) {
      if (logoUrl) {
        liveAvatar.innerHTML = `<img src="${store.escapeHtml(logoUrl)}" alt="شعار المتجر">`;
      } else {
        liveAvatar.textContent = initial;
      }
    }
  }

  function compressLogoFile(file) {
    return new Promise((resolve, reject) => {
      if (!file || !/^image\/(png|jpeg|webp)$/.test(file.type)) {
        return reject(new Error('اختر صورة بصيغة PNG أو JPG أو WebP فقط.'));
      }
      if (file.size > 5 * 1024 * 1024) {
        return reject(new Error('حجم الصورة كبير جداً (الحد الأقصى 5 ميجابايت).'));
      }
      const reader = new window.FileReader();
      reader.onerror = () => reject(new Error('تعذر قراءة ملف الصورة.'));
      reader.onload = () => {
        const img = new window.Image();
        img.onerror = () => reject(new Error('الملف لا يحتوي على صورة صالحة.'));
        img.onload = () => {
          const maxDim = 256;
          const canvas = window.document.createElement('canvas');
          canvas.width = maxDim;
          canvas.height = maxDim;
          const ctx = canvas.getContext('2d');
          ctx.clearRect(0, 0, maxDim, maxDim);
          const scale = Math.min(maxDim / img.width, maxDim / img.height);
          const w = Math.round(img.width * scale);
          const h = Math.round(img.height * scale);
          ctx.drawImage(img, Math.round((maxDim - w) / 2), Math.round((maxDim - h) / 2), w, h);

          let out = canvas.toDataURL('image/webp', 0.86);
          if (!out.startsWith('data:image/webp')) {
            out = canvas.toDataURL('image/png');
          }
          if (out.length > 105000) {
            out = canvas.toDataURL('image/jpeg', 0.8);
          }
          if (out.length > 110000) {
            return reject(new Error('تعذر ضغط الشعار للحجم المناسب، اختر صورة أبسط.'));
          }
          resolve(out);
        };
        img.src = reader.result;
      };
      reader.readAsDataURL(file);
    });
  }

  function renderLivePreview() {
    const screen = $('livePreviewScreen');
    if (!screen || !pageData) return;

    screen.setAttribute('data-phone-theme', pageData.theme === 'dark' ? 'dark' : 'light');
    renderLogoUI();
    $('livePreviewTitle').textContent = pageData.title || 'متجري';
    $('livePreviewSub').textContent = pageData.subtitle || '';

    const notice = $('livePreviewNotice');
    if (pageData.notice) {
      notice.textContent = pageData.notice;
      notice.hidden = false;
    } else {
      notice.hidden = true;
    }

    const list = $('livePreviewWallets');
    list.classList.toggle('two-col', pageData.layout === 'two');

    const visible = (pageData.wallets || []).filter(w => w.enabled !== false && w.accounts.some(a => a.number));
    if (!visible.length) {
      list.innerHTML = `<div style="text-align:center;font-size:12px;color:var(--p-muted);padding:24px 8px;">أضف محفظة ورقم حساب لتظهر هنا فوراً.</div>`;
    } else {
      list.innerHTML = visible.map(entry => {
        const w = cat.getWallet(entry.wallet_id);
        const first = entry.accounts.find(a => a.number) || entry.accounts[0];
        const count = entry.accounts.filter(a => a.number).length;
        return `
          <div class="pw-card">
            <div class="pw-top">
              ${cat.renderWalletIcon(w.id, 30)}
              <div class="pw-meta">
                <div class="pw-name">${store.escapeHtml(w.name)}${count > 1 ? ` (${count})` : ''}</div>
                <div class="pw-num">${store.escapeHtml(first.number)}</div>
              </div>
            </div>
            <div class="pw-copy-btn" style="background:${w.color};color:${w.btnInk || '#ffffff'};pointer-events:none;">نسخ وفتح</div>
          </div>`;
      }).join('');
    }

    const shareUrl = store.buildShareUrl(pageData, Boolean(cloudUser && pageData.id));
    const openBtn = $('openLivePageBtn');
    if (openBtn) openBtn.href = shareUrl;
  }

  function renderWalletsEditor() {
    const container = $('builderWalletsList');
    if (!container || !pageData) return;

    if (!pageData.wallets.length) {
      container.innerHTML = `<div class="wh-notice">لم تضف أي محفظة بعد. اضغط على «إضافة محفظة» لاختيار محافظك اليمنية.</div>`;
      return;
    }

    container.innerHTML = pageData.wallets.map((entry, idx) => {
      const w = cat.getWallet(entry.wallet_id);
      const accountsHtml = entry.accounts.map((acc, aIdx) => `
        <div class="account-row" data-wallet-idx="${idx}" data-acc-idx="${aIdx}">
          <div class="account-row-head">
            <span>حساب / فرع #${aIdx + 1}</span>
            ${entry.accounts.length > 1 ? `<button type="button" class="mini-icon-btn danger" data-remove-acc="${idx}:${aIdx}" aria-label="حذف هذا الحساب">×</button>` : ''}
          </div>
          <div class="field">
            <label>النوع</label>
            <select data-acc-field="type">
              <option value="subscriber" ${acc.type === 'subscriber' ? 'selected' : ''}>رقم المشترك</option>
              <option value="point" ${acc.type === 'point' ? 'selected' : ''}>رقم النقطة</option>
              <option value="account" ${acc.type === 'account' ? 'selected' : ''}>رقم الحساب البنكي</option>
              <option value="transfer" ${acc.type === 'transfer' ? 'selected' : ''}>رقم الحوالة / الهاتف</option>
            </select>
          </div>
          <div class="field">
            <label>العملة</label>
            <select data-acc-field="currency">
              <option value="YER" ${acc.currency === 'YER' ? 'selected' : ''}>ريال يمني (YER)</option>
              <option value="SAR" ${acc.currency === 'SAR' ? 'selected' : ''}>ريال سعودي (SAR)</option>
              <option value="USD" ${acc.currency === 'USD' ? 'selected' : ''}>دولار أمريكي (USD)</option>
            </select>
          </div>
          <div class="field">
            <label>اسم الفرع أو الوصف</label>
            <input type="text" maxlength="60" data-acc-field="branch" value="${store.escapeHtml(acc.branch)}" placeholder="الفرع الرئيسي">
          </div>
          <div class="field">
            <label>الرقم</label>
            <input type="text" maxlength="40" dir="ltr" data-acc-field="number" value="${store.escapeHtml(acc.number)}" placeholder="782611415">
          </div>
          <div class="field full">
            <label>ملاحظة قصيرة للعميل (اختياري)</label>
            <input type="text" maxlength="140" data-acc-field="note" value="${store.escapeHtml(acc.note)}" placeholder="مثال: أرسل صورة السند عبر واتساب بعد التحويل">
          </div>
        </div>
      `).join('');

      return `
        <article class="builder-wallet-card" data-wallet-card="${idx}">
          <div class="builder-wallet-head">
            <div class="builder-wallet-id">
              ${cat.renderWalletIcon(w.id, 38)}
              <div>
                <strong>${store.escapeHtml(w.name)}</strong>
                <div style="font-size:12px;color:var(--muted);">${store.escapeHtml(w.en)}</div>
              </div>
            </div>
            <div class="builder-wallet-controls">
              <label style="display:inline-flex;align-items:center;gap:6px;font-size:13px;font-weight:700;margin-left:6px;cursor:pointer;">
                <input type="checkbox" data-toggle-wallet="${idx}" ${entry.enabled !== false ? 'checked' : ''}>
                <span>مفعّل</span>
              </label>
              <button type="button" class="mini-icon-btn" data-move-wallet="${idx}:-1" aria-label="تحريك لأعلى" ${idx === 0 ? 'disabled' : ''}>↑</button>
              <button type="button" class="mini-icon-btn" data-move-wallet="${idx}:1" aria-label="تحريك لأسفل" ${idx === pageData.wallets.length - 1 ? 'disabled' : ''}>↓</button>
              <button type="button" class="mini-icon-btn danger" data-delete-wallet="${idx}" aria-label="حذف المحفظة">×</button>
            </div>
          </div>

          <div class="field" style="margin-bottom:8px;">
            <label>اسم المستفيد لهذه المحفظة (اتركه فارغاً لاستخدام الاسم الافتراضي)</label>
            <input type="text" maxlength="80" data-wallet-beneficiary="${idx}" value="${store.escapeHtml(entry.beneficiary)}" placeholder="${store.escapeHtml(pageData.beneficiary || 'الاسم الافتراضي')}">
          </div>

          ${accountsHtml}

          <div style="margin-top:10px;">
            <button type="button" class="btn btn-outline btn-sm" data-add-account="${idx}">+ إضافة فرع أو عملة أخرى لـ ${store.escapeHtml(w.name)}</button>
          </div>
        </article>`;
    }).join('');
  }

  function safeQrUrl(url) {
    try {
      qr.encode(url);
      return url;
    } catch (_) {
      return new URL('pay.html?s=' + encodeURIComponent(pageData?.slug || 'aljahfali'), window.location.href).href;
    }
  }

  function renderQrTab() {
    if (!pageData || !qr) return;
    const shareUrl = store.buildShareUrl(pageData);
    $('shareUrlInput').value = shareUrl;
    $('dashPosterTitle').textContent = pageData.title;
    $('dashPosterSub').textContent = pageData.subtitle || 'امسح الباركود لعرض جميع المحافظ والحسابات';

    const cloudPrompt = $('qrCloudPrompt');
    if (cloudPrompt) {
      cloudPrompt.hidden = Boolean(cloudUser && pageData.id);
    }

    $('dashQrSvgBox').innerHTML = qr.toSVG(safeQrUrl(shareUrl), {
      size: 216,
      margin: 3,
      darkColor: '#064e83',
      lightColor: '#ffffff'
    });

    const active = pageData.wallets.filter(w => w.enabled !== false && w.accounts.some(a => a.number));
    $('dashPosterWallets').innerHTML = active.slice(0, 6)
      .map(w => `<span class="qr-poster-chip">${store.escapeHtml(cat.getWallet(w.wallet_id).name)}</span>`)
      .join('');

    const waText = encodeURIComponent(`صفحة الدفع الموحد — ${pageData.title}:\n${shareUrl}`);
    $('dashShareWaBtn').href = `https://wa.me/?text=${waText}`;
  }

  async function renderStatsTab() {
    if (!pageData) return;
    const stats = await store.loadStats(pageData);
    $('statVisits').textContent = String(stats.visits || 0);
    $('statCopies').textContent = String(stats.copies || 0);
    const activeCount = pageData.wallets.filter(w => w.enabled !== false && w.accounts.some(a => a.number)).length;
    $('statActiveWallets').textContent = String(activeCount);

    const barsBox = $('statWalletBars');
    const entries = Object.entries(stats.by_wallet || {}).sort((a, b) => b[1] - a[1]);
    if (!entries.length) {
      barsBox.innerHTML = `<p class="dash-panel-sub" style="margin:0;">لا توجد عمليات نسخ مسجلة بعد. افتح صفحتك وجرّب نسخ أحد الأرقام لتظهر الإحصائيات فوراً.</p>`;
      return;
    }
    const maxVal = Math.max(...entries.map(x => x[1]), 1);
    barsBox.innerHTML = entries.map(([walletId, count]) => {
      const w = cat.getWallet(walletId);
      const pct = Math.max(8, Math.round((count / maxVal) * 100));
      return `
        <div class="stat-bar-row">
          <div class="stat-bar-head">
            <span>${store.escapeHtml(w.name)}</span>
            <span>${count} عملية نسخ</span>
          </div>
          <div class="stat-bar-track">
            <div class="stat-bar-fill" style="width:${pct}%;background:${w.color}"></div>
          </div>
        </div>`;
    }).join('');
  }

  function addWallet(walletId) {
    if (!cat.WALLET_MAP[walletId]) return;
    pageData.wallets.push({
      id: store.uid('ent'),
      wallet_id: walletId,
      enabled: true,
      beneficiary: pageData.beneficiary || '',
      accounts: [{
        id: store.uid('acc'),
        type: walletId === 'kuraimi' || walletId === 'banktransfer' ? 'account' : (walletId === 'remittance' ? 'transfer' : 'subscriber'),
        branch: 'الفرع الرئيسي',
        currency: 'YER',
        number: pageData.whatsapp ? pageData.whatsapp.replace(/^967/, '') : '',
        note: ''
      }]
    });
    store.saveLocalPage(pageData);
    renderWalletsEditor();
    renderLivePreview();
    showToast(`تمت إضافة ${cat.getWallet(walletId).name}`);
  }

  function openPickerModal() {
    const grid = $('walletPickerGrid');
    grid.innerHTML = cat.WALLETS.map(w => `
      <button type="button" class="picker-item" data-pick-wallet="${store.escapeHtml(w.id)}">
        ${cat.renderWalletIcon(w.id, 42)}
        <span>${store.escapeHtml(w.name)}</span>
      </button>
    `).join('');
    $('walletPickerModal').hidden = false;
  }

  function closePickerModal() {
    $('walletPickerModal').hidden = true;
  }

  function triggerDownload(dataUrl, filename) {
    const a = window.document.createElement('a');
    a.href = dataUrl;
    a.download = filename;
    window.document.body.appendChild(a);
    a.click();
    window.document.body.removeChild(a);
  }

  async function saveAll() {
    readIdentityInputsIntoState();
    $('pageSlug').value = pageData.slug;
    const btn = $('savePageBtn');
    btn.disabled = true;
    const prevText = btn.textContent;
    btn.textContent = 'جاري الحفظ...';
    try {
      const result = await store.saveMyPage(pageData);
      pageData = result.page;
      updateSyncUI(result.synced);
      renderLivePreview();
      if (!$('tabQr').hidden) renderQrTab();
      if (result.warning) {
        showNotice(result.warning, 'warn');
      } else {
        showNotice(result.message, 'success');
      }
      showToast(result.synced ? 'تم الحفظ والمزامنة السحابية' : 'تم حفظ الصفحة بنجاح');
    } finally {
      btn.disabled = false;
      btn.textContent = prevText;
    }
  }

  function updateSyncUI(isCloud) {
    const badge = $('syncStatusBadge');
    const loginBtn = $('cloudLoginBtn');
    const configured = Boolean(window.AlJahfaliCloud?.config?.isConfigured());
    if (isCloud || cloudUser) {
      badge.textContent = cloudUser?.email ? `مرتبط سحابياً (${cloudUser.email})` : 'مرتبط بحسابك السحابي';
      badge.classList.add('cloud');
      if (loginBtn) loginBtn.hidden = true;
    } else {
      badge.textContent = 'حفظ محلي فوري (جاهز للمشاركة)';
      badge.classList.remove('cloud');
      if (loginBtn) loginBtn.hidden = !configured;
    }
  }

  function bindEvents() {
    const menuBtn = $('whMenuToggle');
    const nav = $('whNav');
    if (menuBtn && nav) {
      menuBtn.addEventListener('click', () => {
        const open = nav.classList.toggle('open');
        menuBtn.setAttribute('aria-expanded', String(open));
      });
    }

    window.document.querySelectorAll('[data-dash-tab]').forEach(btn => {
      btn.addEventListener('click', () => switchTab(btn.getAttribute('data-dash-tab')));
    });

    window.document.querySelectorAll('[data-goto-tab]').forEach(btn => {
      btn.addEventListener('click', () => switchTab(btn.getAttribute('data-goto-tab')));
    });

    // Live updates on identity fields
    ['pageTitle', 'pageBeneficiary', 'pageSubtitle', 'pageSlug', 'pageWhatsapp', 'pageNotice', 'pageTheme', 'pageLayout'].forEach(id => {
      const el = $(id);
      if (!el) return;
      const evt = el.tagName === 'SELECT' ? 'change' : 'input';
      el.addEventListener(evt, () => {
        readIdentityInputsIntoState();
        store.saveLocalPage(pageData);
        renderLivePreview();
      });
    });

    $('savePageBtn').addEventListener('click', saveAll);

    const logoBtn = $('uploadLogoBtn');
    const logoInput = $('pageLogoInput');
    const removeLogoBtn = $('removeLogoBtn');
    if (logoBtn && logoInput) {
      logoBtn.addEventListener('click', () => logoInput.click());
      logoInput.addEventListener('change', async () => {
        const file = logoInput.files && logoInput.files[0];
        logoInput.value = '';
        if (!file) return;
        try {
          const dataUrl = await compressLogoFile(file);
          pageData.logo_url = dataUrl;
          store.saveLocalPage(pageData);
          renderLivePreview();
          showToast('تم رفع شعار المتجر بنجاح! اضغط حفظ لنشره');
        } catch (err) {
          showNotice(err.message || 'تعذر رفع الشعار.', 'warn');
        }
      });
    }
    if (removeLogoBtn) {
      removeLogoBtn.addEventListener('click', () => {
        pageData.logo_url = '';
        store.saveLocalPage(pageData);
        renderLivePreview();
        showToast('تم حذف الشعار');
      });
    }

    $('loadOfficialPresetBtn').addEventListener('click', () => {
      const preset = cat.createOfficialDemoPage();
      preset.id = pageData.id;
      preset.slug = pageData.slug || 'aljahfali';
      preset.is_demo = false;
      pageData = store.sanitizePage(preset);
      store.saveLocalPage(pageData);
      syncIdentityInputsFromState();
      renderWalletsEditor();
      renderLivePreview();
      showToast('تم تحميل نموذج الجحفلي الكامل بنجاح');
    });

    $('openWalletPickerBtn').addEventListener('click', openPickerModal);
    $('pickerModalClose').addEventListener('click', closePickerModal);
    $('walletPickerModal').addEventListener('click', e => {
      if (e.target.id === 'walletPickerModal') closePickerModal();
    });
    $('walletPickerGrid').addEventListener('click', e => {
      const btn = e.target.closest('[data-pick-wallet]');
      if (!btn) return;
      addWallet(btn.getAttribute('data-pick-wallet'));
      closePickerModal();
    });

    // Delegate wallet editor events
    const list = $('builderWalletsList');
    list.addEventListener('click', e => {
      const addAcc = e.target.closest('[data-add-account]');
      if (addAcc) {
        const idx = Number(addAcc.getAttribute('data-add-account'));
        pageData.wallets[idx].accounts.push({
          id: store.uid('acc'),
          type: 'point',
          branch: 'فرع جديد',
          currency: 'YER',
          number: '',
          note: ''
        });
        store.saveLocalPage(pageData);
        renderWalletsEditor();
        renderLivePreview();
        return;
      }

      const remAcc = e.target.closest('[data-remove-acc]');
      if (remAcc) {
        const [wIdx, aIdx] = remAcc.getAttribute('data-remove-acc').split(':').map(Number);
        if (pageData.wallets[wIdx].accounts.length > 1) {
          pageData.wallets[wIdx].accounts.splice(aIdx, 1);
          store.saveLocalPage(pageData);
          renderWalletsEditor();
          renderLivePreview();
        }
        return;
      }

      const delW = e.target.closest('[data-delete-wallet]');
      if (delW) {
        const idx = Number(delW.getAttribute('data-delete-wallet'));
        pageData.wallets.splice(idx, 1);
        store.saveLocalPage(pageData);
        renderWalletsEditor();
        renderLivePreview();
        return;
      }

      const moveW = e.target.closest('[data-move-wallet]');
      if (moveW) {
        const [idx, dir] = moveW.getAttribute('data-move-wallet').split(':').map(Number);
        const target = idx + dir;
        if (target >= 0 && target < pageData.wallets.length) {
          const item = pageData.wallets.splice(idx, 1)[0];
          pageData.wallets.splice(target, 0, item);
          store.saveLocalPage(pageData);
          renderWalletsEditor();
          renderLivePreview();
        }
      }
    });

    list.addEventListener('change', e => {
      const toggle = e.target.closest('[data-toggle-wallet]');
      if (toggle) {
        const idx = Number(toggle.getAttribute('data-toggle-wallet'));
        pageData.wallets[idx].enabled = toggle.checked;
        store.saveLocalPage(pageData);
        renderLivePreview();
        return;
      }
      const fieldEl = e.target.closest('[data-acc-field]');
      if (fieldEl) {
        const row = fieldEl.closest('.account-row');
        const wIdx = Number(row.getAttribute('data-wallet-idx'));
        const aIdx = Number(row.getAttribute('data-acc-idx'));
        const key = fieldEl.getAttribute('data-acc-field');
        pageData.wallets[wIdx].accounts[aIdx][key] = fieldEl.value;
        store.saveLocalPage(pageData);
        renderLivePreview();
      }
    });

    list.addEventListener('input', e => {
      const benefEl = e.target.closest('[data-wallet-beneficiary]');
      if (benefEl) {
        const idx = Number(benefEl.getAttribute('data-wallet-beneficiary'));
        pageData.wallets[idx].beneficiary = benefEl.value.trim().slice(0, 80);
        store.saveLocalPage(pageData);
        renderLivePreview();
        return;
      }
      const fieldEl = e.target.closest('[data-acc-field]');
      if (fieldEl) {
        const row = fieldEl.closest('.account-row');
        const wIdx = Number(row.getAttribute('data-wallet-idx'));
        const aIdx = Number(row.getAttribute('data-acc-idx'));
        const key = fieldEl.getAttribute('data-acc-field');
        pageData.wallets[wIdx].accounts[aIdx][key] = key === 'number'
          ? store.sanitizeNumber(fieldEl.value)
          : fieldEl.value.slice(0, 140);
        store.saveLocalPage(pageData);
        renderLivePreview();
      }
    });

    $('copyShareUrlBtn').addEventListener('click', async () => {
      const url = $('shareUrlInput').value;
      await store.copyText(url);
      showToast('تم نسخ رابط صفحتك بنجاح');
    });

    $('dashDownloadPosterBtn').addEventListener('click', () => {
      const url = safeQrUrl(store.buildShareUrl(pageData, Boolean(cloudUser && pageData.id)));
      const names = pageData.wallets.filter(w => w.enabled !== false && w.accounts.some(a => a.number)).map(w => cat.getWallet(w.wallet_id).name);
      const png = qr.renderPosterDataURL({
        title: pageData.title,
        subtitle: pageData.subtitle,
        url,
        walletNames: names,
        notice: pageData.notice
      });
      triggerDownload(png, `aljahfali-poster-${pageData.slug}.png`);
      showToast('تم تحميل بطاقة الطباعة PNG');
    });

    $('dashDownloadQrOnlyBtn').addEventListener('click', () => {
      const url = safeQrUrl(store.buildShareUrl(pageData, Boolean(cloudUser && pageData.id)));
      const png = qr.renderQRImageDataURL(url, 800, '#064e83');
      triggerDownload(png, `aljahfali-qr-${pageData.slug}.png`);
      showToast('تم تحميل صورة باركود QR');
    });

    $('dashPrintPosterBtn').addEventListener('click', () => {
      window.print();
    });

    $('refreshStatsBtn').addEventListener('click', renderStatsTab);

    window.document.addEventListener('keydown', e => {
      if (e.key === 'Escape') closePickerModal();
    });
  }

  async function init() {
    store.initTheme('light');
    bindEvents();

    const loaded = await store.loadMyPage();
    pageData = loaded.page;
    cloudUser = loaded.user;

    updateSyncUI(loaded.source === 'cloud');
    syncIdentityInputsFromState();
    renderWalletsEditor();
    renderLivePreview();

    // Handle deep-link ?add=<wallet_id> from directory page
    const params = new URLSearchParams(window.location.search);
    const addId = params.get('add');
    if (addId && cat.WALLET_MAP[addId]) {
      addWallet(addId);
      switchTab('wallets');
      try { window.history.replaceState(null, '', 'wallets-dashboard.html'); } catch (_) {}
    }
  }

  if (window.document.readyState === 'loading') {
    window.document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})(window);

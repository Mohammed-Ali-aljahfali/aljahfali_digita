/* Descriptive Subscriptions Catalog & Details Controller — Static, Price-Free, WhatsApp-First */
(function () {
  'use strict';

  const core = window.StoreCore;
  const $ = id => document.getElementById(id);

  if (!core) {
    const notice = $('catalogNotice');
    if (notice) notice.textContent = 'تعذر تحميل البيانات حالياً. يرجى تحديث الصفحة أو التواصل عبر واتساب.';
    document.querySelectorAll('[aria-busy="true"]').forEach(el => el.setAttribute('aria-busy', 'false'));
    return;
  }

  const esc = value => core.escapeHTML(String(value ?? ''));
  const safe = (value, fallback = '') => core.safeURL(value, fallback);
  const safeColor = (value, fallback = '#0070F0') => core.safeHexColor(value, fallback);
  const normalize = text => core.normalizeArabicSearch(text);

  const categoryLabels = {
    ai: 'الذكاء الاصطناعي',
    design: 'التصميم والمونتاج',
    entertainment: 'الترفيه',
    productivity: 'الإنتاجية والتعليم',
    microsoft: 'مايكروسوفت',
    security: 'الحماية والأمان'
  };

  const categoryOrder = ['ai', 'design', 'productivity', 'microsoft', 'entertainment', 'security'];

  const icons = {
    check: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m5 12 4 4L19 6"/></svg>',
    shield: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/><path d="m9 12 2 2 4-4"/></svg>',
    whatsapp: '<svg viewBox="0 0 448 512" aria-hidden="true"><path d="M380.9 97.1C339 55.1 283.2 32 223.9 32c-122.4 0-222 99.6-222 222 0 39.1 10.2 77.3 29.6 111L0 480l117.7-30.9c32.4 17.7 68.9 27 106.1 27h.1c122.3 0 224.1-99.6 224.1-222 0-59.3-25.2-115-67.1-157zm-157 341.6c-33.2 0-65.7-8.9-94-25.7l-6.7-4-69.8 18.3L72 359.2l-4.4-7c-18.5-29.4-28.2-63.3-28.2-98.2 0-101.7 82.8-184.5 184.6-184.5 49.3 0 95.6 19.2 130.4 54.1 34.8 34.9 56.2 81.2 56.1 130.5 0 101.8-84.9 184.6-186.6 184.6zm101.2-138.2c-5.5-2.8-32.8-16.2-37.9-18-5.1-1.9-8.8-2.8-12.5 2.8-3.7 5.6-14.3 18-17.6 21.8-3.2 3.7-6.5 4.2-12 1.4-32.6-16.3-54-29.1-75.5-66-5.7-9.8 5.7-9.1 16.3-30.3 1.8-3.7 .9-6.9-.5-9.7-1.4-2.8-12.5-30.1-17.1-41.2-4.5-10.8-9.1-9.3-12.5-9.5-3.2-.2-6.9-.2-10.6-.2-3.7 0-9.7 1.4-14.8 6.9-5.1 5.6-19.4 19-19.4 46.3 0 27.3 19.9 53.7 22.6 57.4 2.8 3.7 39.1 59.7 94.8 83.8 35.2 15.2 49 16.5 66.6 13.9 10.7-1.6 32.8-13.4 37.4-26.4 4.6-13 4.6-24.1 3.2-26.4-1.3-2.5-5-3.9-10.5-6.6z"/></svg>'
  };

  const page = document.body.dataset.storePage || 'catalog';
  const params = new URLSearchParams(location.search);

  const state = {
    products: [],
    category: 'all',
    shown: 12
  };

  function productUrl(id) {
    return 'product.html?id=' + encodeURIComponent(String(id || ''));
  }

  function absoluteProductUrl(id) {
    const base = window.ALJAHFALI_CONFIG?.siteUrl || 'https://aljahfalidigital.com';
    return base.replace(/\/$/, '') + '/' + productUrl(id);
  }

  function activationLabel(product) {
    return product?.activation_type || product?.modal_data?.account_type || '';
  }

  function whatsappPackageLink(product) {
    const lines = [
      'مرحباً فريق الجحفلي للحلول الرقمية، أرغب في الاستفسار وطلب الباقة التالية:',
      '• الباقة: ' + (product.title || product.brand_label || ''),
      product.duration ? '• المدة: ' + product.duration : '',
      '• الرابط: ' + absoluteProductUrl(product.id)
    ].filter(Boolean);
    return core.whatsappURL(lines.join('\n'));
  }

  function stringList(value) {
    if (Array.isArray(value)) return value.filter(item => typeof item === 'string' && item.trim());
    if (typeof value === 'string' && value.trim()) return [value];
    return [];
  }

  /* ==================== Dual-Track Ticker Marquee ==================== */
  function initSubscriptionsMarquee() {
    const top = $('subMarqueeTop');
    const bottom = $('subMarqueeBottom');
    const viewport = $('subMarqueeViewport');
    if (!top || !bottom || !viewport || !state.products.length) return;

    const mid = Math.ceil(state.products.length / 2);
    const firstHalf = state.products.slice(0, mid);
    const secondHalf = state.products.slice(mid);

    function tileHtml(product) {
      const accent = safeColor(product.brand_color, '#0070F0');
      const iconSrc = safe(product.icon, 'assets/logo.png');
      const catText = categoryLabels[product.category] || 'اشتراك رقمي';
      const label = product.brand_label || product.title || '';
      return `<a class="sub-ticker-tile" href="${productUrl(product.id)}" draggable="false" style="--tile-accent:${esc(accent)}">
        <span class="sub-ticker-icon"><img src="${esc(iconSrc)}" width="26" height="26" alt="" loading="lazy"></span>
        <span class="sub-ticker-info">
          <strong>${esc(label)}</strong>
          <span>${esc(catText)}</span>
        </span>
      </a>`;
    }

    top.innerHTML = firstHalf.concat(firstHalf).map(tileHtml).join('');
    bottom.innerHTML = secondHalf.concat(secondHalf).map(tileHtml).join('');

    const countEl = $('marqueeTotalCount');
    if (countEl) countEl.textContent = String(state.products.length);

    let isDown = false;
    let startX = 0;
    let startScroll = 0;
    let dragged = false;

    viewport.addEventListener('pointerdown', event => {
      isDown = true;
      dragged = false;
      startX = event.clientX;
      startScroll = viewport.scrollLeft;
      viewport.classList.add('dragging');
    });

    viewport.addEventListener('pointermove', event => {
      if (!isDown) return;
      const dx = event.clientX - startX;
      if (Math.abs(dx) > 6) dragged = true;
      viewport.scrollLeft = startScroll - dx;
    });

    const endDrag = () => {
      isDown = false;
      viewport.classList.remove('dragging');
    };

    viewport.addEventListener('pointerup', endDrag);
    viewport.addEventListener('pointerleave', endDrag);
    viewport.addEventListener('pointercancel', endDrag);
    viewport.addEventListener('click', event => {
      if (dragged) event.preventDefault();
    });
  }

  /* ==================== Catalog Rendering ==================== */
  function buildFilters() {
    const list = $('categoryList');
    if (!list) return;

    const counts = new Map();
    state.products.forEach(p => {
      const cat = p.category || 'other';
      counts.set(cat, (counts.get(cat) || 0) + 1);
    });

    const sortedCategories = [...counts.keys()].sort((a, b) => {
      const ia = categoryOrder.indexOf(a);
      const ib = categoryOrder.indexOf(b);
      return (ia === -1 ? 99 : ia) - (ib === -1 ? 99 : ib);
    });

    if (state.category !== 'all' && !counts.has(state.category)) {
      state.category = 'all';
    }

    list.innerHTML =
      `<button class="category-button" type="button" data-category="all" aria-pressed="${state.category === 'all'}">جميع الباقات<span class="count">${state.products.length}</span></button>` +
      sortedCategories.map(id =>
        `<button class="category-button" type="button" data-category="${esc(id)}" aria-pressed="${state.category === id}">${esc(categoryLabels[id] || id)}<span class="count">${counts.get(id)}</span></button>`
      ).join('');

    const durations = [...new Set(state.products.map(p => p.duration).filter(Boolean))];
    const activations = [...new Set(state.products.map(activationLabel).filter(Boolean))];

    const populateSelect = (id, values, placeholder) => {
      const select = $(id);
      if (!select) return;
      const current = select.value;
      select.innerHTML = `<option value="">${esc(placeholder)}</option>` +
        values.map(v => `<option value="${esc(v)}">${esc(v)}</option>`).join('');
      if (values.includes(current)) select.value = current;
    };

    populateSelect('durationFilter', durations, 'كل المدد');
    populateSelect('activationFilter', activations, 'كل أنواع التفعيل');
  }

  function filteredProducts() {
    const query = normalize($('searchInput')?.value || '');
    const duration = $('durationFilter')?.value || '';
    const method = $('activationFilter')?.value || '';

    const filtered = state.products.filter(product => {
      if (state.category !== 'all' && (product.category || 'other') !== state.category) return false;
      if (duration && product.duration !== duration) return false;
      if (method && activationLabel(product) !== method) return false;
      if (query) {
        const haystack = normalize([
          product.title,
          product.raw_name,
          product.service_name,
          product.service_key,
          product.brand_label,
          product.card_desc,
          categoryLabels[product.category] || ''
        ].join(' '));
        if (!haystack.includes(query)) return false;
      }
      return true;
    });

    const sort = $('sortProducts')?.value || 'default';
    if (sort === 'name-asc') {
      filtered.sort((a, b) => String(a.brand_label || a.title).localeCompare(String(b.brand_label || b.title), 'ar'));
    } else if (sort === 'category') {
      filtered.sort((a, b) => {
        const ia = categoryOrder.indexOf(a.category || '');
        const ib = categoryOrder.indexOf(b.category || '');
        return (ia === -1 ? 99 : ia) - (ib === -1 ? 99 : ib);
      });
    }

    return filtered;
  }

  function productCard(product) {
    const accent = safeColor(product.brand_color, '#0070F0');
    const iconSrc = safe(product.icon, 'assets/logo.png');
    const act = activationLabel(product);
    const features = stringList(product.modal_data?.features).slice(0, 2);
    const waHref = whatsappPackageLink(product);
    const catName = categoryLabels[product.category] || product.service_name || '';

    return `<article class="product-card" style="--brand-accent:${esc(accent)}">
      <div class="card-top">
        <div class="product-logo-wrap">
          <img class="product-logo" src="${esc(iconSrc)}" width="34" height="34" alt="شعار ${esc(product.brand_label || product.title)}" loading="lazy">
        </div>
        <span class="availability">${icons.shield}<span>${product.is_guaranteed !== false ? 'ضمان كامل' : 'متاح للطلب'}</span></span>
      </div>
      <div class="service-label">${esc(catName)}</div>
      <h3><a href="${productUrl(product.id)}">${esc(product.title || product.brand_label)}</a></h3>
      <p class="card-description">${esc(product.card_desc || product.modal_data?.raw_description_ar || '')}</p>
      <div class="card-meta">
        ${product.duration ? `<span>${esc(product.duration)}</span>` : ''}
        ${act ? `<span title="${esc(act)}">${esc(act)}</span>` : ''}
      </div>
      ${features.length ? `<ul class="card-highlights">${features.map(item => `<li>${icons.check}<span>${esc(item)}</span></li>`).join('')}</ul>` : ''}
      <div class="card-footer">
        <p class="card-inquiry-note">للاستفسار عن الباقة وطلب التفعيل الفوري:</p>
        <div class="card-actions">
          <a class="btn btn-whatsapp" href="${esc(waHref)}" target="_blank" rel="noopener noreferrer">${icons.whatsapp}<span>اطلب عبر واتساب</span></a>
          <a class="btn btn-secondary btn-details" href="${productUrl(product.id)}">التفاصيل</a>
        </div>
      </div>
    </article>`;
  }

  function renderCatalog() {
    const grid = $('productsGrid');
    if (!grid) return;

    const products = filteredProducts();
    grid.setAttribute('aria-busy', 'false');

    const countEl = $('resultsCount');
    if (countEl) {
      countEl.textContent = products.length === state.products.length
        ? `عرض ${products.length} باقة رقمية متاحة للطلب عبر واتساب`
        : `تم العثور على ${products.length} باقة مطابقة`;
    }

    const clearBtn = $('searchClear');
    if (clearBtn) clearBtn.hidden = !($('searchInput')?.value || '').trim();

    if (!products.length) {
      grid.innerHTML = `<div class="state-box">
        <h3>لم نجد باقة مطابقة لبحثك</h3>
        <p>جرّب البحث باسم منصة آخر أو امسح عوامل التصفية، أو تواصل معنا مباشرة عبر واتساب لطلب أي باقة تحتاجها.</p>
        <div class="hero-actions" style="justify-content:center">
          <button type="button" class="btn btn-secondary" data-action="reset-filters">مسح عوامل التصفية</button>
          <a class="btn btn-whatsapp" href="${esc(core.whatsappURL('مرحباً، أرغب في الاستفسار عن باقة اشتراك رقمي.'))}" target="_blank" rel="noopener noreferrer">${icons.whatsapp}<span>استفسر عبر واتساب</span></a>
        </div>
      </div>`;
    } else {
      grid.innerHTML = products.slice(0, state.shown).map(productCard).join('');
    }

    const loadMoreWrap = $('loadMoreWrap');
    const loadMoreBtn = $('loadMore');
    if (loadMoreWrap && loadMoreBtn) {
      const remaining = Math.max(0, products.length - state.shown);
      loadMoreWrap.hidden = remaining === 0;
      loadMoreBtn.textContent = `عرض المزيد من الباقات (${remaining})`;
    }
  }

  function resetFilters() {
    state.category = 'all';
    state.shown = 12;
    ['searchInput', 'durationFilter', 'activationFilter'].forEach(id => {
      if ($(id)) $(id).value = '';
    });
    if ($('sortProducts')) $('sortProducts').value = 'default';
    buildFilters();
    renderCatalog();
  }

  /* ==================== Product Details Rendering ==================== */
  function renderChecklistSection(title, values) {
    const items = stringList(values);
    if (!items.length) return '';
    return `<section class="panel detail-section">
      <h2>${esc(title)}</h2>
      <ul class="feature-checklist">${items.map(text => `<li>${icons.check}<span>${esc(text)}</span></li>`).join('')}</ul>
    </section>`;
  }

  function renderActivationSteps(steps) {
    if (!Array.isArray(steps) || !steps.length) return '';
    return `<section class="panel detail-section">
      <h2>خطوات التفعيل بعد الاستلام</h2>
      <ol class="steps-ordered">${steps.map(step => {
        const text = typeof step === 'string' ? step : (step?.text || step?.description || step?.title || '');
        return text ? `<li class="activation-step"><span>${esc(text)}</span></li>` : '';
      }).join('')}</ol>
    </section>`;
  }

  function renderProduct() {
    const container = $('productContent');
    if (!container) return;

    const id = params.get('id');
    const product = state.products.find(p => String(p.id) === String(id));
    container.setAttribute('aria-busy', 'false');

    if (!product) {
      container.innerHTML = `<div class="state-box">
        <h1 class="page-title">الباقة غير موجودة</h1>
        <p>قد يكون الرابط غير صحيح. يمكنك تصفح جميع الباقات المتوفرة أو التواصل معنا مباشرة عبر واتساب.</p>
        <div class="hero-actions" style="justify-content:center">
          <a class="btn" href="subscriptions.html">تصفح جميع الباقات</a>
          <a class="btn btn-whatsapp" href="${esc(core.whatsappURL('مرحباً، أود الاستفسار عن باقات الاشتراكات الرقمية.'))}" target="_blank" rel="noopener noreferrer">${icons.whatsapp}<span>تواصل عبر واتساب</span></a>
        </div>
      </div>`;
      return;
    }

    const m = product.modal_data || {};
    const accent = safeColor(product.brand_color, '#0070F0');
    const iconSrc = safe(product.icon, 'assets/logo.png');
    const waHref = whatsappPackageLink(product);
    const act = activationLabel(product) || 'حسب الباقة المختارة';
    const warranty = product.warranty_policy || product.warranty_text || 'ضمان كامل طوال مدة الاشتراك مع دعم فني مباشر.';
    const pageUrl = absoluteProductUrl(product.id);

    if ($('productBreadcrumb')) $('productBreadcrumb').textContent = product.brand_label || product.title;
    document.title = `${product.title} | الجحفلي للحلول الرقمية`;

    const setAttr = (selector, attr, val) => {
      const node = document.querySelector(selector);
      if (node) node.setAttribute(attr, val);
    };
    setAttr('link[rel="canonical"]', 'href', pageUrl);
    setAttr('meta[property="og:url"]', 'content', pageUrl);
    setAttr('meta[property="og:title"]', 'content', document.title);
    setAttr('meta[name="description"]', 'content', product.card_desc || product.title);
    setAttr('meta[property="og:description"]', 'content', product.card_desc || product.title);
    setAttr('meta[property="og:image"]', 'content', new URL(iconSrc, 'https://aljahfalidigital.com/').href);

    container.innerHTML = `<div class="product-layout">
      <div class="product-details">
        <section class="panel product-hero-panel" style="--brand-accent:${esc(accent)}">
          <div class="product-summary">
            <div class="product-logo-wrap">
              <img class="product-logo" src="${esc(iconSrc)}" width="50" height="50" alt="شعار ${esc(product.brand_label || product.title)}">
            </div>
            <div>
              <span class="eyebrow">${esc(categoryLabels[product.category] || product.service_name || 'اشتراك رقمي')}</span>
              <h1>${esc(product.title)}</h1>
              <div class="card-meta" style="margin-bottom:0">
                <span class="availability">${icons.shield}<span>${product.is_guaranteed !== false ? 'ضمان كامل' : 'متاح للطلب'}</span></span>
                ${product.duration ? `<span>${esc(product.duration)}</span>` : ''}
                ${act ? `<span>${esc(act)}</span>` : ''}
              </div>
            </div>
          </div>
          <div class="product-description">${esc(m.raw_description_ar || product.card_desc || '')}</div>
        </section>

        ${renderChecklistSection('مميزات الباقة', m.features)}

        <section class="panel detail-section">
          <h2>تفاصيل التفعيل والضمان</h2>
          <dl class="detail-grid">
            <div><dt>نوع التفعيل</dt><dd>${esc(m.activation_methods || act)}</dd></div>
            <div><dt>طريقة الطلب والتسليم</dt><dd>تواصل وطلب مباشر عبر واتساب وتفعيل سريع لحسابك.</dd></div>
            <div><dt>مدة الباقة</dt><dd>${esc(product.duration || 'حسب الاتفاق عبر واتساب')}</dd></div>
            <div><dt>الضمان والدعم</dt><dd>${esc(warranty)}</dd></div>
          </dl>
        </section>

        ${renderChecklistSection('الأجهزة والمنصات المدعومة', m.where_to_use)}
        ${renderChecklistSection('أبرز الاستخدامات', m.how_to_use)}
        ${renderActivationSteps(m.step_by_step_activation)}
      </div>

      <aside class="panel inquiry-panel" aria-label="طلب الباقة عبر واتساب">
        <span class="inquiry-badge">${icons.shield}<span>متاح للطلب والاستفسار</span></span>
        <h2 class="panel-title">اطلب هذه الباقة الآن</h2>
        <p class="small muted">للحصول على تفاصيل الباقة والتفعيل الفوري، تواصل معنا مباشرة عبر واتساب وسيتم خدمتك فوراً.</p>

        <div class="inquiry-specs">
          <div class="inquiry-spec-row"><span>المنصة</span><strong>${esc(product.brand_label || product.service_name || '')}</strong></div>
          <div class="inquiry-spec-row"><span>المدة</span><strong>${esc(product.duration || 'حسب الباقة')}</strong></div>
          <div class="inquiry-spec-row"><span>نوع التفعيل</span><strong>${esc(act)}</strong></div>
          <div class="inquiry-spec-row"><span>الضمان</span><strong>${esc(product.warranty_text || 'ضمان كامل طوال المدة')}</strong></div>
        </div>

        <a class="btn btn-whatsapp btn-block" id="productWhatsappBtn" href="${esc(waHref)}" target="_blank" rel="noopener noreferrer">${icons.whatsapp}<span>اطلب الباقة عبر واتساب</span></a>
        <a class="btn btn-secondary btn-block" href="subscriptions.html">تصفح باقي الباقات</a>
        <p class="delivery-note">خدمة العملاء عبر واتساب: <strong><bdi>782611415</bdi></strong><br>رد سريع وتفعيل مضمون بإشراف مباشر من الجحفلي للحلول الرقمية.</p>
        <p class="small space-top"><a href="policy.html?slug=warranty">سياسة الضمان</a> · <a href="policy.html?slug=terms">شروط الاستخدام</a></p>
      </aside>
    </div>`;

    const related = state.products
      .filter(p => p.id !== product.id && (p.category === product.category || p.service_key === product.service_key))
      .slice(0, 3);
    if ($('relatedSection') && $('relatedGrid')) {
      $('relatedSection').hidden = !related.length;
      $('relatedGrid').innerHTML = related.map(productCard).join('');
    }

    // Descriptive Schema.org Service metadata — strictly without prices/offers
    let structured = $('productStructuredData');
    if (!structured) {
      structured = document.createElement('script');
      structured.id = 'productStructuredData';
      structured.type = 'application/ld+json';
      document.head.appendChild(structured);
    }
    const schema = {
      '@context': 'https://schema.org',
      '@type': 'Service',
      name: product.title,
      description: product.card_desc || product.title,
      provider: {
        '@type': 'Organization',
        name: 'الجحفلي للحلول الرقمية',
        url: 'https://aljahfalidigital.com/'
      },
      url: pageUrl
    };
    structured.textContent = JSON.stringify(schema).replace(/</g, '\\u003c');
  }

  function installEvents() {
    $('menuToggle')?.addEventListener('click', () => {
      const open = $('storeNav')?.classList.toggle('open');
      $('menuToggle')?.setAttribute('aria-expanded', String(Boolean(open)));
    });

    $('storeNav')?.querySelectorAll('a').forEach(link => {
      link.addEventListener('click', () => {
        $('storeNav')?.classList.remove('open');
        $('menuToggle')?.setAttribute('aria-expanded', 'false');
      });
    });

    $('filtersToggle')?.addEventListener('click', () => {
      const panel = $('filtersPanel');
      if (!panel) return;
      panel.hidden = !panel.hidden;
      $('filtersToggle').setAttribute('aria-expanded', String(!panel.hidden));
    });

    $('searchInput')?.addEventListener('input', () => {
      state.shown = 12;
      renderCatalog();
    });

    $('searchClear')?.addEventListener('click', () => {
      if ($('searchInput')) {
        $('searchInput').value = '';
        $('searchInput').focus();
      }
      state.shown = 12;
      renderCatalog();
    });

    ['durationFilter', 'activationFilter', 'sortProducts'].forEach(id => {
      $(id)?.addEventListener('change', () => {
        state.shown = 12;
        renderCatalog();
      });
    });

    $('resetFilters')?.addEventListener('click', resetFilters);

    $('loadMore')?.addEventListener('click', () => {
      state.shown += 12;
      renderCatalog();
    });

    document.addEventListener('click', event => {
      const catBtn = event.target.closest('[data-category]');
      if (catBtn) {
        state.category = catBtn.dataset.category || 'all';
        state.shown = 12;
        buildFilters();
        renderCatalog();
        return;
      }
      const actionBtn = event.target.closest('[data-action="reset-filters"]');
      if (actionBtn) {
        resetFilters();
      }
    });
  }

  function init() {
    state.products = Array.isArray(window.PRODUCTS_CATALOG)
      ? window.PRODUCTS_CATALOG.filter(p => p && typeof p.id === 'string' && p.is_active !== false)
      : [];

    const initialCat = params.get('category');
    if (initialCat && categoryLabels[initialCat]) {
      state.category = initialCat;
    }

    installEvents();

    if (page === 'catalog') {
      const totalStat = $('heroTotalPackages');
      if (totalStat) totalStat.textContent = `+${state.products.length}`;
      initSubscriptionsMarquee();
      buildFilters();
      renderCatalog();
    } else if (page === 'product') {
      renderProduct();
    }
  }

  init();
})();

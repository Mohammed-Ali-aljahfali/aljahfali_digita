/* Customer assistant widget — icon-only floating launcher, 100% local & database-free. */
(function () {
  'use strict';

  if (document.getElementById('storeAssistant') || window.ALJAHFALI_CONFIG?.assistant?.enabled === false) return;

  const config = window.ALJAHFALI_CONFIG || {};
  const MAX_MESSAGE = 1000;
  const publicHistory = [];
  let lastFocused = null;

  const allowedPages = new Set([
    'index.html',
    'about.html',
    'pricing.html',
    'contact.html',
    'subscriptions.html',
    'product.html',
    'policy.html',
    'terms.html',
    'privacy.html',
    'refund.html',
    'warranty.html',
    'payment-delivery.html',
    'assistant-help.html'
  ]);

  function el(tag, className, text, attributes) {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (text) node.textContent = text;
    Object.entries(attributes || {}).forEach(([key, value]) => node.setAttribute(key, value));
    return node;
  }

  function icon(kind) {
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.setAttribute('viewBox', '0 0 24 24');
    svg.setAttribute('aria-hidden', 'true');
    svg.setAttribute('focusable', 'false');
    const path = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    const paths = {
      close: 'm6 6 12 12M6 18 18 6',
      send: 'm21 3-7 18-4-7-7-4 18-7ZM10 14 21 3',
      spark: 'm12 3 2.3 6.2L20.5 11.5l-6.2 2.3L12 20l-2.3-6.2L3.5 11.5l6.2-2.3L12 3ZM19.5 3v3.5M17.75 4.75h3.5',
      whatsapp: 'M21 11.5a8.38 8.38 0 0 1-.9 3.8 8.5 8.5 0 0 1-7.6 4.7 8.38 8.38 0 0 1-3.8-.9L3 21l1.9-5.7a8.38 8.38 0 0 1-.9-3.8 8.5 8.5 0 0 1 4.7-7.6 8.38 8.38 0 0 1 3.8-.9h.5a8.48 8.48 0 0 1 8 8v.5z',
      grid: 'M4 4h6v6H4V4Zm10 0h6v6h-6V4ZM4 14h6v6H4v-6Zm10 0h6v6h-6v-6Z',
      code: 'm16 18 6-6-6-6M8 6l-6 6 6 6',
      reset: 'M4 10a8 8 0 1 1 1 7M4 4v6h6',
      support: 'M4 13v-2a8 8 0 0 1 16 0v2M4 12H2v6h4v-6H4Zm16 0h2v6h-4v-6h2Zm0 6c0 3-4 3-7 3'
    };
    path.setAttribute('d', paths[kind] || paths.spark);
    svg.append(path);
    return svg;
  }

  function safeSourceURL(value) {
    if (typeof value !== 'string' || value.length > 600) return null;
    try {
      const url = new URL(value, location.href);
      if (url.username || url.password || !['https:', 'http:'].includes(url.protocol)) return null;
      if (url.origin !== location.origin && !['https://aljahfalidigital.com', 'https://www.aljahfalidigital.com'].includes(url.origin)) return null;
      const path = url.pathname.replace(/^\//, '') || 'index.html';
      if (!allowedPages.has(path)) return null;
      if (url.hash && !/^#[a-zA-Z0-9_-]{1,80}$/.test(url.hash)) return null;
      for (const [key, val] of url.searchParams) {
        if (path === 'product.html' && key === 'id' && /^[a-zA-Z0-9_-]{1,120}$/.test(val)) continue;
        if (path === 'policy.html' && key === 'slug' && ['terms', 'privacy', 'refunds', 'warranty', 'payment-delivery'].includes(val)) continue;
        return null;
      }
      return url.href;
    } catch {
      return null;
    }
  }

  function context() {
    const page = location.pathname.split('/').pop() || 'index.html';
    const productId = page === 'product.html' ? new URLSearchParams(location.search).get('id') : null;
    return {
      page: allowedPages.has(page) ? page : 'index.html',
      ...(productId && /^[a-zA-Z0-9_-]{1,120}$/.test(productId) ? { productId } : {})
    };
  }

  const phone = /^\d{8,15}$/.test(String(config.supportPhone || '')) ? config.supportPhone : '967782611415';

  // Root container + icon-only floating launch button (zero visible text)
  const root = el('section', 'store-assistant', '', {
    id: 'storeAssistant',
    dir: 'rtl',
    'aria-label': 'المساعد الذكي'
  });

  const dock = document.querySelector('.floating-actions');
  const launch = el('button', dock ? 'floating-btn sa-launch sa-launch-docked' : 'sa-launch', '', {
    type: 'button',
    'aria-label': 'فتح مساعد الجحفلي',
    title: 'مساعد الجحفلي الذكي',
    'aria-haspopup': 'dialog',
    'aria-expanded': 'false',
    'aria-controls': 'assistantDialog'
  });
  const launchMark = el('span', 'sa-launch-mark');
  launchMark.append(icon('spark'));
  launch.append(launchMark);

  const dialog = el('dialog', 'sa-panel', '', {
    id: 'assistantDialog',
    'aria-labelledby': 'assistantTitle',
    'aria-describedby': 'assistantDescription',
    'aria-modal': 'true'
  });

  const header = el('header', 'sa-header');
  const mark = el('span', 'sa-mark');
  mark.append(icon('spark'));
  const heading = el('div', 'sa-heading');
  heading.append(el('h2', '', 'مساعد الجحفلي', { id: 'assistantTitle' }));
  heading.append(el('span', 'sa-mode', 'دليل ذكي للباقات والخدمات'));
  const close = el('button', 'sa-icon-button', '', { type: 'button', 'aria-label': 'إغلاق المساعد' });
  close.append(icon('close'));
  header.append(mark, heading, close);

  const description = el('p', 'sa-visually-hidden', 'مساعد الجحفلي للإجابة الفورية عن باقات الاشتراكات الرقمية والخدمات البرمجية دون حفظ أي بيانات.', {
    id: 'assistantDescription'
  });

  const log = el('div', 'sa-messages', '', {
    role: 'log',
    'aria-live': 'polite',
    'aria-relevant': 'additions',
    'aria-label': 'المحادثة',
    tabindex: '0'
  });

  const quick = el('div', 'sa-quick', '', { 'aria-label': 'أسئلة مقترحة' });
  const quickPrompts = [
    ['تصفح الباقات', 'ما هي باقات الاشتراكات المتوفرة لديكم؟', 'grid', 'اكتشف أشهر المنصات'],
    ['طريقة الطلب', 'كيف أطلب باقة اشتراك عبر واتساب؟', 'whatsapp', 'تواصل سريع ومباشر'],
    ['خدماتنا البرمجية', 'ما الخدمات البرمجية وتصميم المواقع التي تقدمونها؟', 'code', 'مواقع، تطبيقات، وبوتات'],
    ['التواصل والدعم', 'كيف أتواصل مع فريق الجحفلي؟', 'support', 'واتساب وتليجرام مباشر']
  ];

  quickPrompts.forEach(([title, message, symbol, caption]) => {
    const button = el('button', 'sa-chip', '', { type: 'button', 'aria-label': title });
    const badge = el('span', 'sa-chip-icon');
    badge.append(icon(symbol));
    button.append(badge, el('strong', '', title), el('span', 'sa-chip-caption', caption));
    button.addEventListener('click', () => submit(message));
    quick.append(button);
  });

  const status = el('p', 'sa-status', '', { role: 'status', 'aria-live': 'polite' });
  const controls = el('div', 'sa-request-controls');
  controls.append(status);

  const form = el('form', 'sa-form');
  const inputLabel = el('label', 'sa-visually-hidden', 'اكتب سؤالك للمساعد', { for: 'assistantInput' });
  const input = el('textarea', 'sa-input', '', {
    id: 'assistantInput',
    name: 'message',
    rows: '1',
    maxlength: String(MAX_MESSAGE),
    placeholder: 'اسأل عن أي باقة اشتراك أو خدمة…',
    'aria-describedby': 'assistantPrivacy',
    required: ''
  });
  const send = el('button', 'sa-send', '', { type: 'submit', 'aria-label': 'إرسال السؤال' });
  send.append(icon('send'));
  form.append(inputLabel, input, send);

  const privacy = el('p', 'sa-privacy', 'يعمل المساعد محلياً داخل متصفحك بخصوصية تامة دون حفظ أي بيانات أو قواعد بيانات.', {
    id: 'assistantPrivacy'
  });

  const footer = el('footer', 'sa-footer');
  const support = el('a', 'sa-support', '', {
    href: 'https://wa.me/' + phone,
    target: '_blank',
    rel: 'noopener noreferrer'
  });
  support.append(icon('whatsapp'), el('span', '', 'تحدث عبر واتساب'));
  const clear = el('button', 'sa-text-button', 'محادثة جديدة', { type: 'button' });
  clear.prepend(icon('reset'));
  const help = el('a', 'sa-help', 'عن المساعد والخصوصية', { href: 'assistant-help.html' });
  footer.append(support, clear, help);

  dialog.append(header, description, log, controls, form, privacy, footer);
  if (dock) {
    dock.append(launch);
    root.append(dialog);
  } else {
    root.append(launch, dialog);
  }
  document.body.append(root);

  function scrollLog() {
    log.scrollTop = log.scrollHeight;
  }

  function appendMessage(role, text, response) {
    const row = el('article', 'sa-message sa-message-' + role);
    const speaker = el('span', 'sa-speaker', role === 'user' ? 'أنت' : 'مساعد الجحفلي');
    if (role === 'assistant') speaker.prepend(icon('spark'));
    row.append(speaker);
    row.append(el('p', 'sa-message-text', String(text).slice(0, 5000)));
    if (response?.notice) row.append(el('p', 'sa-message-notice', String(response.notice).slice(0, 400)));

    const sources = Array.isArray(response?.sources) ? response.sources.slice(0, 4) : [];
    if (sources.length) {
      const links = el('div', 'sa-sources', '', { 'aria-label': 'روابط ذات صلة' });
      const added = new Set();
      for (const source of sources) {
        const href = safeSourceURL(source?.url);
        if (!href || added.has(href)) continue;
        added.add(href);
        links.append(el('a', 'sa-source', String(source.title || 'عرض التفاصيل').slice(0, 90), { href }));
      }
      if (links.childNodes.length) row.append(links);
    }

    log.append(row);
    while (log.children.length > 30) log.firstElementChild.remove();
    if (role === 'assistant') {
      log.scrollTop += row.getBoundingClientRect().top - log.getBoundingClientRect().top - 20;
    } else {
      scrollLog();
    }
  }

  function welcome() {
    const card = el('article', 'sa-message sa-message-assistant sa-welcome');
    const welcomeMark = el('span', 'sa-welcome-mark');
    welcomeMark.append(icon('spark'));
    const title = el('h3', 'sa-welcome-title');
    title.append(el('span', '', 'أهلاً بك في الجحفلي'), el('strong', '', 'كيف نساعدك اليوم؟'));
    card.append(
      welcomeMark,
      title,
      el('p', 'sa-message-text', 'اسألني عن أي باقة اشتراك رقمي أو خدمة برمجية وسأرشدك مباشرة للتفاصيل والتواصل عبر واتساب.'),
      el('p', 'sa-quick-label', 'اختر موضوعاً، أو اكتب سؤالك'),
      quick
    );
    log.append(card);
    log.scrollTop = 0;
  }

  function resizeInput() {
    input.style.height = 'auto';
    input.style.height = Math.min(input.scrollHeight || 48, 120) + 'px';
  }

  function openPanel() {
    lastFocused = document.activeElement;
    if (!dialog.open) {
      if (typeof dialog.showModal === 'function') dialog.showModal();
      else dialog.setAttribute('open', '');
    }
    launch.setAttribute('aria-expanded', 'true');
    document.body.classList.add('sa-dialog-open');
    if (window.matchMedia?.('(pointer: coarse)').matches) close.focus();
    else input.focus();
  }

  function closePanel() {
    if (typeof dialog.close === 'function') dialog.close();
    else dialog.removeAttribute('open');
    launch.setAttribute('aria-expanded', 'false');
    document.body.classList.remove('sa-dialog-open');
    (lastFocused?.isConnected ? lastFocused : launch).focus();
  }

  function resetConversation(message = '') {
    publicHistory.length = 0;
    log.replaceChildren();
    input.value = '';
    resizeInput();
    welcome();
    status.textContent = message;
  }

  function localAnswer(payload) {
    const knowledge = window.StoreAssistantKnowledge;
    if (typeof knowledge?.answer !== 'function') {
      return {
        answer: 'يمكنك تصفح دليل الاشتراكات الرقمية أو التواصل معنا مباشرة عبر واتساب على الرقم 782611415.',
        mode: 'guide',
        sources: [
          { title: 'باقات الاشتراكات', url: 'subscriptions.html' },
          { title: 'تواصل معنا', url: 'contact.html' }
        ]
      };
    }
    return knowledge.answer(payload, {
      products: Array.isArray(window.PRODUCTS_CATALOG) ? window.PRODUCTS_CATALOG : []
    });
  }

  const containsCredentials = text => /(?:\bgsk_[a-zA-Z0-9]{12,}|\bsk-[a-zA-Z0-9_-]{12,}|\bsb_secret_[a-zA-Z0-9_-]{12,}|\beyJ[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+\.[a-zA-Z0-9_-]+|(?:password|كلمة\s*(?:المرور|السر)|رمز\s*التحقق|otp)\s*[:=]\s*\S{3,}|\b(?:\d[ -]?){13,19}\b)/i.test(text);

  function submit(rawMessage) {
    const message = String(rawMessage || '').trim();
    if (!message || message.length > MAX_MESSAGE) {
      status.textContent = message ? 'اختصر السؤال إلى 1000 حرف كحد أقصى.' : 'اكتب سؤالك أولاً.';
      input.focus();
      return;
    }
    if (containsCredentials(message)) {
      input.value = '';
      resizeInput();
      status.textContent = 'لم يُعالج السؤال لاحتوائه على بيانات حساسة. تجنّب كتابة كلمات المرور أو الأرقام السرية.';
      input.focus();
      return;
    }

    const payload = {
      message,
      history: publicHistory.slice(-6).map(item => ({ ...item })),
      context: context()
    };

    const welcomeCard = log.querySelector('.sa-welcome');
    if (welcomeCard) welcomeCard.hidden = true;

    appendMessage('user', message);
    input.value = '';
    resizeInput();
    status.textContent = '';

    const response = localAnswer(payload);
    appendMessage('assistant', response.answer, response);

    publicHistory.push(
      { role: 'user', content: message },
      { role: 'assistant', content: String(response.answer || '').slice(0, MAX_MESSAGE) }
    );
    if (publicHistory.length > 8) publicHistory.splice(0, publicHistory.length - 8);
  }

  launch.addEventListener('click', openPanel);
  close.addEventListener('click', closePanel);
  dialog.addEventListener('cancel', event => {
    event.preventDefault();
    closePanel();
  });
  dialog.addEventListener('keydown', event => {
    if (event.key === 'Escape') {
      event.preventDefault();
      closePanel();
      return;
    }
    if (event.key !== 'Tab') return;
    const focusables = [...dialog.querySelectorAll('button:not([disabled]),a[href],textarea,[tabindex="0"]')]
      .filter(node => !node.hidden && !node.closest('[hidden]'));
    const first = focusables[0];
    const last = focusables[focusables.length - 1];
    if (event.shiftKey && (document.activeElement === first || !dialog.contains(document.activeElement))) {
      event.preventDefault();
      last?.focus();
    } else if (!event.shiftKey && (document.activeElement === last || !dialog.contains(document.activeElement))) {
      event.preventDefault();
      first?.focus();
    }
  });

  form.addEventListener('submit', event => {
    event.preventDefault();
    submit(input.value);
  });

  input.addEventListener('input', resizeInput);
  input.addEventListener('keydown', event => {
    if (event.key === 'Enter' && !event.shiftKey && !event.isComposing) {
      event.preventDefault();
      submit(input.value);
    }
  });

  clear.addEventListener('click', () => {
    resetConversation('بدأت محادثة جديدة.');
    input.focus();
  });

  welcome();
})();

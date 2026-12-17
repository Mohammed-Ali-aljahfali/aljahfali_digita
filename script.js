// الجحفلي للحلول الرقمية — Interactive UI, Marquee Showcase, and Hardened Form Actions
(function () {
  'use strict';

  const siteHeader = document.getElementById('siteHeader');
  const scrollProgress = document.getElementById('scrollProgress');
  const menuToggle = document.getElementById('menuToggle');
  const mainNav = document.getElementById('mainNav');

  window.addEventListener('scroll', () => {
    if (siteHeader) siteHeader.classList.toggle('scrolled', window.scrollY > 35);
    if (scrollProgress) {
      const max = document.documentElement.scrollHeight - window.innerHeight;
      const pct = max > 0 ? (window.scrollY / max) * 100 : 0;
      scrollProgress.style.width = `${pct}%`;
    }
  }, { passive: true });

  if (menuToggle && mainNav) {
    menuToggle.addEventListener('click', () => {
      const active = mainNav.classList.toggle('active');
      menuToggle.classList.toggle('active', active);
      menuToggle.setAttribute('aria-expanded', String(active));
    });
  }

  document.querySelectorAll('.main-nav a').forEach(link => {
    link.addEventListener('click', () => {
      mainNav?.classList.remove('active');
      menuToggle?.classList.remove('active');
      menuToggle?.setAttribute('aria-expanded', 'false');
    });
  });

  const reveals = document.querySelectorAll('.reveal');
  if (reveals.length && 'IntersectionObserver' in window) {
    const observer = new IntersectionObserver((entries) => {
      entries.forEach(entry => {
        if (entry.isIntersecting) {
          entry.target.classList.add('active');
          observer.unobserve(entry.target);
        }
      });
    }, { threshold: 0.12 });
    reveals.forEach(el => observer.observe(el));
  } else {
    reveals.forEach(el => el.classList.add('active'));
  }

  function cleanField(value, maxLen = 500) {
    return String(value || '').replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/g, '').trim().slice(0, maxLen);
  }

  function openExternalSafe(url) {
    window.open(url, '_blank', 'noopener,noreferrer');
  }

  // Contact forms handler — builds a WhatsApp or Telegram message locally (no database).
  document.querySelectorAll('.contact-form').forEach(form => {
    form.addEventListener('submit', (e) => {
      e.preventDefault();

      const data = new FormData(form);
      const name = cleanField(data.get('name'), 120);
      const phone = cleanField(data.get('phone'), 40);
      const email = cleanField(data.get('email'), 120);
      const service = cleanField(data.get('service'), 80);
      const budget = cleanField(data.get('budget'), 80);
      const message = cleanField(data.get('message'), 1200);

      let text = 'طلب خدمة جديد من موقع الجحفلي للحلول الرقمية:\n';
      text += '------------------------------------------\n';
      text += `الاسم: ${name}\n`;
      text += `الهاتف: ${phone}\n`;
      if (email) text += `البريد الإلكتروني: ${email}\n`;
      if (service) text += `نوع الخدمة: ${service}\n`;
      if (budget) text += `الميزانية: ${budget}\n`;
      text += `وصف المشروع:\n${message}\n`;
      text += '------------------------------------------\n';
      text += 'تم الإرسال من موقع: aljahfalidigital.com';

      const submitter = e.submitter;
      const action = submitter ? submitter.getAttribute('data-action') : 'whatsapp';
      const note = form.querySelector('.form-note') || document.getElementById('formNote');

      if (action === 'telegram') {
        const tgUrl = 'https://t.me/AljahfaliDigitalBot';
        if (navigator.clipboard && navigator.clipboard.writeText) {
          navigator.clipboard.writeText(text).then(() => {
            if (note) note.textContent = 'تم نسخ تفاصيل طلبك تلقائياً! سيفتح تليجرام الآن، يرجى لصق الرسالة وإرسالها للبوت.';
            setTimeout(() => openExternalSafe(tgUrl), 1200);
          }).catch(() => {
            if (note) note.textContent = 'يرجى فتح تليجرام ومراسلة البوت @AljahfaliDigitalBot مباشرة.';
            openExternalSafe(tgUrl);
          });
        } else {
          if (note) note.textContent = 'سيفتح تليجرام الآن لمراسلة البوت @AljahfaliDigitalBot.';
          openExternalSafe(tgUrl);
        }
      } else {
        const supportPhone = window.ALJAHFALI_CONFIG?.supportPhone || '967782611415';
        const url = `https://wa.me/${supportPhone}?text=${encodeURIComponent(text)}`;
        if (note) note.textContent = 'تم تجهيز رسالتك، سيتم فتح واتساب لإرسال الطلب.';
        openExternalSafe(url);
      }
    });
  });

  // Auto Image Slideshow Slider for Hero Section
  const heroSlides = document.querySelectorAll('.hero-slide');
  const heroDots = document.querySelectorAll('.hero-slider-dots .dot');
  if (heroSlides.length > 0 && heroDots.length > 0) {
    let currentSlide = 0;
    const slideInterval = 4000;

    function showHeroSlide(index) {
      heroSlides[currentSlide].classList.remove('active');
      heroDots[currentSlide].classList.remove('active');
      currentSlide = index % heroSlides.length;
      heroSlides[currentSlide].classList.add('active');
      heroDots[currentSlide].classList.add('active');
    }

    let slideTimer = setInterval(() => showHeroSlide(currentSlide + 1), slideInterval);
    heroDots.forEach((dot, idx) => {
      dot.addEventListener('click', () => {
        clearInterval(slideTimer);
        showHeroSlide(idx);
        slideTimer = setInterval(() => showHeroSlide(currentSlide + 1), slideInterval);
      });
    });
  }

  // Auto Image/GIF Slideshow for Service Cards
  document.querySelectorAll('.card-slider').forEach(slider => {
    const slides = slider.querySelectorAll('.card-slide');
    const dots = slider.parentElement?.querySelectorAll('.card-slider-dots .card-dot') || [];
    if (slides.length > 0 && dots.length > 0) {
      let current = 0;
      const interval = 3500;

      function showCardSlide(index) {
        slides[current].classList.remove('active');
        dots[current].classList.remove('active');
        current = index % slides.length;
        slides[current].classList.add('active');
        dots[current].classList.add('active');
      }

      let timer = setInterval(() => showCardSlide(current + 1), interval);
      dots.forEach((dot, idx) => {
        dot.addEventListener('click', () => {
          clearInterval(timer);
          showCardSlide(idx);
          timer = setInterval(() => showCardSlide(current + 1), interval);
        });
      });
    }
  });

  // Homepage Dual-Track Subscriptions Marquee Showcase
  function initHomeSubscriptionsMarquee() {
    const top = document.getElementById('homeSubMarqueeTop');
    const bottom = document.getElementById('homeSubMarqueeBottom');
    const viewport = document.getElementById('homeSubMarqueeViewport');
    const catalog = Array.isArray(window.PRODUCTS_CATALOG) ? window.PRODUCTS_CATALOG : [];
    const core = window.StoreCore;
    if (!top || !bottom || !viewport || !catalog.length || !core) return;

    const categoryLabels = {
      ai: 'الذكاء الاصطناعي',
      design: 'التصميم والمونتاج',
      entertainment: 'الترفيه',
      productivity: 'الإنتاجية والتعليم',
      microsoft: 'مايكروسوفت',
      security: 'الحماية والأمان'
    };

    const mid = Math.ceil(catalog.length / 2);
    const firstHalf = catalog.slice(0, mid);
    const secondHalf = catalog.slice(mid);

    function tileHtml(product) {
      const accent = core.safeHexColor(product.brand_color, '#0070F0');
      const iconSrc = core.safeURL(product.icon, 'assets/logo.png');
      const label = product.brand_label || product.title || '';
      const cat = categoryLabels[product.category] || 'اشتراك رقمي';
      return `<a class="home-ticker-tile" href="product.html?id=${encodeURIComponent(product.id)}" draggable="false" style="--tile-accent:${core.escapeHTML(accent)}">
        <span class="home-ticker-icon"><img src="${core.escapeHTML(iconSrc)}" width="26" height="26" alt="" loading="lazy"></span>
        <span class="home-ticker-info">
          <strong>${core.escapeHTML(label)}</strong>
          <span>${core.escapeHTML(cat)}</span>
        </span>
      </a>`;
    }

    top.innerHTML = firstHalf.concat(firstHalf).map(tileHtml).join('');
    bottom.innerHTML = secondHalf.concat(secondHalf).map(tileHtml).join('');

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
    viewport.addEventListener('pointercancel', endDrag);
    viewport.addEventListener('click', e => {
      if (dragged) e.preventDefault();
    });
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', initHomeSubscriptionsMarquee);
  } else {
    initHomeSubscriptionsMarquee();
  }

  // FAQ Accordion + Typewriter Effect
  const faqItems = document.querySelectorAll('.faq-item');
  let activeTypingInterval = null;

  function typeAnswer(typedEl, text, speed = 18) {
    typedEl.textContent = '';
    typedEl.classList.add('typing');
    let i = 0;
    const interval = setInterval(() => {
      typedEl.textContent += text[i];
      i++;
      if (i >= text.length) {
        clearInterval(interval);
        typedEl.classList.remove('typing');
      }
    }, speed);
    return interval;
  }

  faqItems.forEach(item => {
    const question = item.querySelector('.faq-question');
    const typedEl = item.querySelector('.faq-typed');
    const answerText = item.dataset.answer || '';
    if (!question) return;

    question.addEventListener('click', () => {
      const isOpen = item.classList.contains('faq-open');

      faqItems.forEach(other => {
        other.classList.remove('faq-open');
        const otherTyped = other.querySelector('.faq-typed');
        if (otherTyped) {
          otherTyped.textContent = '';
          otherTyped.classList.remove('typing');
        }
      });

      if (activeTypingInterval) {
        clearInterval(activeTypingInterval);
        activeTypingInterval = null;
      }

      if (!isOpen) {
        item.classList.add('faq-open');
        if (typedEl && answerText) {
          activeTypingInterval = typeAnswer(typedEl, answerText, 18);
        }
      }
    });
  });
})();

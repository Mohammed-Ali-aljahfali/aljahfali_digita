/* Public static knowledge guide for Aljahfali Digital Solutions.
 * Descriptive, price-free, WhatsApp-first, and database-free.
 */
(function (root) {
  'use strict';

  const POLICY_IDS = ['terms', 'privacy', 'refunds', 'warranty', 'payment-delivery'];
  const POLICY_NAMES = {
    terms: 'شروط الاستخدام',
    privacy: 'سياسة الخصوصية',
    refunds: 'الاستبدال والاسترجاع',
    warranty: 'سياسة الضمان',
    'payment-delivery': 'التواصل والتسليم'
  };

  const STOP = new Set([
    'في', 'من', 'الى', 'الي', 'على', 'علي', 'عن', 'هذا', 'هذه', 'هو', 'هي', 'ما', 'ماذا', 'هل',
    'كم', 'كيف', 'انا', 'اريد', 'ابغي', 'ابي', 'عندي', 'لي', 'او', 'و', 'يا', 'لو', 'سمحت',
    'فضلك', 'ممكن', 'the', 'a', 'an', 'is', 'are', 'what', 'how', 'please', 'i', 'want', 'to', 'for'
  ]);

  const clean = (value, max = 600) => typeof value === 'string' || typeof value === 'number'
    ? String(value).replace(/<[^>]*>/g, ' ').replace(/[\u0000-\u001f\u007f]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, max)
    : '';

  const array = value => Array.isArray(value) ? value : [];
  const list = (value, limit = 6, length = 220) => array(value)
    .slice(0, limit)
    .map(item => clean(typeof item === 'object' ? item?.text : item, length))
    .filter(Boolean);

  function normalize(value) {
    return clean(value, 5000)
      .toLowerCase()
      .normalize('NFKC')
      .replace(/[\u064b-\u065f\u0670\u0640]/g, '')
      .replace(/[أإآٱ]/g, 'ا')
      .replace(/ى/g, 'ي')
      .replace(/ة/g, 'ه')
      .replace(/شات\s*(?:جي\s*بي\s*تي|جبت|جبيتي)|chat\s*gpt/gi, 'chatgpt')
      .replace(/تشات\s*جي\s*بي\s*تي/g, 'chatgpt')
      .replace(/بلس/g, 'plus')
      .replace(/برو(?=\s|$)/g, 'pro')
      .replace(/جيميني/g, 'gemini')
      .replace(/كانفا/g, 'canva')
      .replace(/فيجما|فجما/g, 'figma')
      .replace(/كاب\s*كات/g, 'capcut')
      .replace(/مايكروسوفت|ميكروسوفت/g, 'microsoft')
      .replace(/اوفيس/g, 'office')
      .replace(/ويندوز/g, 'windows')
      .replace(/يوتيوب/g, 'youtube')
      .replace(/كاسبرسكي/g, 'kaspersky')
      .replace(/كلود/g, 'claude')
      .replace(/ادوبي/g, 'adobe')
      .replace(/نتفلكس|نتفليكس/g, 'netflix')
      .replace(/سبوتيفاي/g, 'spotify')
      .replace(/[^\p{L}\p{N}_]+/gu, ' ')
      .trim();
  }

  const tokens = text => [...new Set(normalize(text).split(' ').filter(part => part.length > 1 && !STOP.has(part)))];
  const productURL = id => 'product.html?id=' + encodeURIComponent(id);

  function publicProduct(entity) {
    const modal = entity?.modal_data && typeof entity.modal_data === 'object' ? entity.modal_data : {};
    return {
      id: clean(entity?.id, 180),
      title: clean(entity?.title || entity?.brand_label, 180),
      name: clean(entity?.brand_label || entity?.title, 180),
      productId: clean(entity?.id, 180),
      service: clean(entity?.service_name, 140),
      category: clean(entity?.category, 100),
      description: clean(modal.raw_description_ar || entity?.card_desc || entity?.description, 650),
      duration: clean(entity?.duration, 100),
      activation: clean(entity?.activation_type || modal.account_type || modal.activation_methods, 220),
      warranty: clean(entity?.warranty_policy || entity?.warranty_text, 240),
      features: list(modal.features, 5),
      devices: list(modal.where_to_use, 4)
    };
  }

  function productText(data) {
    return [
      data.title,
      data.service,
      data.duration && 'المدة: ' + data.duration,
      data.activation && 'نوع التفعيل: ' + data.activation,
      data.warranty && 'الضمان: ' + data.warranty,
      data.description,
      data.features.length && 'المميزات: ' + data.features.join('؛ '),
      data.devices.length && 'الأجهزة المدعومة: ' + data.devices.join('؛ ')
    ].filter(Boolean).join('\n').slice(0, 2600);
  }

  const STATIC = [
    {
      id: 'guide:welcome',
      title: 'أهلاً بك في الجحفلي',
      url: 'subscriptions.html',
      keywords: 'مرحبا اهلا السلام عليكم هلا مساعد مساعدة help hello hi welcome',
      text: 'أهلاً بك في الجحفلي للحلول الرقمية. أساعدك في التعرف على باقات الاشتراكات الرقمية ومميزاتها، وخدمات تصميم المواقع والتطبيقات وبوتات تليجرام، وأوجّهك لطلب أي باقة أو خدمة مباشرة عبر واتساب على الرقم 782611415.'
    },
    {
      id: 'guide:order',
      title: 'طريقة طلب باقة عبر واتساب',
      url: 'subscriptions.html',
      keywords: 'كيف اطلب اشتري طلب باقة اشتراك تواصل واتساب order buy request whatsapp',
      text: 'طلب أي باقة اشتراك لدينا سهل ومباشر ولا يتطلب إنشاء حساب: تصفّح دليل الاشتراكات الرقمية واختر الباقة التي تناسبك، ثم اضغط على زر «اطلب عبر واتساب» وستُفتح محادثة جاهزة باسم الباقة على الرقم 782611415 لتزويدك بالتفاصيل وتفعيل الاشتراك فوراً.'
    },
    {
      id: 'guide:pricing',
      title: 'الاستفسار عن الأسعار عبر واتساب',
      url: 'contact.html',
      keywords: 'سعر اسعار بكم كم تكلفة فلوس ريال دولار سعودي price cost how much',
      text: 'الموقع تعريفي لعرض تفاصيل ومميزات الباقات والخدمات دون عرض أسعار ثابتة. لمعرفة السعر الحالي وأفضل عرض متاح لأي باقة اشتراك أو مشروع برمجي، تواصل معنا مباشرة عبر واتساب على الرقم 782611415 وسنرد عليك فوراً.'
    },
    {
      id: 'guide:delivery',
      title: 'التسليم والتفعيل والضمان',
      url: 'policy.html?slug=payment-delivery',
      keywords: 'تسليم تفعيل وقت متى توصيل ضمان delivery activate activation',
      text: 'يتم تجهيز وتفعيل الباقات الرقمية والتسليم المباشر عبر واتساب بعد التواصل والتأكيد مع فريق الجحفلي، مع ضمان كامل طوال مدة الباقة ودعم فني مستمر عبر الرقم 782611415.'
    },
    {
      id: 'guide:services',
      title: 'خدمات الجحفلي الرقمية والبرمجية',
      url: 'index.html#services',
      keywords: 'خدمات موقع مواقع تطبيق تطبيقات برمجة اتمتة بوت تلجرام تليجرام تصميم هوية شعارات صيانة الحاسوب seo تسويق web website mobile app design automation bot',
      text: 'نقدّم في الجحفلي للحلول الرقمية تصميم وتطوير المواقع التعريفية والمتاجر، برمجة تطبيقات الجوال بـ Flutter، برمجة بوتات تليجرام الذكية للأعمال، تصميم الهويات البصرية والشعارات، تحسين محركات البحث SEO، التسويق الرقمي، والدعم الفني وصيانة الحاسوب.'
    },
    {
      id: 'guide:service-plans',
      title: 'باقات تصميم المواقع والأنظمة',
      url: 'pricing.html',
      keywords: 'باقات خدمات موقع اساسية احترافية متقدمة تطوير موقع نظام project plan',
      text: 'نوفر ثلاث باقات مرنة لتنفيذ المواقع والأنظمة: الباقة الأساسية للأفراد والمشاريع الصغيرة، الباقة الاحترافية للشركات والمؤسسات، والباقة المتقدمة للأنظمة المخصصة. يمكنك استعراض تفاصيلها في صفحة باقات الخدمات وطلب عرض خاص عبر واتساب.'
    },
    {
      id: 'guide:support',
      title: 'التواصل المباشر مع الجحفلي',
      url: 'contact.html',
      keywords: 'دعم تواصل واتساب رقم مشكلة مساعدة موظف انسان contact whatsapp support help phone',
      text: 'يمكنك التواصل المباشر مع محمد الجحفلي وفريق الدعم عبر واتساب أو الاتصال على الرقم 782611415 (+967782611415)، أو عبر بوت تليجرام الرسمي @AljahfaliDigitalBot، أو من خلال نموذج صفحة التواصل.'
    },
    {
      id: 'guide:about',
      title: 'عن الجحفلي للحلول الرقمية',
      url: 'about.html',
      keywords: 'من انتم الجحفلي المنصة الشركة اليمن صنعاء about platform',
      text: 'الجحفلي للحلول الرقمية (Aljahfali Digital Solutions) متخصصة في تطوير المواقع والتطبيقات وبوتات تليجرام والهوية البصرية وتوفير دليل باقات الاشتراكات الرقمية للسوق اليمني والعربي بخدمة مباشرة وموثوقة عبر واتساب.'
    }
  ];

  const POLICY_TEXTS = {
    terms: 'توضح شروط الاستخدام ضوابط تصفح موقع الجحفلي للحلول الرقمية وطلب الخدمات والباقات الرقمية عبر قنوات التواصل المعتمدة. جميع الباقات تُطلب وتُؤكد مباشرة عبر واتساب 782611415.',
    privacy: 'الموقع تعريفي بالكامل ولا يحتوي على قواعد بيانات أو تسجيل حسابات، ولا يحفظ محادثات المساعد الذكي على أي خادم. عند تواصلك عبر واتساب أو نموذج التواصل تُستخدم بياناتك للرد على استفسارك فقط.',
    refunds: 'نحرص على رضاك التام عن كل باقة وخدمة. في حال وجود أي خلل فني يتعذر حله في الاشتراك ضمن فترة الضمان، يتم الاستبدال الفوري أو المعالجة العادلة بالتنسيق المباشر عبر واتساب 782611415.',
    warranty: 'تأتي باقات الاشتراكات الرقمية بضمان طوال مدة الباقة المحددة في صفحة التفاصيل ضد أي توقف فني غير ناتج عن مخالفة شروط الاستخدام، مع دعم فني مباشر عبر واتساب.',
    'payment-delivery': 'بعد اختيار الباقة والتواصل عبر واتساب 782611415 وتأكيد التفاصيل، يتم تفعيل وتسليم اشتراكك مباشرة في نفس المحادثة مع خطوات الاستخدام والدعم.'
  };

  function buildDocuments(records = {}) {
    const docs = STATIC.map(doc => ({ ...doc, kind: 'guide' }));
    const products = array(records.products)
      .slice(0, 400)
      .filter(product => product && product.is_active !== false && clean(product.id));

    for (const product of products) {
      const data = publicProduct(product);
      const keywords = [
        data.name,
        data.service,
        product.raw_name,
        product.service_key,
        data.category
      ].map(v => clean(v, 150)).join(' ');
      docs.push({
        id: 'product:' + data.id,
        kind: 'product',
        title: data.title,
        url: productURL(data.id),
        keywords,
        text: productText(data),
        data
      });
    }

    for (const id of POLICY_IDS) {
      const keywords = {
        terms: 'شروط استخدام قوانين terms',
        privacy: 'خصوصية بيانات حفظ محادثة privacy data',
        refunds: 'استرجاع استرداد استبدال ارجاع تعويض refund return exchange',
        warranty: 'ضمان عطل توقف تعويض warranty guarantee',
        'payment-delivery': 'سياسة تسليم تفعيل delivery'
      }[id];
      docs.push({
        id: 'policy:' + id,
        kind: 'policy',
        policyId: id,
        title: POLICY_NAMES[id],
        url: 'policy.html?slug=' + id,
        keywords,
        text: POLICY_TEXTS[id]
      });
    }

    return docs;
  }

  function intent(message) {
    const q = normalize(message);
    if (/^(مرحبا|مرحبا بك|اهلا|اهلا وسهلا|السلام عليكم|هلا|hello|hi|السلام عليكم ورحمه الله)$/.test(q)) return 'welcome';
    if (/استرجاع|استرداد|استبدال|ارجاع|refund|return policy/.test(q)) return 'refunds';
    if (/خصوصيه|privacy/.test(q)) return 'privacy';
    if (/ضمان|warranty|guarantee/.test(q)) return 'warranty';
    if (/شروط|terms/.test(q)) return 'terms';
    if (/كيف اطلب|كيف اشتري|طريقه الطلب|طريقه الشراء|خطوات الطلب|how (?:to )?(?:buy|order)/.test(q)) return 'order';
    if (/تسليم|توصيل|متي يصل|وقت التفعيل|delivery/.test(q)) return 'delivery';
    if (/موظف|واتساب|الدعم|تواصل|انسان|رقم|human|support|contact|whatsapp/.test(q)) return 'support';
    if (/خدمات|مواقع|تطبيقات|بوت|تليجرام|تصميم|برمجه|سيو|seo/.test(q)) return 'services';
    return '';
  }

  function selectDocuments(payload = {}, documents = []) {
    const docs = array(documents);
    const message = clean(payload.message, 1500);
    const words = tokens(message);
    const query = normalize(message);

    // Check product matches first so asking "كم سعر ChatGPT" answers specifically about ChatGPT without showing prices.
    const previous = array(payload.history)
      .filter(item => item?.role === 'user')
      .slice(-2)
      .map(item => clean(item.content, 1500))
      .join(' ');
    const followup = words.length < 4 && /سعر|ثمن|بكم|كم|مميز|تفاصيل|مده|اجهزه|تفعيل|price|cost|details/.test(query);
    const contextWords = followup ? tokens(previous) : [];

    const rankedProducts = docs
      .filter(doc => doc.kind === 'product')
      .map(doc => {
        const title = normalize(doc.title + ' ' + (doc.data?.name || ''));
        const keyword = normalize(doc.keywords);
        const body = normalize(doc.text);
        let score = 0;
        for (const word of words) {
          if (title.split(' ').includes(word)) score += 9;
          else if (keyword.split(' ').includes(word)) score += 6;
          else if (body.includes(word)) score += 1;
        }
        for (const word of contextWords) {
          if (title.split(' ').includes(word) || keyword.split(' ').includes(word)) score += 4;
        }
        if (payload.context?.productId && doc.data?.productId === payload.context.productId && (followup || /هذا|هذه|الباقه|الاشتراك|المنتج/.test(query))) {
          score += 20;
        }
        if (query.includes(normalize(doc.data?.name)) && normalize(doc.data?.name).length > 2) score += 16;
        return { doc, score };
      })
      .filter(item => item.score >= 5)
      .sort((a, b) => b.score - a.score);

    if (rankedProducts.length) {
      const cutoff = Math.max(5, rankedProducts[0].score * 0.5);
      return rankedProducts.filter(item => item.score >= cutoff).slice(0, 3).map(item => item.doc);
    }

    // Pure general pricing inquiry (no specific product named)
    if (/سعر|اسعار|بكم|تكلفه|price|cost/.test(query)) {
      return docs.filter(doc => doc.id === 'guide:pricing');
    }

    const topic = intent(message);
    const key = ['terms', 'privacy', 'refunds', 'warranty'].includes(topic)
      ? 'policy:' + topic
      : topic ? 'guide:' + topic : '';
    if (key) {
      const matches = docs.filter(doc => doc.id === key);
      if (matches.length) return matches;
    }

    const rankedGuides = docs
      .filter(doc => doc.kind !== 'product')
      .map(doc => {
        const title = normalize(doc.title);
        const keyword = normalize(doc.keywords);
        const body = normalize(doc.text);
        let score = 0;
        for (const word of words) {
          if (title.split(' ').includes(word)) score += 8;
          else if (keyword.split(' ').includes(word)) score += 5;
          else if (body.includes(word)) score += 1;
        }
        return { doc, score };
      })
      .filter(item => item.score >= 3)
      .sort((a, b) => b.score - a.score);

    if (!rankedGuides.length) return [];
    return rankedGuides.slice(0, 2).map(item => item.doc);
  }

  const sources = docs => [...new Map(docs.map(doc => [doc.url, { title: doc.title, url: doc.url }])).values()].slice(0, 4);

  function guideAnswer(payload = {}, selectedDocs = []) {
    const selected = array(selectedDocs).slice(0, 4);
    const base = {
      mode: 'guide',
      sources: [],
      notice: 'دليل فوري لموقع الجحفلي — للاستفسار والطلب المباشر تواصل عبر واتساب 782611415.'
    };

    if (!selected.length) {
      return {
        ...base,
        answer: 'أستطيع مساعدتك في استكشاف باقات الاشتراكات الرقمية ومميزاتها، أو التعرف على خدمات تطوير المواقع والتطبيقات وبوتات تليجرام. اكتب اسم المنصة التي تبحث عنها أو تواصل معنا مباشرة عبر واتساب على الرقم 782611415.',
        sources: [
          { title: 'تصفح باقات الاشتراكات', url: 'subscriptions.html' },
          { title: 'تواصل معنا', url: 'contact.html' }
        ]
      };
    }

    const productDocs = selected.filter(doc => doc.kind === 'product');
    if (productDocs.length) {
      const lines = productDocs.map(doc => {
        const d = doc.data;
        const parts = [
          d.title,
          d.duration && '• المدة: ' + d.duration,
          d.activation && '• التفعيل: ' + d.activation,
          d.warranty && '• الضمان: ' + d.warranty,
          d.features.length && '• أبرز المميزات: ' + d.features.slice(0, 2).join(' — ')
        ];
        return parts.filter(Boolean).join('\n');
      });

      const intro = productDocs.length > 1
        ? 'إليك تفاصيل الباقات المرتبطة بسؤالك:'
        : 'إليك تفاصيل الباقة من دليل الجحفلي:';
      const outro = 'لا نعرض الأسعار داخل الموقع؛ للاستفسار وطلب التفعيل الفوري اضغط على زر «تحدث عبر واتساب» أو راسلنا على الرقم 782611415.';

      return {
        ...base,
        answer: `${intro}\n\n${lines.join('\n\n')}\n\n${outro}`,
        sources: sources(productDocs)
      };
    }

    return {
      ...base,
      answer: selected.map(doc => doc.text).join('\n\n').slice(0, 3200),
      sources: sources(selected)
    };
  }

  function answer(payload, records) {
    return guideAnswer(payload, selectDocuments(payload, buildDocuments(records)));
  }

  const api = Object.freeze({ buildDocuments, selectDocuments, guideAnswer, answer, normalize });
  root.StoreAssistantKnowledge = api;
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
})(typeof window !== 'undefined' ? window : globalThis);

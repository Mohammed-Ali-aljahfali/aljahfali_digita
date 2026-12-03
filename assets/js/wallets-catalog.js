/* Complete 19 Yemeni Wallets & Payment Channels Catalog
 * Includes official HD local icons, accessible brand colors, verified Google Play / App Store links,
 * and Android/iOS direct app launch identifiers for Al-Jahfali Digital Solutions.
 */
(function (window) {
  'use strict';

  const ACCOUNT_TYPES = Object.freeze({
    subscriber: 'رقم المشترك',
    point: 'رقم النقطة',
    account: 'رقم الحساب',
    transfer: 'رقم الحوالة / الهاتف'
  });

  const CURRENCIES = Object.freeze({
    YER: { code: 'YER', label: 'ريال يمني', short: 'ر.ي' },
    SAR: { code: 'SAR', label: 'ريال سعودي', short: 'ر.س' },
    USD: { code: 'USD', label: 'دولار أمريكي', short: 'USD' }
  });

  const WALLETS = Object.freeze([
    {
      id: 'jaib',
      name: 'جيب',
      en: 'Jaib',
      icon: 'assets/wallet_icons/jaib.webp',
      category: 'wallet',
      color: '#c71d38',
      nameColor: '#c71d38',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: 'com.ahd.jaib',
      androidScheme: null,
      iosScheme: null,
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.ahd.jaib',
      appStoreUrl: 'https://apps.apple.com/ye/app/jaib-digital-wallet/id6472856710',
      websiteUrl: 'https://jaib.com.ye',
      shortDesc: 'محفظة إلكترونية يمنية سريعة للتحويل ودفع المشتريات ونقاط البيع.',
      guide: 'افتح تطبيق جيب، اختر التحويل أو الدفع لنقطة، الصق الرقم المنسوخ وتأكد من مطابقة اسم المستفيد قبل التأكيد.'
    },
    {
      id: 'floosak',
      name: 'فلوسك',
      en: 'Floosak',
      icon: 'assets/wallet_icons/floosak.webp',
      category: 'wallet',
      color: '#009bbb',
      nameColor: '#00788d',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: 'co.ysys.floosak',
      androidScheme: 'floosak',
      iosScheme: 'branchsters',
      playStoreUrl: 'https://play.google.com/store/apps/details?id=co.ysys.floosak',
      appStoreUrl: 'https://apps.apple.com/ye/app/floosak/id1382486018',
      websiteUrl: 'https://floosak.com',
      shortDesc: 'محفظة فلوسك للتحويلات الفورية وشراء الخدمات وسداد الفواتير.',
      guide: 'افتح تطبيق فلوسك، انتقل إلى تحويل أموال أو دفع تاجر، الصق الرقم وتحقق من الاسم ثم أرسل السند.'
    },
    {
      id: 'hasib',
      name: 'حاسب',
      en: 'Hasib',
      icon: 'assets/wallet_icons/hasib.webp',
      category: 'wallet',
      color: '#713f98',
      nameColor: '#713f98',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: 'com.KuraimiBank',
      androidScheme: 'kuraimi',
      iosScheme: null,
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.KuraimiBank',
      appStoreUrl: 'https://apps.apple.com/ye/app/kuraimi-jawal/id1279242179',
      websiteUrl: 'https://kuraimibank.com/ar/services/39',
      shortDesc: 'خدمة الدفع الفوري «حاسب» من بنك الكريمي للتجار ونقاط البيع.',
      guide: 'من تطبيق كريمي جوال اختر خدمة حاسب، أدخل رقم النقطة أو التاجر وتأكد من الاسم ثم أتمم الدفع.'
    },
    {
      id: 'jawali',
      name: 'جوالي',
      en: 'Jawali',
      icon: 'assets/wallet_icons/jawali.webp',
      category: 'wallet',
      color: '#f6b21f',
      nameColor: '#936400',
      btnInk: '#173451',
      supportsPoint: true,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: 'com.ama.wecashmobileapp',
      androidScheme: 'jawali',
      iosScheme: 'jawali',
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.ama.wecashmobileapp',
      appStoreUrl: 'https://apps.apple.com/ye/app/%D8%AC%D9%88%D8%A7%D9%84%D9%8A/id1622872097',
      websiteUrl: 'https://www.jawali.com.ye',
      shortDesc: 'محفظة جوالي المنتشرة في اليمن للتحويلات السريعة ودفع المشتريات.',
      guide: 'من تطبيق جوالي اختر تحويل إلى مشترك أو دفع لوكيل/تاجر، الصق الرقم وتأكد من الاسم قبل التأكيد.'
    },
    {
      id: 'mahfathati',
      name: 'محفظتي',
      en: 'Mahfathati',
      icon: 'assets/wallet_icons/mahfathati.webp',
      category: 'wallet',
      color: '#1a69ad',
      nameColor: '#1a69ad',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: 'com.tiib.mahfathati',
      androidScheme: 'mahfathati',
      iosScheme: 'mahfathati',
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.tiib.mahfathati',
      appStoreUrl: 'https://apps.apple.com/ye/app/mahfathati/id1463475087',
      websiteUrl: 'https://www.tadhamonbank.com',
      shortDesc: 'محفظة «محفظتي» التابعة لبنك التضامن للتحويلات ودفع المشتريات.',
      guide: 'افتح تطبيق محفظتي، اختر تحويل أو دفع نقاط بيع، أدخل الرقم المنسوخ وأكمل العملية بأمان.'
    },
    {
      id: 'onecash',
      name: 'ون كاش',
      en: 'OneCash',
      icon: 'assets/wallet_icons/onecash.webp',
      category: 'wallet',
      color: '#f07b24',
      nameColor: '#b45b11',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: 'com.one.onecustomer',
      androidScheme: 'onecash',
      iosScheme: 'onecash',
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.one.onecustomer',
      appStoreUrl: 'https://apps.apple.com/ye/app/one-cash-digital-wallet/id1661455867',
      websiteUrl: 'https://onecashye.com',
      shortDesc: 'محفظة ون كاش الرقمية للتحويلات المباشرة والدفع للتجار بدون تعقيد.',
      guide: 'من تطبيق ون كاش اختر إرسال أموال أو دفع مشتريات، الصق رقم الحساب وتحقق من اسم المستفيد.'
    },
    {
      id: 'mfloos',
      name: 'ام فلوس',
      en: 'Mfloos',
      icon: 'assets/wallet_icons/mfloos.webp',
      category: 'wallet',
      color: '#69328e',
      nameColor: '#69328e',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER', 'SAR'],
      androidPackage: 'wallet.mfloos.com.mflooswallet.customer',
      androidScheme: 'kuraimi',
      iosScheme: null,
      playStoreUrl: 'https://play.google.com/store/apps/details?id=wallet.mfloos.com.mflooswallet.customer',
      appStoreUrl: 'https://apps.apple.com/ye/app/kuraimi-jawal/id1279242179',
      websiteUrl: 'https://kuraimibank.com/ar/services/28',
      shortDesc: 'خدمة ام فلوس من بنك الكريمي للتحويلات اليومية السريعة.',
      guide: 'من تطبيق كريمي جوال أو ام فلوس اختر تحويل ام فلوس، أدخل الرقم وتحقق من الاسم قبل الإرسال.'
    },
    {
      id: 'kuraimi',
      name: 'تحويل كريمي',
      en: 'Kuraimi Transfer',
      icon: 'assets/wallet_icons/kuraimi.webp',
      category: 'bank',
      color: '#713f98',
      nameColor: '#713f98',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: 'com.KuraimiBank',
      androidScheme: 'kuraimi',
      iosScheme: null,
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.KuraimiBank',
      appStoreUrl: 'https://apps.apple.com/ye/app/kuraimi-jawal/id1279242179',
      websiteUrl: 'https://kuraimibank.com/ar/services/12',
      shortDesc: 'حسابات بنك الكريمي الإسلامي عبر تطبيق كريمي جوال للتحويل والإيداع المباشر.',
      guide: 'افتح تطبيق كريمي جوال، اختر التحويل بين الحسابات، حدد العملة الصحيحة وتأكد من اسم صاحب الحساب.'
    },
    {
      id: 'mobilemoney',
      name: 'موبايل موني',
      en: 'Mobile Money',
      icon: 'assets/wallet_icons/mobilemoney.webp',
      category: 'wallet',
      color: '#194b96',
      nameColor: '#194b96',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER'],
      androidPackage: 'cac.mobilemoney.app',
      androidScheme: 'mobilemoney',
      iosScheme: 'mobilemoney',
      playStoreUrl: 'https://play.google.com/store/apps/details?id=cac.mobilemoney.app',
      appStoreUrl: 'https://apps.apple.com/ye/app/mobile-money-cac-bank/id6751777871',
      websiteUrl: 'https://www.cacbank.com.ye/ar/E-Services/E-Money/Mobile-Money',
      shortDesc: 'محفظة موبايل موني من كاك بنك للتحويلات وسداد الفواتير والخدمات.',
      guide: 'افتح تطبيق موبايل موني، انتقل إلى التحويل أو الدفع للتاجر، الصق الرقم وأكد العملية.'
    },
    {
      id: 'cash',
      name: 'كاش',
      en: 'Cash',
      icon: 'assets/wallet_icons/cash.webp',
      category: 'wallet',
      color: '#007d7c',
      nameColor: '#007d7c',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: 'com.tamkeen.sms',
      androidScheme: 'cash',
      iosScheme: 'cash',
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.tamkeen.sms',
      appStoreUrl: 'https://apps.apple.com/ye/app/cash-e-wallet/id1607537166',
      websiteUrl: 'https://cashe-wallet.com/ar',
      shortDesc: 'محفظة كاش من تمكين للتحويلات المالية والدفع الإلكتروني في اليمن.',
      guide: 'افتح تطبيق كاش، اختر تحويل إلى محفظة أو دفع لتاجر، الصق الرقم وتحقق من اسم المستفيد.'
    },
    {
      id: 'sabacash',
      name: 'سبأ كاش',
      en: 'SabaCash',
      icon: 'assets/wallet_icons/sabacash.webp',
      category: 'wallet',
      color: '#e32635',
      nameColor: '#d11e2d',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: 'com.yottagate.sabacash',
      androidScheme: 'sabacash',
      iosScheme: 'sabacash',
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.yottagate.sabacash',
      appStoreUrl: 'https://apps.apple.com/ye/app/sabacash/id1591917243',
      websiteUrl: 'https://sabacash.com',
      shortDesc: 'محفظة سبأ كاش للتحويلات الفورية وسداد المشتريات الرقمية.',
      guide: 'افتح تطبيق سبأ كاش، اختر التحويل إلى مشترك أو دفع لتاجر، الصق الرقم وتحقق من الاسم.'
    },
    {
      id: 'mpay',
      name: 'إم باي',
      en: 'mPay',
      icon: 'assets/wallet_icons/mpay.webp',
      category: 'wallet',
      color: '#1969a0',
      nameColor: '#1969a0',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: 'com.almutakamila.mpay',
      androidScheme: 'mpay',
      iosScheme: 'mpay',
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.almutakamila.mpay',
      appStoreUrl: 'https://apps.apple.com/ye/app/id1660391235',
      websiteUrl: 'https://mpay.ye',
      shortDesc: 'محفظة إم باي للدفع الإلكتروني وتحويل الرصيد بين المشتركين.',
      guide: 'افتح تطبيق إم باي، اختر تحويل أو دفع نقاط بيع، الصق الرقم وتحقق من اسم المستفيد.'
    },
    {
      id: 'yemenwallet',
      name: 'يمن والت',
      en: 'YemenWallet',
      icon: 'assets/wallet_icons/yemenwallet.webp',
      category: 'wallet',
      color: '#6ab935',
      nameColor: '#427d20',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: 'com.s2m.yemenpost.customer.android',
      androidScheme: 'yemenwallet',
      iosScheme: 'yemenwallet',
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.s2m.yemenpost.customer.android',
      appStoreUrl: 'https://apps.apple.com/ye/app/%D9%8A%D9%85%D9%86-%D9%88%D8%A7%D9%84%D8%AA/id6449282553',
      websiteUrl: 'https://yemenwallet.com',
      shortDesc: 'محفظة يمن والت للتحويلات المحلية ودفع المشتريات بكل مرونة.',
      guide: 'افتح تطبيق يمن والت، اختر إرسال أموال أو دفع لتاجر، الصق الرقم وتأكد من الاسم.'
    },
    {
      id: 'pyes',
      name: 'بيس',
      en: 'PYes',
      icon: 'assets/wallet_icons/pyes.webp',
      category: 'wallet',
      color: '#0eb5b8',
      nameColor: '#087b7d',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: 'com.alamalbank.amb',
      androidScheme: 'pyes',
      iosScheme: 'pyes',
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.alamalbank.amb',
      appStoreUrl: 'https://apps.apple.com/ye/app/pyes-%D8%A8%D9%8A%D8%B3/id6474688858',
      websiteUrl: 'https://alamalbank.com',
      shortDesc: 'محفظة بيس الرقمية من بنك الأمل للتمويل الأصغر للمدفوعات الحديثة.',
      guide: 'افتح تطبيق بيس، اختر تحويل أو دفع مشتريات، الصق الرقم المنسوخ وتأكد من بيانات المستفيد.'
    },
    {
      id: 'shamilmoney',
      name: 'شامل موني',
      en: 'Shamil Money',
      icon: 'assets/wallet_icons/shamilmoney.webp',
      category: 'wallet',
      color: '#008579',
      nameColor: '#007368',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: 'shamil.bank.yemen.bahrain.wallet.money',
      androidScheme: 'shamelmoney',
      iosScheme: 'shamelmoney',
      playStoreUrl: 'https://play.google.com/store/apps/details?id=shamil.bank.yemen.bahrain.wallet.money',
      appStoreUrl: 'https://apps.apple.com/ye/app/shamil-money/id1583463359',
      websiteUrl: 'https://shamilmoney.com.ye',
      shortDesc: 'محفظة شامل موني من مصرف اليمن والبحرين الشامل للدفع والتحويل.',
      guide: 'افتح تطبيق شامل موني، اختر التحويل إلى رقم أو نقطة، الصق الرقم وأكمل التحويل.'
    },
    {
      id: 'easy',
      name: 'إيزي',
      en: 'Easy',
      icon: 'assets/wallet_icons/easy.webp',
      category: 'wallet',
      color: '#a1c724',
      nameColor: '#627c0c',
      btnInk: '#173451',
      supportsPoint: true,
      currencies: ['YER', 'SAR'],
      androidPackage: 'com.easy_aio.client',
      androidScheme: null,
      iosScheme: null,
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.easy_aio.client',
      appStoreUrl: 'https://apps.apple.com/ye/app/%D9%85%D8%AD%D9%81%D8%B8%D8%A9-%D8%A7%D9%8A%D8%B2%D9%8A/id6751516672',
      websiteUrl: 'https://www.easy-fintech.com',
      shortDesc: 'محفظة إيزي كاش للمدفوعات اليومية والتحويل الفوري للتجار.',
      guide: 'افتح تطبيق إيزي، اختر تحويل إلى مشترك أو تاجر، الصق الرقم وتحقق من الاسم.'
    },
    {
      id: 'banky',
      name: 'بنكي',
      en: 'Banky',
      icon: 'assets/wallet_icons/banky.webp',
      category: 'bank',
      color: '#126b91',
      nameColor: '#126b91',
      btnInk: '#ffffff',
      supportsPoint: true,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: 'com.bankylite.commercial',
      androidScheme: null,
      iosScheme: null,
      playStoreUrl: 'https://play.google.com/store/apps/details?id=com.bankylite.commercial',
      appStoreUrl: 'https://apps.apple.com/ye/app/%D8%A8%D9%86%D9%83%D9%8A/id6443647632',
      websiteUrl: 'https://www.yk-bank.com/ar/Personal/banking-services/banky-lite',
      shortDesc: 'خدمة بنكي لايت من بنك اليمن والكويت للتحويلات المصرفية السريعة.',
      guide: 'افتح تطبيق بنكي، اختر التحويل أو الدفع للتاجر، الصق الرقم وتأكد من مطابقة اسم المستفيد.'
    },
    {
      id: 'banktransfer',
      name: 'تحويل بنكي',
      en: 'Bank Transfer',
      icon: 'assets/wallet_icons/banktransfer.svg',
      category: 'bank',
      color: '#064e83',
      nameColor: '#064e83',
      btnInk: '#ffffff',
      supportsPoint: false,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: null,
      androidScheme: null,
      iosScheme: null,
      playStoreUrl: null,
      appStoreUrl: null,
      websiteUrl: null,
      shortDesc: 'الحسابات البنكية المحلية والدولية (كاك بنك، التضامن، الأمل، العمقي وغيرها).',
      guide: 'استخدم رقم الحساب والعملة المحددة للتحويل عبر تطبيق البنك أو الإيداع في أقرب فرع، ثم احتفظ بالإشعار.'
    },
    {
      id: 'remittance',
      name: 'حوالات مالية',
      en: 'Remittance',
      icon: 'assets/wallet_icons/remittance.svg',
      category: 'remittance',
      color: '#b45309',
      nameColor: '#92400e',
      btnInk: '#ffffff',
      supportsPoint: false,
      currencies: ['YER', 'SAR', 'USD'],
      androidPackage: null,
      androidScheme: null,
      iosScheme: null,
      playStoreUrl: null,
      appStoreUrl: null,
      websiteUrl: null,
      shortDesc: 'شبكات الحوالات اليمنية (النجم، الامتياز، الحزمي، سويد، يمن إكسبرس وغيرها).',
      guide: 'حوّل عبر أقرب شبكة صرافة باسم المستفيد الكامل ورقم الهاتف الموضح، ثم أرسل رقم الحوالة وصورة السند.'
    }
  ]);

  const WALLET_MAP = Object.freeze(
    WALLETS.reduce((acc, w) => {
      acc[w.id] = w;
      return acc;
    }, {})
  );

  function getWallet(id) {
    return WALLET_MAP[id] || WALLETS[0];
  }

  function escapeAttr(val) {
    return String(val == null ? '' : val).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
  }

  function renderWalletIcon(id, size) {
    const w = getWallet(id);
    const s = Number(size) || 48;
    return `<img src="${escapeAttr(w.icon)}" alt="${escapeAttr(w.name)}" width="${s}" height="${s}" class="wallet-emblem" loading="lazy" decoding="async" draggable="false">`;
  }

  function createOfficialDemoPage() {
    return {
      id: 'official-aljahfali',
      slug: 'aljahfali',
      title: 'الجحفلي للحلول الرقمية',
      subtitle: 'بوابة الدفع الموحدة — الاشتراكات الرقمية والبرمجيات',
      beneficiary: 'محمد الجحفلي',
      whatsapp: '967782611415',
      notice: 'تأكد من مطابقة اسم المستفيد (محمد الجحفلي) قبل إتمام التحويل',
      theme: 'light',
      layout: 'one',
      is_published: true,
      is_demo: true,
      wallets: [
        {
          id: 'ent_jaib',
          wallet_id: 'jaib',
          enabled: true,
          beneficiary: 'محمد الجحفلي',
          accounts: [
            { id: 'acc_jb1', type: 'subscriber', branch: 'الحساب الرسمي — صنعاء', currency: 'YER', number: '782611415', note: '' },
            { id: 'acc_jb2', type: 'subscriber', branch: 'حساب الريال السعودي', currency: 'SAR', number: '782611415', note: 'أرسل صورة السند عبر واتساب بعد التحويل' }
          ]
        },
        {
          id: 'ent_floosak',
          wallet_id: 'floosak',
          enabled: true,
          beneficiary: 'محمد الجحفلي',
          accounts: [
            { id: 'acc_f1', type: 'subscriber', branch: 'الفرع الرئيسي', currency: 'YER', number: '782611415', note: '' }
          ]
        },
        {
          id: 'ent_jawali',
          wallet_id: 'jawali',
          enabled: true,
          beneficiary: 'محمد الجحفلي',
          accounts: [
            { id: 'acc_j1', type: 'subscriber', branch: 'الحساب الرسمي', currency: 'YER', number: '782611415', note: 'للتحويل السريع بالريال اليمني' },
            { id: 'acc_j2', type: 'point', branch: 'نقطة مبيعات الاشتراكات', currency: 'YER', number: '782611415', note: 'أرسل صورة السند عبر واتساب بعد التحويل' }
          ]
        },
        {
          id: 'ent_kuraimi',
          wallet_id: 'kuraimi',
          enabled: true,
          beneficiary: 'محمد الجحفلي',
          accounts: [
            { id: 'acc_k1', type: 'account', branch: 'حساب ريال يمني (صنعاء)', currency: 'YER', number: '782611415', note: 'التحويل عبر كريمي جوال أو حاسب' },
            { id: 'acc_k2', type: 'account', branch: 'حساب ريال سعودي', currency: 'SAR', number: '782611415', note: 'مخصص للاشتراكات المسعّرة بالريال السعودي' },
            { id: 'acc_k3', type: 'account', branch: 'حساب دولار أمريكي', currency: 'USD', number: '782611415', note: 'تواصل عبر واتساب لتأكيد السند' }
          ]
        },
        {
          id: 'ent_onecash',
          wallet_id: 'onecash',
          enabled: true,
          beneficiary: 'محمد الجحفلي',
          accounts: [
            { id: 'acc_oc1', type: 'subscriber', branch: 'الحساب الرسمي', currency: 'YER', number: '782611415', note: '' }
          ]
        },
        {
          id: 'ent_cash',
          wallet_id: 'cash',
          enabled: true,
          beneficiary: 'محمد الجحفلي',
          accounts: [
            { id: 'acc_cs1', type: 'subscriber', branch: 'الحساب الرسمي', currency: 'YER', number: '782611415', note: '' }
          ]
        },
        {
          id: 'ent_sabacash',
          wallet_id: 'sabacash',
          enabled: true,
          beneficiary: 'محمد الجحفلي',
          accounts: [
            { id: 'acc_sc1', type: 'subscriber', branch: 'الحساب الرسمي', currency: 'YER', number: '782611415', note: '' }
          ]
        },
        {
          id: 'ent_pyes',
          wallet_id: 'pyes',
          enabled: true,
          beneficiary: 'محمد الجحفلي',
          accounts: [
            { id: 'acc_py1', type: 'subscriber', branch: 'الحساب الرسمي', currency: 'YER', number: '782611415', note: '' }
          ]
        },
        {
          id: 'ent_remit',
          wallet_id: 'remittance',
          enabled: true,
          beneficiary: 'محمد علي الجحفلي',
          accounts: [
            { id: 'acc_rm1', type: 'transfer', branch: 'شبكة النجم / الامتياز / الحزمي', currency: 'YER', number: '782611415', note: 'حوّل بالاسم الكامل ثم أرسل رقم الحوالة عبر واتساب' },
            { id: 'acc_rm2', type: 'transfer', branch: 'حوالات بالريال السعودي أو الدولار', currency: 'SAR', number: '782611415', note: 'متاح من داخل وخارج اليمن' }
          ]
        }
      ]
    };
  }

  window.AlJahfaliWalletsCatalog = Object.freeze({
    WALLETS,
    WALLET_MAP,
    ACCOUNT_TYPES,
    CURRENCIES,
    getWallet,
    renderWalletIcon,
    createOfficialDemoPage
  });
})(window);

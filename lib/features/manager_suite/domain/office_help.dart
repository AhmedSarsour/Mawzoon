import '../../../core/localization/localized_text.dart';
import 'manager_navigation.dart';

// What each back-office page's "?" says: 3 things on the page, 3 things you
// can do, 1 real example. Pure data. Digits are 0-9, even in Arabic.

/// A page with a "?".
enum OfficeHelpPage {
  /// Today.
  today,

  /// Orders.
  orders,

  /// Customers.
  customers,

  /// Activity log.
  activity,

  /// Inventory.
  inventory,

  /// Recipes (calibrator).
  recipes,

  /// Offers › Coupons.
  coupons,

  /// Offers › Plans.
  plans,

  /// Offers › New dishes.
  drops,

  /// Offers › Sales & refunds.
  sales,

  /// Offers › Deal values.
  settings,
}

/// The "?" page for [tab] (and, on Offers, its [section]).
OfficeHelpPage helpPageFor(ManagerTab tab, [OffersSection? section]) =>
    switch (tab) {
      ManagerTab.today => OfficeHelpPage.today,
      ManagerTab.orders => OfficeHelpPage.orders,
      ManagerTab.customers => OfficeHelpPage.customers,
      ManagerTab.activity => OfficeHelpPage.activity,
      ManagerTab.inventory => OfficeHelpPage.inventory,
      ManagerTab.recipes => OfficeHelpPage.recipes,
      ManagerTab.offers => switch (section ?? OffersSection.coupons) {
          OffersSection.coupons => OfficeHelpPage.coupons,
          OffersSection.plans => OfficeHelpPage.plans,
          OffersSection.drops => OfficeHelpPage.drops,
          OffersSection.sales => OfficeHelpPage.sales,
          OffersSection.settings => OfficeHelpPage.settings,
        },
    };

/// One page's help, resolved to a language.
final class OfficeHelp {
  /// Creates the help.
  const OfficeHelp({
    required this.title,
    required this.here,
    required this.can,
    required this.example,
  });

  /// The sheet's title.
  final String title;

  /// What is on the page (3 lines).
  final List<String> here;

  /// What you can do there (3 lines).
  final List<String> can;

  /// One concrete example.
  final String example;
}

/// The help for [page] in [language].
OfficeHelp helpFor(OfficeHelpPage page, AppLanguage language) {
  final _Help h = _help[page]!;
  String r(LocalizedText t) => t.resolve(language);
  return OfficeHelp(
    title: r(h.title),
    here: h.here.map(r).toList(growable: false),
    can: h.can.map(r).toList(growable: false),
    example: r(h.example),
  );
}

final class _Help {
  const _Help(this.title, this.here, this.can, this.example);
  final LocalizedText title;
  final List<LocalizedText> here;
  final List<LocalizedText> can;
  final LocalizedText example;
}

typedef _L = LocalizedText;

const Map<OfficeHelpPage, _Help> _help = <OfficeHelpPage, _Help>{
  OfficeHelpPage.today: _Help(
    _L(ar: 'صفحة اليوم', en: 'Today'),
    <_L>[
      _L(
        ar: 'كم جمعت، ومقارنته بنفس اليوم من الأسبوع الماضي',
        en: 'What you collected, against the same day last week',
      ),
      _L(
        ar: 'متى يأتي الزبائن: ساعة الذروة باللون البرتقالي',
        en: 'When guests come: the peak hour is the orange bar',
      ),
      _L(
        ar: 'ما يحتاج انتباهك الآن، وأين ذهب المال في الخصومات والإلغاءات',
        en: 'What needs you now, and where money went on discounts and cancellations',
      ),
    ],
    <_L>[
      _L(
        ar: 'تغيير الفترة: اليوم، 7 أيام، 30 يومًا',
        en: 'Switch the span: today, 7 days, 30 days',
      ),
      _L(
        ar: 'الضغط على أي تنبيه لتذهب إليه مباشرة',
        en: 'Tap any alert to jump straight to it',
      ),
      _L(
        ar: 'رؤية أين يتوقف الزبائن قبل أن يطلبوا',
        en: 'See where guests stop before ordering',
      ),
    ],
    _L(
      ar: 'الذروة الساعة 20:00؟ جهّز الدجاج قبل 19:00. وإذا توقف 70% بعد مشاهدة الطبق، فراجع السعر أو الصورة.',
      en: 'Peak at 20:00? Prep the chicken before 19:00. If 70% stop after viewing a plate, look at its price or photo.',
    ),
  ),
  OfficeHelpPage.orders: _Help(
    _L(ar: 'صفحة الطلبات', en: 'Orders'),
    <_L>[
      _L(
        ar: 'كل طلب وحالته الآن: جديد، قيد التحضير، جاهز، مكتمل',
        en: 'Every order and where it is now: new, being made, ready, completed',
      ),
      _L(
        ar: 'من تعامل مع الطلب ومتى، في كل مرحلة',
        en: 'Who handled it and when, at every step',
      ),
      _L(
        ar: 'كيف دُفع الطلب، وإن كان الزبون عائدًا',
        en: 'How it was paid, and whether the guest is a regular',
      ),
    ],
    <_L>[
      _L(
        ar: 'البحث برقم الطلب أو آخر رقمين من الهاتف',
        en: 'Search by order number or the last 2 phone digits',
      ),
      _L(
        ar: 'تصفية الطلبات: جارية، بانتظار الدفع، ملغاة',
        en: 'Filter: active, awaiting payment, cancelled',
      ),
      _L(
        ar: 'فتح أي طلب لرؤية مراحله ودفعه بالتفصيل',
        en: 'Open any order to see its steps and payment',
      ),
    ],
    _L(
      ar: 'زبون يقول «دفعت ولم يصلني شيء»: اكتب آخر رقمين من هاتفه، افتح الطلب، وانظر عند أي مرحلة توقف.',
      en: 'A guest says "I paid and got nothing": type their last 2 digits, open the order, see which step it stopped at.',
    ),
  ),
  OfficeHelpPage.customers: _Help(
    _L(ar: 'صفحة الزبائن', en: 'Customers'),
    <_L>[
      _L(
        ar: 'كل زبون: عدد طلباته وكم أنفق',
        en: 'Every guest: how many orders and how much spent',
      ),
      _L(ar: 'أول طلب وآخر طلب لكل زبون', en: 'Their first and last order'),
      _L(
        ar: 'أختامه نحو الطبق المجاني',
        en: 'Their stamps toward a free plate',
      ),
    ],
    <_L>[
      _L(
        ar: 'الترتيب: الأكثر إنفاقًا، الأحدث، أو من غابوا 30 يومًا',
        en: 'Sort: top spenders, newest, or gone 30 days',
      ),
      _L(
        ar: 'معرفة من يستحق رسالة شكر أو عرض عودة',
        en: 'Spot who deserves a thank-you or a come-back offer',
      ),
      _L(
        ar: 'حذف بيانات زبون طلب ذلك (من زر ⋯)',
        en: 'Erase a guest who asked for it (from ⋯)',
      ),
    ],
    _L(
      ar: 'رتّب حسب «غابوا 30 يومًا»: زبون طلب 12 مرة ثم اختفى يستحق كوبونًا شخصيًا.',
      en: 'Sort by "gone 30 days": a guest with 12 orders who vanished is worth a personal coupon.',
    ),
  ),
  OfficeHelpPage.activity: _Help(
    _L(ar: 'صفحة السجل', en: 'Activity'),
    <_L>[
      _L(
        ar: 'كل تغيير حدث في المطعم: من فعله ومتى',
        en: 'Every change made in the shop: who and when',
      ),
      _L(
        ar: 'الجرد، البضاعة الواصلة، التالف، والإلغاءات',
        en: 'Counts, deliveries, write-offs, cancellations',
      ),
      _L(
        ar: 'تغييرات الأسعار والعروض والفريق',
        en: 'Price, offer and team changes',
      ),
    ],
    <_L>[
      _L(
        ar: 'التصفية حسب القسم: المخزون، الطلبات، المال…',
        en: 'Filter by area: inventory, orders, money…',
      ),
      _L(
        ar: 'الرجوع إلى أي يوم سابق بزر «عرض المزيد»',
        en: 'Go back to earlier days with "Show more"',
      ),
      _L(
        ar: 'معرفة من أوقف طبقًا أو ألغى طلبًا',
        en: 'Find who took a dish off or cancelled an order',
      ),
    ],
    _L(
      ar: 'الكمية في المخزون غريبة؟ صفِّ على «المخزون» لترى من سجّل تالفًا أو جردًا اليوم.',
      en: 'Stock looks wrong? Filter by Inventory to see who logged a count or write-off today.',
    ),
  ),
  OfficeHelpPage.inventory: _Help(
    _L(ar: 'صفحة المخزون', en: 'Inventory'),
    <_L>[
      _L(
        ar: 'ما في المخزن الآن، مقسّمًا حسب المكان',
        en: 'What is on the shelf now, by storage area',
      ),
      _L(
        ar: 'كم طبقًا يكفي كل صنف قبل أن ينفد',
        en: 'How many plates each item still makes',
      ),
      _L(
        ar: 'ما نفد، والأطباق المتوقفة بسببه',
        en: 'What ran out, and which dishes stopped because of it',
      ),
    ],
    <_L>[
      _L(
        ar: 'بدء جرد: تعدّ ما عندك ويُصحَّح الرقم',
        en: 'Start a count: you count, the numbers are corrected',
      ),
      _L(ar: 'تسجيل بضاعة وصلت (من زر ⋯)', en: 'Log a delivery (from ⋯)'),
      _L(
        ar: 'تسجيل تالف، أو إيقاف طبق يدويًا',
        en: 'Log a write-off, or take a dish off by hand',
      ),
    ],
    _L(
      ar: 'وصلت 5 كجم سلمون: اضغط ⋯ ثم «استلام بضاعة»، اختر السلمون واكتب 5. يعود الطبق إلى القائمة تلقائيًا.',
      en: '5 kg of salmon arrived: tap ⋯, then "Receive", pick salmon and type 5. The dish comes back on the menu by itself.',
    ),
  ),
  OfficeHelpPage.recipes: _Help(
    _L(ar: 'صفحة المقادير', en: 'Recipes'),
    <_L>[
      _L(
        ar: 'كل مكوّن، والقيم الغذائية المنشورة له',
        en: 'Every component and its published nutrition',
      ),
      _L(
        ar: 'ما سيراه الضيف من سعرات قبل أن تحفظ',
        en: 'The calories a guest will see, before you save',
      ),
      _L(
        ar: 'ما يسحبه المكوّن من المخزون في الطبق',
        en: 'What the component draws from the store per plate',
      ),
    ],
    <_L>[
      _L(
        ar: 'إدخال قياس دفعة جديدة: بروتين، دهون، كربوهيدرات',
        en: 'Enter a new batch: protein, fat, carbs',
      ),
      _L(
        ar: 'مقارنة الجديد بالمنشور قبل الحفظ',
        en: 'Compare it with what is published before saving',
      ),
      _L(
        ar: 'العودة إلى القيم المنشورة متى شئت',
        en: 'Go back to the published figures at any time',
      ),
    ],
    _L(
      ar: 'دفعة دجاج جاءت أقل دهنًا: اختر صدر الدجاج، أنقص الدهون 1 غ، راجع السعرات الجديدة واحفظ.',
      en: 'A leaner chicken batch: pick the breast, lower fat by 1 g, check the new calories, save.',
    ),
  ),
  OfficeHelpPage.coupons: _Help(
    _L(ar: 'صفحة الكوبونات', en: 'Coupons'),
    <_L>[
      _L(
        ar: 'كل كوبون: خصمه، حدّه، وتاريخ انتهائه',
        en: 'Every coupon: its discount, cap and end date',
      ),
      _L(
        ar: 'أي الكوبونات مفعّلة الآن وأيها متوقف',
        en: 'Which are on now and which are off',
      ),
      _L(
        ar: 'شروطه: أول طلب فقط، أو حد أدنى للطبق',
        en: 'Its rules: first order only, or a minimum plate',
      ),
    ],
    <_L>[
      _L(
        ar: 'إنشاء كوبون جديد بنسبة أو بمبلغ',
        en: 'Create a coupon, percent or fixed',
      ),
      _L(
        ar: 'إيقاف كوبون مؤقتًا بضغطة واحدة',
        en: 'Switch one off with a single tap',
      ),
      _L(
        ar: 'تعديل الخصم أو الحد أو تاريخ الانتهاء',
        en: 'Edit the discount, cap or end date',
      ),
    ],
    _L(
      ar: 'تريد عرضًا ليوم الجمعة فقط؟ أنشئ FRIDAY15 بخصم 15% وحد 80 طلبًا، واجعله ينتهي مساء الجمعة.',
      en: 'A Friday-only deal? Create FRIDAY15 at 15% off, capped at 80 orders, ending Friday night.',
    ),
  ),
  OfficeHelpPage.plans: _Help(
    _L(ar: 'صفحة الخطط', en: 'Plans'),
    <_L>[
      _L(
        ar: 'خطط الوجبات والباقات التي يشتريها الزبائن',
        en: 'The meal plans and packs guests buy',
      ),
      _L(
        ar: 'سعر كل خطة وعدد أطباقها ومدتها',
        en: 'Each plan’s price, plates and length',
      ),
      _L(
        ar: 'مزايا الأعضاء: الخصم والوصول المبكر',
        en: 'Member perks: discount and early access',
      ),
    ],
    <_L>[
      _L(ar: 'إنشاء خطة أو باقة جديدة', en: 'Create a plan or pack'),
      _L(
        ar: 'تعديل السعر أو عدد الأطباق',
        en: 'Change the price or plate count',
      ),
      _L(
        ar: 'إيقاف خطة دون أن يتأثر من اشتراها',
        en: 'Switch a plan off without touching those who bought it',
      ),
    ],
    _L(
      ar: 'باقة 10 أطباق بسعر ₪ 450 لمدة 30 يومًا: الزبون يدفع مرة، ويطلب متى شاء خلال الشهر.',
      en: 'A 10-plate pack at ₪ 450 for 30 days: the guest pays once and orders any time that month.',
    ),
  ),
  OfficeHelpPage.drops: _Help(
    _L(ar: 'صفحة الأطباق الجديدة', en: 'New dishes'),
    <_L>[
      _L(
        ar: 'الأطباق الجديدة التي تُفتح للأعضاء أولًا',
        en: 'New dishes members see first',
      ),
      _L(
        ar: 'موعد فتح كل طبق لجميع الزبائن',
        en: 'When each opens to everyone',
      ),
      _L(
        ar: 'ما يراه الزبون العادي قبل ذلك: «يُفتح قريبًا»',
        en: 'What others see until then: "Opens soon"',
      ),
    ],
    <_L>[
      _L(
        ar: 'إضافة طبق جديد وتحديد موعد فتحه',
        en: 'Add a new dish and set its opening time',
      ),
      _L(ar: 'تقديم الموعد أو تأخيره', en: 'Move the opening earlier or later'),
      _L(ar: 'فتح الطبق للجميع فورًا', en: 'Open it to everyone right now'),
    ],
    _L(
      ar: 'طبق سلمون جديد؟ افتحه للأعضاء اليوم، وللجميع بعد 48 ساعة. الأعضاء يشعرون بقيمة اشتراكهم.',
      en: 'A new salmon dish? Open it to members today and to everyone in 48 hours. Members feel their plan is worth it.',
    ),
  ),
  OfficeHelpPage.sales: _Help(
    _L(ar: 'صفحة المبيعات والاسترداد', en: 'Sales & refunds'),
    <_L>[
      _L(
        ar: 'كل خطة بيعت: متى وبكم',
        en: 'Every plan sold: when and for how much',
      ),
      _L(ar: 'ما استُرد منها ومتى', en: 'Which were refunded, and when'),
      _L(
        ar: 'المبلغ الذي يُعاد للزبون عند الاسترداد',
        en: 'How much goes back to the guest on a refund',
      ),
    ],
    <_L>[
      _L(
        ar: 'استرداد خطة لزبون طلب ذلك',
        en: 'Refund a plan a guest asked to cancel',
      ),
      _L(
        ar: 'رؤية المبلغ المستحق قبل التأكيد',
        en: 'See the amount owed before you confirm',
      ),
      _L(
        ar: 'التأكد أن الخطة لم تُسترد من قبل',
        en: 'Check it wasn’t refunded already',
      ),
    ],
    _L(
      ar: 'زبون يريد إلغاء خطته بعد طبقين: اضغط «استرداد»، والصفحة تقول لك كم تسلّمه بالضبط.',
      en: 'A guest cancels after 2 plates: tap "Refund" and the page tells you exactly what to hand back.',
    ),
  ),
  OfficeHelpPage.settings: _Help(
    _L(ar: 'صفحة قيم العروض', en: 'Deal values'),
    <_L>[
      _L(ar: 'سعر الطبقين وسعر العائلة', en: 'The Duo and Family prices'),
      _L(
        ar: 'هدية الترحيب ومكافأة دعوة صديق',
        en: 'The welcome gift and the invite reward',
      ),
      _L(
        ar: 'كم ختمًا يلزم للطبق المجاني',
        en: 'How many stamps earn a free plate',
      ),
    ],
    <_L>[
      _L(ar: 'تغيير أي قيمة وحفظها', en: 'Change any value and save it'),
      _L(
        ar: 'قيمتان لا تتوافقان؟ لا يُرسل شيء حتى تصحّحهما',
        en: 'Two values that clash are held back until you fix them',
      ),
      _L(
        ar: 'إرسال ما غيّرته فقط، والباقي يبقى كما هو',
        en: 'Only what you changed is sent; the rest stays',
      ),
    ],
    _L(
      ar: 'تريد زيارات أكثر؟ اجعل الطبق المجاني بعد 8 أختام بدل 10، وراقب «زبائن عائدون» في صفحة اليوم.',
      en: 'Want more visits? Make the free plate 8 stamps instead of 10, then watch "returning customers" on Today.',
    ),
  ),
};

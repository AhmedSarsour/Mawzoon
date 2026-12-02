import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../core/menu/mawzoon_catalog.dart';
import '../../../core/pricing/money.dart';
import '../../../core/validation/mask_phone.dart';
import '../../offers/domain/offer_copy.dart' show ltr, shekels;
import 'office.dart';

// Every sentence the office tabs say, as pure functions. Digits are 0-9.

String _t(AppLanguage l, String ar, String en) =>
    l == AppLanguage.arabic ? ar : en;

/// A signed whole percent: `▲ 12%`, `▼ 3%`, or `—` with nothing to compare.
String deltaText(int? percent, AppLanguage language) {
  if (percent == null) return '—';
  if (percent == 0) return '= 0%';
  final String figure = '${percent.abs()}%';
  return '${percent > 0 ? '▲' : '▼'} ${language == AppLanguage.arabic ? ltr(figure) : figure}';
}

/// Which way a change feels: good, bad, or neutral. Cancellations and the like
/// would flip it; the four KPIs here are all "more is better".
int deltaSign(int? percent) =>
    percent == null || percent == 0 ? 0 : percent.sign;

/// Names a discount source for the discounts line.
String discountSourceName(String label, AppLanguage l) => switch (label) {
      'bundle' => _t(l, 'طبقان / عائلة', 'Duo / Family'),
      'credit' => _t(l, 'أطباق الخطط', 'Plan plates'),
      'member' => _t(l, 'بطاقة العضو', 'Member card'),
      'welcome' => _t(l, 'ترحيب', 'Welcome'),
      'stamp' => _t(l, 'أختام', 'Stamps'),
      'referral' => _t(l, 'مكافآت الدعوة', 'Invite rewards'),
      'referral_code' => _t(l, 'رموز الأصدقاء', 'Friend codes'),
      'coupon' => _t(l, 'كوبونات', 'Coupons'),
      _ => label,
    };

/// A funnel step's name.
String funnelStepName(FunnelStep s, AppLanguage l) => switch (s) {
      FunnelStep.appOpen => _t(l, 'فتح التطبيق', 'Opened the app'),
      FunnelStep.plateViewed => _t(l, 'شاهد طبقًا', 'Viewed a plate'),
      FunnelStep.orderTapped => _t(l, 'ضغط اطلب', 'Tapped order'),
      FunnelStep.orderPlaced => _t(l, 'أرسل الطلب', 'Sent the order'),
    };

/// The one sentence under the funnel: the step losing the most people, and the
/// share of those who reached it. Null with nobody lost.
String? funnelDropText(OfficeFunnel funnel, AppLanguage l) {
  final (FunnelStep, FunnelStep, int)? drop = funnel.biggestDrop;
  if (drop == null) return null;
  final int reached =
      funnel.steps.firstWhere(((FunnelStep, int) s) => s.$1 == drop.$1).$2;
  if (reached <= 0) return null;
  final String percent = '${drop.$3 * 100 ~/ reached}%';
  final String from = funnelStepName(drop.$1, l);
  final String to = funnelStepName(drop.$2, l);
  return _t(
    l,
    'أكبر خسارة: من «$from» إلى «$to» (${ltr(percent)} توقفوا)',
    'Biggest loss: from "$from" to "$to" ($percent stopped)',
  );
}

/// `يومين`, `3 أيام`, `11 يومًا`: days after a preposition.
String daysCountedAr(int n) => arabicCounted(
      n,
      one: 'يوم واحد',
      two: 'يومين',
      few: 'أيام',
      many: 'يومًا',
    );

/// An order status for a chip.
String statusName(String status, bool paid, AppLanguage l) => switch (status) {
      'AWAITING_PAYMENT' => _t(l, 'بانتظار الدفع', 'Awaiting payment'),
      'PENDING' || 'ACCEPTED' => paid
          ? _t(l, 'بانتظار الطباخ', 'Waiting for a cook')
          : _t(l, 'جديد', 'New'),
      'ASSEMBLING' => _t(l, 'قيد التحضير', 'Being made'),
      'READY' => _t(l, 'جاهز', 'Ready'),
      'COMPLETED' => _t(l, 'مكتمل', 'Completed'),
      'CANCELLED' => _t(l, 'ملغى', 'Cancelled'),
      _ => status,
    };

/// The orders filter chip's name.
String orderFilterName(OrderFilter f, AppLanguage l) => switch (f) {
      OrderFilter.all => _t(l, 'الكل', 'All'),
      OrderFilter.active => _t(l, 'جارية', 'Active'),
      OrderFilter.unpaid => _t(l, 'بانتظار الدفع', 'Unpaid'),
      OrderFilter.completed => _t(l, 'مكتملة', 'Completed'),
      OrderFilter.cancelled => _t(l, 'ملغاة', 'Cancelled'),
    };

/// How a payment or event happened, in words.
String eventText(OrderEvent e, AppLanguage l) {
  final String who = e.actorName ?? '';
  return switch (e.kind) {
    'placed' => _t(l, 'أُرسل الطلب', 'Order sent'),
    'paid' =>
      who.isEmpty ? _t(l, 'دُفع', 'Paid') : _t(l, 'دُفع · $who', 'Paid · $who'),
    _ => switch (e.toStatus) {
        'ACCEPTED' || 'PENDING' => _t(l, 'وصل المطبخ', 'Reached the kitchen'),
        'ASSEMBLING' => _t(l, 'بدأ المطبخ', 'Kitchen started'),
        'READY' => _t(l, 'جاهز', 'Ready'),
        'COMPLETED' => _t(l, 'سُلّم', 'Handed over'),
        'CANCELLED' => _t(l, 'أُلغي', 'Cancelled'),
        _ => e.toStatus ?? '',
      },
  };
}

/// "Customer …18", or the name and the tail.
String customerLabel(String? name, String? phoneTail, AppLanguage l) {
  final String tail = maskPhone(phoneTail);
  if (name != null && tail.isNotEmpty) return '$name ${ltr(tail)}';
  if (name != null) return name;
  if (tail.isNotEmpty) return '${_t(l, 'زبون', 'Customer')} ${ltr(tail)}';
  return _t(l, 'بلا رقم', 'No number');
}

/// The area names of the activity log.
String areaName(String area, AppLanguage l) => switch (area) {
      'stock' => _t(l, 'المخزون', 'Stock'),
      'recipe' => _t(l, 'المقادير', 'Recipes'),
      'menu' => _t(l, 'القائمة', 'Menu'),
      'prices' => _t(l, 'الأسعار', 'Prices'),
      'offers' => _t(l, 'العروض', 'Offers'),
      'money' => _t(l, 'المال', 'Money'),
      'orders' => _t(l, 'الطلبات', 'Orders'),
      'staff' => _t(l, 'الفريق', 'Staff'),
      _ => area,
    };

/// The areas the log can be filtered by, in order.
const List<String> activityAreas = <String>[
  'stock',
  'recipe',
  'menu',
  'prices',
  'offers',
  'money',
  'orders',
  'staff',
];

/// What one activity row says: a headline and the old → new lines.
final class ActivityText {
  /// Creates the text.
  const ActivityText(this.headline, this.details);

  /// "Khaled counted: Salmon".
  final String headline;

  /// "stock: 4200 ← 3600" lines.
  final List<String> details;
}

/// Writes a row in words. [stockName] resolves an ingredient id to a name; the
/// compiled catalogue is the default, and the raw id is shown if unknown.
ActivityText describeActivity(
  ActivityRow row,
  AppLanguage l, {
  String Function(String id)? stockName,
}) {
  final String who = row.actorName ?? _t(l, 'النظام', 'System');
  String target() {
    final String? raw = row.target;
    if (raw == null) return '';
    if (row.area == 'stock') {
      final String? name = stockName != null
          ? stockName(raw)
          : MawzoonCatalog.optionById(raw)?.name.resolve(l);
      return name ?? raw;
    }
    return raw;
  }

  final String on = target();
  final String what = on.isEmpty ? '' : ': $on';
  final String headline = switch ((row.area, row.action)) {
    ('stock', 'count') => _t(l, '$who جرد$what', '$who counted$what'),
    ('stock', 'delivery') =>
      _t(l, '$who استلم بضاعة$what', '$who received a delivery$what'),
    ('stock', 'write_off') => _t(l, '$who أتلف$what', '$who wrote off$what'),
    ('orders', 'cancel') =>
      _t(l, '$who ألغى الطلب$what', '$who cancelled order$what'),
    (_, 'insert') => _t(
        l,
        '$who أضاف ${areaName(row.area, l)}$what',
        '$who added ${areaName(row.area, l)}$what',
      ),
    (_, 'delete') => _t(
        l,
        '$who حذف ${areaName(row.area, l)}$what',
        '$who removed ${areaName(row.area, l)}$what',
      ),
    _ => _t(
        l,
        '$who عدّل ${areaName(row.area, l)}$what',
        '$who changed ${areaName(row.area, l)}$what',
      ),
  };
  return ActivityText(headline, <String>[
    for (final MapEntry<String, (Object?, Object?)> e in row.changes.entries)
      '${columnName(e.key, l)}: ${_value(e.key, e.value.$1, l)} ← ${_value(e.key, e.value.$2, l)}',
  ]);
}

/// A column's name for the log; the raw name when unknown.
String columnName(String column, AppLanguage l) => switch (column) {
      'stock_minor_units' => _t(l, 'الكمية', 'Quantity'),
      'price_minor_units' => _t(l, 'السعر', 'Price'),
      'value' => _t(l, 'القيمة', 'Value'),
      'active' => _t(l, 'مفعّل', 'On'),
      'welcome_minor_units' => _t(l, 'هدية الترحيب', 'Welcome gift'),
      'duo_minor_units' => _t(l, 'سعر الطبقين', 'Duo price'),
      'family_minor_units' => _t(l, 'سعر العائلة', 'Family price'),
      'stamp_target' => _t(l, 'أختام الطبق المجاني', 'Stamps per free plate'),
      'cancel_reason' => _t(l, 'السبب', 'Reason'),
      _ => column,
    };

String _value(String column, Object? v, AppLanguage l) {
  if (v == null) return '—';
  if (v is bool) return v ? _t(l, 'نعم', 'yes') : _t(l, 'لا', 'no');
  if (v is num &&
      column.endsWith('_minor_units') &&
      column != 'stock_minor_units') {
    return l == AppLanguage.arabic
        ? ltr(shekels(Money(v.toInt()), l))
        : shekels(Money(v.toInt()), l);
  }
  if (v is num && column.endsWith('_basis_points')) {
    final String p = '${v.toInt() ~/ 100}%';
    return l == AppLanguage.arabic ? ltr(p) : p;
  }
  final String s = '$v';
  return l == AppLanguage.arabic ? ltr(s) : s;
}

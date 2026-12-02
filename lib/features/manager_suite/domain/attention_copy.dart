import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../core/menu/mawzoon_catalog.dart';
import '../../offers/domain/offer_copy.dart' show dayMonth, ltr, platesCounted;
import 'attention.dart';
import 'manager_navigation.dart';
import 'office.dart' show OrderFilter;
import 'office_copy.dart' show daysCountedAr;

// What each "needs attention" row says and where its one action leads. Pure.
// Arabic is written to avoid agreeing with a dish name's gender.

/// One row's words.
final class AttentionText {
  /// Creates the words.
  const AttentionText({
    required this.title,
    required this.detail,
    required this.action,
  });

  /// What is wrong.
  final String title;

  /// One line more.
  final String detail;

  /// The one thing to do.
  final String action;
}

/// Where a row's action goes.
typedef AttentionTarget = ({
  ManagerTab tab,
  OffersSection? section,
  OrderFilter? filter,
});

/// The page that fixes [item].
AttentionTarget attentionTarget(AttentionItem item) => switch (item) {
      SoldOutAttention() || RunningLowAttention() => (
          tab: ManagerTab.inventory,
          section: null,
          filter: null
        ),
      UnpaidAttention() => (
          tab: ManagerTab.orders,
          section: null,
          filter: OrderFilter.unpaid,
        ),
      CouponEndingAttention() => (
          tab: ManagerTab.offers,
          section: OffersSection.coupons,
          filter: null,
        ),
    };

/// Whole calendar days from [now] to [end], on the phone's calendar. Counted
/// on dates, not hours, so a 23-hour (clock change) day is still one day.
int calendarDaysUntil(DateTime end, DateTime now) {
  DateTime day(DateTime d) {
    final DateTime l = d.toLocal();
    return DateTime.utc(l.year, l.month, l.day);
  }

  return day(end).difference(day(now)).inDays;
}

/// The words for [item]. [nameOf] resolves a menu component id; the compiled
/// catalogue is the default, and the raw id is shown if unknown.
AttentionText describeAttention(
  AttentionItem item,
  AppLanguage language, {
  required DateTime now,
  String? Function(String id)? nameOf,
}) {
  final bool ar = language == AppLanguage.arabic;
  String t(String a, String e) => ar ? a : e;
  String name(String id) =>
      (nameOf != null
          ? nameOf(id)
          : MawzoonCatalog.optionById(id)?.name.resolve(language)) ??
      id;

  switch (item) {
    case SoldOutAttention(:final List<String> componentIds):
      final int n = componentIds.length;
      return AttentionText(
        title: n == 1
            ? t(
                'نفد: ${name(componentIds.first)}',
                'Sold out: ${name(componentIds.first)}',
              )
            : t(
                arabicCounted(
                  n,
                  one: 'صنف واحد نفد',
                  two: 'صنفان نفدا',
                  few: 'أصناف نفدت',
                  many: 'صنفًا نفد',
                ),
                '$n dishes sold out',
              ),
        detail: n == 1
            ? t('متوقف الآن في القائمة', 'Off the menu until restocked')
            : componentIds.map(name).join(t('، ', ', ')),
        action: t('استلام بضاعة', 'Receive stock'),
      );
    case RunningLowAttention(:final List<(String, int)> components):
      final int n = components.length;
      final (String firstId, int portions) = components.first;
      return AttentionText(
        title: n == 1
            ? '${name(firstId)}: ${t('المتبقي', 'left')} '
                '${platesCounted(portions, language)}'
            : t(
                arabicCounted(
                  n,
                  one: 'صنف واحد قارب النفاد',
                  two: 'صنفان قاربا النفاد',
                  few: 'أصناف قاربت النفاد',
                  many: 'صنفًا قارب النفاد',
                ),
                '$n dishes running low',
              ),
        detail: n == 1
            ? t('قاربت الكمية على النفاد', 'Running low')
            : components
                .map(((String, int) c) => '${name(c.$1)} (${c.$2})')
                .join(t('، ', ', ')),
        action: t('استلام بضاعة', 'Receive stock'),
      );
    case UnpaidAttention(:final int orders):
      return AttentionText(
        title: t(
          arabicCounted(
            orders,
            one: 'طلب واحد لم يُدفع بعد',
            two: 'طلبان لم يُدفعا بعد',
            few: 'طلبات لم تُدفع بعد',
            many: 'طلبًا لم يُدفع بعد',
          ),
          '$orders ${orders == 1 ? 'order' : 'orders'} not paid yet',
        ),
        detail: t('لم يُسجَّل الدفع', 'No payment recorded yet'),
        action: t('عرض', 'View'),
      );
    case CouponEndingAttention(:final String code, :final DateTime endsAt):
      final int days = calendarDaysUntil(endsAt, now);
      final String when = switch (days) {
        <= 0 => t('ينتهي اليوم', 'ends today'),
        1 => t('ينتهي غدًا', 'ends tomorrow'),
        _ => t('ينتهي بعد ${daysCountedAr(days)}', 'ends in $days days'),
      };
      return AttentionText(
        title: t('كوبون ${ltr(code)} $when', 'Coupon $code $when'),
        detail: t(
          'حتى ${dayMonth(endsAt.toLocal(), language)}',
          'Until ${dayMonth(endsAt.toLocal(), language)}',
        ),
        action: t('فتح', 'Open'),
      );
  }
}

/// The card's count: `أمر واحد`, `أمران`, `3 أمور`, `11 أمرًا`.
String mattersCounted(int n, AppLanguage language) =>
    language == AppLanguage.arabic
        ? arabicCounted(
            n,
            one: 'أمر واحد',
            two: 'أمران',
            few: 'أمور',
            many: 'أمرًا',
          )
        : '$n ${n == 1 ? 'item' : 'items'}';

import 'package:flutter/material.dart';

import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../offers/domain/offer_copy.dart' show ltr;
import '../domain/customer_erasure.dart';
import '../domain/office.dart';
import '../domain/office_copy.dart';
import 'erase_customer_sheet.dart';
import 'office_widgets.dart';

/// Who comes back and who stopped. A customer is one verified phone (or an
/// account that never confirmed one), shown by name and the last 2 digits.
class OfficeCustomersScreen extends StatefulWidget {
  /// Creates the screen. [now] is injectable for tests.
  const OfficeCustomersScreen({
    required this.office,
    this.eraser,
    this.now,
    super.key,
  });

  /// Erases a customer who asked by email. Null: no such button.
  final CustomerEraser? eraser;

  /// Where the list comes from.
  final OfficeGateway office;

  /// The time "last order" is measured from; defaults to the phone's clock.
  final DateTime? now;

  /// Customers per page.
  static const int pageSize = 50;

  @override
  State<OfficeCustomersScreen> createState() => _OfficeCustomersScreenState();
}

class _OfficeCustomersScreenState extends State<OfficeCustomersScreen> {
  CustomerSort _sort = CustomerSort.spend;
  List<OfficeCustomer> _rows = <OfficeCustomer>[];
  bool _loading = true;
  bool _failed = false;
  bool _more = false;
  bool _end = false;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    final int gen = ++_gen;
    setState(() {
      if (more) {
        _more = true;
      } else {
        _loading = true;
      }
    });
    final List<OfficeCustomer>? page = await widget.office.customers(
      _sort,
      offset: more ? _rows.length : 0,
      limit: OfficeCustomersScreen.pageSize,
    );
    if (!mounted || gen != _gen) return;
    setState(() {
      _loading = false;
      _more = false;
      _failed = page == null;
      if (page != null) {
        _rows = more ? <OfficeCustomer>[..._rows, ...page] : page;
        _end = page.length < OfficeCustomersScreen.pageSize;
      }
    });
  }

  String _ago(DateTime? at, AppLanguage language) {
    if (at == null) return '—';
    final int days =
        (widget.now ?? DateTime.now()).difference(at).inDays.clamp(0, 99999);
    if (days == 0) return language == AppLanguage.arabic ? 'اليوم' : 'Today';
    return language == AppLanguage.arabic
        ? 'قبل ${daysCountedAr(days)}'
        : '$days ${days == 1 ? 'day' : 'days'} ago';
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    return Column(
      children: <Widget>[
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            context.space.comfortable,
            0,
            context.space.comfortable,
            context.space.snug,
          ),
          child: OfficeChips(
            chips: <OfficeChip>[
              for (final CustomerSort s in CustomerSort.values)
                OfficeChip(
                  label: switch (s) {
                    CustomerSort.spend => t('الأكثر إنفاقًا', 'Top spenders'),
                    CustomerSort.recent => t('الأحدث', 'Most recent'),
                    CustomerSort.away => t('غابوا 30 يومًا', 'Away 30 days'),
                  },
                  active: s == _sort,
                  onTap: () {
                    _sort = s;
                    _load();
                  },
                ),
            ],
          ),
        ),
        Expanded(
          child: _rows.isEmpty
              ? OfficeStatus(
                  loading: _loading,
                  failed: _failed,
                  emptyText: t('لا زبائن بعد', 'No customers yet'),
                  onRetry: _load,
                )
              : ListView(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    context.space.comfortable,
                    0,
                    context.space.comfortable,
                    context.space.section,
                  ),
                  children: <Widget>[
                    for (final OfficeCustomer c in _rows)
                      Padding(
                        padding: EdgeInsetsDirectional.only(
                          bottom: context.space.snug,
                        ),
                        child: _CustomerTile(
                          customer: c,
                          lastOrder: _ago(c.lastAt, language),
                        ),
                      ),
                    if (!_end)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OfficeChip(
                          label: _more
                              ? t('جارٍ التحميل…', 'Loading…')
                              : t('عرض المزيد', 'Load more'),
                          active: false,
                          onTap: () {
                            if (!_more) _load(more: true);
                          },
                        ),
                      ),
                    MawzoonText(
                      t(
                        'الزبون هنا رقم هاتف مؤكَّد. من أعاد تثبيت التطبيق دون تأكيد رقمه يظهر مرتين.',
                        'A customer here is a confirmed phone. Someone who reinstalls without confirming appears twice.',
                      ),
                      style: context.type.caption,
                      color: context.colors.inkFaint,
                    ),
                  ],
                ),
        ),
        if (widget.eraser != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: context.space.comfortable,
                vertical: context.space.tight,
              ),
              child: OfficeChip(
                key: const ValueKey<String>('customers.erase'),
                label: t('حذف زبون (طلب حذف)', 'Erase a customer (deletion request)'),
                active: false,
                onTap: () => showEraseCustomerSheet(
                  context,
                  eraser: widget.eraser!,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// `يومًا` agreed for "N days ago" in Arabic (the number leads).
String daysCountedAr(int n) => arabicCounted(
      n,
      one: 'يوم واحد',
      two: 'يومين',
      few: 'أيام',
      many: 'يومًا',
    );

class _CustomerTile extends StatelessWidget {
  const _CustomerTile({required this.customer, required this.lastOrder});

  final OfficeCustomer customer;
  final String lastOrder;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final OfficeCustomer c = customer;
    final String who = c.hasPhone || c.name != null
        ? customerLabel(c.name, c.phoneTail, language)
        : (ar ? 'بلا رقم' : 'No number');
    final String stamps = c.stamps == null || c.stampTarget == null
        ? ''
        : ' · ${ar ? 'أختام' : 'stamps'} ${c.stamps}/${c.stampTarget}';
    final String spent =
        ar ? ltr(c.spent.format(language)) : c.spent.format(language);
    return OfficeCard(
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                MawzoonText(who, style: context.type.dishName),
                MawzoonText(
                  '${ar ? arabicOrders(c.orders) : '${c.orders} orders'} · '
                  '${ar ? 'آخر طلب' : 'last order'} $lastOrder$stamps',
                  style: context.type.caption,
                  color: context.colors.inkSoft,
                ),
              ],
            ),
          ),
          MawzoonText(spent, style: context.type.body),
        ],
      ),
    );
  }
}

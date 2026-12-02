import 'package:flutter/material.dart';

import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../offers/domain/offer_copy.dart' show ltr, shekels;
import '../domain/customer_erasure.dart';
import '../domain/office.dart';
import '../domain/office_copy.dart';
import '../domain/office_help.dart';
import 'erase_customer_sheet.dart';
import 'manager_layout.dart';
import 'office_page_header.dart';
import 'office_segmented.dart';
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
    final CustomerEraser? eraser = widget.eraser;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        OfficePageHeader(
          title: t('الزبائن', 'Customers'),
          help: OfficeHelpPage.customers,
          trailing: <Widget>[
            OfficeSegmented<CustomerSort>(
              values: CustomerSort.values,
              selected: _sort,
              label: (CustomerSort s) => switch (s) {
                CustomerSort.spend => t('الأكثر إنفاقًا', 'Top spenders'),
                CustomerSort.recent => t('الأحدث', 'Most recent'),
                CustomerSort.away => t('غابوا 30 يومًا', 'Away 30 days'),
              },
              onSelected: (CustomerSort s) {
                _sort = s;
                _load();
              },
            ),
            // Rare and irreversible: behind "⋯", not on the page.
            if (eraser != null)
              OfficeMenuButton(
                key: const ValueKey<String>('customers.more'),
                actions: <OfficeMenuAction>[
                  OfficeMenuAction(
                    key: const ValueKey<String>('customers.erase'),
                    label: t(
                      'حذف زبون (طلب حذف)',
                      'Erase a customer (deletion request)',
                    ),
                    icon: Icons.person_remove_outlined,
                    onTap: () =>
                        showEraseCustomerSheet(context, eraser: eraser),
                  ),
                ],
              ),
          ],
        ),
        Expanded(
          child: _rows.isEmpty
              ? OfficeStatus(
                  loading: _loading,
                  failed: _failed,
                  emptyText: t('لا زبائن بعد', 'No customers yet'),
                  onRetry: _load,
                )
              : Opacity(
                  opacity: _loading ? ManagerLayout.staleOpacity : 1,
                  child: SingleChildScrollView(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      context.space.comfortable,
                      0,
                      context.space.comfortable,
                      context.space.section,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        OfficeList(
                          rows: <Widget>[
                            for (final OfficeCustomer c in _rows)
                              _CustomerTile(
                                customer: c,
                                lastOrder: _ago(c.lastAt, language),
                                firstOrder: c.firstAt == null
                                    ? null
                                    : _ago(c.firstAt, language),
                              ),
                          ],
                        ),
                        SizedBox(height: context.space.base),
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
                ),
        ),
      ],
    );
  }
}

class _CustomerTile extends StatelessWidget {
  const _CustomerTile({
    required this.customer,
    required this.lastOrder,
    this.firstOrder,
  });

  final OfficeCustomer customer;
  final String lastOrder;
  final String? firstOrder;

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
        : ' · ${ar ? 'أختام' : 'stamps'} ${ltr('${c.stamps}/${c.stampTarget}')}';
    final String first = firstOrder == null
        ? ''
        : ' · ${ar ? 'أول طلب' : 'first order'} $firstOrder';
    return Padding(
      padding: EdgeInsetsDirectional.all(context.space.base),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                MawzoonText(
                  who,
                  style: context.type.dishName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                MawzoonText(
                  '${ar ? arabicOrders(c.orders) : '${c.orders} orders'} · '
                  '${ar ? 'آخر طلب' : 'last order'} $lastOrder$first$stamps',
                  style: context.type.caption,
                  color: context.colors.inkSoft,
                ),
              ],
            ),
          ),
          SizedBox(width: context.space.snug),
          ltrText(
            context,
            shekels(c.spent, language),
            context.type.body,
            color: context.colors.ink,
          ),
        ],
      ),
    );
  }
}

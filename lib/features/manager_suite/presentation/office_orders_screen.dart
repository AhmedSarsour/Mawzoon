import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../offers/domain/offer_copy.dart' show ltr;
import '../domain/office.dart';
import '../domain/office_copy.dart';
import 'office_widgets.dart';

/// "Where is 214? Who took the cash?": the orders log with filters, a search
/// on the order number or the last 2 digits of the phone, "load more" by
/// keyset, and one order's timeline. Phones are never shown beyond `…18`.
class OfficeOrdersScreen extends StatefulWidget {
  /// Creates the screen. [today] is injectable for tests.
  const OfficeOrdersScreen({required this.office, this.today, super.key});

  /// Where the orders come from.
  final OfficeGateway office;

  /// The day the span ends on; defaults to the phone's date.
  final DateTime? today;

  @override
  State<OfficeOrdersScreen> createState() => _OfficeOrdersScreenState();
}

class _OfficeOrdersScreenState extends State<OfficeOrdersScreen> {
  OfficeRange _range = OfficeRange.week;
  OrderFilter _filter = OrderFilter.all;
  final TextEditingController _search = TextEditingController();
  List<OfficeOrderRow> _rows = <OfficeOrderRow>[];
  int? _next;
  bool _loading = true;
  bool _failed = false;
  bool _more = false;
  String? _selected;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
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
    final (DateTime from, DateTime to) =
        _range.span(widget.today ?? DateTime.now());
    final String q = _search.text.trim();
    final OrdersPage? page = await widget.office.orders(
      from: from,
      to: to,
      filter: _filter,
      search: q.isEmpty ? null : q,
      before: more ? _next : null,
    );
    if (!mounted || gen != _gen) return;
    setState(() {
      _loading = false;
      _more = false;
      _failed = page == null;
      if (page != null) {
        _rows = more ? <OfficeOrderRow>[..._rows, ...page.rows] : page.rows;
        _next = page.nextBefore;
        if (!more) _selected = null;
      }
    });
  }

  void _open(OfficeOrderRow row, bool wide) {
    if (wide) {
      setState(() => _selected = row.id);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.colors.canvas,
      builder: (BuildContext context) => FractionallySizedBox(
        heightFactor: 0.85,
        child: OrderDetailView(office: widget.office, row: row),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final Widget controls = Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        context.space.comfortable,
        0,
        context.space.comfortable,
        context.space.snug,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            key: const ValueKey<String>('orders.search'),
            controller: _search,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(9),
            ],
            onSubmitted: (_) => _load(),
            style: context.type.body,
            decoration: InputDecoration(
              isDense: true,
              hintText: t(
                'رقم الطلب أو آخر رقمين من الهاتف',
                'Order number, or the last 2 digits of the phone',
              ),
              suffixIcon: IconButton(
                tooltip: t('بحث', 'Search'),
                onPressed: _load,
                icon: const Icon(Icons.search_rounded),
              ),
            ),
          ),
          SizedBox(height: context.space.snug),
          OfficeChips(
            chips: <OfficeChip>[
              for (final OrderFilter f in OrderFilter.values)
                OfficeChip(
                  label: orderFilterName(f, language),
                  active: f == _filter,
                  onTap: () {
                    _filter = f;
                    _load();
                  },
                ),
            ],
          ),
          SizedBox(height: context.space.snug),
          OfficeChips(
            chips: <OfficeChip>[
              for (final OfficeRange r in OfficeRange.values)
                OfficeChip(
                  label: switch (r) {
                    OfficeRange.today => t('اليوم', 'Today'),
                    OfficeRange.week => t('7 أيام', '7 days'),
                    OfficeRange.month => t('30 يومًا', '30 days'),
                  },
                  active: r == _range,
                  onTap: () {
                    _range = r;
                    _load();
                  },
                ),
            ],
          ),
        ],
      ),
    );
    final Widget list = _rows.isEmpty
        ? OfficeStatus(
            loading: _loading,
            failed: _failed,
            emptyText: t('لا طلبات تطابق هذا', 'No orders match'),
            onRetry: _load,
          )
        : LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) {
              final bool wide = box.maxWidth >= 900;
              final Widget rows = ListView(
                padding: EdgeInsetsDirectional.fromSTEB(
                  context.space.comfortable,
                  0,
                  wide ? context.space.snug : context.space.comfortable,
                  context.space.section,
                ),
                children: <Widget>[
                  for (final OfficeOrderRow r in _rows)
                    Padding(
                      padding: EdgeInsetsDirectional.only(
                          bottom: context.space.snug),
                      child: _OrderTile(
                        row: r,
                        selected: wide && r.id == _selected,
                        onTap: () => _open(r, wide),
                      ),
                    ),
                  if (_next != null)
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
                ],
              );
              if (!wide) return rows;
              final OfficeOrderRow? sel = _rows
                  .where((OfficeOrderRow r) => r.id == _selected)
                  .firstOrNull;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(flex: 3, child: rows),
                  Expanded(
                    flex: 2,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(
                        end: context.space.comfortable,
                      ),
                      child: sel == null
                          ? OfficeStatus(
                              emptyText: t(
                                'اختر طلبًا لترى مراحله',
                                'Pick an order to see its steps',
                              ),
                            )
                          : OrderDetailView(
                              key: ValueKey<String>(sel.id),
                              office: widget.office,
                              row: sel,
                            ),
                    ),
                  ),
                ],
              );
            },
          );
    return Column(
      children: <Widget>[controls, Expanded(child: list)],
    );
  }
}

class _OrderTile extends StatelessWidget {
  const _OrderTile({
    required this.row,
    required this.selected,
    required this.onTap,
  });

  final OfficeOrderRow row;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final DateTime at = row.createdAt.toLocal();
    final String hh = at.hour.toString().padLeft(2, '0');
    final String mm = at.minute.toString().padLeft(2, '0');
    final String who = customerLabel(row.customerName, row.phoneTail, language);
    return OfficeCard(
      selected: selected,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              ltrText(
                context,
                '#${row.number}',
                context.type.dishName,
              ),
              SizedBox(width: context.space.snug),
              ltrText(
                context,
                '$hh:$mm',
                context.type.caption,
                color: context.colors.inkSoft,
              ),
              const Spacer(),
              MawzoonText(
                statusName(row.status, row.paid, language),
                style: context.type.caption,
                color: row.status == 'CANCELLED'
                    ? context.colors.ember
                    : context.colors.inkSoft,
              ),
            ],
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: MawzoonText(
                  '$who${row.returning ? ' · ${ar ? 'عائد' : 'returning'}' : ''}',
                  style: context.type.body,
                ),
              ),
              ltrText(
                context,
                row.total.format(language),
                context.type.body,
              ),
            ],
          ),
          if (row.discountLabel != null || row.plates > 0)
            MawzoonText(
              <String>[
                if (row.plates > 0)
                  ar ? arabicPlates(row.plates) : '${row.plates} plates',
                if (row.discountLabel != null)
                  discountSourceName(row.discountLabel!, language),
              ].join(' · '),
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
        ],
      ),
    );
  }
}

/// One order in full: plates, who it is, the timeline and the payment.
class OrderDetailView extends StatefulWidget {
  /// Creates the view for [row]; the rest is read from the server.
  const OrderDetailView({required this.office, required this.row, super.key});

  /// Where the detail comes from.
  final OfficeGateway office;

  /// The list line, shown at once while the detail loads.
  final OfficeOrderRow row;

  @override
  State<OrderDetailView> createState() => _OrderDetailViewState();
}

class _OrderDetailViewState extends State<OrderDetailView> {
  OfficeOrderDetail? _detail;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.office.order(widget.row.id).then((OfficeOrderDetail? d) {
      if (mounted) {
        setState(() {
          _detail = d;
          _failed = d == null;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final OfficeOrderRow r = widget.row;
    final OfficeOrderDetail? d = _detail;
    final String? note = d?.note;
    String clock(DateTime at) {
      final DateTime l = at.toLocal();
      return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
    }

    final List<Widget> steps = <Widget>[
      if (d != null && d.events.isNotEmpty)
        for (final OrderEvent e in d.events)
          _Step(time: clock(e.at), text: eventText(e, language))
      else
        // Before Module 15 nothing was recorded: say only what is known.
        _Step(time: clock(r.createdAt), text: t('أُرسل الطلب', 'Order sent')),
    ];
    return OfficeCard(
      child: ListView(
        shrinkWrap: true,
        children: <Widget>[
          Row(
            children: <Widget>[
              ltrText(context, '#${r.number}', context.type.display),
              const Spacer(),
              MawzoonText(
                statusName(r.status, r.paid, language),
                style: context.type.caption,
                color: context.colors.inkSoft,
              ),
            ],
          ),
          MawzoonText(
            <String>[
              customerLabel(r.customerName, r.phoneTail, language),
              if (r.customerOrders > 0)
                t('الطلب رقم ${r.customerOrders} له',
                    'order ${r.customerOrders} for them'),
            ].join(' · '),
            key: const ValueKey<String>('detail.customer'),
            style: context.type.caption,
            color: context.colors.inkSoft,
          ),
          SizedBox(height: context.space.snug),
          if (d != null)
            for (final String title in d.plateTitles)
              MawzoonText(title, style: context.type.body),
          if (note != null)
            MawzoonText(
              t('ملاحظة: $note', 'Note: $note'),
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
          if (_failed)
            MawzoonText(
              t('تعذّر تحميل التفاصيل', "Couldn't load the details"),
              style: context.type.caption,
              color: context.colors.ember,
            ),
          SizedBox(height: context.space.base),
          MawzoonText(t('المراحل', 'Steps'), style: context.type.capsuleLabel),
          SizedBox(height: context.space.tight),
          ...steps,
          if (d != null && d.payments.isNotEmpty) ...<Widget>[
            SizedBox(height: context.space.base),
            MawzoonText(t('الدفع', 'Payment'),
                style: context.type.capsuleLabel),
            for (final OrderPayment p in d.payments)
              MawzoonText(
                <String>[
                  p.method,
                  if (ar)
                    ltr(p.amount.format(language))
                  else
                    p.amount.format(language),
                  if (p.staffName != null) p.staffName!,
                ].join(' · '),
                style: context.type.caption,
                color: context.colors.inkSoft,
              ),
          ],
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.time, required this.text});

  final String time;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsetsDirectional.only(bottom: context.space.tight),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 52,
              child: ltrText(
                context,
                time,
                context.type.caption,
                color: context.colors.inkSoft,
              ),
            ),
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.colors.ember,
              ),
            ),
            SizedBox(width: context.space.snug),
            Expanded(child: MawzoonText(text, style: context.type.body)),
          ],
        ),
      );
}

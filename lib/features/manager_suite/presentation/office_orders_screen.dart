import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../core/pricing/money.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../offers/domain/offer_copy.dart' show ltr, shekels;
import '../domain/office.dart';
import '../domain/office_copy.dart';
import '../domain/office_help.dart';
import 'manager_layout.dart';
import 'office_page_header.dart';
import 'office_segmented.dart';
import 'office_widgets.dart';

/// "Where is 214? Who took the cash?": the orders log with filters, a search
/// on the order number or the last 2 digits of the phone, "load more" by
/// keyset, and one order's timeline. Phones are never shown beyond `…18`.
class OfficeOrdersScreen extends StatefulWidget {
  /// Creates the screen. [today] is injectable for tests.
  const OfficeOrdersScreen({
    required this.office,
    this.today,
    this.initialFilter,
    super.key,
  });

  /// The filter an alert asked for. It opens on 30 days then, so nothing the
  /// alert counted falls outside the span.
  final OrderFilter? initialFilter;

  /// Where the orders come from.
  final OfficeGateway office;

  /// The day the span ends on; defaults to the phone's date.
  final DateTime? today;

  @override
  State<OfficeOrdersScreen> createState() => _OfficeOrdersScreenState();
}

class _OfficeOrdersScreenState extends State<OfficeOrdersScreen> {
  late OfficeRange _range =
      widget.initialFilter == null ? OfficeRange.week : OfficeRange.month;
  late OrderFilter _filter = widget.initialFilter ?? OrderFilter.all;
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
    final Widget search = TextField(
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
        filled: true,
        fillColor: officeCardColor(context),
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
    );
    final Widget filters = OfficeSegmented<OrderFilter>(
      values: OrderFilter.values,
      selected: _filter,
      label: (OrderFilter f) => orderFilterName(f, language),
      onSelected: (OrderFilter f) {
        _filter = f;
        _load();
      },
    );
    final Widget controls = Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        context.space.comfortable,
        0,
        context.space.comfortable,
        context.space.base,
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) =>
            box.maxWidth >= ManagerLayout.splitBreakpoint
                ? Row(
                    children: <Widget>[
                      Expanded(child: search),
                      SizedBox(width: context.space.base),
                      ConstrainedBox(
                        constraints:
                            BoxConstraints(maxWidth: box.maxWidth * 0.65),
                        child: filters,
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      search,
                      SizedBox(height: context.space.snug),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: filters,
                      ),
                    ],
                  ),
      ),
    );
    final Widget list = _rows.isEmpty
        ? OfficeStatus(
            loading: _loading,
            failed: _failed,
            emptyText: t('لا طلبات تطابق هذا', 'No orders match'),
            onRetry: _load,
          )
        : Opacity(
            opacity: _loading ? ManagerLayout.staleOpacity : 1,
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints box) =>
                  _split(context, box.maxWidth >= ManagerLayout.splitBreakpoint),
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        OfficePageHeader(
          title: t('الطلبات', 'Orders'),
          help: OfficeHelpPage.orders,
          trailing: <Widget>[
            OfficeSegmented<OfficeRange>(
              values: OfficeRange.values,
              selected: _range,
              label: (OfficeRange r) => switch (r) {
                OfficeRange.today => t('اليوم', 'Today'),
                OfficeRange.week => t('7 أيام', '7 days'),
                OfficeRange.month => t('30 يومًا', '30 days'),
              },
              onSelected: (OfficeRange r) {
                _range = r;
                _load();
              },
            ),
          ],
        ),
        controls,
        Expanded(child: list),
      ],
    );
  }

  /// The list; on wide, with the picked order open beside it (the first one
  /// until another is picked, so the pane is never an empty box).
  Widget _split(BuildContext context, bool wide) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final OfficeOrderRow sel = _rows.firstWhere(
      (OfficeOrderRow r) => r.id == _selected,
      orElse: () => _rows.first,
    );
    final Widget rows = SingleChildScrollView(
      key: const ValueKey<String>('orders.list'),
      padding: EdgeInsetsDirectional.fromSTEB(
        context.space.comfortable,
        0,
        wide ? context.space.base : context.space.comfortable,
        context.space.section,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          OfficeList(
            rows: <Widget>[
              for (final OfficeOrderRow r in _rows)
                _OrderTile(
                  key: ValueKey<String>('order.${r.number}'),
                  row: r,
                  selected: wide && r.id == sel.id,
                  onTap: () => _open(r, wide),
                ),
            ],
          ),
          if (_next != null) ...<Widget>[
            SizedBox(height: context.space.base),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OfficeChip(
                label: _more
                    ? (ar ? 'جارٍ التحميل…' : 'Loading…')
                    : (ar ? 'عرض المزيد' : 'Load more'),
                active: false,
                onTap: () {
                  if (!_more) _load(more: true);
                },
              ),
            ),
          ],
        ],
      ),
    );
    if (!wide) return rows;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(child: rows),
        Padding(
          padding: EdgeInsetsDirectional.only(
            end: context.space.comfortable,
            bottom: context.space.comfortable,
          ),
          child: SizedBox(
            width: ManagerLayout.detailPaneWidth,
            child: OrderDetailView(
              key: ValueKey<String>(sel.id),
              office: widget.office,
              row: sel,
            ),
          ),
        ),
      ],
    );
  }
}

/// The colour a status asks for: money missing, being worked on, ready, or
/// nothing to do.
Color? _statusTone(BuildContext context, String status, bool paid) =>
    switch (status) {
      'AWAITING_PAYMENT' => context.colors.protein,
      'PENDING' || 'ACCEPTED' =>
        paid ? context.colors.carb : context.colors.protein,
      'ASSEMBLING' => context.colors.carb,
      'READY' => context.colors.olive,
      _ => null,
    };

String _clock(DateTime at) {
  final DateTime l = at.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

String _money(Money m, AppLanguage l) =>
    l == AppLanguage.arabic ? ltr(shekels(m, l)) : shekels(m, l);

class _OrderTile extends StatelessWidget {
  const _OrderTile({
    required this.row,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final OfficeOrderRow row;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final String who = customerLabel(row.customerName, row.phoneTail, language);
    return TactileFeedbackWell(
      onPressed: onTap,
      selected: selected,
      child: Container(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: context.space.base,
          vertical: context.space.base,
        ),
        decoration: BoxDecoration(
          color: selected ? context.colors.structureElevated : null,
          border: BorderDirectional(
            start: BorderSide(
              color: selected ? context.colors.ember : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        child: Row(
          children: <Widget>[
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 56),
              child: ltrText(context, '#${row.number}', context.type.dishName),
            ),
            SizedBox(width: context.space.snug),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  MawzoonText(
                    '$who${row.returning ? ' · ${ar ? 'عائد' : 'returning'}' : ''}',
                    style: context.type.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  MawzoonText(
                    <String>[
                      if (row.plates > 0)
                        ar ? arabicPlates(row.plates) : '${row.plates} plates',
                      ltr(_clock(row.createdAt)),
                      if (row.discountLabel != null)
                        discountSourceName(row.discountLabel!, language),
                    ].join(' · '),
                    style: context.type.caption,
                    color: context.colors.inkFaint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            SizedBox(width: context.space.snug),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  ltrText(
                    context,
                    shekels(row.total, language),
                    context.type.body,
                    color: context.colors.ink,
                  ),
                  OfficeTag(
                    statusName(row.status, row.paid, language),
                    tone: _statusTone(context, row.status, row.paid),
                  ),
                ],
              ),
            ),
          ],
        ),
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
    final List<(String, String)> steps = d != null && d.events.isNotEmpty
        ? <(String, String)>[
            for (final OrderEvent e in d.events)
              (_clock(e.at), eventText(e, language)),
          ]
        // Before Module 15 nothing was recorded: say only what is known.
        : <(String, String)>[
            (_clock(r.createdAt), t('أُرسل الطلب', 'Order sent')),
          ];
    return OfficeCard(
      child: ListView(
        shrinkWrap: true,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: context.space.snug,
            children: <Widget>[
              ltrText(context, '#${r.number}', context.type.display),
              OfficeTag(
                statusName(r.status, r.paid, language),
                tone: _statusTone(context, r.status, r.paid),
              ),
            ],
          ),
          SizedBox(height: context.space.snug),
          MawzoonText(
            <String>[
              customerLabel(r.customerName, r.phoneTail, language),
              if (r.customerOrders > 0)
                t(
                  'الطلب رقم ${r.customerOrders} له',
                  'order ${r.customerOrders} for them',
                ),
            ].join(' · '),
            key: const ValueKey<String>('detail.customer'),
            style: context.type.caption,
            color: context.colors.inkSoft,
          ),
          MawzoonText(
            '${t('المجموع', 'Total')}: ${_money(r.total, language)}',
            style: context.type.sectionTitle,
          ),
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
          SizedBox(height: context.space.snug),
          for (int i = 0; i < steps.length; i++)
            _Step(
              time: steps[i].$1,
              text: steps[i].$2,
              latest: i == steps.length - 1,
            ),
          if (d != null && d.payments.isNotEmpty) ...<Widget>[
            SizedBox(height: context.space.base),
            MawzoonText(
              t('الدفع', 'Payment'),
              style: context.type.capsuleLabel,
            ),
            for (final OrderPayment p in d.payments)
              MawzoonText(
                <String>[
                  p.method,
                  _money(p.amount, language),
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

/// One step on a line; the latest stands out.
class _Step extends StatelessWidget {
  const _Step({required this.time, required this.text, required this.latest});

  final String time;
  final String text;
  final bool latest;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Column(
              children: <Widget>[
                Container(
                  width: 11,
                  height: 11,
                  margin: EdgeInsetsDirectional.only(top: context.space.snug),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color:
                        latest ? context.colors.ember : context.colors.olive,
                  ),
                ),
                if (!latest)
                  Expanded(
                    child: Container(width: 2, color: context.colors.hairline),
                  ),
              ],
            ),
            SizedBox(width: context.space.base),
            Expanded(
              child: Padding(
                padding: EdgeInsetsDirectional.only(bottom: context.space.snug),
                child: MawzoonText(text, style: context.type.body),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.topEnd,
              child: ltrText(
                context,
                time,
                context.type.caption,
                color: context.colors.inkSoft,
              ),
            ),
          ],
        ),
      );
}

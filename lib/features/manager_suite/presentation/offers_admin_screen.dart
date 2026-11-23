import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/localization/localized_text.dart';
import '../../../core/menu/ingredient_option.dart';
import '../../../core/menu/mawzoon_catalog.dart';
import '../../../core/pricing/money.dart';
import '../../../core/pricing/offer_discount.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../curated_menu/data/signature_plate_catalog.dart';
import '../../curated_menu/domain/signature_plate.dart';
import '../../offers/domain/offer_copy.dart';
import '../domain/admin_input.dart';
import '../domain/offers_admin.dart';
import '../domain/office.dart' show OfferSettingsAdmin;
import 'inventory_screen.dart' show ManagerMetrics;
import 'offer_settings_panel.dart';

enum _Section { coupons, plans, drops, sales, settings }

/// The manager's offers desk: coupons, plans, held-back dishes, refunds.
///
/// Shown only to a manager account (the shell asks `isManager`); the server
/// checks every write again, so hiding this is a courtesy, not the lock.
class OffersAdminScreen extends StatefulWidget {
  /// Creates the screen.
  const OffersAdminScreen({required this.admin, this.settings, super.key});

  /// The deal values editor. Null: no "Deal values" section.
  final OfferSettingsAdmin? settings;

  /// Where the data lives.
  final OffersAdmin admin;

  @override
  State<OffersAdminScreen> createState() => _OffersAdminScreenState();
}

class _OffersAdminScreenState extends State<OffersAdminScreen> {
  _Section _section = _Section.coupons;
  List<AdminCoupon>? _coupons;
  List<AdminPlan>? _plans;
  List<AdminDrop>? _drops;
  List<AdminSale>? _sales;
  bool _failed = false;
  bool _loading = true;
  LocalizedText? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool get _ar => context.appLanguage == AppLanguage.arabic;
  String _t(String ar, String en) => _ar ? ar : en;

  Future<void> _load() async {
    setState(() => _loading = true);
    final _Section section = _section;
    final bool ok = switch (section) {
      _Section.coupons => (_coupons = await widget.admin.coupons()) != null,
      _Section.plans => (_plans = await widget.admin.plans()) != null,
      _Section.drops => (_drops = await widget.admin.drops()) != null,
      _Section.sales => (_sales = await widget.admin.sales()) != null,
      // The panel loads its own values.
      _Section.settings => true,
    };
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = !ok;
    });
  }

  void _go(_Section next) {
    if (next == _section) return;
    setState(() {
      _section = next;
      _notice = null;
    });
    _load();
  }

  /// Shows what a write did, then reloads.
  Future<void> _after(AdminResult result) async {
    setState(() {
      _notice = switch (result) {
        AdminResult.ok => const LocalizedText(ar: 'تم الحفظ', en: 'Saved'),
        AdminResult.notManager => const LocalizedText(
            ar: 'هذا الحساب ليس حساب مدير',
            en: 'This account is not a manager',
          ),
        AdminResult.invalid => const LocalizedText(
            ar: 'رفض الخادم هذه القيم. راجع الحدود',
            en: 'The server rejected these values. Check the limits',
          ),
        AdminResult.failed => const LocalizedText(
            ar: 'لا اتصال. لم يُحفظ شيء',
            en: 'No connection. Nothing was saved',
          ),
      };
    });
    if (result == AdminResult.ok) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.space.comfortable,
          ),
          child: Row(
            children: <Widget>[
              for (final (_Section s, String ar, String en)
                  in <(_Section, String, String)>[
                (_Section.coupons, 'الكوبونات', 'Coupons'),
                (_Section.plans, 'الخطط', 'Plans'),
                (_Section.drops, 'أطباق جديدة', 'New dishes'),
                (_Section.sales, 'المبيعات والاسترداد', 'Sales & refunds'),
                if (widget.settings != null)
                  (_Section.settings, 'قيم العروض', 'Deal values'),
              ]) ...<Widget>[
                _SectionChip(
                  label: _t(ar, en),
                  active: s == _section,
                  onTap: () => _go(s),
                ),
                SizedBox(width: context.space.snug),
              ],
            ],
          ),
        ),
        if (_notice != null)
          Padding(
            padding: EdgeInsetsDirectional.symmetric(
              horizontal: context.space.comfortable,
              vertical: context.space.snug,
            ),
            child: MawzoonText(
              _notice!.resolve(language),
              key: const ValueKey<String>('admin-notice'),
              style: context.type.capsuleLabel,
              color: context.colors.olive,
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _failed
                  ? Center(
                      child: MawzoonText(
                        _t(
                          'تعذّر التحميل. تحقق من الاتصال',
                          "Couldn't load. Check the connection",
                        ),
                        style: context.type.body,
                        color: context.colors.ember,
                      ),
                    )
                  : switch (_section) {
                      _Section.coupons => _couponsList(context),
                      _Section.plans => _plansList(context),
                      _Section.drops => _dropsList(context),
                      _Section.sales => _salesList(context),
                      _Section.settings => OfferSettingsPanel(
                          admin: widget.settings!,
                        ),
                    },
        ),
      ],
    );
  }

  // ── Coupons ────────────────────────────────────────────────────────────────

  Widget _couponsList(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final List<AdminCoupon> list = _coupons ?? const <AdminCoupon>[];
    return _ListFrame(
      addLabel: _t('كوبون جديد', 'New coupon'),
      onAdd: () async {
        final AdminCoupon? c = await showDialog<AdminCoupon>(
          context: context,
          builder: (_) => const _CouponDialog(),
        );
        if (c != null) await _after(await widget.admin.saveCoupon(c));
      },
      empty: _t('لا كوبونات بعد', 'No coupons yet'),
      children: <Widget>[
        for (final AdminCoupon c in list)
          _Tile(
            title: c.code,
            titleLtr: true,
            subtitle: <String>[
              couponWorth(
                CouponTerms(kind: c.kind, value: c.value),
                language,
              ),
              if (c.firstOrderOnly) _t('الطلب الأول فقط', 'First order only'),
              if (c.maxRedemptions != null)
                _t(
                  'حتى ${c.maxRedemptions} استخدام',
                  'Up to ${c.maxRedemptions} uses',
                ),
              if (c.endsAt != null)
                _t(
                  'حتى ${dayMonth(c.endsAt!, language)}',
                  'Until ${dayMonth(c.endsAt!, language)}',
                ),
            ].join(' · '),
            on: c.active,
            onToggle: (bool on) async =>
                _after(await widget.admin.saveCoupon(c.withActive(on))),
            onTap: () async {
              final AdminCoupon? edited = await showDialog<AdminCoupon>(
                context: context,
                builder: (_) => _CouponDialog(initial: c),
              );
              if (edited != null) {
                await _after(await widget.admin.saveCoupon(edited));
              }
            },
          ),
      ],
    );
  }

  // ── Plans ──────────────────────────────────────────────────────────────────

  Widget _plansList(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final List<AdminPlan> list = _plans ?? const <AdminPlan>[];
    return _ListFrame(
      addLabel: _t('خطة جديدة', 'New plan'),
      onAdd: () async {
        final AdminPlan? p = await showDialog<AdminPlan>(
          context: context,
          builder: (_) => const _PlanDialog(),
        );
        if (p != null) await _after(await widget.admin.savePlan(p));
      },
      empty: _t('لا خطط بعد', 'No plans yet'),
      note: _t(
        'تغيير السعر لا يمسّ ما دفعه المشتركون. إيقاف الخطة يخفيها دون إنهاء اشتراك أحد.',
        "A price change never touches what members already paid. Switching a "
            'plan off hides it without ending anyone.',
      ),
      children: <Widget>[
        for (final AdminPlan p in list)
          _Tile(
            title: _ar ? p.nameAr : p.nameEn,
            subtitle: <String>[
              shekels(p.price, language),
              if (p.plates > 0) platesCounted(p.plates, language),
              if (p.memberBasisPoints > 0) '${p.memberBasisPoints ~/ 100}%',
              if (p.isPack) _t('باقة لمرة واحدة', 'One-time pack'),
            ].join(' · '),
            on: p.active,
            onToggle: (bool on) async => _after(
              await widget.admin.savePlan(
                AdminPlan(
                  code: p.code,
                  nameAr: p.nameAr,
                  nameEn: p.nameEn,
                  price: p.price,
                  plates: p.plates,
                  memberBasisPoints: p.memberBasisPoints,
                  earlyAccessHours: p.earlyAccessHours,
                  periodDays: p.periodDays,
                  rolloverCap: p.rolloverCap,
                  isPack: p.isPack,
                  active: on,
                  sortOrder: p.sortOrder,
                ),
              ),
            ),
            onTap: () async {
              final AdminPlan? edited = await showDialog<AdminPlan>(
                context: context,
                builder: (_) => _PlanDialog(initial: p),
              );
              if (edited != null) {
                await _after(await widget.admin.savePlan(edited));
              }
            },
          ),
      ],
    );
  }

  // ── Drops ──────────────────────────────────────────────────────────────────

  Widget _dropsList(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final List<AdminDrop> list = _drops ?? const <AdminDrop>[];
    return _ListFrame(
      addLabel: _t('تأجيل طبق', 'Hold back a dish'),
      onAdd: () async {
        final AdminDrop? d = await showDialog<AdminDrop>(
          context: context,
          builder: (_) => const _DropDialog(),
        );
        if (d != null) {
          await _after(await widget.admin.setDrop(d.itemId, d.publicFrom));
        }
      },
      empty: _t('لا أطباق مؤجلة', 'No dishes held back'),
      note: _t(
        'المشتركون يصلون إليه قبل الجميع بحسب خطتهم. لا يُعرض لغيرهم حتى الموعد.',
        'Members get it early, by their plan. Nobody else sees it until then.',
      ),
      children: <Widget>[
        for (final AdminDrop d in list)
          _Tile(
            title: _dropName(d.itemId, language),
            subtitle: _t(
              'يُفتح للجميع ${dayMonth(d.publicFrom, language)} · '
                  '${weekdayTime(d.publicFrom, language)}',
              'Opens to everyone ${dayMonth(d.publicFrom, language)} · '
                  '${weekdayTime(d.publicFrom, language)}',
            ),
            trailingLabel: _t('افتحه الآن', 'Release now'),
            onTrailing: () async =>
                _after(await widget.admin.setDrop(d.itemId, null)),
          ),
      ],
    );
  }

  // ── Sales ──────────────────────────────────────────────────────────────────

  Widget _salesList(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final List<AdminSale> list = _sales ?? const <AdminSale>[];
    return _ListFrame(
      empty: _t('لا مبيعات بعد', 'No sales yet'),
      note: _t(
        'استرد فقط بعد انتهاء طلبات الزبون المفتوحة. الخادم يحسب المبلغ، وأنت تسلّمه يدًا بيد.',
        'Refund only after the guest’s open orders finish. The server '
            'works out the amount; you hand it back yourself.',
      ),
      children: <Widget>[
        for (final AdminSale s in list)
          _Tile(
            title: '${s.planCode} · ${shekels(s.amount, language)}',
            titleLtr: true,
            subtitle: s.refunded
                ? _t(
                    'مُسترد: ${shekels(s.refund ?? Money.zero, language)}',
                    'Refunded: ${shekels(s.refund ?? Money.zero, language)}',
                  )
                : dayMonth(s.createdAt, language),
            trailingLabel: s.refunded ? null : _t('استرداد', 'Refund'),
            onTrailing: s.refunded ? null : () => _refund(s),
          ),
      ],
    );
  }

  Future<void> _refund(AdminSale sale) async {
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        backgroundColor: context.colors.structure,
        title: MawzoonText(
          _t('استرداد هذا البيع؟', 'Refund this sale?'),
          style: context.type.sectionTitle,
        ),
        content: MawzoonText(
          _t(
            'تُنهى الخطة وتُغلق أطباقها غير المستخدمة الآن. لا يمكن التراجع.',
            'The plan ends and its unused plates close now. This can’t be '
                'undone.',
          ),
          style: context.type.body,
          color: context.colors.inkSoft,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(_t('رجوع', 'Back')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(_t('استرد', 'Refund')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final RefundOutcome outcome = await widget.admin.refund(sale.id);
    if (!mounted) return;
    final AppLanguage language = context.appLanguage;
    if (outcome.result == AdminResult.ok && outcome.amount != null) {
      setState(() {
        _notice = LocalizedText(
          ar: 'سلّم الزبون ${ltr(shekels(outcome.amount!, language))}',
          en: 'Hand the guest ${shekels(outcome.amount!, language)}',
        );
      });
      await _load();
    } else {
      await _after(outcome.result);
    }
  }
}

/// The compiled menu's name for a drop id; the id itself if unknown.
String _dropName(String id, AppLanguage language) {
  final SignaturePlate? plate = SignaturePlateCatalog.byId(id);
  if (plate != null) return plate.name.resolve(language);
  final IngredientOption? option = MawzoonCatalog.optionById(id);
  return option?.name.resolve(language) ?? id;
}

class _SectionChip extends StatelessWidget {
  const _SectionChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TactileFeedbackWell(
        onPressed: onTap,
        selected: active,
        semanticLabel: label,
        child: Container(
          constraints:
              const BoxConstraints(minHeight: ManagerMetrics.touchTarget),
          alignment: Alignment.center,
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: context.space.base,
          ),
          decoration: BoxDecoration(
            color: active ? context.colors.structureElevated : null,
            borderRadius: context.space.pillRadius,
            border: Border.all(
              color: active ? context.colors.ember : context.colors.hairline,
            ),
          ),
          child: MawzoonText(
            label,
            style: context.type.capsuleLabel,
            color: active ? context.colors.ink : context.colors.inkSoft,
          ),
        ),
      );
}

class _ListFrame extends StatelessWidget {
  const _ListFrame({
    required this.children,
    required this.empty,
    this.addLabel,
    this.onAdd,
    this.note,
  });

  final List<Widget> children;
  final String empty;
  final String? addLabel;
  final VoidCallback? onAdd;
  final String? note;

  @override
  Widget build(BuildContext context) => ListView(
        padding: EdgeInsetsDirectional.all(context.space.comfortable),
        children: <Widget>[
          if (note != null)
            Padding(
              padding: EdgeInsetsDirectional.only(bottom: context.space.base),
              child: MawzoonText(
                note!,
                style: context.type.caption,
                color: context.colors.inkSoft,
              ),
            ),
          if (onAdd != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TactileFeedbackWell(
                onPressed: onAdd,
                semanticLabel: addLabel,
                child: Container(
                  constraints: const BoxConstraints(
                    minHeight: ManagerMetrics.touchTarget,
                  ),
                  alignment: Alignment.center,
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: context.space.comfortable,
                  ),
                  decoration: BoxDecoration(
                    color: context.colors.ember,
                    borderRadius: context.space.pillRadius,
                  ),
                  child: MawzoonText(
                    addLabel ?? '',
                    style: context.type.buttonLabel,
                    color: context.colors.onEmber,
                  ),
                ),
              ),
            ),
          SizedBox(height: context.space.base),
          if (children.isEmpty)
            MawzoonText(
              empty,
              style: context.type.body,
              color: context.colors.inkSoft,
            )
          else
            ...children,
        ],
      );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.title,
    required this.subtitle,
    this.titleLtr = false,
    this.on,
    this.onToggle,
    this.onTap,
    this.trailingLabel,
    this.onTrailing,
  });

  final String title;
  final String subtitle;
  final bool titleLtr;
  final bool? on;
  final ValueChanged<bool>? onToggle;
  final VoidCallback? onTap;
  final String? trailingLabel;
  final VoidCallback? onTrailing;

  @override
  Widget build(BuildContext context) {
    final Widget titleText = MawzoonText(title, style: context.type.dishName);
    return Padding(
      padding: EdgeInsetsDirectional.only(bottom: context.space.snug),
      child: TactileFeedbackWell(
        onPressed: onTap,
        enabled: onTap != null,
        semanticLabel: title,
        child: Container(
          constraints:
              const BoxConstraints(minHeight: ManagerMetrics.touchTarget),
          padding: EdgeInsetsDirectional.all(context.space.base),
          decoration: BoxDecoration(
            color: context.colors.structure,
            borderRadius: context.space.surfaceRadius,
            border: Border.all(color: context.colors.hairline),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    titleLtr
                        ? Directionality(
                            textDirection: TextDirection.ltr,
                            child: titleText,
                          )
                        : titleText,
                    MawzoonText(
                      subtitle,
                      style: context.type.caption,
                      color: context.colors.inkSoft,
                    ),
                  ],
                ),
              ),
              if (on != null && onToggle != null)
                Switch(value: on!, onChanged: onToggle),
              if (trailingLabel != null)
                TextButton(
                  onPressed: onTrailing,
                  child: Text(trailingLabel!),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Dialogs ─────────────────────────────────────────────────────────────────

InputDecoration _field(BuildContext context, String label, {String? hint}) =>
    InputDecoration(labelText: label, hintText: hint, isDense: true);

final List<TextInputFormatter> _decimal = <TextInputFormatter>[
  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
];
final List<TextInputFormatter> _digits = <TextInputFormatter>[
  FilteringTextInputFormatter.digitsOnly,
];

class _CouponDialog extends StatefulWidget {
  const _CouponDialog({this.initial});

  final AdminCoupon? initial;

  @override
  State<_CouponDialog> createState() => _CouponDialogState();
}

class _CouponDialogState extends State<_CouponDialog> {
  late final TextEditingController _code =
      TextEditingController(text: widget.initial?.code ?? '');
  late final TextEditingController _value = TextEditingController(
    text: switch (widget.initial) {
      null => '',
      final AdminCoupon c when c.kind == CouponKind.percent =>
        _trim(c.value / 100),
      final AdminCoupon c => _trim(c.value / 100),
    },
  );
  late final TextEditingController _min = TextEditingController(
    text: widget.initial == null || widget.initial!.minPlate.isZero
        ? ''
        : _trim(widget.initial!.minPlate.minorUnits / 100),
  );
  late final TextEditingController _max = TextEditingController(
    text: widget.initial?.maxRedemptions?.toString() ?? '',
  );
  late CouponKind _kind = widget.initial?.kind ?? CouponKind.percent;
  late bool _first = widget.initial?.firstOrderOnly ?? false;
  late bool _active = widget.initial?.active ?? true;
  DateTime? _ends;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ends = widget.initial?.endsAt;
  }

  static String _trim(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2);

  @override
  void dispose() {
    _code.dispose();
    _value.dispose();
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  void _save() {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final String code = _code.text.trim().toUpperCase();
    final int? value = _kind == CouponKind.percent
        ? parsePercentBasisPoints(_value.text)
        : parseShekels(_value.text)?.minorUnits;
    final Money? min =
        _min.text.trim().isEmpty ? Money.zero : parseShekels(_min.text);
    final int? max =
        _max.text.trim().isEmpty ? null : parseCount(_max.text, max: 1000000);
    if (!RegExp(r'^[A-Z0-9_-]{3,24}$').hasMatch(code)) {
      setState(
        () => _error = ar
            ? 'الكوبون: 3 إلى 24 حرفًا إنجليزيًا أو رقمًا'
            : 'Code: 3 to 24 letters or digits',
      );
      return;
    }
    if (value == null || value <= 0 || min == null) {
      setState(
        () => _error = ar ? 'راجع القيمة والحد الأدنى' : 'Check the value',
      );
      return;
    }
    if (_max.text.trim().isNotEmpty && (max == null || max <= 0)) {
      setState(
        () => _error = ar ? 'عدد الاستخدامات غير صحيح' : 'Bad number of uses',
      );
      return;
    }
    Navigator.of(context).pop(
      AdminCoupon(
        code: code,
        kind: _kind,
        value: value,
        firstOrderOnly: _first,
        minPlate: min,
        maxRedemptions: max,
        perPhoneLimit: widget.initial?.perPhoneLimit ?? 1,
        startsAt: widget.initial?.startsAt,
        endsAt: _ends,
        active: _active,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    return AlertDialog(
      backgroundColor: context.colors.structure,
      title: MawzoonText(
        widget.initial == null
            ? t('كوبون جديد', 'New coupon')
            : t('تعديل الكوبون', 'Edit coupon'),
        style: context.type.sectionTitle,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              key: const ValueKey<String>('coupon-code'),
              controller: _code,
              enabled: widget.initial == null,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9_-]')),
                LengthLimitingTextInputFormatter(24),
              ],
              decoration:
                  _field(context, t('الكوبون', 'Code'), hint: 'FIRST20'),
            ),
            SegmentedButton<CouponKind>(
              segments: <ButtonSegment<CouponKind>>[
                ButtonSegment<CouponKind>(
                  value: CouponKind.percent,
                  label: Text(t('نسبة %', 'Percent')),
                ),
                ButtonSegment<CouponKind>(
                  value: CouponKind.fixed,
                  label: Text(t('مبلغ ₪', 'Amount')),
                ),
              ],
              selected: <CouponKind>{_kind},
              onSelectionChanged: (Set<CouponKind> s) =>
                  setState(() => _kind = s.first),
            ),
            TextField(
              key: const ValueKey<String>('coupon-value'),
              controller: _value,
              keyboardType: TextInputType.number,
              inputFormatters: _decimal,
              decoration: _field(
                context,
                _kind == CouponKind.percent
                    ? t('الخصم %', 'Discount %')
                    : t('الخصم ₪', 'Discount ₪'),
              ),
            ),
            TextField(
              controller: _min,
              keyboardType: TextInputType.number,
              inputFormatters: _decimal,
              decoration: _field(
                context,
                t('أقل سعر للطبق ₪ (اختياري)', 'Minimum plate ₪ (optional)'),
              ),
            ),
            TextField(
              controller: _max,
              keyboardType: TextInputType.number,
              inputFormatters: _digits,
              decoration: _field(
                context,
                t('أقصى عدد استخدامات (اختياري)', 'Max uses (optional)'),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _first,
              onChanged: (bool v) => setState(() => _first = v),
              title: Text(t('الطلب الأول فقط', 'First order only')),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _active,
              onChanged: (bool v) => setState(() => _active = v),
              title: Text(t('مفعّل', 'Active')),
            ),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    _ends == null
                        ? t('بلا تاريخ انتهاء', 'No end date')
                        : t(
                            'ينتهي ${dayMonth(_ends!, language)}',
                            'Ends ${dayMonth(_ends!, language)}',
                          ),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    final DateTime today = DateUtils.dateOnly(DateTime.now());
                    final DateTime? picked = await showDatePicker(
                      context: context,
                      initialDate: _ends ?? today.add(const Duration(days: 30)),
                      firstDate: today,
                      lastDate: today.add(const Duration(days: 730)),
                    );
                    // End of the chosen day, so the last day still counts.
                    if (picked != null) {
                      setState(
                        () => _ends = DateTime(
                          picked.year,
                          picked.month,
                          picked.day,
                          23,
                          59,
                        ),
                      );
                    }
                  },
                  child: Text(t('اختر تاريخًا', 'Pick a date')),
                ),
                if (_ends != null)
                  IconButton(
                    onPressed: () => setState(() => _ends = null),
                    icon: const Icon(Icons.clear),
                  ),
              ],
            ),
            if (_error != null)
              MawzoonText(
                _error!,
                style: context.type.caption,
                color: context.colors.ember,
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t('رجوع', 'Back')),
        ),
        TextButton(
          key: const ValueKey<String>('coupon-save'),
          onPressed: _save,
          child: Text(t('حفظ', 'Save')),
        ),
      ],
    );
  }
}

class _PlanDialog extends StatefulWidget {
  const _PlanDialog({this.initial});

  final AdminPlan? initial;

  @override
  State<_PlanDialog> createState() => _PlanDialogState();
}

class _PlanDialogState extends State<_PlanDialog> {
  late final AdminPlan? p = widget.initial;
  late final TextEditingController _code =
      TextEditingController(text: p?.code ?? '');
  late final TextEditingController _nameAr =
      TextEditingController(text: p?.nameAr ?? '');
  late final TextEditingController _nameEn =
      TextEditingController(text: p?.nameEn ?? '');
  late final TextEditingController _price = TextEditingController(
    text: p == null ? '' : (p!.price.minorUnits / 100).toStringAsFixed(2),
  );
  late final TextEditingController _plates =
      TextEditingController(text: '${p?.plates ?? 0}');
  late final TextEditingController _card =
      TextEditingController(text: '${(p?.memberBasisPoints ?? 0) ~/ 100}');
  late final TextEditingController _early =
      TextEditingController(text: '${p?.earlyAccessHours ?? 0}');
  late final TextEditingController _days =
      TextEditingController(text: '${p?.periodDays ?? 30}');
  late final TextEditingController _roll =
      TextEditingController(text: '${p?.rolloverCap ?? 0}');
  late bool _pack = p?.isPack ?? false;
  late bool _active = p?.active ?? true;
  String? _error;

  @override
  void dispose() {
    for (final TextEditingController c in <TextEditingController>[
      _code,
      _nameAr,
      _nameEn,
      _price,
      _plates,
      _card,
      _early,
      _days,
      _roll,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final String code = _code.text.trim();
    final Money? price = parseShekels(_price.text);
    final int? plates = parseCount(_plates.text, max: 200);
    final int? card = parsePercentBasisPoints(_card.text);
    final int? early = parseCount(_early.text, max: 336);
    final int? days = parseCount(_days.text, max: 366);
    final int? roll = parseCount(_roll.text);
    if (!RegExp(r'^[a-z0-9_]{1,40}$').hasMatch(code) ||
        _nameAr.text.trim().isEmpty ||
        _nameEn.text.trim().isEmpty ||
        price == null ||
        price.isZero ||
        plates == null ||
        card == null ||
        card > 5000 ||
        early == null ||
        days == null ||
        days == 0 ||
        roll == null) {
      setState(
        () => _error = ar
            ? 'راجع الحقول: الرمز بأحرف إنجليزية صغيرة، والحدود ضمن المسموح'
            : 'Check the fields: lowercase code, values inside the limits',
      );
      return;
    }
    Navigator.of(context).pop(
      AdminPlan(
        code: code,
        nameAr: _nameAr.text.trim(),
        nameEn: _nameEn.text.trim(),
        price: price,
        plates: plates,
        memberBasisPoints: card,
        earlyAccessHours: early,
        periodDays: days,
        rolloverCap: roll,
        isPack: _pack,
        active: _active,
        sortOrder: p?.sortOrder ?? 0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    Widget num(TextEditingController c, String label, {bool decimal = false}) =>
        TextField(
          controller: c,
          keyboardType: TextInputType.number,
          inputFormatters: decimal ? _decimal : _digits,
          decoration: _field(context, label),
        );
    return AlertDialog(
      backgroundColor: context.colors.structure,
      title: MawzoonText(
        p == null ? t('خطة جديدة', 'New plan') : t('تعديل الخطة', 'Edit plan'),
        style: context.type.sectionTitle,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: _code,
              enabled: p == null,
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp('[a-z0-9_]')),
                LengthLimitingTextInputFormatter(40),
              ],
              decoration:
                  _field(context, t('الرمز', 'Code'), hint: 'plates_12'),
            ),
            TextField(
              controller: _nameAr,
              decoration: _field(context, t('الاسم بالعربية', 'Arabic name')),
            ),
            TextField(
              controller: _nameEn,
              decoration:
                  _field(context, t('الاسم بالإنجليزية', 'English name')),
            ),
            num(
              _price,
              t('السعر ₪ (شامل الضريبة)', 'Price ₪ (VAT included)'),
              decimal: true,
            ),
            num(
              _plates,
              t('عدد الأطباق (0 للبطاقة)', 'Plates (0 for the card)'),
            ),
            num(_card, t('خصم البطاقة %', 'Card discount %')),
            num(_early, t('ساعات الوصول المبكر', 'Early access hours')),
            num(_days, t('مدة الصلاحية بالأيام', 'Days it lasts')),
            num(_roll, t('أطباق تنتقل عند التجديد', 'Plates carried over')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _pack,
              onChanged: (bool v) => setState(() => _pack = v),
              title: Text(t('باقة لمرة واحدة', 'One-time pack')),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _active,
              onChanged: (bool v) => setState(() => _active = v),
              title: Text(t('معروضة للبيع', 'On sale')),
            ),
            if (_error != null)
              MawzoonText(
                _error!,
                style: context.type.caption,
                color: context.colors.ember,
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t('رجوع', 'Back')),
        ),
        TextButton(
          key: const ValueKey<String>('plan-save'),
          onPressed: _save,
          child: Text(t('حفظ', 'Save')),
        ),
      ],
    );
  }
}

class _DropDialog extends StatefulWidget {
  const _DropDialog();

  @override
  State<_DropDialog> createState() => _DropDialogState();
}

class _DropDialogState extends State<_DropDialog> {
  String? _item;
  DateTime? _at;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final List<(String, String)> items = <(String, String)>[
      for (final SignaturePlate p in SignaturePlateCatalog.all)
        (p.id, '${t('طبق', 'Plate')}: ${p.name.resolve(language)}'),
      for (final IngredientOption o in MawzoonCatalog.all)
        (o.id, o.name.resolve(language)),
    ];
    return AlertDialog(
      backgroundColor: context.colors.structure,
      title: MawzoonText(
        t('تأجيل طبق جديد', 'Hold back a new dish'),
        style: context.type.sectionTitle,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DropdownButton<String>(
            isExpanded: true,
            hint: Text(t('اختر الطبق', 'Pick the dish')),
            value: _item,
            items: <DropdownMenuItem<String>>[
              for (final (String id, String label) in items)
                DropdownMenuItem<String>(value: id, child: Text(label)),
            ],
            onChanged: (String? v) => setState(() => _item = v),
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  _at == null
                      ? t('لم يُحدَّد الموعد', 'No time chosen')
                      : '${dayMonth(_at!, language)} · '
                          '${weekdayTime(_at!, language)}',
                ),
              ),
              TextButton(
                onPressed: () async {
                  final DateTime today = DateUtils.dateOnly(DateTime.now());
                  final DateTime? day = await showDatePicker(
                    context: context,
                    initialDate: today.add(const Duration(days: 1)),
                    firstDate: today,
                    lastDate: today.add(const Duration(days: 365)),
                  );
                  if (day == null || !context.mounted) return;
                  final TimeOfDay? time = await showTimePicker(
                    context: context,
                    initialTime: const TimeOfDay(hour: 12, minute: 0),
                  );
                  if (time == null) return;
                  setState(
                    () => _at = DateTime(
                      day.year,
                      day.month,
                      day.day,
                      time.hour,
                      time.minute,
                    ),
                  );
                },
                child: Text(t('اختر الموعد', 'Pick the time')),
              ),
            ],
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t('رجوع', 'Back')),
        ),
        TextButton(
          key: const ValueKey<String>('drop-save'),
          onPressed: _item == null || _at == null
              ? null
              : () => Navigator.of(context)
                  .pop(AdminDrop(itemId: _item!, publicFrom: _at!)),
          child: Text(t('حفظ', 'Save')),
        ),
      ],
    );
  }
}

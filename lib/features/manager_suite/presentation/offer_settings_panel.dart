import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/localization/localized_text.dart';
import '../../../core/pricing/money.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../domain/admin_input.dart';
import '../domain/office.dart';
import '../domain/offers_admin.dart' show AdminResult;
import 'office_widgets.dart';

/// The deal values a manager tunes without a release: welcome gift, stamp
/// card, Duo/Family prices, referral values. Sends only what changed.
class OfferSettingsPanel extends StatefulWidget {
  /// Creates the panel.
  const OfferSettingsPanel({required this.admin, super.key});

  /// Reads and writes the values.
  final OfferSettingsAdmin admin;

  @override
  State<OfferSettingsPanel> createState() => _OfferSettingsPanelState();
}

class _OfferSettingsPanelState extends State<OfferSettingsPanel> {
  OfferSettings? _before;
  bool _loading = true;
  bool _failed = false;
  bool _saving = false;
  LocalizedText? _notice;
  bool _noticeIsError = false;

  final Map<String, TextEditingController> _c = <String, TextEditingController>{
    for (final String k in _keys) k: TextEditingController(),
  };

  static const List<String> _keys = <String>[
    'welcome',
    'welcomeDays',
    'stampTarget',
    'stampBonus',
    'stampRewardDays',
    'duo',
    'family',
    'refFriend',
    'refReward',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final TextEditingController c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _shekels(Money m) {
    final int whole = m.minorUnits ~/ Money.minorPerMajor;
    final int frac = m.minorUnits % Money.minorPerMajor;
    return frac == 0 ? '$whole' : '$whole.${frac.toString().padLeft(2, '0')}';
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final OfferSettings? s = await widget.admin.settings();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = s == null;
      _before = s;
      if (s != null) {
        _c['welcome']!.text = _shekels(s.welcome);
        _c['welcomeDays']!.text = '${s.welcomeDays}';
        _c['stampTarget']!.text = '${s.stampTarget}';
        _c['stampBonus']!.text = '${s.stampSignupBonus}';
        _c['stampRewardDays']!.text = '${s.stampRewardDays}';
        _c['duo']!.text = _shekels(s.duo);
        _c['family']!.text = _shekels(s.family);
        _c['refFriend']!.text = _shekels(s.referralFriend);
        _c['refReward']!.text = _shekels(s.referralReward);
      }
    });
  }

  OfferSettings? _read() {
    final Money? welcome = parseShekels(_c['welcome']!.text);
    final int? welcomeDays = parseCount(_c['welcomeDays']!.text, max: 366);
    final int? target = parseCount(_c['stampTarget']!.text, max: 50);
    final int? bonus = parseCount(_c['stampBonus']!.text, max: 50);
    final int? rewardDays = parseCount(_c['stampRewardDays']!.text, max: 366);
    final Money? duo = parseShekels(_c['duo']!.text);
    final Money? family = parseShekels(_c['family']!.text);
    final Money? friend = parseShekels(_c['refFriend']!.text);
    final Money? reward = parseShekels(_c['refReward']!.text);
    if (welcome == null ||
        welcomeDays == null ||
        target == null ||
        bonus == null ||
        rewardDays == null ||
        duo == null ||
        family == null ||
        friend == null ||
        reward == null) {
      return null;
    }
    return OfferSettings(
      duo: duo,
      family: family,
      referralFriend: friend,
      referralReward: reward,
      welcome: welcome,
      welcomeDays: welcomeDays,
      stampTarget: target,
      stampSignupBonus: bonus,
      stampRewardDays: rewardDays,
    );
  }

  void _say(String ar, String en, {bool error = false}) => setState(() {
        _notice = LocalizedText(ar: ar, en: en);
        _noticeIsError = error;
      });

  Future<void> _save() async {
    final OfferSettings? before = _before;
    if (before == null || _saving) return;
    final OfferSettings? next = _read();
    if (next == null) {
      _say('تأكد من الأرقام المكتوبة', 'Check the numbers typed', error: true);
      return;
    }
    if (next.problem != null) {
      _say(
        next.stampTarget != 0 && next.stampSignupBonus >= next.stampTarget
            ? 'ختم الهدية يجب أن يكون أقل من عدد أختام الطبق المجاني'
            : 'قيمة خارج الحدود. راجع الأرقام',
        next.stampTarget != 0 && next.stampSignupBonus >= next.stampTarget
            ? 'The gift stamps must be fewer than the stamps for a free plate'
            : 'A value is out of range. Check the numbers',
        error: true,
      );
      return;
    }
    final Map<String, Object?> changes = next.changesFrom(before);
    if (changes.isEmpty) {
      _say('لا تغييرات للحفظ', 'No changes to save');
      return;
    }
    setState(() => _saving = true);
    final AdminResult result = await widget.admin.saveSettings(changes);
    if (!mounted) return;
    setState(() => _saving = false);
    switch (result) {
      case AdminResult.ok:
        _say('تم الحفظ. الضيوف يرونها في طلبهم القادم',
            'Saved. Guests see it on their next visit');
        await _load();
      case AdminResult.notManager:
        _say('هذا الحساب ليس حساب مدير', 'This account is not a manager',
            error: true);
      case AdminResult.invalid:
        _say('رفض الخادم هذه القيم. راجع الحدود',
            'The server rejected these values. Check the limits',
            error: true);
      case AdminResult.failed:
        _say('لا اتصال. لم يُحفظ شيء', 'No connection. Nothing was saved',
            error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    if (_before == null) {
      return OfficeStatus(loading: _loading, failed: _failed, onRetry: _load);
    }
    Widget field(
      String key,
      String label, {
      bool money = false,
      String? hint,
    }) =>
        Padding(
          padding: EdgeInsetsDirectional.only(bottom: context.space.snug),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              key: ValueKey<String>('setting.$key'),
              controller: _c[key],
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(
                  RegExp(money ? r'[0-9.]' : r'[0-9]'),
                ),
              ],
              decoration: InputDecoration(
                labelText: label,
                helperText: hint,
                isDense: true,
                suffixText: money ? '₪' : null,
              ),
            ),
          ),
        );
    Widget title(String s) => Padding(
          padding: EdgeInsetsDirectional.only(
            top: context.space.base,
            bottom: context.space.snug,
          ),
          child: MawzoonText(s, style: context.type.capsuleLabel),
        );
    return ListView(
      padding: EdgeInsetsDirectional.all(context.space.comfortable),
      children: <Widget>[
        MawzoonText(
          t(
            'تُحفظ هذه القيم في الخادم وتسري بلا تحديث للتطبيق. البطاقات الحالية تحتفظ بعدد أختامها.',
            'These live on the server and apply without an app update. Existing cards keep their own stamp count.',
          ),
          style: context.type.caption,
          color: context.colors.inkSoft,
        ),
        title(t('هدية الترحيب', 'Welcome gift')),
        field('welcome', t('القيمة', 'Amount'),
            money: true, hint: t('0 = متوقفة', '0 = off')),
        field('welcomeDays', t('تنتهي بعد (أيام)', 'Lasts (days)')),
        title(t('بطاقة الأختام', 'Stamp card')),
        field(
            'stampTarget', t('أختام الطبق المجاني', 'Stamps for a free plate'),
            hint: t('0 = لا بطاقات جديدة', '0 = no new cards')),
        field('stampBonus',
            t('ختم هدية عند البداية', 'Gift stamps at the start')),
        field('stampRewardDays',
            t('الطبق المجاني ينتهي بعد (أيام)', 'Free plate lasts (days)')),
        title(t('الطبقان والعائلة', 'Duo and Family')),
        field('duo', t('سعر الطبقين', 'Two plates'), money: true),
        field('family', t('سعر الأربعة', 'Four plates'), money: true),
        title(t('دعوة صديق', 'Invite a friend')),
        field('refFriend', t('خصم الصديق', "Friend's discount"), money: true),
        field('refReward', t('مكافأة صاحب الدعوة', "Inviter's reward"),
            money: true),
        if (_notice != null)
          Padding(
            padding: EdgeInsetsDirectional.only(top: context.space.snug),
            child: MawzoonText(
              _notice!.resolve(language),
              key: const ValueKey<String>('settings.notice'),
              style: context.type.capsuleLabel,
              color:
                  _noticeIsError ? context.colors.ember : context.colors.olive,
            ),
          ),
        SizedBox(height: context.space.base),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OfficeChip(
            label: _saving ? t('جارٍ الحفظ…', 'Saving…') : t('حفظ', 'Save'),
            active: true,
            onTap: _save,
          ),
        ),
      ],
    );
  }
}

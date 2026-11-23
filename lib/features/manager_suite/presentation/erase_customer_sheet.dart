import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/localization/arabic_count.dart';
import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/controls/confirm_sheet_parts.dart';
import '../../../ui_primitives/controls/mawzoon_input_decoration.dart';
import '../../../ui_primitives/interaction/haptics.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../cart_checkout/domain/guest_phone.dart';
import '../../offers/domain/offer_copy.dart' show dayMonth, ltr;
import '../domain/customer_erasure.dart';

/// Opens the erase tool. Serves the email path on the delete-account page:
/// someone who can't use the app asks by email, the manager proves it is them
/// by SMS, then erases here.
Future<void> showEraseCustomerSheet(
  BuildContext context, {
  required CustomerEraser eraser,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) => EraseCustomerSheet(eraser: eraser),
    );

/// Phone, then what would go, then a ticked box, then one red button.
class EraseCustomerSheet extends StatefulWidget {
  /// Creates the sheet.
  const EraseCustomerSheet({required this.eraser, super.key});

  /// Does the work.
  final CustomerEraser eraser;

  @override
  State<EraseCustomerSheet> createState() => _EraseCustomerSheetState();
}

class _EraseCustomerSheetState extends State<EraseCustomerSheet> {
  final TextEditingController _phone = TextEditingController();
  ErasePreview? _preview;
  String? _e164;
  bool _verified = false;
  bool _busy = false;
  bool _erased = false;
  EraseResult? _problem;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _lookUp() async {
    final String? e164 = israeliMobile(_phone.text);
    if (e164 == null || _busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final ErasePreviewAnswer answer = await widget.eraser.preview(e164);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _e164 = e164;
      _preview = answer.preview;
      _problem = answer.result == EraseResult.ok ? null : answer.result;
      _verified = false;
    });
  }

  Future<void> _erase() async {
    final String? e164 = _e164;
    // Double tap or unticked box: nothing happens.
    if (e164 == null || _busy || !_verified) return;
    MawzoonHaptics.selection();
    setState(() {
      _busy = true;
      _problem = null;
    });
    final EraseResult result = await widget.eraser.erase(e164);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result == EraseResult.ok) {
        _erased = true;
        _preview = null;
      } else {
        _problem = result;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final ErasePreview? preview = _preview;
    final Color red = dangerRed(context.colors);
    final bool canLook = israeliMobile(_phone.text) != null && !_busy;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.canvas,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.space.radiusPlatter),
        ),
        border: Border.all(color: context.colors.hairline),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.9,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsetsDirectional.only(
              start: context.space.comfortable,
              end: context.space.comfortable,
              top: context.space.comfortable,
              bottom: context.space.comfortable +
                  MediaQuery.viewInsetsOf(context).bottom,
            ),
            children: <Widget>[
              MawzoonText(
                t('حذف زبون', 'Erase a customer'),
                style: context.type.sectionTitle,
              ),
              SizedBox(height: context.space.tight),
              MawzoonText(
                t(
                  'لطلب وصل بالبريد: تأكّد أولًا أن صاحب الطلب يملك الرقم، برمز SMS.',
                  'For a request that came by email: first check the sender '
                      'owns the number, by SMS.',
                ),
                style: context.type.body,
                color: context.colors.inkSoft,
              ),
              SizedBox(height: context.space.base),
              if (_erased)
                ConfirmBox(
                  key: const ValueKey<String>('erase.done'),
                  heading: t('تم', 'Done'),
                  lines: <String>[
                    t(
                      'حُذف الحساب. بقيت الفواتير بلا اسم أو رقم.',
                      'The account is erased. Receipts stay, without a name or number.',
                    ),
                  ],
                  bullets: false,
                )
              else ...<Widget>[
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: TextField(
                    key: const ValueKey<String>('erase.phone'),
                    controller: _phone,
                    enabled: !_busy,
                    keyboardType: TextInputType.phone,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(RegExp('[0-9+ -]')),
                      LengthLimitingTextInputFormatter(16),
                    ],
                    onChanged: (_) => setState(() {
                      // A different number is a different customer.
                      _preview = null;
                      _e164 = null;
                      _verified = false;
                      _problem = null;
                    }),
                    onSubmitted: (_) => _lookUp(),
                    cursorColor: context.colors.ember,
                    style: context.type.body.copyWith(
                      color: context.colors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: mawzoonInputDecoration(
                      context,
                      hint: '05X-XXX-XXXX',
                    ),
                  ),
                ),
                SizedBox(height: context.space.snug),
                ConfirmButton(
                  key: const ValueKey<String>('erase.lookup'),
                  label: t('ابحث', 'Look up'),
                  outlined: true,
                  foreground: context.colors.ink,
                  enabled: canLook,
                  onPressed: _lookUp,
                ),
                if (preview != null) ...<Widget>[
                  SizedBox(height: context.space.base),
                  ConfirmBox(
                    key: const ValueKey<String>('erase.preview'),
                    heading: t('سيُحذف حساب', 'Will erase the account'),
                    lines: <String>[
                      ar ? 'ينتهي بـ ${ltr(preview.phoneTail)}' : 'Ending in ${preview.phoneTail}',
                      _ordersLine(preview, language),
                    ],
                  ),
                  SizedBox(height: context.space.snug),
                  _OwnershipCheck(
                    value: _verified,
                    enabled: !_busy,
                    label: t(
                      'تأكدتُ برمز SMS أن صاحب الطلب يملك هذا الرقم',
                      'I checked by SMS that the requester owns this number',
                    ),
                    onChanged: (bool v) => setState(() => _verified = v),
                  ),
                ],
                if (_problem != null) ...<Widget>[
                  SizedBox(height: context.space.snug),
                  MawzoonText(
                    eraseRefusal(_problem!)!.resolve(language),
                    key: const ValueKey<String>('erase.problem'),
                    style: context.type.caption,
                    color: red,
                  ),
                ],
                if (preview != null) ...<Widget>[
                  SizedBox(height: context.space.base),
                  ConfirmButton(
                    key: const ValueKey<String>('erase.confirm'),
                    label: _busy
                        ? t('جارٍ الحذف…', 'Erasing…')
                        : t('احذف نهائيًا', 'Erase forever'),
                    background: red,
                    foreground: context.colors.canvas,
                    enabled: _verified && !_busy,
                    onPressed: _erase,
                  ),
                ],
              ],
              SizedBox(height: context.space.snug),
              ConfirmButton(
                label: _erased ? t('إغلاق', 'Close') : t('إلغاء', 'Cancel'),
                outlined: true,
                foreground: context.colors.ink,
                enabled: !_busy,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _ordersLine(ErasePreview p, AppLanguage language) {
    final bool ar = language == AppLanguage.arabic;
    if (p.orders == 0) {
      return ar ? 'بلا طلبات' : 'No orders';
    }
    final String last = p.lastOrderNumber == null
        ? ''
        : ar
            ? ' · آخر طلب M-${p.lastOrderNumber}'
                '${p.lastOrderAt == null ? '' : ' (${dayMonth(p.lastOrderAt!, language)})'}'
            : ' · last order M-${p.lastOrderNumber}'
                '${p.lastOrderAt == null ? '' : ' (${dayMonth(p.lastOrderAt!, language)})'}';
    return ar
        ? 'الطلبات التي تبقى بلا اسم: ${arabicOrders(p.orders)}$last'
        : '${p.orders} ${p.orders == 1 ? 'order stays' : 'orders stay'} anonymous$last';
  }
}

class _OwnershipCheck extends StatelessWidget {
  const _OwnershipCheck({
    required this.value,
    required this.enabled,
    required this.label,
    required this.onChanged,
  });

  final bool value;
  final bool enabled;
  final String label;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: InkWell(
          key: const ValueKey<String>('erase.verified'),
          onTap: enabled ? () => onChanged(!value) : null,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: context.space.thumbTarget),
            child: Row(
              children: <Widget>[
                Checkbox(
                  value: value,
                  onChanged: enabled ? (bool? v) => onChanged(v ?? false) : null,
                  activeColor: context.colors.ink,
                ),
                Expanded(child: MawzoonText(label, style: context.type.body)),
              ],
            ),
          ),
        ),
      );
}

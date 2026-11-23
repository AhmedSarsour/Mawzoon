import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/controls/mawzoon_input_decoration.dart';
import '../../../ui_primitives/interaction/haptics.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../account/presentation/privacy_notice.dart';
import '../../cart_checkout/domain/guest_phone.dart';
import '../domain/offer_copy.dart';
import '../domain/offers.dart';
import 'offer_widgets.dart';

/// Digits in the SMS code. Supabase sends 6 by default.
const int phoneCodeLength = 6;

/// Asks the guest to prove their phone with an SMS code (O2).
///
/// Returns the proven number (`+972…`), or null if they backed out or it
/// didn't work. Never blocks ordering: the guest can always close it and order
/// at full price. Only a coupon or joining a plan needs this.
Future<String?> showPhoneVerifySheet(
  BuildContext context, {
  required PhoneVerifier verifier,
  required LocalizedText reason,
}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) => Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: PhoneVerifySheet(verifier: verifier, reason: reason),
      ),
    );

enum _Step { number, code }

/// The phone + code sheet.
class PhoneVerifySheet extends StatefulWidget {
  /// Creates the sheet.
  const PhoneVerifySheet({
    required this.verifier,
    required this.reason,
    super.key,
  });

  /// Sends and checks codes.
  final PhoneVerifier verifier;

  /// Why we ask, in one line ("to use the coupon").
  final LocalizedText reason;

  @override
  State<PhoneVerifySheet> createState() => _PhoneVerifySheetState();
}

class _PhoneVerifySheetState extends State<PhoneVerifySheet> {
  final TextEditingController _number = TextEditingController();
  final TextEditingController _code = TextEditingController();
  _Step _step = _Step.number;
  String? _e164;
  bool _busy = false;
  LocalizedText? _error;

  @override
  void dispose() {
    _number.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final String? e164 = israeliMobile(_number.text);
    if (e164 == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final PhoneCodeRequest result = await widget.verifier.requestCode(e164);
    if (!mounted) return;
    setState(() {
      _busy = false;
      switch (result) {
        case PhoneCodeRequest.sent:
          _e164 = e164;
          _step = _Step.code;
          _code.clear();
        case PhoneCodeRequest.rateLimited:
          _error = const LocalizedText(
            ar: 'محاولات كثيرة. جرّب بعد قليل',
            en: 'Too many tries. Try again soon',
          );
        case PhoneCodeRequest.invalidNumber:
          _error = const LocalizedText(
            ar: 'لم نستطع إرسال رمز لهذا الرقم. تأكد منه',
            en: "We couldn't send a code to that number. Check it",
          );
        case PhoneCodeRequest.failed:
          _error = _offline;
      }
    });
  }

  Future<void> _check(String code) async {
    if (code.length != phoneCodeLength || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final PhoneCodeResult result = await widget.verifier.submitCode(code);
    if (!mounted) return;
    switch (result) {
      case PhoneCodeResult.verified:
        MawzoonHaptics.medium();
        Navigator.of(context).pop(_e164);
      case PhoneCodeResult.wrongCode:
        setState(() {
          _busy = false;
          _code.clear();
          _error = const LocalizedText(
            ar: 'الرمز غير صحيح أو انتهت صلاحيته',
            en: 'That code is wrong or has expired',
          );
        });
      case PhoneCodeResult.failed:
        setState(() {
          _busy = false;
          _error = _offline;
        });
    }
  }

  static const LocalizedText _offline = LocalizedText(
    ar: 'تعذّر الاتصال. يمكنك الطلب الآن بالسعر الكامل',
    en: "Couldn't connect. You can still order now at full price",
  );

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final bool codeStep = _step == _Step.code;
    final String? e164 = _e164;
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
        child: Padding(
          padding: EdgeInsetsDirectional.all(context.space.comfortable),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              MawzoonText(
                codeStep
                    ? (ar ? 'أدخل الرمز' : 'Enter the code')
                    : (ar ? 'أكّد رقم جوالك' : 'Confirm your phone'),
                style: context.type.sectionTitle,
              ),
              SizedBox(height: context.space.tight),
              MawzoonText(
                codeStep && e164 != null
                    ? (ar
                        ? 'أرسلنا رمزًا إلى ${ltr(formatIsraeliMobile(e164))}'
                        : 'We sent a code to ${formatIsraeliMobile(e164)}')
                    : widget.reason.resolve(language),
                style: context.type.body,
                color: context.colors.inkSoft,
              ),
              SizedBox(height: context.space.base),
              Directionality(
                textDirection: TextDirection.ltr,
                child: codeStep
                    ? TextField(
                        key: const ValueKey<String>('code-field'),
                        controller: _code,
                        autofocus: true,
                        enabled: !_busy,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(phoneCodeLength),
                        ],
                        onChanged: (String v) => _check(v),
                        cursorColor: context.colors.ember,
                        style: context.type.macroFigure.copyWith(
                          fontSize: 30,
                          letterSpacing: 8,
                          color: context.colors.ink,
                        ),
                        decoration: mawzoonInputDecoration(context),
                      )
                    : TextField(
                        key: const ValueKey<String>('number-field'),
                        controller: _number,
                        autofocus: true,
                        enabled: !_busy,
                        keyboardType: TextInputType.phone,
                        autofillHints: const <String>[
                          AutofillHints.telephoneNumberNational,
                        ],
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.allow(
                            RegExp('[0-9٠-٩۰-۹]'),
                          ),
                          LengthLimitingTextInputFormatter(10),
                        ],
                        onChanged: (_) => setState(() => _error = null),
                        onSubmitted: (_) => _send(),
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
              if (!codeStep) ...<Widget>[
                SizedBox(height: context.space.tight),
                const PrivacyNotice(),
              ],
              if (_error != null) ...<Widget>[
                SizedBox(height: context.space.snug),
                MawzoonText(
                  _error!.resolve(language),
                  style: context.type.caption,
                  color: context.colors.ember,
                ),
              ],
              SizedBox(height: context.space.base),
              if (!codeStep)
                ShineCta(
                  label: ar ? 'أرسل الرمز' : 'Send the code',
                  busy: _busy,
                  onPressed: israeliMobile(_number.text) == null ? null : _send,
                )
              else
                Row(
                  children: <Widget>[
                    _TextAction(
                      label: ar ? 'غيّر الرقم' : 'Change number',
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _step = _Step.number;
                                _error = null;
                              }),
                    ),
                    const Spacer(),
                    _TextAction(
                      label: ar ? 'أعد إرسال الرمز' : 'Resend the code',
                      onPressed: _busy ? null : _send,
                    ),
                  ],
                ),
              SizedBox(height: context.space.snug),
              Center(
                child: _TextAction(
                  label: ar ? 'ليس الآن' : 'Not now',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TextAction extends StatelessWidget {
  const _TextAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TactileFeedbackWell(
        onPressed: onPressed,
        enabled: onPressed != null,
        semanticLabel: label,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: context.space.thumbTarget),
          child: Center(
            widthFactor: 1,
            child: MawzoonText(
              label,
              style: context.type.capsuleLabel,
              color: onPressed == null
                  ? context.colors.inkFaint
                  : context.colors.inkSoft,
            ),
          ),
        ),
      );
}

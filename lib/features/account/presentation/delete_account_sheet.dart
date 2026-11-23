import 'package:flutter/material.dart';

import '../../../core/config/legal_links.dart';
import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/interaction/haptics.dart';
import '../../../ui_primitives/controls/confirm_sheet_parts.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../domain/account_deletion.dart';

/// Opens the confirm sheet. True only once the server has deleted the account
/// (and this phone is already a fresh guest).
Future<bool> showDeleteAccountSheet(
  BuildContext context, {
  required AccountDeleter deleter,
  required DeleteLosses losses,
  required bool signedIn,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) => DeleteAccountSheet(
        deleter: deleter,
        losses: losses,
        signedIn: signedIn,
      ),
    ) ??
    false;

/// Say what is lost first, then one red button.
class DeleteAccountSheet extends StatefulWidget {
  /// Creates the sheet.
  const DeleteAccountSheet({
    required this.deleter,
    required this.losses,
    required this.signedIn,
    super.key,
  });

  /// Does the deleting.
  final AccountDeleter deleter;

  /// What the guest has that goes away.
  final DeleteLosses losses;

  /// A guest with a confirmed phone, or one without (then it says "data").
  final bool signedIn;

  @override
  State<DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends State<DeleteAccountSheet> {
  bool _busy = false;
  DeleteOutcome? _refused;

  Future<void> _delete() async {
    // Double tap: the second one finds _busy set and does nothing.
    if (_busy) return;
    MawzoonHaptics.selection();
    setState(() {
      _busy = true;
      _refused = null;
    });
    final DeleteOutcome outcome = await widget.deleter.deleteMyAccount();
    if (!mounted) return;
    if (outcome == DeleteOutcome.deleted) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _refused = outcome;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final DeleteOutcome? refused = _refused;
    final bool waiting = refused == DeleteOutcome.activeOrder;
    final String contact = LegalLinks.contactLine(language);
    final String? prepaid = prepaidPlatesNotice(
      widget.losses.plateCredits,
      language,
      contact: contact,
    );
    final List<String> lossLines = deleteLossLines(widget.losses, language);
    final Color red = dangerRed(context.colors);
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
            padding: EdgeInsetsDirectional.all(context.space.comfortable),
            children: <Widget>[
              MawzoonText(
                widget.signedIn
                    ? t('حذف حسابك نهائيًا؟', 'Delete your account forever?')
                    : t('حذف بياناتك نهائيًا؟', 'Delete your data forever?'),
                key: const ValueKey<String>('delete.title'),
                style: context.type.sectionTitle,
              ),
              SizedBox(height: context.space.base),
              if (waiting)
                ConfirmBox(
                  key: const ValueKey<String>('delete.blocked'),
                  heading: t('طلبك قيد التحضير', 'Your order is being made'),
                  lines: <String>[
                    deleteRefusal(DeleteOutcome.activeOrder, email: contact)!
                        .resolve(language),
                  ],
                  bullets: false,
                )
              else ...<Widget>[
                if (lossLines.isNotEmpty)
                  ConfirmBox(
                    heading: t('ستخسر', "You'll lose"),
                    lines: lossLines,
                  )
                else if (!widget.signedIn)
                  ConfirmBox(
                    heading: t('ستُحذف', 'Will be deleted'),
                    lines: <String>[
                      t(
                        'بيانات استخدام هذا الهاتف وملف الضيف',
                        "This phone's usage data and guest profile",
                      ),
                    ],
                  ),
                if (prepaid != null) ...<Widget>[
                  SizedBox(height: context.space.snug),
                  MawzoonText(
                    prepaid,
                    key: const ValueKey<String>('delete.prepaid'),
                    style: context.type.caption,
                    color: context.colors.inkSoft,
                  ),
                ],
                SizedBox(height: context.space.snug),
                ConfirmBox(
                  heading: t('نحتفظ به', 'We keep'),
                  lines: <String>[
                    t(
                      'فواتير طلباتك بدون اسمك أو رقمك، لمدة 7 سنوات كما يطلب القانون',
                      'Receipts for your orders without your name or number, '
                          'for 7 years as the law requires',
                    ),
                  ],
                ),
              ],
              if (refused != null && !waiting) ...<Widget>[
                SizedBox(height: context.space.snug),
                MawzoonText(
                  deleteRefusal(refused, email: contact)!.resolve(language),
                  key: const ValueKey<String>('delete.refusal'),
                  style: context.type.caption,
                  color: red,
                ),
              ],
              SizedBox(height: context.space.base),
              ConfirmButton(
                key: const ValueKey<String>('delete.confirm'),
                label: _busy
                    ? t('جارٍ الحذف…', 'Deleting…')
                    : t('احذف نهائيًا', 'Delete forever'),
                background: red,
                foreground: context.colors.canvas,
                enabled: !_busy && !waiting,
                onPressed: _delete,
              ),
              SizedBox(height: context.space.snug),
              ConfirmButton(
                key: const ValueKey<String>('delete.cancel'),
                label: waiting ? t('حسنًا', 'OK') : t('إلغاء', 'Cancel'),
                outlined: true,
                foreground: context.colors.ink,
                enabled: !_busy,
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/config/legal_links.dart';
import '../../../core/localization/localized_text.dart';
import '../../../core/validation/mask_phone.dart';
import '../../../ui_primitives/interaction/haptics.dart';
import '../../../ui_primitives/menu/menu_scope.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../../cart_checkout/presentation/order_gateway_scope.dart';
import '../../offers/application/offers_controller.dart';
import '../../offers/domain/offer_copy.dart';
import '../../offers/domain/offer_rules.dart';
import '../../offers/domain/offers.dart';
import '../../offers/presentation/offers_scope.dart';
import '../../offers/presentation/verify_flow.dart';
import '../domain/account_deletion.dart';
import '../domain/analytics_consent.dart';
import '../domain/past_order.dart';
import 'account_scope.dart';
import 'delete_account_sheet.dart';
import 'legal_link.dart';

/// How many past orders the sheet lists.
const int pastOrdersShown = 10;

/// The avatar's sheet: sign in or see the number, stamps and rewards, and the
/// last orders with "order again". Returns what "order again" could rebuild
/// (plates and what was left out), or null if the guest just closed it.
Future<Reorder?> showAccountSheet(BuildContext context) =>
    showModalBottomSheet<Reorder>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) => const AccountSheet(),
    );

/// The sheet's content.
class AccountSheet extends StatefulWidget {
  /// Creates the sheet.
  const AccountSheet({super.key});

  @override
  State<AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<AccountSheet> {
  Future<List<HistoryOrder>?>? _orders;

  /// The account was deleted while this sheet was open: never show or fetch
  /// the old account's orders again.
  bool _deleted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_deleted) return;
    // Read once per opening, not on every rebuild.
    _orders ??= OrderGatewayScope.maybeOf(context)
        ?.history
        ?.recent(limit: pastOrdersShown);
  }

  Future<void> _signIn() async {
    final String? phone = await verifyPhoneAndClaim(
      context,
      reason: const LocalizedText(
        ar: 'نحفظ أختامك وهداياك وطلباتك مع رقمك',
        en: 'We keep your stamps, gifts and orders with your number',
      ),
    );
    if (phone != null && mounted) setState(() {});
  }

  DeleteLosses _losses(OffersSnapshot? snap, int rewards) {
    final LoyaltyCard? card = snap?.loyalty;
    return DeleteLosses(
      stamps: card == null || card.target <= 0 || card.stamps <= 0
          ? null
          : '${card.stamps}/${card.target}',
      rewards: rewards,
      plateCredits: snap?.credits ?? 0,
    );
  }

  Future<void> _delete(DeleteLosses losses, {required bool signedIn}) async {
    final AccountDeleter? deleter = AccountScope.maybeOf(context)?.deleter;
    if (deleter == null) return;
    final OffersController? offers = OffersScope.peek(context)?.controller;
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(context);
    final NavigatorState navigator = Navigator.of(context);
    final AppLanguage language = context.appLanguage;
    final TextStyle style = context.type.capsuleLabel;
    final Color ink = context.colors.ink;
    final bool deleted = await showDeleteAccountSheet(
      context,
      deleter: deleter,
      losses: losses,
      signedIn: signedIn,
    );
    if (!deleted) return;
    // The old account's stamps and orders must not flash again.
    offers?.reset();
    unawaited(offers?.load());
    if (mounted) {
      setState(() {
        _deleted = true;
        _orders = null;
      });
    }
    final bool ar = language == AppLanguage.arabic;
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          signedIn
              ? (ar ? 'تم حذف حسابك' : 'Your account is deleted')
              : (ar ? 'تم حذف بياناتك' : 'Your data is deleted'),
          style: style.copyWith(color: ink),
        ),
      ),
    );
    if (navigator.mounted) navigator.pop();
  }

  void _reorder(HistoryOrder order) {
    MawzoonHaptics.selection();
    final Set<String> locked =
        OffersScope.peek(context)?.controller.lockedItems ?? const <String>{};
    Navigator.of(context).pop(
      rebuildOrder(
        order,
        availability: MenuScope.of(context).availability,
        locked: locked,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final OffersScope? scope = OffersScope.maybeOf(context);
    final OffersController? offers = scope?.controller;
    final OffersSnapshot? snap = offers?.snapshot;
    final DateTime? now = offers?.serverNow;
    final bool signedIn = snap?.phoneVerified ?? false;
    final String? phone = scope?.verifiedPhone?.call();
    final LoyaltyCard? card = snap?.loyalty;
    final int rewards =
        snap == null || now == null ? 0 : usableRewards(snap, now).length;
    final AccountScope? account = AccountScope.maybeOf(context);
    final AccountDeleter? deleter = account?.deleter;
    final AnalyticsConsent? analytics = account?.analytics;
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
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsetsDirectional.all(context.space.comfortable),
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: context.colors.structureElevated,
                      border: Border.all(color: context.colors.hairline),
                    ),
                    child: Icon(
                      signedIn
                          ? Icons.person_rounded
                          : Icons.person_outline_rounded,
                      color: context.colors.ink,
                    ),
                  ),
                  SizedBox(width: context.space.snug),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        MawzoonText(
                          t('حسابي', 'My account'),
                          style: context.type.sectionTitle,
                        ),
                        if (signedIn && phone != null)
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: MawzoonText(
                              key: const ValueKey<String>('account.phone'),
                              maskPhone(phone),
                              style: context.type.caption,
                              color: context.colors.inkSoft,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: context.space.base),
              if (!signedIn && scope?.verifier != null)
                _SignIn(onPressed: _signIn)
              else if (signedIn) ...<Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _Stat(
                        key: const ValueKey<String>('account.stamps'),
                        big: card == null || card.target <= 0
                            ? '—'
                            : '${card.stamps}/${card.target}',
                        label: t('أختام', 'Stamps'),
                      ),
                    ),
                    SizedBox(width: context.space.snug),
                    Expanded(
                      child: _Stat(
                        key: const ValueKey<String>('account.rewards'),
                        big: rewards == 0
                            ? t('لا مكافآت', 'No rewards')
                            : rewardsCounted(rewards, language),
                        label: rewards == 0
                            ? t('اطلب لتجمع أختامًا', 'Order to collect stamps')
                            : t('في انتظارك', 'Waiting for you'),
                      ),
                    ),
                  ],
                ),
              ],
              SizedBox(height: context.space.base),
              MawzoonText(
                t('طلباتي السابقة', 'Past orders'),
                style: context.type.caption,
                color: context.colors.inkSoft,
              ),
              SizedBox(height: context.space.tight),
              _HistoryOrders(future: _orders, onReorder: _reorder),
              if (analytics != null) ...<Widget>[
                SizedBox(height: context.space.base),
                _AnalyticsSwitch(consent: analytics),
              ],
              SizedBox(height: context.space.snug),
              Row(
                children: <Widget>[
                  LegalLink(
                    key: const ValueKey<String>('account.legal.privacy'),
                    label: t('الخصوصية', 'Privacy'),
                    url: LegalLinks.privacy(language),
                  ),
                  MawzoonText(
                    ' · ',
                    style: context.type.caption,
                    color: context.colors.inkSoft,
                  ),
                  LegalLink(
                    key: const ValueKey<String>('account.legal.terms'),
                    label: t('الشروط', 'Terms'),
                    url: LegalLinks.terms(language),
                  ),
                  const Spacer(),
                  if (deleter != null)
                    _DeleteRow(
                      label: signedIn
                          ? t('حذف حسابي', 'Delete my account')
                          : t('حذف بياناتي', 'Delete my data'),
                      onPressed: () => _delete(
                        _losses(snap, rewards),
                        signedIn: signedIn,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Help improve Mawzoon": on by default, off stops every usage event.
class _AnalyticsSwitch extends StatelessWidget {
  const _AnalyticsSwitch({required this.consent});

  final AnalyticsConsent consent;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final String label = ar ? 'ساعدنا نحسّن موزون' : 'Help improve Mawzoon';
    return ListenableBuilder(
      listenable: consent,
      builder: (BuildContext context, Widget? _) => MergeSemantics(
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  MawzoonText(label, style: context.type.body),
                  MawzoonText(
                    ar
                        ? 'إحصاءات استخدام مجهولة، بلا اسم أو رقم'
                        : 'Anonymous usage counts, no name or number',
                    style: context.type.caption,
                    color: context.colors.inkSoft,
                  ),
                ],
              ),
            ),
            Semantics(
              label: label,
              child: Switch(
                key: const ValueKey<String>('account.analytics'),
                value: consent.enabled,
                activeTrackColor: context.colors.olive,
                onChanged: (bool on) => unawaited(consent.set(on)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The quiet last row: findable (the stores require it), not a loud button.
class _DeleteRow extends StatelessWidget {
  const _DeleteRow({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TactileFeedbackWell(
        onPressed: onPressed,
        semanticLabel: label,
        child: ConstrainedBox(
          key: const ValueKey<String>('account.delete'),
          constraints: BoxConstraints(minHeight: context.space.thumbTarget),
          child: Center(
            widthFactor: 1,
            child: MawzoonText(
              label,
              style: context.type.caption
                  .copyWith(decoration: TextDecoration.underline),
              color: context.colors.inkSoft,
            ),
          ),
        ),
      );
}

class _SignIn extends StatelessWidget {
  const _SignIn({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final String label = ar ? 'أكّد رقمي' : 'Confirm my number';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        MawzoonText(
          ar
              ? 'أكّد رقمك مرة واحدة لتحفظ أختامك وهداياك حتى لو غيّرت هاتفك.'
              : 'Confirm your number once to keep your stamps and gifts, even '
                  'if you change phones.',
          style: context.type.body,
          color: context.colors.inkSoft,
        ),
        SizedBox(height: context.space.snug),
        TactileFeedbackWell(
          onPressed: onPressed,
          semanticLabel: label,
          child: Container(
            key: const ValueKey<String>('account.signin'),
            constraints: BoxConstraints(minHeight: context.space.thumbTarget),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.colors.ember,
              borderRadius: context.space.pillRadius,
            ),
            child: MawzoonText(
              label,
              style: context.type.buttonLabel,
              color: context.colors.onEmber,
            ),
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.big, required this.label, super.key});

  final String big;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsetsDirectional.all(context.space.base),
        decoration: BoxDecoration(
          color: context.colors.structure,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.colors.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            MawzoonText(big, style: context.type.capsuleLabel),
            MawzoonText(
              label,
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
          ],
        ),
      );
}

class _HistoryOrders extends StatelessWidget {
  const _HistoryOrders({required this.future, required this.onReorder});

  final Future<List<HistoryOrder>?>? future;
  final ValueChanged<HistoryOrder> onReorder;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    final Future<List<HistoryOrder>?>? f = future;
    if (f == null) {
      return _Note(ar ? 'لا طلبات سابقة بعد' : 'No past orders yet');
    }
    return FutureBuilder<List<HistoryOrder>?>(
      future: f,
      builder: (BuildContext context, AsyncSnapshot<List<HistoryOrder>?> snap) {
        if (snap.connectionState != ConnectionState.done) {
          return _Note(ar ? 'جارٍ التحميل…' : 'Loading…');
        }
        final List<HistoryOrder>? orders = snap.data;
        if (orders == null) {
          return _Note(
            ar
                ? 'تعذّر تحميل طلباتك. جرّب لاحقًا'
                : "Couldn't load your orders. Try later",
          );
        }
        if (orders.isEmpty) {
          return _Note(ar ? 'لا طلبات سابقة بعد' : 'No past orders yet');
        }
        return Column(
          children: <Widget>[
            for (final HistoryOrder o in orders)
              _OrderRow(order: o, onReorder: () => onReorder(o)),
          ],
        );
      },
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsetsDirectional.symmetric(vertical: context.space.base),
        child: MawzoonText(
          text,
          style: context.type.body,
          color: context.colors.inkSoft,
        ),
      );
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.order, required this.onReorder});

  final HistoryOrder order;
  final VoidCallback onReorder;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final DateTime? at = order.createdAt;
    final String when = at == null ? '' : dayMonth(at, language);
    final String sub = <String>[
      if (when.isNotEmpty) when,
      shekels(order.total, language),
    ].join(' · ');
    final String title = order.plates.isEmpty
        ? 'M-${order.number}'
        : order.plates.map((HistoryPlate p) => p.title).join(' + ');
    final String again = ar ? 'اطلبه مجددًا' : 'Order again';
    return Container(
      key: ValueKey<String>('account.order.${order.number}'),
      padding: EdgeInsetsDirectional.symmetric(vertical: context.space.snug),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.colors.hairline)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                MawzoonText(
                  title,
                  style: context.type.capsuleLabel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Directionality(
                  textDirection: Directionality.of(context),
                  child: MawzoonText(
                    sub,
                    style: context.type.caption,
                    color: context.colors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
          if (order.canReorder) ...<Widget>[
            SizedBox(width: context.space.snug),
            TactileFeedbackWell(
              onPressed: onReorder,
              semanticLabel: '$again: $title',
              child: Container(
                key: ValueKey<String>('account.reorder.${order.number}'),
                constraints:
                    BoxConstraints(minHeight: context.space.thumbTarget),
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: context.space.base,
                ),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: context.colors.structureElevated,
                  borderRadius: context.space.pillRadius,
                  border: Border.all(color: context.colors.hairline),
                ),
                child: MawzoonText(again, style: context.type.caption),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

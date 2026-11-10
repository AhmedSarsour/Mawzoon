import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/interaction/haptics.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../domain/offer_copy.dart';
import '../domain/offers.dart';
import 'offer_widgets.dart';
import 'offers_scope.dart';

/// Opens the system share sheet with [text]. [origin] is where an iPad anchors
/// its popover; phones ignore it.
Future<void> shareWithSystem(String text, Rect? origin) async {
  await SharePlus.instance.share(
    ShareParams(text: text, sharePositionOrigin: origin),
  );
}

/// What the invitation says in a message: the code, and what it is worth.
/// No store link: none exists yet, and a made-up one would be worse than none.
String inviteMessage(ReferralOpen referral, AppLanguage language) {
  final String friend = shekels(referral.friend, language);
  return language == AppLanguage.arabic
      ? 'جرّب موزون! اكتب الرمز ${referral.code} في طلبك الأول '
          'واحصل على خصم ${ltr(friend)}'
      : 'Try Mawzoon! Enter ${referral.code} on your first order for $friend off';
}

/// "Invite a friend": the code, share and copy, and the rewards waiting to be
/// spent. One primary action (share): WhatsApp is where invites travel.
class InviteScreen extends StatefulWidget {
  /// Creates the screen. [share] is injectable for tests.
  const InviteScreen({
    required this.referral,
    this.share = shareWithSystem,
    super.key,
  });

  /// The open invitation from `my_referral()`.
  final ReferralOpen referral;

  /// Sends the message out.
  final Future<void> Function(String text, Rect? origin) share;

  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  bool _copied = false;

  Future<void> _share(BuildContext buttonContext) async {
    MawzoonHaptics.medium();
    final RenderObject? box = buttonContext.findRenderObject();
    final Rect? origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    await widget.share(
      inviteMessage(widget.referral, context.appLanguage),
      origin,
    );
  }

  Future<void> _copy() async {
    MawzoonHaptics.selection();
    await Clipboard.setData(ClipboardData(text: widget.referral.code));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    String t(String a, String e) => ar ? a : e;
    final ReferralOpen r = widget.referral;
    final OffersScope? scope = OffersScope.maybeOf(context);
    final List<OfferReward> rewards =
        scope?.controller.snapshot?.rewards ?? const <OfferReward>[];
    final DateTime? now = scope?.controller.serverNow;
    final String friend = ltr(shekels(r.friend, language));
    final String reward = ltr(shekels(r.reward, language));
    final String headline = r.friend == r.reward
        ? t(
            '$reward لك و$friend لصديقك',
            '$reward for you and $friend for them',
          )
        : t(
            '$friend لصديقك و$reward لك',
            '$friend for them and $reward for you',
          );
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: MawzoonText(
          t('ادعُ صديقًا', 'Invite a friend'),
          style: context.type.sectionTitle,
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsetsDirectional.all(context.space.comfortable),
          children: <Widget>[
            Container(
              key: const ValueKey<String>('invite.card'),
              clipBehavior: Clip.antiAlias,
              padding: EdgeInsetsDirectional.all(context.space.comfortable),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                color: context.colors.structure,
                border: Border.all(color: context.colors.hairline),
              ),
              child: Stack(
                children: <Widget>[
                  // End side (left in Arabic), clear of the text column.
                  const PositionedDirectional(
                    end: -30,
                    bottom: -36,
                    child: Breathing(
                      child: FoodCutout(
                        'assets/food/components/protein_grilled_salmon.webp',
                        width: 160,
                        height: 160,
                      ),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      MawzoonText(headline, style: context.type.display),
                      SizedBox(height: context.space.tight),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 240),
                        child: MawzoonText(
                          t(
                            'يدخل رمزك في طلبه الأول، وتصلك مكافأتك بعد أن '
                                'يستلم طلبه',
                            'Your code goes on their first order, and your '
                                'reward arrives once they collect it',
                          ),
                          style: context.type.body,
                          color: context.colors.inkSoft,
                        ),
                      ),
                      SizedBox(height: context.space.base),
                      MawzoonText(
                        t('رمزك', 'Your code'),
                        style: context.type.caption,
                        color: context.colors.inkSoft,
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: SelectableText(
                            r.code,
                            key: const ValueKey<String>('invite.code'),
                            style: context.type.macroFigure.copyWith(
                              fontSize: 30,
                              letterSpacing: 3,
                              color: context.colors.carb,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: context.space.base),
            Builder(
              builder: (BuildContext buttonContext) => ShineCta(
                label: t('شارك الرمز', 'Share the code'),
                onPressed: () => _share(buttonContext),
              ),
            ),
            SizedBox(height: context.space.snug),
            QuietButton(
              label: _copied
                  ? t('تم النسخ', 'Copied')
                  : t('انسخ الرمز', 'Copy the code'),
              onPressed: _copy,
            ),
            if (rewards.isNotEmpty) ...<Widget>[
              SizedBox(height: context.space.comfortable),
              MawzoonText(
                t('مكافآتك', 'Your rewards'),
                style: context.type.capsuleLabel,
                color: context.colors.inkSoft,
              ),
              SizedBox(height: context.space.snug),
              for (final OfferReward reward in rewards)
                _RewardCard(reward: reward, now: now),
            ],
          ],
        ),
      ),
    );
  }
}

class _RewardCard extends StatelessWidget {
  const _RewardCard({required this.reward, required this.now});

  final OfferReward reward;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final AppLanguage language = context.appLanguage;
    final bool ar = language == AppLanguage.arabic;
    final DateTime? ends = reward.endsAt;
    final DateTime? at = now;
    final String? left = ends == null || at == null
        ? null
        : (() {
            final int days =
                (ends.difference(at).inHours / 24).ceil().clamp(1, 9999);
            return ar
                ? 'تنتهي بعد ${daysCounted(days, language)}'
                : 'Ends in ${daysCounted(days, language)}';
          })();
    return Container(
      margin: EdgeInsetsDirectional.only(bottom: context.space.snug),
      padding: EdgeInsetsDirectional.all(context.space.base),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.colors.carb),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                MawzoonText(
                  ar
                      ? 'خصم ${ltr(shekels(reward.value, language))}'
                      : '${shekels(reward.value, language)} off',
                  style: context.type.display.copyWith(fontSize: 22),
                  color: context.colors.carb,
                ),
                if (left != null)
                  MawzoonText(
                    left,
                    style: context.type.caption,
                    color: context.colors.inkSoft,
                  ),
              ],
            ),
          ),
          SizedBox(width: context.space.base),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: MawzoonText(
              ar
                  ? 'تظهر لك في صفحة الدفع، تستخدمها بضغطة'
                  : 'It shows at checkout, one tap to use',
              style: context.type.caption,
              color: context.colors.inkSoft,
            ),
          ),
        ],
      ),
    );
  }
}

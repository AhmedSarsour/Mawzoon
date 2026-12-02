import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/localization/localized_text.dart';
import '../../../ui_primitives/motion/spring_sheet.dart';
import '../../../ui_primitives/motion/tactile_feedback_well.dart';
import '../../../ui_primitives/text/mawzoon_text.dart';
import '../../../ui_primitives/theme/theme_context.dart';
import '../domain/help_seen_store.dart';
import '../domain/office_help.dart';
import 'manager_layout.dart';

/// Hands the "seen" memory to every page's "?" without each page passing it on.
/// No scope, or a null store: the "?" never glows.
class OfficeHelpScope extends InheritedWidget {
  /// Creates the scope.
  const OfficeHelpScope({required this.store, required super.child, super.key});

  /// Which pages were already seen.
  final HelpSeenStore? store;

  /// The nearest store.
  static HelpSeenStore? storeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OfficeHelpScope>()?.store;

  @override
  bool updateShouldNotify(OfficeHelpScope old) => store != old.store;
}

/// The "?" beside a page title. Glows on the page's first visit, then stays
/// quiet. Key it by [page]: leaving the page closes its sheet.
class OfficeHelpButton extends StatefulWidget {
  /// Creates the button.
  const OfficeHelpButton({required this.page, super.key});

  /// Whose help it opens.
  final OfficeHelpPage page;

  @override
  State<OfficeHelpButton> createState() => _OfficeHelpButtonState();
}

class _OfficeHelpButtonState extends State<OfficeHelpButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: ManagerLayout.helpPulseCycle * ManagerLayout.helpPulseCount,
  );
  HelpSeenStore? _store;
  bool _asked = false;
  bool _opened = false;
  Route<void>? _sheet;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _store = OfficeHelpScope.storeOf(context);
    if (!_asked) {
      _asked = true;
      unawaited(_maybePulse());
    }
  }

  Future<void> _maybePulse() async {
    final HelpSeenStore? store = _store;
    if (store == null || ManagerLayout.helpPulseCount <= 0) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    if (await store.seen(widget.page)) return;
    if (!mounted || _opened) return;
    // A TickerFuture only completes if the glow ran to its end: leaving the
    // page half way leaves it unseen.
    unawaited(
      _pulse.forward().then((_) => store.markSeen(widget.page)),
    );
    setState(() {});
  }

  @override
  void dispose() {
    final Route<void>? sheet = _sheet;
    if (sheet != null) {
      // The page (or the layout) changed under the sheet. The navigator can't
      // be touched while the tree is being torn down, so wait a frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (sheet.isActive) sheet.navigator?.removeRoute(sheet);
      });
    }
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_sheet != null) return;
    _opened = true;
    _pulse.reset();
    setState(() {});
    unawaited(_store?.markSeen(widget.page));
    final OfficeHelp help = helpFor(widget.page, context.appLanguage);
    final bool wide =
        MediaQuery.sizeOf(context).width >= ManagerLayout.railBreakpoint;
    if (wide) {
      final Route<void> route = _sidePanel(context, help);
      _sheet = route;
      await Navigator.of(context, rootNavigator: true).push<void>(route);
    } else {
      await showSpringSheet<void>(
        context,
        builder: (BuildContext context) {
          _sheet = ModalRoute.of<void>(context);
          return _BottomHelp(help: help);
        },
      );
    }
    _sheet = null;
  }

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    return TactileFeedbackWell(
      onPressed: _open,
      semanticLabel: ar ? 'ما هذه الصفحة؟' : 'What is this page?',
      child: SizedBox.square(
        dimension: ManagerMetrics.touchTarget,
        child: Center(
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (BuildContext context, Widget? child) {
              if (!_pulse.isAnimating) return child!;
              // 0 → 1 once per cycle.
              final double t =
                  (_pulse.value * ManagerLayout.helpPulseCount) % 1;
              return DecoratedBox(
                key: const ValueKey<String>('help-pulse'),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: context.colors.ember.withValues(
                        alpha: ManagerLayout.helpPulseOpacity * (1 - t),
                      ),
                      spreadRadius: ManagerLayout.helpPulseSpread * t,
                    ),
                  ],
                ),
                child: child,
              );
            },
            child: Container(
              width: ManagerLayout.helpButtonSize,
              height: ManagerLayout.helpButtonSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: officeCardColor(context),
                shape: BoxShape.circle,
                border: Border.all(color: context.colors.hairline),
              ),
              child: Text(
                '?',
                textDirection: TextDirection.ltr,
                style: context.type.macroUnit.copyWith(
                  fontSize: 14,
                  color: context.colors.inkSoft,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The wide help: a panel from the end side, over a scrim. Tapping the scrim,
/// back and Esc all close it (a dismissible dialog route gives all three).
Route<void> _sidePanel(BuildContext context, OfficeHelp help) =>
    RawDialogRoute<void>(
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: context.colors.scrim.withValues(alpha: 0.35),
      transitionDuration: ManagerLayout.helpSlide,
      pageBuilder: (BuildContext context, _, __) => SafeArea(
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: EdgeInsetsDirectional.all(context.space.base),
            child: SizedBox(
              width: ManagerLayout.helpSheetWidth,
              height: double.infinity,
              child: Material(
                color: officeCardColor(context),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(ManagerLayout.heroRadius),
                  side: BorderSide(color: context.colors.hairline),
                ),
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(child: _HelpBody(help: help)),
              ),
            ),
          ),
        ),
      ),
      transitionBuilder:
          (BuildContext context, Animation<double> a, _, child) =>
              SlideTransition(
        // With a text direction, a positive x means "past the end side".
        textDirection: Directionality.of(context),
        position: Tween<Offset>(begin: const Offset(1.1, 0), end: Offset.zero)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
        child: child,
      ),
    );

class _BottomHelp extends StatelessWidget {
  const _BottomHelp({required this.help});

  final OfficeHelp help;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height *
              ManagerLayout.helpSheetMaxHeight,
        ),
        child: SizedBox(
          width: double.infinity,
          child: Material(
            color: officeCardColor(context),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(ManagerLayout.heroRadius),
            ),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(child: _HelpBody(help: help)),
            ),
          ),
        ),
      );
}

class _HelpBody extends StatelessWidget {
  const _HelpBody({required this.help});

  final OfficeHelp help;

  @override
  Widget build(BuildContext context) {
    final bool ar = context.appLanguage == AppLanguage.arabic;
    Widget caption(String text) => Padding(
          padding: EdgeInsetsDirectional.only(
            top: context.space.comfortable,
            bottom: context.space.snug,
          ),
          child: MawzoonText(
            text,
            style: context.type.caption,
            color: context.colors.inkFaint,
          ),
        );
    return Padding(
      key: const ValueKey<String>('help-sheet'),
      padding: EdgeInsetsDirectional.all(context.space.loose),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: officeWash(context.colors.ember),
                  borderRadius: context.space.controlRadius,
                ),
                child: Text(
                  '?',
                  textDirection: TextDirection.ltr,
                  style: context.type.macroUnit.copyWith(
                    fontSize: 17,
                    color: context.colors.ember,
                  ),
                ),
              ),
              SizedBox(width: context.space.base),
              Expanded(
                child: Semantics(
                  header: true,
                  child: MawzoonText(
                    help.title,
                    style: context.type.sectionTitle,
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey<String>('help-close'),
                tooltip: ar ? 'إغلاق' : 'Close',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: Icon(Icons.close, color: context.colors.inkSoft),
              ),
            ],
          ),
          caption(ar ? 'في هذه الصفحة' : 'On this page'),
          for (int i = 0; i < help.here.length; i++)
            _Numbered(number: i + 1, text: help.here[i]),
          caption(ar ? 'يمكنك' : 'You can'),
          for (int i = 0; i < help.can.length; i++)
            _Numbered(number: i + 1, text: help.can[i]),
          SizedBox(height: context.space.comfortable),
          Container(
            padding: EdgeInsetsDirectional.all(context.space.base),
            decoration: BoxDecoration(
              color: officeWash(context.colors.olive),
              borderRadius: context.space.surfaceRadius,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                MawzoonText(
                  ar ? 'مثال' : 'For example',
                  style: context.type.capsuleLabel,
                  color: context.colors.olive,
                ),
                MawzoonText(help.example, style: context.type.body),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Numbered extends StatelessWidget {
  const _Numbered({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsetsDirectional.only(bottom: context.space.snug),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.colors.structureElevated,
                borderRadius: BorderRadius.circular(context.space.snug),
              ),
              child: Text(
                '$number',
                textDirection: TextDirection.ltr,
                style: context.type.macroUnit.copyWith(
                  fontSize: 12,
                  color: context.colors.inkSoft,
                ),
              ),
            ),
            SizedBox(width: context.space.base),
            Expanded(child: MawzoonText(text, style: context.type.body)),
          ],
        ),
      );
}

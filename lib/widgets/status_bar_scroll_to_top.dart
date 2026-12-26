import 'package:flutter/material.dart';

import '../theme/app_motion.dart';
import '../utils/tab_reselect.dart' show scrollToTop;

/// On iPhone, tapping the status bar (the clock at the top) scrolls the page
/// back to the top, as every iOS app does. Flutter's Scaffold only does it
/// for the route's primary scroll controller, which the app's screens don't
/// use (each keeps its own), so this does it for [controller]: wrap the
/// screen's Scaffold in it.
class StatusBarScrollToTop extends StatelessWidget {
  const StatusBarScrollToTop({super.key, required this.controller, required this.child});

  final ScrollController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final statusBar = MediaQuery.paddingOf(context).top;
    if (Theme.of(context).platform != TargetPlatform.iOS || statusBar <= 0) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        // Over the screen's own status bar area, so this tap wins over the
        // Scaffold's (which would scroll a controller nothing uses).
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: statusBar,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: () => scrollToTop(controller, animate: !AppMotion.reduced(context)),
          ),
        ),
      ],
    );
  }
}

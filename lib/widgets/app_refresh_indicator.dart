import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Pull-to-refresh as the app first had it: Flutter's own spinner, in the
/// accent colour, coming down from the top of the list.
///
/// Every list that can be pulled uses this, so the look lives in one place.
/// [edgeOffset] moves the spinner down, for a list that starts under a
/// floating button or the status bar.
class AppRefreshIndicator extends StatelessWidget {
  const AppRefreshIndicator({super.key, required this.onRefresh, required this.child, this.edgeOffset = 0});

  final RefreshCallback onRefresh;
  final Widget child;
  final double edgeOffset;

  /// The [edgeOffset] for a page that runs under the status bar: the
  /// spinner rests just below it, clear of the notch. The spinner already
  /// drops 40 from its edge, so the whole status bar would be too low.
  static double underStatusBar(BuildContext context) => math.max(0, MediaQuery.paddingOf(context).top - 28);

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: onRefresh,
        edgeOffset: edgeOffset,
        color: Theme.of(context).colorScheme.primary,
        child: child,
      );
}

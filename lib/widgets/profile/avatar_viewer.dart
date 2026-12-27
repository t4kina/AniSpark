import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../theme/app_layout.dart';
import '../../theme/app_motion.dart';
import '../motion/rounded_hero.dart';

/// Opens [url], a profile picture, large over a darkened page. Tagged
/// [heroTag], the picture that was tapped grows into it and shrinks back
/// when it closes; a tap anywhere closes it. A picture that isn't square
/// gives its [aspectRatio] (width over height).
Future<void> showAvatarViewer(
  BuildContext context, {
  required String url,
  required Object heroTag,
  double aspectRatio = 1,
}) =>
    Navigator.push(
      context,
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black87,
        barrierDismissible: true,
        transitionDuration: AppMotion.of(context, AppMotion.long),
        reverseTransitionDuration: AppMotion.of(context, AppMotion.medium),
        pageBuilder: (_, _, _) => AvatarViewer(url: url, heroTag: heroTag, aspectRatio: aspectRatio),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      ),
    );

/// A profile picture as large as the screen allows, rounded, with pinch to
/// zoom. See [showAvatarViewer].
class AvatarViewer extends StatelessWidget {
  const AvatarViewer({super.key, required this.url, required this.heroTag, this.aspectRatio = 1});

  final String url;
  final Object heroTag;
  final double aspectRatio;

  /// Its corners: the circle it came from opens into a rounded square.
  static const radius = BorderRadius.all(Radius.circular(AppRadius.lg));

  /// Room left around it on a phone.
  static const _margin = AppSpace.xl;

  /// No larger than this on a wide screen.
  static const _maxSide = 480.0;

  /// No taller than this share of the screen.
  static const _maxHeightShare = 0.8;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final side = (screen.shortestSide - 2 * _margin).clamp(0.0, _maxSide);
    final width = math.min(side, screen.height * _maxHeightShare * aspectRatio);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.pop(context),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(
          child: InteractiveViewer(
            minScale: 1,
            maxScale: 4,
            child: SizedBox(
              width: width,
              height: width / aspectRatio,
              child: RoundedHero(
                tag: heroTag,
                borderRadius: radius,
                // Decoded at full size: it is shown large and zoomed into.
                child: CachedNetworkImage(imageUrl: url, fit: BoxFit.cover),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

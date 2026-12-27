import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_layout.dart';
import '../theme/app_motion.dart';
import '../theme/app_text.dart';
import '../utils/haptics.dart';
import 'skeletons.dart';

/// Opens what [builder] makes (a [PreviewCard]) over the page, which goes
/// out of focus. [context] is that of what was held: the card grows out of
/// it.
Future<void> showPreview(BuildContext context, {required WidgetBuilder builder}) {
  mediumHaptic();
  final box = context.findRenderObject();
  final screen = MediaQuery.sizeOf(context);
  final held = box is RenderBox && box.hasSize ? box.localToGlobal(box.size.center(Offset.zero)) : null;
  // Where on the screen it was held, as the point the card grows from.
  final origin = held == null
      ? Alignment.center
      : Alignment((held.dx / screen.width) * 2 - 1, (held.dy / screen.height) * 2 - 1);
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.transparent,
    transitionDuration: AppMotion.of(context, AppMotion.medium),
    pageBuilder: (context, _, _) => builder(context),
    transitionBuilder: (context, animation, _, child) {
      final shown = CurvedAnimation(parent: animation, curve: AppMotion.enter, reverseCurve: AppMotion.exit);
      return Stack(
        fit: StackFit.expand,
        children: [
          // The page behind goes out of focus as the card comes in.
          AnimatedBuilder(
            animation: shown,
            builder: (_, _) => BackdropFilter(
              filter: ImageFilter.blur(sigmaX: _backdropBlur * shown.value, sigmaY: _backdropBlur * shown.value),
              child: ColoredBox(color: Colors.black.withValues(alpha: _backdropDim * shown.value)),
            ),
          ),
          FadeTransition(
            opacity: shown,
            child: ScaleTransition(
              alignment: origin,
              scale: Tween(begin: _startScale, end: 1.0).animate(shown),
              child: child,
            ),
          ),
        ],
      );
    },
  );
}

const _backdropBlur = 14.0;
const _backdropDim = 0.45;
const _startScale = 0.86;

/// The card holding something opens (see [showPreview]): a [header], what
/// it is [about] and its [actions] side by side. A tap off it closes it.
///
/// Its size never changes: what is still [loading] has its room from the
/// start.
class PreviewCard extends StatelessWidget {
  const PreviewCard({
    super.key,
    required this.header,
    required this.about,
    required this.loading,
    required this.actions,
  });

  /// As tall as [pictureSize].
  final Widget header;

  /// Empty while there is nothing to say.
  final String about;
  final bool loading;
  final List<Widget> actions;

  /// The cover or photo at the start of the header.
  static const pictureSize = Size(100, 142);
  static const _maxWidth = 340.0;
  static const _aboutLines = 5;

  /// In a box as tall as [_aboutLines] whether it is loading, there or
  /// missing, so the card never changes height.
  Widget _about(BuildContext context) {
    final style = AppText.body.copyWith(color: context.colors.textSecondary, height: 1.4);
    final lineHeight = MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
    final Widget content;
    if (about.isNotEmpty) {
      content = Text(about, maxLines: _aboutLines, overflow: TextOverflow.ellipsis, style: style);
    } else if (loading) {
      content = Skeleton(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var line = 0; line < 3; line++)
              Padding(
                padding: EdgeInsets.only(top: lineHeight - 12),
                child: SkeletonBox(width: line == 2 ? 160 : null, height: 12),
              ),
          ],
        ),
      );
    } else {
      content = const SizedBox.shrink();
    }
    return SizedBox(
      height: lineHeight * _aboutLines,
      width: double.infinity,
      child: Align(alignment: Alignment.topLeft, child: content),
    );
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        // A tap anywhere off the card closes it.
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).pop(),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.xl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxWidth),
                child: GestureDetector(
                  // Taps on the card itself stay on it.
                  onTap: () {},
                  child: Material(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: AppRadius.lgAll,
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.lg),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          header,
                          const SizedBox(height: AppSpace.md),
                          _about(context),
                          const SizedBox(height: AppSpace.lg),
                          Row(
                            children: [
                              for (final (i, action) in actions.indexed) ...[
                                if (i > 0) const SizedBox(width: AppSpace.md),
                                Expanded(child: action),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

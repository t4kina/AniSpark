import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_layout.dart';
import '../../theme/app_motion.dart';

/// A thin bar of how far through a series someone is ([value] of [total]).
/// When the value changes the fill glides to its new length instead of
/// jumping there.
class ProgressLine extends StatelessWidget {
  const ProgressLine({super.key, required this.value, required this.total}) : assert(total > 0);

  final int value;
  final int total;

  static const height = 3.0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: AppRadius.pillAll,
      child: SizedBox(
        height: height,
        child: ColoredBox(
          color: cs.surfaceContainerHighest,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: (value / total).clamp(0.0, 1.0)),
            duration: AppMotion.of(context, AppMotion.medium),
            curve: AppMotion.standard,
            builder: (_, fraction, child) => FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: fraction,
              child: child,
            ),
            child: ColoredBox(color: cs.primary, child: const SizedBox.expand()),
          ),
        ),
      ),
    );
  }
}

/// A "+1" that pops in when [value] changes, stays a moment and fades away:
/// the answer to "did that count?" after adding or taking away an episode.
/// It wears the accent when the value went up and grey when it went down.
///
/// Put it right after the text it belongs to, in a row centred on its cross
/// axis. It always holds the same width and no height at all: the badge is
/// painted over the line, centred on it, so showing and going moves
/// nothing around it.
class ChangeBadge extends StatefulWidget {
  const ChangeBadge({super.key, required this.value});

  final int value;

  /// From the pop to the end of the fade.
  static const duration = Duration(milliseconds: 1100);

  @override
  State<ChangeBadge> createState() => _ChangeBadgeState();
}

class _ChangeBadgeState extends State<ChangeBadge> with SingleTickerProviderStateMixin {
  // The shares of the run spent popping in and, at the end, fading out.
  static const _popUntil = 0.22;
  static const _fadeFrom = 0.72;
  static const _gap = 6.0;

  /// Room for a "+1"; a longer number paints past it.
  static const _width = 28.0;

  late final AnimationController _run = AnimationController(vsync: this, duration: ChangeBadge.duration)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _run.reset();
    });

  /// How far the last change went.
  int _change = 0;

  @override
  void didUpdateWidget(ChangeBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value == oldWidget.value) return;
    _change = widget.value - oldWidget.value;
    _run.forward(from: 0);
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    return SizedBox(
      width: _gap + _width,
      height: 0,
      child: AnimatedBuilder(
        animation: _run,
        builder: (_, _) {
          if (_run.isDismissed) return const SizedBox.shrink();
          final t = _run.value;
          final scale = reduced || t >= _popUntil ? 1.0 : Curves.easeOutBack.transform(t / _popUntil);
          final opacity = t <= _fadeFrom ? 1.0 : 1 - (t - _fadeFrom) / (1 - _fadeFrom);
          // Taller than its box on purpose: it overflows evenly above and
          // below, which centres it on the line without widening the line.
          return OverflowBox(
            alignment: AlignmentDirectional.centerStart,
            minWidth: 0,
            maxWidth: double.infinity,
            minHeight: 0,
            maxHeight: double.infinity,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: _gap),
              child: Opacity(
                opacity: opacity,
                child: Transform.scale(scale: scale, child: _badge(context)),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _badge(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final wentUp = _change > 0;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: wentUp ? cs.primary.withValues(alpha: 0.22) : cs.surfaceContainerHighest,
        borderRadius: AppRadius.pillAll,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        child: Text(
          wentUp ? '+$_change' : '−${-_change}',
          maxLines: 1,
          style: TextStyle(
            fontSize: 11,
            height: 1.3,
            fontWeight: FontWeight.w700,
            // The accent, nearer the text's colour so it reads on its tint.
            color: wentUp ? Color.lerp(cs.primary, cs.onSurface, 0.35) : context.colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

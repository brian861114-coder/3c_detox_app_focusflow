import 'dart:math';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// `MM:SS`, or `H:MM:SS` from one hour up.
String formatCountdown(int seconds) {
  String two(int value) => value.toString().padLeft(2, '0');
  final minutesAndSeconds = '${two(seconds ~/ 60 % 60)}:${two(seconds % 60)}';
  return seconds < 3600 ? minutesAndSeconds : '${seconds ~/ 3600}:$minutesAndSeconds';
}

/// A thick activity ring that empties as the countdown runs.
class TimerDial extends StatelessWidget {
  final int seconds;
  final double fraction;
  final String caption;
  /// Start and end of the ring's gradient.
  final List<Color> colors;

  /// Set while the time can be changed; shows an edit mark.
  final VoidCallback? onTap;
  final String editLabel;

  const TimerDial({
    super.key,
    required this.seconds,
    required this.fraction,
    required this.caption,
    required this.colors,
    required this.editLabel,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Semantics(
        button: onTap != null,
        hint: onTap != null ? editLabel : null,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: CustomPaint(
              painter: _RingPainter(fraction: fraction, colors: colors),
              child: SizedBox.square(
                dimension: 264,
                child: Padding(
                  padding: const EdgeInsets.all(38),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(caption, textAlign: TextAlign.center, maxLines: 2, style: AppText.detail),
                      FittedBox(child: Text(formatCountdown(seconds), style: AppText.figure)),
                      SizedBox(
                        height: 28,
                        child: onTap == null
                            ? null
                            : Text(editLabel, style: AppText.detail.copyWith(color: AppColors.blueText)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  static const _width = 24.0;

  final double fraction;
  final List<Color> colors;

  const _RingPainter({required this.fraction, required this.colors});

  @override
  void paint(Canvas canvas, Size size) {
    final ring = (Offset.zero & size).deflate(_width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _width
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(ring, 0, 2 * pi, false, paint..color = colors.first.withValues(alpha: 0.16));
    if (fraction <= 0) return;
    paint
      ..color = colors.first
      ..shader = LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.topRight,
        colors: colors,
      ).createShader(ring);
    canvas.drawArc(ring, -pi / 2, 2 * pi * fraction, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fraction != fraction || old.colors != colors;
}

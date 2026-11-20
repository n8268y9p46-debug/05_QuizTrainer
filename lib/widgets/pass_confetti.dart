import 'dart:math';

import 'package:material_ui/material_ui.dart';

class PassConfetti extends StatelessWidget {
  final VoidCallback? onStarted;
  const PassConfetti({super.key, this.onStarted});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const SizedBox.shrink();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) onStarted?.call();
    });
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1500),
        builder: (context, progress, _) => progress == 1
            ? const SizedBox.shrink()
            : CustomPaint(painter: _Particles(progress), size: Size.infinite),
      ),
    );
  }
}

class _Particles extends CustomPainter {
  final double t;
  _Particles(this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final random = Random(47);
    final paint = Paint();
    final colors = [Colors.amber, Colors.cyan, Colors.pink, Colors.lime];
    for (var i = 0; i < 60; i++) {
      final start = random.nextDouble();
      final drift = random.nextDouble() - .5;
      final speed = .4 + random.nextDouble() * .7;
      paint.color = colors[i % colors.length].withValues(alpha: 1 - t);
      canvas.save();
      canvas.translate(
        size.width * (start + drift * t * .35),
        -10 + size.height * (speed * t * t),
      );
      canvas.rotate((start + t) * 9);
      canvas.drawRect(const Rect.fromLTWH(0, 0, 5, 10), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Particles old) => old.t != t;
}

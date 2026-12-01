import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/ember_button.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const _AsphaltGrain(),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MOTO\nBROS',
                    style: Theme.of(context).textTheme.displayLarge?.copyWith(
                          fontSize: 56,
                        ),
                  ),
                  const Spacer(),
                  Text(
                    'Yolda yalnız değilsin.',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Artçı bul, rotanı yayınla, garajını göster. Radar açıkken konvoy senin etrafında toplanır.',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 36),
                  EmberButton(
                    label: 'Kaskı tak, gir',
                    onPressed: () => context.push('/giris'),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: TextButton(
                      onPressed: () => context.push('/kayit'),
                      child: const Text(
                        'Yeni plaka — hesap aç',
                        style: TextStyle(color: AppColors.mist),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AsphaltGrain extends StatelessWidget {
  const _AsphaltGrain();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _AsphaltPainter(),
      child: const SizedBox.expand(),
    );
  }
}

class _AsphaltPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.ink);

    final ring = Paint()
      ..color = AppColors.ember.withValues(alpha: 0.16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final origin = Offset(size.width * 0.78, size.height * 0.22);
    for (var i = 1; i <= 5; i++) {
      canvas.drawCircle(origin, 42.0 * i, ring);
    }

    final dash = Paint()
      ..color = AppColors.rail
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.square;
    final x = size.width * 0.18;
    for (var y = size.height * 0.12; y < size.height * 0.72; y += 28) {
      canvas.drawLine(Offset(x, y), Offset(x, y + 14), dash);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

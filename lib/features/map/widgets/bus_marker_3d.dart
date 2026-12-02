import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/freshness_helper.dart';

/// Ônibus em 3D top-down/isométrico estilo Google Maps & Uber:
/// - Pulso de radar animado apenas para ônibus reais com GPS ao vivo (`live`).
/// - Ícone âmbar sem pulso quando sinal atrasado/instável.
/// - Ícone cinza translúcido + etiqueta "Simulação" quando `source == 'simulated'`.
class BusMarker3D extends StatefulWidget {
  const BusMarker3D({
    super.key,
    required this.bearing,
    required this.label,
    this.freshness = SignalFreshnessLevel.live,
    this.isSimulated = false,
    this.isSelected = false,
    this.onTap,
  });

  final double bearing;
  final String label;
  final SignalFreshnessLevel freshness;
  final bool isSimulated;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  State<BusMarker3D> createState() => _BusMarker3DState();
}

class _BusMarker3DState extends State<BusMarker3D>
    with SingleTickerProviderStateMixin {
  late final AnimationController _radarController;

  bool get _shouldPulse =>
      !widget.isSimulated && widget.freshness == SignalFreshnessLevel.live;

  @override
  void initState() {
    super.initState();
    _radarController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    if (_shouldPulse) {
      _radarController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant BusMarker3D oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_shouldPulse && !_radarController.isAnimating) {
      _radarController.repeat();
    } else if (!_shouldPulse && _radarController.isAnimating) {
      _radarController.stop();
    }
  }

  @override
  void dispose() {
    _radarController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final angleRad = widget.bearing * math.pi / 180.0;
    final showRadarPulse =
        !widget.isSimulated && widget.freshness == SignalFreshnessLevel.live;

    final Color accentColor;
    if (widget.isSimulated) {
      accentColor = const Color(0xFF94A3B8);
    } else if (widget.freshness == SignalFreshnessLevel.live) {
      accentColor = NoPontoColors.accentGreen;
    } else {
      accentColor = NoPontoColors.accentAmber;
    }

    final pillText =
        widget.isSimulated ? 'Simulação · ${widget.label}' : widget.label;

    return GestureDetector(
      onTap: widget.onTap,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          // Pulso de radar expansivo (somente GPS real ao vivo)
          if (showRadarPulse)
            AnimatedBuilder(
              animation: _radarController,
              builder: (_, __) {
                final t = _radarController.value;
                final size = 28.0 + (30.0 * t);
                return Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: accentColor.withValues(alpha: (1 - t) * 0.75),
                      width: 2.0,
                    ),
                    color: accentColor.withValues(alpha: (1 - t) * 0.2),
                  ),
                );
              },
            )
          else if (widget.isSelected)
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accentColor.withValues(alpha: 0.18),
                border: Border.all(
                  color: accentColor.withValues(alpha: 0.65),
                  width: 1.5,
                ),
              ),
            ),

          // Corpo do ônibus 3D (translúcido se simulado para nunca enganar)
          Opacity(
            opacity: widget.isSimulated ? 0.78 : 1.0,
            child: Transform.rotate(
              angle: angleRad,
              child: SizedBox(
                width: 34,
                height: 54,
                child: CustomPaint(
                  painter: _Bus3DPainter(
                    isSelected: widget.isSelected,
                    isSimulated: widget.isSimulated,
                    isDelayed: !widget.isSimulated &&
                        widget.freshness != SignalFreshnessLevel.live,
                  ),
                ),
              ),
            ),
          ),

          // Etiqueta flutuante legível (não rotacionada)
          Positioned(
            bottom: -14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xE6000000),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: accentColor.withValues(alpha: 0.85),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: accentColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    pillText,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                      fontFeatures: [FontFeature.tabularFigures()],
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

class _Bus3DPainter extends CustomPainter {
  const _Bus3DPainter({
    required this.isSelected,
    required this.isSimulated,
    required this.isDelayed,
  });

  final bool isSelected;
  final bool isSimulated;
  final bool isDelayed;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;

    // 1. Cone suave de farol iluminando o asfalto escuro à frente
    final headlightPath = Path()
      ..moveTo(cx - 6, 12)
      ..lineTo(cx - 14, -4)
      ..lineTo(cx + 14, -4)
      ..lineTo(cx + 6, 12)
      ..close();
    final headlightPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [
          Color(0x66FFF7C2),
          Color(0x00FFF7C2),
        ],
      ).createShader(Rect.fromLTWH(cx - 14, -4, 28, 16));
    canvas.drawPath(headlightPath, headlightPaint);

    // 2. Sombra de contato 3D deslocada no solo
    final shadowRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(7.5, 11.5, w - 11, h - 18),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      shadowRect,
      Paint()
        ..color = const Color(0xAA000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
    );

    final Color chassisColor;
    final List<Color> bodyGradient;
    if (isSimulated) {
      chassisColor = const Color(0xFF334155);
      bodyGradient = const [
        Color(0xFF475569),
        Color(0xFF94A3B8),
        Color(0xFFCBD5E1),
        Color(0xFF64748B),
        Color(0xFF334155),
      ];
    } else if (isDelayed) {
      chassisColor = const Color(0xFF9A5B00);
      bodyGradient = const [
        Color(0xFFD97706),
        Color(0xFFFFAB00),
        Color(0xFFFDE047),
        Color(0xFFF59E0B),
        Color(0xFFB45309),
      ];
    } else {
      chassisColor = const Color(0xFF0A6E38);
      bodyGradient = const [
        Color(0xFF00A846),
        Color(0xFF00E676),
        Color(0xFF69F0AE),
        Color(0xFF00C853),
        Color(0xFF008E3C),
      ];
    }

    // 3. Base/Chassi extrudado em 3D
    final chassisRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(6.5, 9.5, w - 13, h - 18),
      const Radius.circular(6),
    );
    canvas.drawRRect(chassisRect, Paint()..color = chassisColor);

    // 4. Carroceria principal
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(6, 7.5, w - 12, h - 19),
      const Radius.circular(5.5),
    );
    final bodyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: bodyGradient,
        stops: const [0.0, 0.25, 0.5, 0.78, 1.0],
      ).createShader(bodyRect.outerRect);
    canvas.drawRRect(bodyRect, bodyPaint);

    // 5. Teto elevado em 3D
    final roofRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(8, 14.5, w - 16, h - 30),
      const Radius.circular(3.5),
    );
    final roofPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFFFFFFF),
          Color(0xFFE4E4E7),
          Color(0xFFD4D4D8),
        ],
      ).createShader(roofRect.outerRect);
    canvas.drawRRect(roofRect, roofPaint);

    // 6. Unidade de Ar-Condicionado 3D no teto
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(10.5, 22.5, w - 20, 10),
        const Radius.circular(2.5),
      ),
      Paint()..color = const Color(0x33000000),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(10, 21.5, w - 20, 9.5),
        const Radius.circular(2.5),
      ),
      Paint()..color = const Color(0xFFF4F4F5),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(12, 23.5, w - 24, 5.5),
        const Radius.circular(1.5),
      ),
      Paint()..color = const Color(0xFF3F3F46),
    );

    // 7. Para-brisa panorâmico dianteiro com reflexo
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(8, 9.2, w - 16, 5.2),
        topLeft: const Radius.circular(4),
        topRight: const Radius.circular(4),
        bottomLeft: const Radius.circular(1.5),
        bottomRight: const Radius.circular(1.5),
      ),
      Paint()..color = const Color(0xFF111827),
    );
    canvas.drawLine(
      const Offset(10, 13.4),
      const Offset(14, 10.2),
      Paint()
        ..color = const Color(0x66FFFFFF)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );

    // 8. Vidro traseiro
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(9, h - 15.2, w - 18, 2.4),
        const Radius.circular(1),
      ),
      Paint()..color = const Color(0xFF18181B),
    );

    // 9. Faróis LED dianteiros e lanternas traseiras vermelhas
    final ledPaint = Paint()..color = const Color(0xFFFFFDE7);
    canvas.drawCircle(const Offset(9.2, 8.8), 1.3, ledPaint);
    canvas.drawCircle(Offset(w - 9.2, 8.8), 1.3, ledPaint);

    final tailPaint = Paint()..color = const Color(0xFFFF1744);
    canvas.drawCircle(Offset(9.2, h - 12.2), 1.2, tailPaint);
    canvas.drawCircle(Offset(w - 9.2, h - 12.2), 1.2, tailPaint);

    // 10. Contorno sutil
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? 1.4 : 0.8
        ..color = isSelected ? Colors.white : const Color(0x55FFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant _Bus3DPainter oldDelegate) =>
      oldDelegate.isSelected != isSelected ||
      oldDelegate.isSimulated != isSimulated ||
      oldDelegate.isDelayed != isDelayed;
}

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// Header banner featuring a welcoming greeting on the left and a stylized
/// smart-home vector illustration on the right, designed to sit directly on
/// top of the upper dashboard cards (Room Temp & Door Contact).
class SmartHomeHeader extends StatelessWidget {
  final bool isAlarmActive;
  final bool isSecurityModeEnabled;
  final bool isSecurityBreachActive;
  final bool isSecurityModeInFlight;
  final bool canControl;
  final bool canCloseAll;
  final VoidCallback? onToggleSecurityMode;
  final VoidCallback? onCloseAll;

  const SmartHomeHeader({
    super.key,
    this.isAlarmActive = false,
    this.isSecurityModeEnabled = false,
    this.isSecurityBreachActive = false,
    this.isSecurityModeInFlight = false,
    this.canControl = false,
    this.canCloseAll = false,
    this.onToggleSecurityMode,
    this.onCloseAll,
  });

  static const double headerHeight = 200;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isLight = theme.brightness == Brightness.light;
    final isCloseAllEnabled = canControl && canCloseAll && onCloseAll != null;
    final isSecurityToggleEnabled =
        canControl && !isSecurityModeInFlight && onToggleSecurityMode != null;

    return SizedBox(
      key: const Key('smart_home_header'),
      height: headerHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 340;

          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Greeting, Close All action & DEVICES label aligned over the left (Room Temp) card
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 4, top: 14, bottom: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Welcome Home',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: isNarrow ? 13 : 14.5,
                              fontWeight: FontWeight.w500,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Team 27 \'s Smart Home',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: isNarrow ? 18 : 21,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              height: 1.15,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 8),
                          FilledButton.tonal(
                            key: const Key('close_all_button'),
                            onPressed: isCloseAllEnabled ? onCloseAll : null,
                            style: FilledButton.styleFrom(
                              shape: const StadiumBorder(),
                              padding: EdgeInsets.symmetric(
                                horizontal: isNarrow ? 10 : 12,
                                vertical: 6,
                              ),
                              minimumSize: const Size(0, 30),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                              backgroundColor: theme.colorScheme.primary
                                  .withValues(alpha: isLight ? 0.12 : 0.22),
                              foregroundColor: isLight
                                  ? AppTheme.primarySeed
                                  : theme.colorScheme.primary,
                              disabledBackgroundColor: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.06),
                              disabledForegroundColor: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.38),
                              textStyle: TextStyle(
                                fontSize: isNarrow ? 11.5 : 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.power_settings_new, size: 14),
                                  SizedBox(width: 5),
                                  Text('Close All'),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'DEVICES',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // House illustration aligned directly over the right (Door Contact) card
              Expanded(
                child: Semantics(
                  button: true,
                  enabled: isSecurityToggleEnabled,
                  toggled: isSecurityModeEnabled,
                  label: isSecurityBreachActive
                      ? 'Security breach detected. Security Mode armed. Tap to disarm.'
                      : (isSecurityModeEnabled
                            ? 'Security Mode armed. Tap to disarm.'
                            : 'Security Mode disarmed. Tap to arm.'),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      key: const Key('security_mode_house_button'),
                      borderRadius: BorderRadius.circular(16),
                      onTap: isSecurityToggleEnabled
                          ? onToggleSecurityMode
                          : null,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CustomPaint(
                            key: const Key('smart_home_illustration_paint'),
                            painter: SmartHomeIllustrationPainter(
                              isLight: isLight,
                              isAlarmActive: isAlarmActive,
                              isSecurityModeEnabled: isSecurityModeEnabled,
                              isSecurityBreachActive: isSecurityBreachActive,
                            ),
                          ),
                          if (isSecurityModeInFlight)
                            Positioned(
                              top: 8,
                              right: 8,
                              child: SizedBox(
                                key: const Key('security_mode_in_flight_spinner'),
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: isLight
                                      ? AppTheme.primarySeed
                                      : theme.colorScheme.primary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Draws the stylized smart-home illustration (hill, house, chimney,
/// thermometer, smart remote module, and wireless signal arcs) using the
/// application's [AppTheme] color palette.
class SmartHomeIllustrationPainter extends CustomPainter {
  final bool isLight;
  final bool isAlarmActive;
  final bool isSecurityModeEnabled;
  final bool isSecurityBreachActive;

  SmartHomeIllustrationPainter({
    required this.isLight,
    required this.isAlarmActive,
    this.isSecurityModeEnabled = false,
    this.isSecurityBreachActive = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final primary = AppTheme.primarySeed;
    final secondary = AppTheme.secondarySeed;
    final roofColor = isLight ? const Color(0xFF153E75) : secondary;
    final hillTopColor = isLight
        ? const Color(0xFF195BB5)
        : const Color(0xFF23477A);
    final hillBottomColor = isLight
        ? const Color(0xFF0F3872)
        : const Color(0xFF162C4D);
    final houseTopColor = isLight
        ? const Color(0xFFEEF5FE)
        : const Color(0xFF2A384D);
    final houseBottomColor = isLight
        ? const Color(0xFFD2E3FC)
        : const Color(0xFF1C2738);
    final remoteColor = isLight
        ? const Color(0xFFC2D7F8)
        : const Color(0xFF334766);
    final remoteBorderColor = isLight
        ? const Color(0xFFA9C6F5)
        : const Color(0xFF47628A);
    final thermometerColor = isAlarmActive
        ? AppTheme.alarmActiveColor
        : primary;

    // 1. Rolling hill / ground mound at the base (sits directly on top of
    //    the Door Contact card)
    final hillPath = Path()
      ..moveTo(w * 0.05, h)
      ..lineTo(w * 0.04, h * 0.91)
      ..cubicTo(w * 0.14, h * 0.72, w * 0.27, h * 0.75, w * 0.38, h * 0.86)
      ..cubicTo(w * 0.52, h * 0.96, w * 0.80, h * 0.71, w * 0.97, h * 0.92)
      ..lineTo(w * 0.99, h)
      ..close();

    final hillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [hillTopColor, hillBottomColor],
      ).createShader(Rect.fromLTWH(0, h * 0.71, w, h * 0.29));
    canvas.drawPath(hillPath, hillPaint);

    // House geometry anchors (centered over the Door Contact card)
    final houseCenterX = w * 0.54;
    final roofPeakY = h * 0.09;
    final eaveY = h * 0.42;
    final houseHalfWidth = w * 0.24;
    final houseLeft = houseCenterX - houseHalfWidth;
    final houseRight = houseCenterX + houseHalfWidth;
    final houseBottom = h;

    // 2. Chimney on the left roof slope
    final chimneyLeft = houseCenterX - houseHalfWidth * 0.72;
    final chimneyWidth = w * 0.068;
    final chimneyTop = h * 0.15;
    final chimneyBottom = h * 0.39;
    final chimneyPaint = Paint()..color = roofColor;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          chimneyLeft,
          chimneyTop + 3,
          chimneyLeft + chimneyWidth,
          chimneyBottom,
        ),
        const Radius.circular(1.5),
      ),
      chimneyPaint,
    );
    // Chimney cap
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          chimneyLeft - 2.5,
          chimneyTop,
          chimneyLeft + chimneyWidth + 2.5,
          chimneyTop + 5.5,
        ),
        const Radius.circular(2),
      ),
      chimneyPaint,
    );

    // 3. House body (pentagon with soft blue-tinted gradient)
    final housePath = Path()
      ..moveTo(houseCenterX, roofPeakY)
      ..lineTo(houseRight, eaveY)
      ..lineTo(houseRight, houseBottom)
      ..lineTo(houseLeft, houseBottom)
      ..lineTo(houseLeft, eaveY)
      ..close();

    final housePaint = Paint()
      ..shader =
          LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [houseTopColor, houseBottomColor],
          ).createShader(
            Rect.fromLTRB(houseLeft, roofPeakY, houseRight, houseBottom),
          );
    canvas.drawPath(housePath, housePaint);

    // 4. Pitched roof (bold chevron with rounded caps)
    final roofOverhangX = w * 0.055;
    final roofSlopeDrop =
        (eaveY - roofPeakY) * (roofOverhangX / houseHalfWidth);
    final roofPaint = Paint()
      ..color = roofColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(5.5, w * 0.036)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final roofPath = Path()
      ..moveTo(houseLeft - roofOverhangX, eaveY + roofSlopeDrop)
      ..lineTo(houseCenterX, roofPeakY)
      ..lineTo(houseRight + roofOverhangX, eaveY + roofSlopeDrop);
    canvas.drawPath(roofPath, roofPaint);

    // 5. Thermometer inside the house
    final thermX = houseCenterX - w * 0.005;
    final thermTopY = h * 0.38;
    final thermBulbY = h * 0.76;
    final bulbRadius = math.max(7.5, w * 0.042);

    // Subtle light halo behind thermometer
    final haloPaint = Paint()
      ..color = (isLight ? Colors.white : const Color(0xFF182232)).withValues(
        alpha: 0.72,
      )
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(thermX, (thermTopY + thermBulbY) / 2),
          width: bulbRadius * 2.2,
          height: (thermBulbY - thermTopY) + bulbRadius * 2.1,
        ),
        Radius.circular(bulbRadius * 1.1),
      ),
      haloPaint,
    );
    canvas.drawCircle(Offset(thermX, thermBulbY), bulbRadius + 3, haloPaint);

    // 5 scale tick marks to the left of the thermometer
    final tickPaint = Paint()
      ..color = secondary.withValues(alpha: 0.55)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 5; i++) {
      final tickY = thermTopY + 3 + i * ((thermBulbY - thermTopY - 12) / 4);
      canvas.drawLine(
        Offset(thermX - bulbRadius - 8, tickY),
        Offset(thermX - bulbRadius - 3.5, tickY),
        tickPaint,
      );
    }

    // Thermometer stem & bulb
    final thermStemPaint = Paint()
      ..color = thermometerColor
      ..strokeWidth = math.max(3.6, w * 0.022)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(thermX, thermTopY + 5),
      Offset(thermX, thermBulbY),
      thermStemPaint,
    );
    canvas.drawCircle(
      Offset(thermX, thermBulbY),
      bulbRadius,
      Paint()..color = thermometerColor,
    );
    // Crisp inner highlight on bulb
    canvas.drawCircle(
      Offset(thermX - bulbRadius * 0.25, thermBulbY - bulbRadius * 0.25),
      bulbRadius * 0.24,
      Paint()..color = Colors.white.withValues(alpha: 0.45),
    );

    // 6. Smart remote / wireless controller module on the right
    final remoteLeft = w * 0.74;
    final remoteRight = w * 0.93;
    final remoteTop = h * 0.46;
    final remoteBottom = h;
    final remoteRect = RRect.fromRectAndCorners(
      Rect.fromLTRB(remoteLeft, remoteTop, remoteRight, remoteBottom),
      topLeft: const Radius.circular(8),
      topRight: const Radius.circular(8),
    );

    // Antenna nub on top-right of the remote
    final antennaX = remoteRight - (remoteRight - remoteLeft) * 0.26;
    final antennaTopY = remoteTop - h * 0.055;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          antennaX - 2.2,
          antennaTopY,
          antennaX + 2.2,
          remoteTop + 3,
        ),
        const Radius.circular(2),
      ),
      Paint()..color = roofColor,
    );

    // Remote body + subtle border
    canvas.drawRRect(remoteRect, Paint()..color = remoteColor);
    canvas.drawRRect(
      remoteRect,
      Paint()
        ..color = remoteBorderColor.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    // Status LED dot on top-left of remote
    canvas.drawCircle(
      Offset(remoteLeft + 7, remoteTop + 8),
      2.2,
      Paint()..color = Colors.white.withValues(alpha: 0.9),
    );

    // Up & Down chevrons inside the remote
    final remoteCenterX = (remoteLeft + remoteRight) / 2;
    final chevronPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.95)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final upY = remoteTop + (remoteBottom - remoteTop) * 0.38;
    final downY = remoteTop + (remoteBottom - remoteTop) * 0.62;
    const chevHalfW = 4.5;
    const chevH = 3.2;

    final upChev = Path()
      ..moveTo(remoteCenterX - chevHalfW, upY + chevH)
      ..lineTo(remoteCenterX, upY)
      ..lineTo(remoteCenterX + chevHalfW, upY + chevH);
    canvas.drawPath(upChev, chevronPaint);

    final downChev = Path()
      ..moveTo(remoteCenterX - chevHalfW, downY - chevH)
      ..lineTo(remoteCenterX, downY)
      ..lineTo(remoteCenterX + chevHalfW, downY - chevH);
    canvas.drawPath(downChev, chevronPaint);

    // 7. Wireless / Wi-Fi signal arcs above the antenna
    final arcCenter = Offset(antennaX, antennaTopY + 1);
    final arcRadii = [w * 0.055, w * 0.092, w * 0.13];
    final arcAlphas = [0.80, 0.50, 0.25];

    for (int i = 0; i < arcRadii.length; i++) {
      final r = arcRadii[i];
      final arcPaint = Paint()
        ..color = primary.withValues(alpha: arcAlphas[i])
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: arcCenter, radius: r),
        -math.pi * 0.78,
        math.pi * 0.56,
        false,
        arcPaint,
      );
    }

    // 8. Transparent Security Mode shield overlay centered over the house
    final shieldTop = h * 0.30;
    final shieldBottom = h * 0.84;
    final shieldHeight = shieldBottom - shieldTop;
    final shieldHalfW = houseHalfWidth * 0.82;
    final shieldShoulderY = shieldTop + shieldHeight * 0.22;
    final shieldCurveY = shieldTop + shieldHeight * 0.62;

    final shieldPath = Path()
      ..moveTo(houseCenterX, shieldTop)
      ..lineTo(houseCenterX + shieldHalfW, shieldShoulderY)
      ..cubicTo(
        houseCenterX + shieldHalfW,
        shieldCurveY,
        houseCenterX + shieldHalfW * 0.48,
        shieldBottom - shieldHeight * 0.08,
        houseCenterX,
        shieldBottom,
      )
      ..cubicTo(
        houseCenterX - shieldHalfW * 0.48,
        shieldBottom - shieldHeight * 0.08,
        houseCenterX - shieldHalfW,
        shieldCurveY,
        houseCenterX - shieldHalfW,
        shieldShoulderY,
      )
      ..close();

    if (isSecurityBreachActive || isSecurityModeEnabled) {
      final shieldColor = isSecurityBreachActive
          ? AppTheme.alarmActiveColor
          : primary;
      canvas.drawPath(
        shieldPath,
        Paint()
          ..color = shieldColor.withValues(alpha: isLight ? 0.26 : 0.34)
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        shieldPath,
        Paint()
          ..color = shieldColor.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeJoin = StrokeJoin.round,
      );
    } else {
      canvas.drawPath(
        shieldPath,
        Paint()
          ..color = (isLight ? primary : secondary).withValues(alpha: 0.25)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant SmartHomeIllustrationPainter oldDelegate) {
    return oldDelegate.isLight != isLight ||
        oldDelegate.isAlarmActive != isAlarmActive ||
        oldDelegate.isSecurityModeEnabled != isSecurityModeEnabled ||
        oldDelegate.isSecurityBreachActive != isSecurityBreachActive;
  }
}

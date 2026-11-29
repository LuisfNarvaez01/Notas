import 'package:flutter/material.dart';

@immutable
class HilvaColors extends ThemeExtension<HilvaColors> {
  final Color canvas;
  final Color card;
  final Color sidebar;
  final Color surfaceAlt;
  final Color primary;
  final Color primaryContainer;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color border;
  final Color success;
  final Color successContainer;
  final Color warning;
  final Color warningContainer;
  final Color info;
  final Color infoContainer;

  const HilvaColors({
    required this.canvas,
    required this.card,
    required this.sidebar,
    required this.surfaceAlt,
    required this.primary,
    required this.primaryContainer,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.border,
    required this.success,
    required this.successContainer,
    required this.warning,
    required this.warningContainer,
    required this.info,
    required this.infoContainer,
  });

  static const light = HilvaColors(
    canvas: Color(0xffF6F7FB),
    card: Color(0xffFFFFFF),
    sidebar: Color(0xffEFF2F8),
    surfaceAlt: Color(0xffE6EBF4),
    primary: Color(0xff3B55D9),
    primaryContainer: Color(0xffE3E8FF),
    onSurface: Color(0xff111827),
    onSurfaceVariant: Color(0xff4B5568),
    border: Color(0xffDCE2EE),
    success: Color(0xff166534),
    successContainer: Color(0xffE6F4EA),
    warning: Color(0xff92400E),
    warningContainer: Color(0xffFEF3C7),
    info: Color(0xff0E7490),
    infoContainer: Color(0xffE0F2FE),
  );

  static const dark = HilvaColors(
    canvas: Color(0xff0E131D),
    card: Color(0xff151C2A),
    sidebar: Color(0xff121825),
    surfaceAlt: Color(0xff1C2537),
    primary: Color(0xff7C96FF),
    primaryContainer: Color(0xff212E59),
    onSurface: Color(0xffF1F5F9),
    onSurfaceVariant: Color(0xff94A3B8),
    border: Color(0xff263147),
    success: Color(0xff6EE7B7),
    successContainer: Color(0xff113328),
    warning: Color(0xffFCD34D),
    warningContainer: Color(0xff3B2A10),
    info: Color(0xff67E8F9),
    infoContainer: Color(0xff123142),
  );

  @override
  HilvaColors copyWith({
    Color? canvas,
    Color? card,
    Color? sidebar,
    Color? surfaceAlt,
    Color? primary,
    Color? primaryContainer,
    Color? onSurface,
    Color? onSurfaceVariant,
    Color? border,
    Color? success,
    Color? successContainer,
    Color? warning,
    Color? warningContainer,
    Color? info,
    Color? infoContainer,
  }) => HilvaColors(
    canvas: canvas ?? this.canvas,
    card: card ?? this.card,
    sidebar: sidebar ?? this.sidebar,
    surfaceAlt: surfaceAlt ?? this.surfaceAlt,
    primary: primary ?? this.primary,
    primaryContainer: primaryContainer ?? this.primaryContainer,
    onSurface: onSurface ?? this.onSurface,
    onSurfaceVariant: onSurfaceVariant ?? this.onSurfaceVariant,
    border: border ?? this.border,
    success: success ?? this.success,
    successContainer: successContainer ?? this.successContainer,
    warning: warning ?? this.warning,
    warningContainer: warningContainer ?? this.warningContainer,
    info: info ?? this.info,
    infoContainer: infoContainer ?? this.infoContainer,
  );

  @override
  HilvaColors lerp(ThemeExtension<HilvaColors>? other, double t) {
    if (other is! HilvaColors) return this;
    return HilvaColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      card: Color.lerp(card, other.card, t)!,
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      primaryContainer: Color.lerp(primaryContainer, other.primaryContainer, t)!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      onSurfaceVariant: Color.lerp(onSurfaceVariant, other.onSurfaceVariant, t)!,
      border: Color.lerp(border, other.border, t)!,
      success: Color.lerp(success, other.success, t)!,
      successContainer: Color.lerp(successContainer, other.successContainer, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer: Color.lerp(warningContainer, other.warningContainer, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoContainer: Color.lerp(infoContainer, other.infoContainer, t)!,
    );
  }
}

extension HilvaThemeContext on BuildContext {
  HilvaColors get hilva =>
      Theme.of(this).extension<HilvaColors>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? HilvaColors.dark
          : HilvaColors.light);
}

(Color fg, Color bg, IconData icon) statusPalette(String status, bool dark) {
  final c = dark ? HilvaColors.dark : HilvaColors.light;
  switch (status) {
    case 'Por aclarar':
      return (c.warning, c.warningContainer, Icons.help_outline_rounded);
    case 'Lista':
      return (c.success, c.successContainer, Icons.check_circle_outline_rounded);
    case 'En desarrollo':
      return (c.info, c.infoContainer, Icons.bolt_rounded);
    case 'Resuelta':
      return (c.success, c.successContainer, Icons.task_alt_rounded);
    case 'Archivada':
      return (c.onSurfaceVariant, c.surfaceAlt, Icons.inventory_2_outlined);
    case 'Capturada':
    default:
      return (c.primary, c.primaryContainer, Icons.inbox_outlined);
  }
}

ThemeData hilvaTheme(bool dark) {
  final c = dark ? HilvaColors.dark : HilvaColors.light;
  final scheme = ColorScheme(
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: c.primary,
    onPrimary: dark ? const Color(0xff0A1024) : Colors.white,
    primaryContainer: c.primaryContainer,
    onPrimaryContainer: c.onSurface,
    secondary: c.info,
    onSecondary: dark ? const Color(0xff081A20) : Colors.white,
    secondaryContainer: c.surfaceAlt,
    onSecondaryContainer: c.onSurface,
    error: dark ? const Color(0xffF87171) : const Color(0xffDC2626),
    onError: Colors.white,
    surface: c.canvas,
    onSurface: c.onSurface,
    surfaceContainerLowest: c.card,
    surfaceContainerLow: c.sidebar,
    surfaceContainer: c.card,
    surfaceContainerHigh: c.surfaceAlt,
    surfaceContainerHighest: c.surfaceAlt,
    onSurfaceVariant: c.onSurfaceVariant,
    outline: c.border,
    outlineVariant: c.border,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    extensions: [c],
    fontFamily: 'Manrope',
    scaffoldBackgroundColor: c.canvas,
    dividerColor: c.border,
    dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.primary,
      selectionColor: c.primary.withValues(alpha: .22),
      selectionHandleColor: c.primary,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.all(
        c.onSurfaceVariant.withValues(alpha: .28),
      ),
      radius: const Radius.circular(8),
      thickness: WidgetStateProperty.all(6),
    ),
    textTheme: TextTheme(
      headlineSmall: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.6,
        color: c.onSurface,
      ),
      titleLarge: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: c.onSurface,
      ),
      titleMedium: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        height: 1.35,
        color: c.onSurface,
      ),
      bodyMedium: TextStyle(fontSize: 14, height: 1.5, color: c.onSurface),
      bodySmall: TextStyle(
        fontSize: 12,
        height: 1.55,
        color: c.onSurfaceVariant,
      ),
      labelMedium: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: c.onSurfaceVariant,
      ),
      labelSmall: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: c.onSurfaceVariant,
      ),
    ),
    cardTheme: CardThemeData(
      color: c.card,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: c.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.card,
      hintStyle: TextStyle(color: c.onSurfaceVariant.withValues(alpha: .8)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.primary, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        minimumSize: const Size(44, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(
          fontFamily: 'Manrope',
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        minimumSize: const Size(44, 44),
        side: BorderSide(color: c.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(
          fontFamily: 'Manrope',
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(
          fontFamily: 'Manrope',
          fontWeight: FontWeight.w600,
          fontSize: 13.5,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.card,
      selectedColor: c.primaryContainer,
      side: BorderSide(color: c.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      labelStyle: TextStyle(
        fontFamily: 'Manrope',
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: c.onSurface,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.card,
      indicatorColor: c.primaryContainer,
      elevation: 0,
      height: 68,
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(
          fontFamily: 'Manrope',
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: c.canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

class HilvaMark extends StatelessWidget {
  final double size;
  final bool badged;
  final double progress;
  const HilvaMark({
    super.key,
    this.size = 32,
    this.badged = false,
    this.progress = 1.0,
  });
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _Mark(
      color: Theme.of(context).colorScheme.primary,
      badged: badged,
      progress: progress.clamp(0.0, 1.0),
    ),
  );
}

class _Mark extends CustomPainter {
  final Color color;
  final bool badged;
  final double progress;
  _Mark({
    required this.color,
    required this.badged,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    if (badged) {
      final rrect = RRect.fromRectAndRadius(
        rect,
        Radius.circular(s.width * .24),
      );
      final bgPaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff18224A), Color(0xff2F46B8)],
        ).createShader(rect);
      canvas.drawRRect(rrect, bgPaint);
      final highlight = Paint()
        ..color = Colors.white.withValues(alpha: .16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (s.width * .025).clamp(0.8, 2.0);
      canvas.drawRRect(rrect.deflate(highlight.strokeWidth / 2), highlight);
    }

    final strokeColor = badged ? const Color(0xffF8FAFF) : color;
    final stroke = Paint()
      ..color = strokeColor
      ..strokeWidth = s.width * (badged ? .105 : .14)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final leftX = s.width * (badged ? .29 : .2);
    final rightX = s.width * (badged ? .71 : .8);
    final topY = s.height * (badged ? .24 : .17);
    final botY = s.height * (badged ? .76 : .83);
    final lowJoinY = s.height * (badged ? .62 : .65);
    final highJoinY = s.height * (badged ? .38 : .35);

    canvas.drawLine(Offset(leftX, topY), Offset(leftX, botY), stroke);
    canvas.drawLine(Offset(rightX, topY), Offset(rightX, botY), stroke);

    final threadPath = Path()
      ..moveTo(leftX, lowJoinY)
      ..cubicTo(
        s.width * .46,
        lowJoinY,
        s.width * .54,
        highJoinY,
        rightX,
        highJoinY,
      );

    if (progress < 1.0) {
      final metrics = threadPath.computeMetrics().toList();
      if (metrics.isNotEmpty) {
        final metric = metrics.first;
        canvas.drawPath(
          metric.extractPath(0, metric.length * progress),
          stroke,
        );
      }
    } else {
      canvas.drawPath(threadPath, stroke);
    }

    if (badged && progress >= .85) {
      final nodeOpacity = ((progress - .85) / .15).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(rightX, highJoinY),
        s.width * .065,
        Paint()..color = const Color(0xff7DD3FC).withValues(alpha: nodeOpacity),
      );
    }
  }

  @override
  bool shouldRepaint(_Mark old) =>
      old.color != color || old.badged != badged || old.progress != progress;
}

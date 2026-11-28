import 'dart:ui' show FontVariation, ImageFilter;

import 'package:FocusFlow/services/settings_service.dart';
import 'package:flutter/material.dart';

abstract final class FF {
  static bool get isDark => SettingsService.instance.theme == 'Dark';

  static Color get bg =>
      isDark ? const Color(0xFF201B2C) : const Color(0xFFF8F6F1);
  static Color get glow =>
      isDark ? const Color(0xFF362A4B) : const Color(0xFFECE6F4);
  static Color get surface =>
      isDark ? const Color(0xFF322A40) : const Color(0xFFFFFEFB);
  static Color get card =>
      isDark ? const Color(0xFF382F48) : const Color(0xFFF0EBF5);
  static Color get accent =>
      isDark ? const Color(0xFFC4B6FA) : const Color(0xFF514184);
  static Color get action => accent;
  static Color get accentFill =>
      isDark ? const Color(0xFF705BA8) : const Color(0xFF382C65);
  static Color get accentSoft =>
      isDark ? const Color(0xFF4B3E67) : const Color(0xFFE8E0F5);
  static Color get success =>
      isDark ? const Color(0xFF81D9AA) : const Color(0xFF1B704C);
  static Color get warning =>
      isDark ? const Color(0xFFFFCB83) : const Color(0xFF8B501B);
  static Color get danger =>
      isDark ? const Color(0xFFFFA4AC) : const Color(0xFFAA3849);
  static Color get dangerFill => const Color(0xFFAA3849);
  static Color get purple =>
      isDark ? const Color(0xFFF0B6E9) : const Color(0xFF81477E);
  static Color get textPri =>
      isDark ? const Color(0xFFF7F1FC) : const Color(0xFF242039);
  static Color get textSec =>
      isDark ? const Color(0xFFD1C6DA) : const Color(0xFF554E61);
  static Color get divider =>
      isDark ? const Color(0xFF50445F) : const Color(0xFFDCD6DF);
  static Color get outline =>
      isDark ? const Color(0xFF9D8DAA) : const Color(0xFF8E8597);

  static TextStyle display(double size) => TextStyle(
    fontFamily: 'Fraunces',
    color: textPri,
    fontSize: size,
    fontVariations: [
      const FontVariation.weight(580),
      FontVariation('opsz', size.clamp(22.0, 48.0)),
      const FontVariation('SOFT', 20),
    ],
    height: 1.06,
    letterSpacing: -size * 0.028,
  );

  static ThemeData theme({bool entry = false}) {
    final brightness = isDark ? Brightness.dark : Brightness.light;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: accentFill,
          brightness: brightness,
        ).copyWith(
          primary: accent,
          onPrimary: isDark ? bg : Colors.white,
          primaryContainer: accentSoft,
          onPrimaryContainer: textPri,
          surface: surface,
          onSurface: textPri,
          onSurfaceVariant: textSec,
          outline: outline,
          outlineVariant: divider,
          error: danger,
        );
    return ThemeData(
      colorScheme: scheme,
      fontFamily: entry ? 'medifont' : null,
      textTheme: entry
          ? const TextTheme(
              bodyMedium: TextStyle(
                fontVariations: [FontVariation.weight(500)],
              ),
              labelLarge: TextStyle(
                fontVariations: [FontVariation.weight(550)],
              ),
            )
          : null,
      scaffoldBackgroundColor: bg,
      canvasColor: surface,
      dividerColor: divider,
      appBarTheme: AppBarTheme(
        backgroundColor: surface.withValues(alpha: isDark ? 0.47 : 0.52),
        foregroundColor: textPri,
        titleTextStyle: display(25),
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark
            ? const Color(0xFFE9DDF2)
            : const Color(0xFF382D48),
        contentTextStyle: TextStyle(color: isDark ? bg : Colors.white),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accentFill,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  // The lists use a painted glass surface so scrolling does not require a
  // separate backdrop filter for every visible row.
  static BoxDecoration panel(
    BuildContext context, {
    required double radius,
    BoxBorder? border,
  }) {
    final highContrast = MediaQuery.highContrastOf(context);
    final color = surface;
    return BoxDecoration(
      color: highContrast ? color : null,
      gradient: highContrast
          ? null
          : LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                color.withValues(alpha: 0.94),
                color.withValues(alpha: isDark ? 0.62 : 0.57),
              ],
            ),
      border: highContrast
          ? Border.all(color: outline)
          : border ?? Border.all(color: isDark ? divider : Colors.white),
      borderRadius: BorderRadius.circular(radius),
    );
  }
}

class FocusFlowBackdrop extends StatelessWidget {
  const FocusFlowBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: FF.bg,
      gradient: MediaQuery.highContrastOf(context)
          ? null
          : RadialGradient(
              center: const Alignment(0.92, 0.26),
              radius: 1.05,
              colors: [FF.glow, FF.bg],
            ),
    ),
    child: child,
  );
}

class FocusFlowScaffold extends StatelessWidget {
  const FocusFlowScaffold({
    super.key,
    this.appBar,
    this.floatingActionButton,
    required this.body,
  });

  final PreferredSizeWidget? appBar;
  final Widget? floatingActionButton;
  final Widget body;

  @override
  Widget build(BuildContext context) => FocusFlowBackdrop(
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: appBar,
      floatingActionButton: floatingActionButton,
      body: body,
    ),
  );
}

class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    this.tint,
    this.radius = const BorderRadius.all(Radius.circular(20)),
    this.floating = false,
    required this.child,
  });

  final Color? tint;
  final BorderRadius radius;
  final bool floating;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = FF.isDark;
    final highContrast = MediaQuery.highContrastOf(context);
    final glass = tint ?? FF.surface;
    final highlights = Colors.white.withValues(alpha: dark ? 0.045 : 0.26);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: const Color(
              0xFF20152C,
            ).withValues(alpha: dark ? 0.34 : 0.09),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          enabled: !highContrast,
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: highContrast
                    ? FF.outline
                    : Colors.white.withValues(alpha: dark ? 0.19 : 0.91),
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: highContrast ? glass : null,
                gradient: highContrast
                    ? null
                    : LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        stops: const [0, 0.62, 1],
                        colors: [
                          Color.alphaBlend(highlights, glass).withValues(
                            alpha: floating
                                ? (dark ? 0.76 : 0.71)
                                : (dark ? 0.93 : 0.84),
                          ),
                          glass.withValues(
                            alpha: floating
                                ? (dark ? 0.62 : 0.50)
                                : (dark ? 0.79 : 0.64),
                          ),
                          glass.withValues(
                            alpha: floating
                                ? (dark ? 0.72 : 0.69)
                                : (dark ? 0.89 : 0.84),
                          ),
                        ],
                      ),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  BoxConstraints? constraints,
}) => showModalBottomSheet<T>(
  context: context,
  backgroundColor: Colors.transparent,
  isScrollControlled: isScrollControlled,
  useSafeArea: useSafeArea,
  constraints: constraints,
  sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : null,
  builder: (context) => GlassSurface(
    radius: const BorderRadius.vertical(top: Radius.circular(28)),
    child: Material(color: Colors.transparent, child: builder(context)),
  ),
);

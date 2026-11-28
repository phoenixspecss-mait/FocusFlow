import 'package:FocusFlow/views/widgets/focusflow_theme.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

export 'package:FocusFlow/views/widgets/focusflow_theme.dart' show GlassSurface;

abstract final class EntryPalette {
  static Color get surface => FF.surface;
  static Color get ink => FF.textPri;
  static Color get secondary => FF.textSec;
  static Color get accent => FF.accent;
  static Color get line => FF.divider;
  static Color get fieldBorder => FF.outline;
  static Color get error => FF.danger;

  static TextStyle display(double size) => FF.display(size);

  static Color artworkTint(Color tint) => FF.isDark
      ? Color.alphaBlend(FF.surface.withValues(alpha: 0.79), tint)
      : tint;

  static TextStyle get eyebrow => TextStyle(
    color: accent,
    fontFamily: 'IBM Plex Mono',
    fontSize: 11,
    height: 1.4,
    letterSpacing: 1,
  );

  static TextStyle get body => TextStyle(
    color: secondary,
    fontSize: 16,
    height: 1.45,
    fontVariations: const [FontVariation.weight(400)],
  );

  static ButtonStyle primaryButton(
    BuildContext context, {
    bool loading = false,
    double minHeight = 54,
  }) {
    return FilledButton.styleFrom(
      minimumSize: Size(0, minHeight),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      backgroundColor: FF.accentFill,
      disabledBackgroundColor: loading ? FF.accentFill : null,
      foregroundColor: Colors.white,
      disabledForegroundColor: loading ? Colors.white : null,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
      ),
      textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        fontVariations: const [FontVariation.weight(550)],
      ),
      animationDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 120),
    );
  }
}

class EntryBackdrop extends StatelessWidget {
  const EntryBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: FF.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Theme(
        data: FF.theme(entry: true),
        child: FocusFlowScaffold(body: SafeArea(child: child)),
      ),
    );
  }
}

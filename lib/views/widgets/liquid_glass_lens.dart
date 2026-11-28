import 'dart:ui' show FragmentProgram, FragmentShader, ImageFilter;

import 'package:flutter/material.dart';

class LiquidGlassLens extends StatefulWidget {
  const LiquidGlassLens({
    super.key,
    required this.dark,
    required this.highContrast,
    required this.dragging,
    required this.radius,
  });

  final bool dark;
  final bool highContrast;
  final bool dragging;
  final BorderRadius radius;

  @override
  State<LiquidGlassLens> createState() => _LiquidGlassLensState();
}

class _LiquidGlassLensState extends State<LiquidGlassLens> {
  static Future<FragmentProgram>? _program;
  FragmentShader? _shader;
  ImageFilter? _refraction;

  @override
  void initState() {
    super.initState();
    if (ImageFilter.isShaderFilterSupported) _loadRefraction();
  }

  Future<void> _loadRefraction() async {
    try {
      final program = await (_program ??= FragmentProgram.fromAsset(
        'shaders/nav_lens.frag',
      ));
      if (!mounted) return;
      final shader = program.fragmentShader();
      _shader = shader;
      setState(() => _refraction = ImageFilter.shader(shader));
    } catch (_) {
      // The tint and rim already render the lens when a filter is unavailable.
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final highContrast = widget.highContrast;
    final radius = widget.radius;
    final tint = dark ? const Color(0xFFCAB5F0) : const Color(0xFFE2D5F9);
    final highlights = dark
        ? Colors.white.withValues(alpha: widget.dragging ? 0.49 : 0.31)
        : Colors.white.withValues(alpha: widget.dragging ? 0.91 : 0.76);

    return ClipRRect(
      borderRadius: radius,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_refraction case final filter? when !highContrast)
            BackdropFilter(filter: filter, child: const SizedBox.expand()),
          DecoratedBox(
            decoration: BoxDecoration(
              color: highContrast
                  ? (dark ? const Color(0xFF50416C) : tint)
                  : null,
              gradient: highContrast
                  ? null
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      stops: const [0, 0.30, 0.73, 1],
                      colors: [
                        highlights,
                        tint.withValues(alpha: dark ? 0.25 : 0.70),
                        tint.withValues(alpha: dark ? 0.11 : 0.44),
                        tint.withValues(alpha: dark ? 0.23 : 0.70),
                      ],
                    ),
              borderRadius: radius,
              border: Border.all(
                color: dark
                    ? Colors.white.withValues(alpha: highContrast ? 0.70 : 0.33)
                    : const Color(
                        0xFF8F78BC,
                      ).withValues(alpha: highContrast ? 0.80 : 0.44),
              ),
            ),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: dark
                      ? const Color(0xFFD7C6ED)
                      : const Color(0xFF8467AD),
                  shape: const StadiumBorder(),
                ),
                child: const SizedBox(width: 16, height: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

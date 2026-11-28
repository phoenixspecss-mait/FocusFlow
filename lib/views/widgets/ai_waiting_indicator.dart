import 'dart:math' as math;

import 'package:flutter/material.dart';

class AiWaitingIndicator extends StatelessWidget {
  const AiWaitingIndicator({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: MediaQuery.disableAnimationsOf(context)
          ? _WaitingDots(color: color)
          : _AnimatedWaitingDots(color: color),
    );
  }
}

class _AnimatedWaitingDots extends StatefulWidget {
  const _AnimatedWaitingDots({required this.color});

  final Color color;

  @override
  State<_AnimatedWaitingDots> createState() => _AnimatedWaitingDotsState();
}

class _AnimatedWaitingDotsState extends State<_AnimatedWaitingDots>
    with SingleTickerProviderStateMixin {
  late final _cycle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _cycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _cycle,
    builder: (_, _) => _WaitingDots(color: widget.color, phase: _cycle.value),
  );
}

class _WaitingDots extends StatelessWidget {
  const _WaitingDots({required this.color, this.phase});

  final Color color;
  final double? phase;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var index = 0; index < 3; index++)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(
                alpha: phase == null
                    ? 0.8
                    : 0.45 +
                          0.55 *
                              (1 +
                                  math.cos(
                                    (phase! - index / 3) * 2 * math.pi,
                                  )) /
                              2,
              ),
            ),
            child: const SizedBox.square(dimension: 6),
          ),
        ),
    ],
  );
}

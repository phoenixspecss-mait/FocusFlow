import 'package:flutter/material.dart';
import 'package:FocusFlow/views/widgets/focusflow_theme.dart';

class FocusFlowWordmark extends StatelessWidget {
  const FocusFlowWordmark({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FocusFlowMark(size: compact ? 32 : 39),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            'FocusFlow',
            style: TextStyle(
              color: FF.textPri,
              fontFamily: 'medifont',
              fontVariations: const [FontVariation.weight(600)],
              fontSize: compact ? 18 : 19,
              letterSpacing: -0.35,
            ),
          ),
        ),
      ],
    );
  }
}

class FocusFlowMark extends StatelessWidget {
  const FocusFlowMark({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/focusflow_icon.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
  }
}

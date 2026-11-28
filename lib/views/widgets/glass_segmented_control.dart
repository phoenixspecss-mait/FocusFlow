import 'package:FocusFlow/views/widgets/focusflow_theme.dart';
import 'package:FocusFlow/views/widgets/liquid_glass_lens.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

class GlassSegment {
  const GlassSegment(
    this.label, {
    this.icon,
    this.color,
    this.enabled = true,
    this.selects = true,
  });

  final String label;
  final IconData? icon;
  final Color? color;
  final bool enabled;
  final bool selects;
}

class GlassSegmentedControl extends StatefulWidget {
  const GlassSegmentedControl({
    super.key,
    required this.segments,
    required this.selectedIndex,
    required this.onSelected,
    this.onUnavailable,
    this.enabled = true,
    this.navigation = false,
    this.lensKey,
  }) : assert(segments.length > 1),
       assert(selectedIndex >= 0 && selectedIndex < segments.length);

  final List<GlassSegment> segments;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final ValueChanged<int>? onUnavailable;
  final bool enabled;
  final bool navigation;
  final Key? lensKey;

  @override
  State<GlassSegmentedControl> createState() => _GlassSegmentedControlState();
}

class _GlassSegmentedControlState extends State<GlassSegmentedControl>
    with SingleTickerProviderStateMixin {
  static const _spring = SpringDescription(
    mass: 1,
    stiffness: 490,
    damping: 42,
  );
  late final _lens = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );
  late int _target = widget.selectedIndex;
  bool _dragging = false;
  double _dragStart = 0;
  double _dragOrigin = 0;
  double _rawPosition = 0;

  @override
  void didUpdateWidget(covariant GlassSegmentedControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragging &&
        (!widget.enabled ||
            oldWidget.selectedIndex != widget.selectedIndex ||
            oldWidget.segments.length != widget.segments.length)) {
      _dragging = false;
      _settle(widget.selectedIndex, velocity: 0);
    } else if (!_dragging && _target != widget.selectedIndex) {
      _settle(widget.selectedIndex);
    }
  }

  @override
  void dispose() {
    _lens.dispose();
    super.dispose();
  }

  void _beginDrag(double position) {
    if (!widget.enabled) return;
    _lens.stop();
    _dragStart = position;
    _dragOrigin = _rawPosition = _lens.value;
    setState(() => _dragging = true);
  }

  void _trackDrag(double position, double tabWidth, double direction) {
    if (!_dragging) return;
    _rawPosition = _dragOrigin + (position - _dragStart) * direction / tabWidth;
    final edge = _rawPosition.clamp(0.0, widget.segments.length - 1.0);
    final excess = _rawPosition - edge;
    _lens.value = edge + (0.22 * excess) / (1 + excess.abs());
  }

  void _settle(int index, {double? velocity}) {
    _target = index;
    final target = index.toDouble();
    if (MediaQuery.disableAnimationsOf(context) ||
        (_lens.value - target).abs() < 0.002) {
      _lens.value = target;
      return;
    }
    _lens.animateWith(
      SpringSimulation(
        _spring,
        _lens.value,
        target,
        (velocity ?? _lens.velocity).clamp(-14.0, 14.0),
        tolerance: const Tolerance(distance: 0.002, velocity: 0.025),
      ),
    );
  }

  void _activate(int index, {double? velocity}) {
    if (!widget.enabled) return;
    final segment = widget.segments[index];
    _settle(
      segment.enabled && segment.selects ? index : widget.selectedIndex,
      velocity: velocity,
    );
    if (segment.enabled) {
      widget.onSelected(index);
    } else {
      widget.onUnavailable?.call(index);
    }
  }

  void _endDrag(double velocity) {
    if (!_dragging) return;
    setState(() => _dragging = false);
    final projection = MediaQuery.disableAnimationsOf(context)
        ? 0.0
        : (velocity * 0.10).clamp(-0.85, 0.85);
    final index = (_rawPosition + projection).round().clamp(
      0,
      widget.segments.length - 1,
    );
    if (index == widget.selectedIndex) {
      _settle(index, velocity: velocity);
    } else {
      _activate(index, velocity: velocity);
    }
  }

  void _cancelDrag() {
    if (!_dragging) return;
    setState(() => _dragging = false);
    _settle(widget.selectedIndex, velocity: 0);
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final direction = Directionality.of(context) == TextDirection.ltr
        ? 1.0
        : -1.0;
    final radius = BorderRadius.circular(widget.navigation ? 34 : 22);
    final lensRadius = BorderRadius.circular(widget.navigation ? 28 : 17);

    return GlassSurface(
      radius: radius,
      floating: widget.navigation,
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final tabWidth = constraints.maxWidth / widget.segments.length;
            return Listener(
              onPointerCancel: (_) => _cancelDrag(),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                dragStartBehavior: DragStartBehavior.down,
                onHorizontalDragStart: widget.enabled && tabWidth > 0
                    ? (details) => _beginDrag(details.localPosition.dx)
                    : null,
                onHorizontalDragUpdate: widget.enabled && tabWidth > 0
                    ? (details) => _trackDrag(
                        details.localPosition.dx,
                        tabWidth,
                        direction,
                      )
                    : null,
                onHorizontalDragEnd: widget.enabled && tabWidth > 0
                    ? (details) => _endDrag(
                        (details.primaryVelocity ?? 0) * direction / tabWidth,
                      )
                    : null,
                onHorizontalDragCancel: widget.enabled ? _cancelDrag : null,
                child: Stack(
                  children: [
                    PositionedDirectional(
                      start: 0,
                      top: 0,
                      bottom: 0,
                      width: tabWidth,
                      child: IgnorePointer(
                        child: AnimatedBuilder(
                          animation: _lens,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 1),
                            child: AnimatedScale(
                              scale: _dragging && !reducedMotion ? 1.06 : 1,
                              duration: reducedMotion
                                  ? Duration.zero
                                  : const Duration(milliseconds: 130),
                              curve: const Cubic(0.23, 1, 0.32, 1),
                              child: LiquidGlassLens(
                                key: widget.lensKey,
                                dark: FF.isDark,
                                highContrast: MediaQuery.highContrastOf(
                                  context,
                                ),
                                dragging: _dragging,
                                radius: lensRadius,
                              ),
                            ),
                          ),
                          builder: (context, child) => Transform.translate(
                            offset: Offset(
                              _lens.value * tabWidth * direction,
                              0,
                            ),
                            child: child,
                          ),
                        ),
                      ),
                    ),
                    Material(
                      color: Colors.transparent,
                      child: Row(
                        children: [
                          for (
                            var index = 0;
                            index < widget.segments.length;
                            index++
                          )
                            Expanded(child: _buildSegment(index, lensRadius)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSegment(int index, BorderRadius radius) {
    final segment = widget.segments[index];
    final selected = widget.selectedIndex == index;
    final color = selected ? segment.color ?? FF.action : FF.textSec;
    final available = widget.enabled && segment.enabled;
    final canTap =
        widget.enabled && (segment.enabled || widget.onUnavailable != null);
    final foreground = available || selected
        ? color
        : color.withValues(alpha: 0.62);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: segment.selects,
      enabled: available,
      label: segment.label,
      child: Tooltip(
        message: segment.label,
        excludeFromSemantics: true,
        child: InkWell(
          borderRadius: radius,
          onTap: canTap ? () => _activate(index) : null,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: segment.icon != null ? 53 : 44,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(3, 8, 3, 5),
              child: ExcludeSemantics(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (segment.icon case final icon?) ...[
                      Icon(
                        icon,
                        size: widget.navigation ? 22 : 18,
                        color: foreground,
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      segment.label,
                      maxLines: widget.navigation ? 1 : 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: foreground,
                        fontSize: widget.navigation ? 11 : 13,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

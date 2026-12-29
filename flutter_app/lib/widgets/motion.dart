import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

/// Shared physics for smooth, consistent scrolling across the app.
const kAppScrollPhysics = BouncingScrollPhysics(
  parent: AlwaysScrollableScrollPhysics(),
);

/// Shared motion curves & durations to keep interactions cohesive.
const kSmoothCurve = Curves.easeOutCubic;
const kBounceCurve = Curves.easeOutBack;
const kScrollCurve = Curves.easeInOutCubic;

/// Subtle tactile scale-down feedback for interactive cards and buttons.
class PressScale extends StatefulWidget {
  const PressScale({
    required this.child,
    this.pressedScale = 0.975,
    super.key,
  });

  final Widget child;
  final double pressedScale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  final _pressed = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _pressed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _pressed.value = true,
      onPointerUp: (_) => _pressed.value = false,
      onPointerCancel: (_) => _pressed.value = false,
      child: ValueListenableBuilder<bool>(
        valueListenable: _pressed,
        child: widget.child,
        builder: (context, pressed, child) => AnimatedScale(
          scale: pressed ? widget.pressedScale : 1.0,
          duration: const Duration(milliseconds: 120),
          curve: pressed ? kSmoothCurve : kBounceCurve,
          child: child,
        ),
      ),
    );
  }
}

/// Gentle fade + micro slide-up entrance suitable for cards and sections.
class SoftEntrance extends StatefulWidget {
  const SoftEntrance({
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 340),
    this.offsetY = 12,
    super.key,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final double offsetY;

  @override
  State<SoftEntrance> createState() => _SoftEntranceState();
}

class _SoftEntranceState extends State<SoftEntrance> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _visible = true);
      });
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) setState(() => _visible = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _visible ? 1.0 : 0.0,
      duration: widget.duration,
      curve: kSmoothCurve,
      child: AnimatedSlide(
        offset: _visible ? Offset.zero : Offset(0, widget.offsetY / 100),
        duration: widget.duration,
        curve: kSmoothCurve,
        child: widget.child,
      ),
    );
  }
}

/// Reveals content once it enters the nearest scroll viewport.
class ScrollReveal extends StatefulWidget {
  const ScrollReveal({
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 360),
    this.offsetY = 12,
    super.key,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final double offsetY;

  @override
  State<ScrollReveal> createState() => _ScrollRevealState();
}

class _ScrollRevealState extends State<ScrollReveal> {
  final _childKey = GlobalKey();
  ScrollPosition? _position;
  bool _visible = false;
  bool _scheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextPosition = Scrollable.maybeOf(context)?.position;
    if (_position == nextPosition) return;
    _position?.removeListener(_checkVisibility);
    _position = nextPosition;
    _position?.addListener(_checkVisibility);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkVisibility());
  }

  void _checkVisibility() {
    if (_visible || _scheduled || !mounted) return;
    final childObject = _childKey.currentContext?.findRenderObject();
    final viewportObject =
        Scrollable.maybeOf(context)?.context.findRenderObject();
    if (childObject is! RenderBox ||
        viewportObject is! RenderBox ||
        !childObject.hasSize ||
        !viewportObject.hasSize) {
      return;
    }

    final childTop = childObject.localToGlobal(Offset.zero).dy;
    final childBottom = childTop + childObject.size.height;
    final viewportTop = viewportObject.localToGlobal(Offset.zero).dy;
    final viewportBottom = viewportTop + viewportObject.size.height;
    if (childBottom > viewportTop && childTop < viewportBottom) {
      _position?.removeListener(_checkVisibility);
      if (widget.delay == Duration.zero) {
        setState(() => _visible = true);
      } else {
        _scheduled = true;
        Future<void>.delayed(widget.delay, () {
          if (mounted && !_visible) {
            setState(() => _visible = true);
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_checkVisibility);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _visible ? 1 : 0,
      duration: widget.duration,
      curve: kSmoothCurve,
      child: AnimatedSlide(
        offset: _visible ? Offset.zero : Offset(0, widget.offsetY / 100),
        duration: widget.duration,
        curve: kSmoothCurve,
        child: KeyedSubtree(key: _childKey, child: widget.child),
      ),
    );
  }
}

/// Staggered scroll-reveal item for lists of tasks, notes, tools, and menu cards.
class ScrollRevealItem extends StatelessWidget {
  const ScrollRevealItem({
    required this.index,
    required this.child,
    this.stepMs = 45,
    this.maxSteps = 8,
    this.duration = const Duration(milliseconds: 340),
    this.offsetY = 14,
    super.key,
  });

  final int index;
  final Widget child;
  final int stepMs;
  final int maxSteps;
  final Duration duration;
  final double offsetY;

  @override
  Widget build(BuildContext context) {
    final clamped = index.clamp(0, maxSteps);
    return ScrollReveal(
      delay: Duration(milliseconds: clamped * stepMs),
      duration: duration,
      offsetY: offsetY,
      child: child,
    );
  }
}

/// Smooth fade + horizontal micro-slide whenever a bottom-nav tab becomes active,
/// while letting IndexedStack preserve scroll and form state.
class AnimatedTabPane extends StatelessWidget {
  const AnimatedTabPane({
    required this.active,
    required this.child,
    super.key,
  });

  final bool active;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !active,
      child: AnimatedOpacity(
        opacity: active ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 220),
        curve: kSmoothCurve,
        child: AnimatedSlide(
          offset: active ? Offset.zero : const Offset(0.025, 0),
          duration: const Duration(milliseconds: 240),
          curve: kSmoothCurve,
          child: child,
        ),
      ),
    );
  }
}

/// 3D perspective tilt card with soft radial spotlight & desktop hover border.
/// Uses a local ValueNotifier so pointer/drag updates stay at 60fps without
/// rebuilding child subtrees.
class TiltCard extends StatefulWidget {
  const TiltCard({
    required this.child,
    this.borderRadius = 25,
    this.maxTilt = 0.06,
    this.glowColor = const Color(0xFFFFFFFF),
    this.glowOpacity = 0.14,
    this.showHoverBorder = true,
    super.key,
  });

  final Widget child;
  final double borderRadius;
  final double maxTilt;
  final Color glowColor;
  final double glowOpacity;
  final bool showHoverBorder;

  @override
  State<TiltCard> createState() => _TiltCardState();
}

class _TiltCardState extends State<TiltCard> {
  final _key = GlobalKey();
  final _state = ValueNotifier<({Offset pos, bool active})>(
    (pos: Offset.zero, active: false),
  );
  bool _pointerDown = false;

  void _update(Offset local) {
    final box = _key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
    final x = ((local.dx / box.size.width) * 2 - 1).clamp(-1.0, 1.0).toDouble();
    final y =
        ((local.dy / box.size.height) * 2 - 1).clamp(-1.0, 1.0).toDouble();
    _state.value = (pos: Offset(x, y), active: true);
  }

  void _reset() {
    if (_state.value.active) {
      _state.value = (pos: Offset.zero, active: false);
    }
  }

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.borderRadius);
    return MouseRegion(
      key: _key,
      onHover: (e) => _update(e.localPosition),
      onExit: (_) {
        if (!_pointerDown) _reset();
      },
      child: Listener(
        onPointerDown: (e) {
          _pointerDown = true;
          _update(e.localPosition);
        },
        onPointerMove: (e) {
          if (_pointerDown) _update(e.localPosition);
        },
        onPointerUp: (_) {
          _pointerDown = false;
          _reset();
        },
        onPointerCancel: (_) {
          _pointerDown = false;
          _reset();
        },
        child: ValueListenableBuilder<({Offset pos, bool active})>(
          valueListenable: _state,
          child: widget.child,
          builder: (context, s, child) {
            final matrix = Matrix4.identity()
              ..setEntry(3, 2, 0.001)
              ..rotateX(s.active ? -s.pos.dy * widget.maxTilt : 0)
              ..rotateY(s.active ? s.pos.dx * widget.maxTilt : 0)
              ..scaleByDouble(
                s.active ? 1.008 : 1.0,
                s.active ? 1.008 : 1.0,
                1.0,
                1.0,
              );
            return AnimatedContainer(
              duration: Duration(milliseconds: s.active ? 90 : 240),
              curve: kSmoothCurve,
              transform: matrix,
              transformAlignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: s.active
                    ? [
                        BoxShadow(
                          color: const Color(0xFF6366F1).withValues(alpha: 0.24),
                          blurRadius: 26,
                          offset: Offset(-s.pos.dx * 6, -s.pos.dy * 4 + 8),
                        ),
                      ]
                    : null,
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: Stack(
                  children: [
                    child!,
                    Positioned.fill(
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          opacity: s.active ? 1.0 : 0.0,
                          duration: const Duration(milliseconds: 180),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: radius,
                              border: widget.showHoverBorder
                                  ? Border.all(
                                      color: widget.glowColor
                                          .withValues(alpha: 0.26),
                                      width: 1.1,
                                    )
                                  : null,
                              gradient: RadialGradient(
                                center: Alignment(s.pos.dx, s.pos.dy),
                                radius: 1.15,
                                colors: [
                                  widget.glowColor
                                      .withValues(alpha: widget.glowOpacity),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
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
}

/// Magnetic & bouncy press-feedback wrapper for primary action buttons.
/// Scales to 0.95 on tap down, bounces back to 1.0 with [Curves.easeOutBack],
/// and shifts slightly toward the touch/cursor position.
class MagneticButton extends StatefulWidget {
  const MagneticButton({
    required this.child,
    this.strength = 4.5,
    this.pressedScale = 0.95,
    this.glowColor = const Color(0xFF6366F1),
    this.borderRadius = 14,
    super.key,
  });

  final Widget child;
  final double strength;
  final double pressedScale;
  final Color glowColor;
  final double borderRadius;

  @override
  State<MagneticButton> createState() => _MagneticButtonState();
}

class _MagneticButtonState extends State<MagneticButton> {
  final _key = GlobalKey();
  final _state = ValueNotifier<({Offset offset, bool active, bool pressed})>(
    (offset: Offset.zero, active: false, pressed: false),
  );

  void _update(Offset local, {bool? pressed}) {
    final box = _key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
    final x = ((local.dx / box.size.width) * 2 - 1).clamp(-1.0, 1.0).toDouble();
    final y =
        ((local.dy / box.size.height) * 2 - 1).clamp(-1.0, 1.0).toDouble();
    _state.value = (
      offset: Offset(x * widget.strength, y * widget.strength),
      active: true,
      pressed: pressed ?? _state.value.pressed,
    );
  }

  void _release() {
    _state.value = (
      offset: _state.value.offset,
      active: _state.value.active,
      pressed: false,
    );
  }

  void _reset() {
    _state.value = (offset: Offset.zero, active: false, pressed: false);
  }

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      key: _key,
      onHover: (e) => _update(e.localPosition),
      onExit: (_) => _reset(),
      child: Listener(
        onPointerDown: (e) => _update(e.localPosition, pressed: true),
        onPointerMove: (e) {
          if (_state.value.pressed) _update(e.localPosition, pressed: true);
        },
        onPointerUp: (_) => _release(),
        onPointerCancel: (_) => _reset(),
        child: ValueListenableBuilder<
            ({Offset offset, bool active, bool pressed})>(
          valueListenable: _state,
          child: widget.child,
          builder: (context, s, child) {
            return AnimatedContainer(
              duration: Duration(milliseconds: s.pressed ? 90 : 200),
              curve: kSmoothCurve,
              transform: Matrix4.translationValues(
                s.offset.dx,
                s.offset.dy,
                0,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.borderRadius),
                boxShadow: s.active && !s.pressed
                    ? [
                        BoxShadow(
                          color: widget.glowColor.withValues(alpha: 0.24),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: AnimatedScale(
                scale: s.pressed ? widget.pressedScale : 1.0,
                duration: Duration(milliseconds: s.pressed ? 95 : 260),
                curve: s.pressed ? Curves.easeOut : kBounceCurve,
                child: child,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Smooth expandable dropdown replacement using [AnimatedSize],
/// [AnimatedSwitcher], and [AnimatedRotation].
class SmoothDropdown<T> extends StatefulWidget {
  const SmoothDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.itemLabel,
    super.key,
  });

  final String label;
  final T value;
  final List<T> items;
  final ValueChanged<T> onChanged;
  final String Function(T item)? itemLabel;

  @override
  State<SmoothDropdown<T>> createState() => _SmoothDropdownState<T>();
}

class _SmoothDropdownState<T> extends State<SmoothDropdown<T>> {
  bool _expanded = false;

  String _labelOf(T item) => widget.itemLabel?.call(item) ?? item.toString();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF070B14) : const Color(0xFFF3F6FC);
    final border = _expanded
        ? const Color(0xFF6366F1)
        : (dark ? const Color(0xFF26334A) : const Color(0xFFE2E8F0));

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: kSmoothCurve,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: border, width: _expanded ? 1.3 : 1.0),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.label,
                          style: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 1),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.25),
                                end: Offset.zero,
                              ).animate(anim),
                              child: child,
                            ),
                          ),
                          child: Align(
                            key: ValueKey(widget.value),
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _labelOf(widget.value),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 220),
                    curve: kSmoothCurve,
                    child: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: kSmoothCurve,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Container(
                    constraints: const BoxConstraints(maxHeight: 200),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: dark
                              ? const Color(0xFF26334A)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                    ),
                    child: SingleChildScrollView(
                      physics: kAppScrollPhysics,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: widget.items.map((item) {
                          final selected = item == widget.value;
                          return InkWell(
                            onTap: () {
                              widget.onChanged(item);
                              setState(() => _expanded = false);
                            },
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                              color: selected
                                  ? const Color(0xFF6366F1)
                                      .withValues(alpha: dark ? 0.2 : 0.1)
                                  : null,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _labelOf(item),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: selected
                                            ? FontWeight.w800
                                            : FontWeight.w500,
                                        color: selected
                                            ? const Color(0xFF6366F1)
                                            : null,
                                      ),
                                    ),
                                  ),
                                  if (selected)
                                    const Icon(
                                      Icons.check_rounded,
                                      size: 16,
                                      color: Color(0xFF6366F1),
                                    ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

/// Self-managed Back to Top button driven directly by [controller] so parent
/// pages never call `setState` on every scroll tick.
class BackToTopButton extends StatefulWidget {
  const BackToTopButton({
    required this.controller,
    this.threshold = 320,
    this.heroTag,
    super.key,
  });

  final ScrollController controller;
  final double threshold;
  final Object? heroTag;

  @override
  State<BackToTopButton> createState() => _BackToTopButtonState();
}

class _BackToTopButtonState extends State<BackToTopButton> {
  final _visible = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant BackToTopButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
      _onScroll();
    }
  }

  void _onScroll() {
    if (!widget.controller.hasClients) return;
    final show = widget.controller.offset > widget.threshold;
    if (show != _visible.value) {
      _visible.value = show;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    _visible.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _visible,
      builder: (context, visible, _) => ExcludeSemantics(
        excluding: !visible,
        child: IgnorePointer(
          ignoring: !visible,
          child: AnimatedScale(
            scale: visible ? 1.0 : 0.72,
            duration: const Duration(milliseconds: 220),
            curve: visible ? kBounceCurve : kSmoothCurve,
            child: AnimatedOpacity(
              opacity: visible ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 180),
              child: FloatingActionButton.small(
                heroTag: widget.heroTag,
                tooltip: 'Kembali ke atas',
                onPressed: () {
                  if (!widget.controller.hasClients) return;
                  widget.controller.animateTo(
                    0,
                    duration: const Duration(milliseconds: 520),
                    curve: kScrollCurve,
                  );
                },
                child: const Icon(Icons.keyboard_arrow_up_rounded),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sticky header delegate with smooth BackdropFilter blur and border elevation
/// when scrolled underneath.
class StickyBlurHeaderDelegate extends SliverPersistentHeaderDelegate {
  StickyBlurHeaderDelegate({
    required this.height,
    required this.child,
    this.padding = EdgeInsets.zero,
  });

  final double height;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final elevated = overlapsContent || shrinkOffset > 4;
    final baseBg = dark ? const Color(0xFF070B14) : const Color(0xFFF3F6FC);
    final borderColor = dark ? const Color(0xFF26334A) : const Color(0xFFE2E8F0);

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: elevated ? 12 : 0,
          sigmaY: elevated ? 12 : 0,
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: kSmoothCurve,
          padding: padding,
          decoration: BoxDecoration(
            color: baseBg.withValues(alpha: elevated ? 0.86 : 1.0),
            border: Border(
              bottom: BorderSide(
                color: elevated ? borderColor : Colors.transparent,
                width: 1,
              ),
            ),
            boxShadow: elevated
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? 0.28 : 0.06),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: child,
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant StickyBlurHeaderDelegate oldDelegate) {
    return height != oldDelegate.height ||
        child != oldDelegate.child ||
        padding != oldDelegate.padding;
  }
}

/// Adds pointer-following light, subtle tilt, and hover lift to interactive cards.
class SpotlightTiltCard extends StatefulWidget {
  const SpotlightTiltCard({required this.child, super.key});

  final Widget child;

  @override
  State<SpotlightTiltCard> createState() => _SpotlightTiltCardState();
}

class _SpotlightTiltCardState extends State<SpotlightTiltCard> {
  final _pointerKey = GlobalKey();
  final _state = ValueNotifier<({Offset pointer, bool active})>(
    (pointer: Offset.zero, active: false),
  );
  bool _pointerDown = false;

  void _updatePointer(Offset localPosition) {
    final renderObject = _pointerKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.hasSize ||
        renderObject.size.isEmpty) {
      return;
    }

    final size = renderObject.size;
    final x =
        ((localPosition.dx / size.width) * 2 - 1).clamp(-1.0, 1.0).toDouble();
    final y =
        ((localPosition.dy / size.height) * 2 - 1).clamp(-1.0, 1.0).toDouble();
    _state.value = (pointer: Offset(x, y), active: true);
  }

  void _reset() {
    if (_state.value.active) {
      _state.value = (pointer: Offset.zero, active: false);
    }
  }

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      key: _pointerKey,
      cursor: SystemMouseCursors.none,
      onHover: (event) => _updatePointer(event.localPosition),
      onExit: (_) {
        if (!_pointerDown) _reset();
      },
      child: Listener(
        onPointerDown: (event) {
          _pointerDown = true;
          _updatePointer(event.localPosition);
        },
        onPointerMove: (event) {
          if (_pointerDown) _updatePointer(event.localPosition);
        },
        onPointerUp: (_) {
          _pointerDown = false;
          _reset();
        },
        onPointerCancel: (_) {
          _pointerDown = false;
          _reset();
        },
        child: ValueListenableBuilder<({Offset pointer, bool active})>(
          valueListenable: _state,
          child: widget.child,
          builder: (context, s, child) => AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: kSmoothCurve,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateX(s.active ? -s.pointer.dy * 0.035 : 0)
              ..rotateY(s.active ? s.pointer.dx * 0.035 : 0)
              ..scaleByDouble(
                  s.active ? 1.012 : 1.0, s.active ? 1.012 : 1.0, 1, 1),
            transformAlignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(19),
              boxShadow: s.active
                  ? [
                      BoxShadow(
                        color: const Color(0xFF5261DA).withValues(alpha: 0.14),
                        blurRadius: 20,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(19),
              child: Stack(
                children: [
                  child!,
                  if (s.active)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(19),
                            border: Border.all(
                              color: const Color(0xFF6677FF)
                                  .withValues(alpha: 0.35),
                            ),
                            gradient: RadialGradient(
                              center: Alignment(s.pointer.dx, s.pointer.dy),
                              radius: 1.2,
                              colors: [
                                const Color(0xFF6677FF).withValues(alpha: 0.12),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (s.active)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Align(
                          alignment: Alignment(s.pointer.dx, s.pointer.dy),
                          child: Transform.translate(
                            offset: const Offset(8, 8),
                            child: const Icon(
                              Icons.eco_rounded,
                              color: Color(0xFF10B981),
                              size: 16,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Subtle looping explicit animation (e.g. Pomodoro running halo or mic indicator).
class PulseGlow extends StatefulWidget {
  const PulseGlow({
    required this.active,
    required this.child,
    this.minScale = 0.94,
    this.maxScale = 1.08,
    this.minOpacity = 0.72,
    this.duration = const Duration(milliseconds: 1100),
    super.key,
  });

  final bool active;
  final Widget child;
  final double minScale;
  final double maxScale;
  final double minOpacity;
  final Duration duration;

  @override
  State<PulseGlow> createState() => _PulseGlowState();
}

class _PulseGlowState extends State<PulseGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    if (widget.active) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant PulseGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.active && _controller.isAnimating) {
      _controller.stop();
      _controller.animateTo(0, duration: const Duration(milliseconds: 200));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_controller.value);
        final scale = widget.minScale + (widget.maxScale - widget.minScale) * t;
        final opacity = widget.minOpacity + (1.0 - widget.minOpacity) * t;
        return Opacity(
          opacity: opacity,
          child: Transform.scale(scale: scale, child: child),
        );
      },
    );
  }
}

/// Smooth 3D Y-axis card flip for StudyCode flashcards.
class FlipCard3D extends StatelessWidget {
  const FlipCard3D({
    required this.showBack,
    required this.front,
    required this.back,
    this.duration = const Duration(milliseconds: 380),
    super.key,
  });

  final bool showBack;
  final Widget front;
  final Widget back;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: showBack ? math.pi : 0),
      duration: duration,
      curve: kSmoothCurve,
      builder: (context, angle, _) {
        final isBackVisible = angle > math.pi / 2;
        final displayAngle = isBackVisible ? angle - math.pi : angle;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateY(displayAngle),
          child: isBackVisible ? back : front,
        );
      },
    );
  }
}

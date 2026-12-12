import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/design/app_tokens.dart';

/// Side menu that slides the whole screen aside instead of covering it: the
/// page (with its tab bar) moves right with rounded corners, the menu sits
/// behind it. Open with the menu button, a swipe from the left edge, or close
/// by tapping or dragging the page back.
class PushDrawer extends StatefulWidget {
  const PushDrawer({super.key, required this.menu, required this.child});

  final Widget menu;
  final Widget child;

  /// Null when the widget is built outside a [PushDrawer] (tests, previews).
  static PushDrawerController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_PushDrawerScope>()
      ?.controller;

  @override
  State<PushDrawer> createState() => _PushDrawerState();
}

/// What the menu button and the menu rows call.
abstract interface class PushDrawerController {
  bool get isOpen;
  void open();
  void close();
}

class _PushDrawerScope extends InheritedWidget {
  const _PushDrawerScope({required this.controller, required super.child});

  final PushDrawerController controller;

  @override
  bool updateShouldNotify(_PushDrawerScope old) => controller != old.controller;
}

class _PushDrawerState extends State<PushDrawer>
    with SingleTickerProviderStateMixin
    implements PushDrawerController {
  static const _fraction = 0.8;
  static const _edge = 28.0;
  static const _gestureZone = 30.0;

  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );

  double _width = 0;

  /// The edge strip stays in the tree until the finger lifts, or the drag
  /// would be cut off the moment the page leaves the edge.
  bool _dragging = false;

  @override
  bool get isOpen => _anim.value > 0.5;

  @override
  void open() {
    // The menu must not open under a keyboard.
    FocusManager.instance.primaryFocus?.unfocus();
    _anim.animateTo(
      1,
      curve: Curves.easeOutCubic,
      duration: const Duration(milliseconds: 260),
    );
  }

  @override
  void close() => _anim.animateBack(
    0,
    curve: Curves.easeOutCubic,
    duration: const Duration(milliseconds: 220),
  );

  void _drag(DragUpdateDetails d) {
    _dragging = true;
    if (_width > 0) _anim.value += d.delta.dx / (_width * _fraction);
  }

  void _release(DragEndDetails d) {
    _dragging = false;
    final v = d.velocity.pixelsPerSecond.dx;
    if (v.abs() > 700) {
      v > 0 ? open() : close();
    } else {
      _anim.value > 0.5 ? open() : close();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final darkPage = Theme.of(context).brightness == Brightness.dark;
    return _PushDrawerScope(
      controller: this,
      child: LayoutBuilder(
        builder: (context, box) {
          _width = box.maxWidth;
          final menuWidth = box.maxWidth * _fraction;
          return ColoredBox(
            color: colors.background,
            child: AnimatedBuilder(
              animation: _anim,
              builder: (context, _) {
                final t = _anim.value;
                final open = t > 0;
                return PopScope(
                  // Back closes the menu before it leaves the screen.
                  canPop: !open,
                  onPopInvokedWithResult: (didPop, _) {
                    if (!didPop) close();
                  },
                  child: Stack(
                    children: [
                      // The menu waits behind the page: not built for touch or
                      // screen readers until it shows.
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: menuWidth,
                        child: Offstage(
                          offstage: !open,
                          child: ExcludeSemantics(
                            excluding: !open,
                            // A swipe left on the menu closes it too.
                            // The status bar sits over the menu now, so its
                            // icons follow the menu's page colour.
                            child: AnnotatedRegion<SystemUiOverlayStyle>(
                              value: darkPage
                                  ? SystemUiOverlayStyle.light
                                  : SystemUiOverlayStyle.dark,
                              child: GestureDetector(
                                onHorizontalDragUpdate: _drag,
                                onHorizontalDragEnd: _release,
                                child: widget.menu,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Transform.translate(
                        offset: Offset(menuWidth * t, 0),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(32 * t),
                            boxShadow: [
                              if (open)
                                BoxShadow(
                                  color: Colors.black.withValues(
                                    alpha: 0.14 * t,
                                  ),
                                  blurRadius: 24,
                                ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(32 * t),
                            child: Stack(
                              children: [
                                // Status icons are dark while the menu shows
                                // behind a light page.
                                AnnotatedRegion<SystemUiOverlayStyle>(
                                  value: t > 0.3 && !darkPage
                                      ? SystemUiOverlayStyle.dark
                                      : SystemUiOverlayStyle.light,
                                  // Its own semantics node, so the page's
                                  // routes cannot hide the menu painted
                                  // under it from screen readers.
                                  child: Semantics(
                                    container: true,
                                    explicitChildNodes: true,
                                    child: ExcludeSemantics(
                                      excluding: open,
                                      child: widget.child,
                                    ),
                                  ),
                                ),
                                if (open)
                                  Positioned.fill(
                                    child: Semantics(
                                      button: true,
                                      label: MaterialLocalizations.of(
                                        context,
                                      ).closeButtonLabel,
                                      child: GestureDetector(
                                        key: const Key('drawer-scrim'),
                                        behavior: HitTestBehavior.opaque,
                                        onTap: close,
                                        onHorizontalDragUpdate: _drag,
                                        onHorizontalDragEnd: _release,
                                        child: ColoredBox(
                                          color: colors.background.withValues(
                                            alpha: 0.5 * t,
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
                      if (!open || _dragging)
                        Positioned(
                          // Android keeps roughly the first 24dp for its back
                          // gesture, so the strip starts after that.
                          left: math.max(
                            MediaQuery.systemGestureInsetsOf(context).left,
                            _gestureZone,
                          ),
                          top: 0,
                          bottom: 0,
                          width: _edge,
                          child: GestureDetector(
                            key: const Key('drawer-edge'),
                            behavior: HitTestBehavior.translucent,
                            onHorizontalDragUpdate: _drag,
                            onHorizontalDragEnd: _release,
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

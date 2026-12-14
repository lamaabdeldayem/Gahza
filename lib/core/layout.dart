// lib/core/layout.dart
//
// Shared rules so every screen works in portrait, landscape (phones turned
// sideways) and on the web:
//  * [Layout.isWide]: landscape phones, tablets and browsers. The shell
//    switches to a side rail and auth screens put the photo beside the form.
//  * [Layout.isShort]: landscape phones (little height). Headers shrink.
//  * [ContentWidth]: keeps content in a readable centred column instead of
//    stretching edge to edge, and clear of the notch / Dynamic Island, which
//    sits at the side in landscape.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

class Layout {
  Layout._();

  /// Same breakpoint as the shell's navigation rail.
  static const double wideBreakpoint = 720;

  /// Widest a column of text and cards gets.
  static const double maxContentWidth = 720;

  /// Wide screens, plus any phone turned sideways (an iPhone SE in
  /// landscape is only 667 wide but just 375 tall).
  static bool isWide(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return size.width >= wideBreakpoint || (size.width > size.height && size.width >= 560);
  }

  static bool isShort(BuildContext context) => MediaQuery.sizeOf(context).height < 500;

  /// Side padding that centres a [maxWidth] column inside [width] and keeps
  /// it [base] away from the edges and the screen's side insets.
  static EdgeInsets sidePadding(
    BuildContext context,
    double width, {
    double base = 0,
    double maxWidth = maxContentWidth,
  }) {
    final insets = MediaQuery.paddingOf(context);
    final centred = math.max(0.0, (width - maxWidth) / 2);
    return EdgeInsets.only(
      left: math.max(base + insets.left, centred + base),
      right: math.max(base + insets.right, centred + base),
    );
  }
}

/// Keeps [child] in a centred column at most [maxWidth] wide, clear of side
/// insets, and as tall as its parent allows. Wrap a screen's body (list or
/// not) in it; app bars and coloured headers stay full width.
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = Layout.maxContentWidth});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => Padding(
          padding: Layout.sidePadding(context, box.maxWidth, maxWidth: maxWidth),
          child: child,
        ),
      );
}

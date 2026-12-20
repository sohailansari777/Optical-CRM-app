import 'package:flutter/material.dart';

/// Reusable ScrollBehavior for screens where visible scrollbar tracks should be hidden
/// without disabling pointer, mouse wheel, trackpad, touch, or keyboard scrolling.
class HiddenScrollBehavior extends MaterialScrollBehavior {
  const HiddenScrollBehavior();

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    // Return the child directly without wrapping in a Scrollbar.
    // This removes visible scrollbar tracks while preserving full scrolling capabilities.
    return child;
  }
}

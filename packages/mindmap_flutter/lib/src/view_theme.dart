import 'package:flutter/material.dart';

/// Colours of the editor itself (not of the map, whose look is its
/// `MindMapTheme`): selection, search hits, drop targets.
@immutable
class MindMapViewTheme {
  const MindMapViewTheme({
    this.selection = const Color(0xFF2962FF),
    this.searchHit = const Color(0x66FFD600),
    this.dropTarget = const Color(0xFF00C853),
    this.linkPreview = const Color(0xFF7C4DFF),
    this.textStyle = const TextStyle(fontSize: 14, height: 1.3),
    this.maxNodeTextWidth = 240,
  });

  factory MindMapViewTheme.of(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return MindMapViewTheme(
      selection: s.primary,
      searchHit: s.tertiaryContainer.withValues(alpha: 0.8),
      dropTarget: s.secondary,
      linkPreview: s.tertiary,
      textStyle: (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(fontSize: 14, height: 1.3),
    );
  }

  final Color selection;
  final Color searchHit;
  final Color dropTarget;
  final Color linkPreview;

  /// The base text style of nodes (the map's theme scales and colours it).
  final TextStyle textStyle;
  final double maxNodeTextWidth;
}

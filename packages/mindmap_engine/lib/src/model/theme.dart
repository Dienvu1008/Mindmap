import 'style.dart';

/// The look of a whole map: colours of the canvas and the branches, and the
/// default node styles per level. A node's own [NodeStyle] is laid over
/// these. Stored inline with the map so it renders the same everywhere.
final class MindMapTheme {
  const MindMapTheme({
    required this.name,
    required this.background,
    required this.branchColors,
    required this.rootStyle,
    required this.topicStyle,
    required this.subtopicStyle,
    this.lineWidth = 2,
  });

  /// A short identifier (`classic`, `dark`, ... or a custom name).
  final String name;
  final ArgbColor background;

  /// Each first-level branch takes the next colour; its descendants and
  /// lines inherit it. At least one colour.
  final List<ArgbColor> branchColors;

  /// The root (level 0).
  final NodeStyle rootStyle;

  /// First-level nodes.
  final NodeStyle topicStyle;

  /// Deeper nodes.
  final NodeStyle subtopicStyle;

  /// Width of the branch lines in logical pixels (1 to 12).
  final int lineWidth;

  static const classic = MindMapTheme(
    name: 'classic',
    background: ArgbColor(0xFFFAFAFA),
    branchColors: [
      ArgbColor(0xFF1E88E5),
      ArgbColor(0xFFE53935),
      ArgbColor(0xFF43A047),
      ArgbColor(0xFFFB8C00),
      ArgbColor(0xFF8E24AA),
      ArgbColor(0xFF00ACC1),
      ArgbColor(0xFFD81B60),
      ArgbColor(0xFF6D4C41),
    ],
    rootStyle: NodeStyle(
      backgroundColor: ArgbColor(0xFF263238),
      textColor: ArgbColor(0xFFFFFFFF),
      shape: NodeShape.roundedRectangle,
      border: NodeBorderStyle.none,
      bold: true,
      fontScale: 140,
      textAlign: TextAlignment.center,
    ),
    topicStyle: NodeStyle(
      backgroundColor: ArgbColor(0xFFFFFFFF),
      textColor: ArgbColor(0xFF212121),
      shape: NodeShape.roundedRectangle,
      border: NodeBorderStyle.solid,
      fontScale: 110,
    ),
    subtopicStyle: NodeStyle(
      textColor: ArgbColor(0xFF212121),
      shape: NodeShape.underline,
      border: NodeBorderStyle.solid,
      fontScale: 100,
    ),
  );

  static const dark = MindMapTheme(
    name: 'dark',
    background: ArgbColor(0xFF121212),
    branchColors: [
      ArgbColor(0xFF64B5F6),
      ArgbColor(0xFFEF9A9A),
      ArgbColor(0xFFA5D6A7),
      ArgbColor(0xFFFFCC80),
      ArgbColor(0xFFCE93D8),
      ArgbColor(0xFF80DEEA),
    ],
    rootStyle: NodeStyle(
      backgroundColor: ArgbColor(0xFFECEFF1),
      textColor: ArgbColor(0xFF121212),
      shape: NodeShape.roundedRectangle,
      border: NodeBorderStyle.none,
      bold: true,
      fontScale: 140,
      textAlign: TextAlignment.center,
    ),
    topicStyle: NodeStyle(
      backgroundColor: ArgbColor(0xFF263238),
      textColor: ArgbColor(0xFFECEFF1),
      shape: NodeShape.roundedRectangle,
      border: NodeBorderStyle.solid,
      fontScale: 110,
    ),
    subtopicStyle: NodeStyle(
      textColor: ArgbColor(0xFFECEFF1),
      shape: NodeShape.underline,
      border: NodeBorderStyle.solid,
      fontScale: 100,
    ),
  );

  static const pastel = MindMapTheme(
    name: 'pastel',
    background: ArgbColor(0xFFFFFDF7),
    branchColors: [
      ArgbColor(0xFF7FB3D5),
      ArgbColor(0xFFF1948A),
      ArgbColor(0xFF82E0AA),
      ArgbColor(0xFFF8C471),
      ArgbColor(0xFFBB8FCE),
    ],
    rootStyle: NodeStyle(
      backgroundColor: ArgbColor(0xFFFDEBD0),
      textColor: ArgbColor(0xFF4A235A),
      shape: NodeShape.ellipse,
      border: NodeBorderStyle.solid,
      bold: true,
      fontScale: 140,
      textAlign: TextAlignment.center,
    ),
    topicStyle: NodeStyle(
      backgroundColor: ArgbColor(0xFFFFFFFF),
      textColor: ArgbColor(0xFF34495E),
      shape: NodeShape.pill,
      border: NodeBorderStyle.solid,
      fontScale: 110,
    ),
    subtopicStyle: NodeStyle(
      textColor: ArgbColor(0xFF34495E),
      shape: NodeShape.underline,
      border: NodeBorderStyle.solid,
      fontScale: 100,
    ),
  );

  static const builtIn = [classic, dark, pastel];

  /// The colour of the branch [index] (0 for the first child of the root).
  ArgbColor branchColor(int index) => branchColors[index % branchColors.length];

  NodeStyle styleForDepth(int depth) => switch (depth) {
        0 => rootStyle,
        1 => topicStyle,
        _ => subtopicStyle,
      };

  String? validate() {
    if (name.isEmpty || name.length > 64) return 'a theme name is 1 to 64 characters';
    if (branchColors.isEmpty || branchColors.length > 32) return 'a theme has 1 to 32 branch colours';
    if (lineWidth < 1 || lineWidth > 12) return 'the line width is 1 to 12';
    return rootStyle.validate() ?? topicStyle.validate() ?? subtopicStyle.validate();
  }

  MindMapTheme copyWith({
    String? name,
    ArgbColor? background,
    List<ArgbColor>? branchColors,
    NodeStyle? rootStyle,
    NodeStyle? topicStyle,
    NodeStyle? subtopicStyle,
    int? lineWidth,
  }) =>
      MindMapTheme(
        name: name ?? this.name,
        background: background ?? this.background,
        branchColors: branchColors ?? this.branchColors,
        rootStyle: rootStyle ?? this.rootStyle,
        topicStyle: topicStyle ?? this.topicStyle,
        subtopicStyle: subtopicStyle ?? this.subtopicStyle,
        lineWidth: lineWidth ?? this.lineWidth,
      );

  Map<String, Object?> toJson() => {
        'name': name,
        'background': background.toHex(),
        'branches': [for (final c in branchColors) c.toHex()],
        'root': rootStyle.toJson(),
        'topic': topicStyle.toJson(),
        'subtopic': subtopicStyle.toJson(),
        'lineWidth': lineWidth,
      };

  factory MindMapTheme.fromJson(Map<String, Object?> json) {
    onlyKeys(json, const {'name', 'background', 'branches', 'root', 'topic', 'subtopic', 'lineWidth'}, 'the theme');
    final name = json['name'], branches = json['branches'], lineWidth = json['lineWidth'] ?? 2;
    if (name is! String || branches is! List || lineWidth is! int) {
      throw const FormatException('a theme needs a name, branch colours and a line width');
    }
    Map<String, Object?> obj(String k) {
      final v = json[k] ?? const <String, Object?>{};
      if (v is! Map<String, Object?>) throw FormatException('theme $k must be an object');
      return v;
    }

    return MindMapTheme(
      name: name,
      background: colorOf(json['background'], 'background') ?? const ArgbColor(0xFFFFFFFF),
      branchColors: [for (final b in branches) colorOf(b, 'branches') ?? (throw const FormatException('bad branch colour'))],
      rootStyle: NodeStyle.fromJson(obj('root')),
      topicStyle: NodeStyle.fromJson(obj('topic')),
      subtopicStyle: NodeStyle.fromJson(obj('subtopic')),
      lineWidth: lineWidth,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MindMapTheme &&
      other.name == name &&
      other.background == background &&
      _sameList(other.branchColors, branchColors) &&
      other.rootStyle == rootStyle &&
      other.topicStyle == topicStyle &&
      other.subtopicStyle == subtopicStyle &&
      other.lineWidth == lineWidth;

  @override
  int get hashCode => Object.hash(name, background, Object.hashAll(branchColors), rootStyle, topicStyle, subtopicStyle, lineWidth);
}

bool _sameList<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

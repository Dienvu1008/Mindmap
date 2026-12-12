/// A colour as 32-bit ARGB (`0xAARRGGBB`), written as `#AARRGGBB`.
extension type const ArgbColor(int value) {
  static ArgbColor? tryParse(String s) {
    final m = RegExp(r'^#([0-9a-fA-F]{8})$').firstMatch(s);
    return m == null ? null : ArgbColor(int.parse(m[1]!, radix: 16));
  }

  int get alpha => (value >> 24) & 0xff;
  int get red => (value >> 16) & 0xff;
  int get green => (value >> 8) & 0xff;
  int get blue => value & 0xff;

  String toHex() => '#${value.toRadixString(16).padLeft(8, '0').toUpperCase()}';

  /// `#RRGGBB` (alpha dropped), for formats without alpha.
  String toRgbHex() => '#${(value & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

enum NodeShape { roundedRectangle, rectangle, ellipse, pill, underline, none }

enum NodeBorderStyle { solid, dashed, dotted, none }

enum TextAlignment { start, center, end }

enum LineStyle { solid, dashed, dotted }

enum ArrowStyle { none, end, both }

T? _enumByName<T extends Enum>(List<T> values, Object? name) {
  if (name == null) return null;
  for (final v in values) {
    if (v.name == name) return v;
  }
  throw FormatException('unknown value "$name" (expected one of ${values.map((v) => v.name).join(', ')})');
}

ArgbColor? _color(Object? v, String key) {
  if (v == null) return null;
  if (v is! String) throw FormatException('$key must be a colour string');
  return ArgbColor.tryParse(v) ?? (throw FormatException('$key: bad colour "$v"'));
}

void _onlyKeys(Map<String, Object?> json, Set<String> allowed, String what) {
  for (final k in json.keys) {
    if (!allowed.contains(k)) throw FormatException('unknown field "$k" in $what');
  }
}

/// How one node looks. Every field is optional: null means "as the theme
/// says". Style never affects the hierarchy.
final class NodeStyle {
  const NodeStyle({
    this.backgroundColor,
    this.textColor,
    this.borderColor,
    this.shape,
    this.border,
    this.icon,
    this.textAlign,
    this.bold,
    this.italic,
    this.fontScale,
  });

  static const empty = NodeStyle();

  final ArgbColor? backgroundColor;
  final ArgbColor? textColor;
  final ArgbColor? borderColor;
  final NodeShape? shape;
  final NodeBorderStyle? border;

  /// An emoji or a short symbol shown before the text (at most 16 chars).
  final String? icon;
  final TextAlignment? textAlign;
  final bool? bold;
  final bool? italic;

  /// Text size relative to the theme, in percent (50 to 400).
  final int? fontScale;

  bool get isEmpty =>
      backgroundColor == null &&
      textColor == null &&
      borderColor == null &&
      shape == null &&
      border == null &&
      icon == null &&
      textAlign == null &&
      bold == null &&
      italic == null &&
      fontScale == null;

  /// [other]'s set fields over this one's.
  NodeStyle merge(NodeStyle other) => NodeStyle(
        backgroundColor: other.backgroundColor ?? backgroundColor,
        textColor: other.textColor ?? textColor,
        borderColor: other.borderColor ?? borderColor,
        shape: other.shape ?? shape,
        border: other.border ?? border,
        icon: other.icon ?? icon,
        textAlign: other.textAlign ?? textAlign,
        bold: other.bold ?? bold,
        italic: other.italic ?? italic,
        fontScale: other.fontScale ?? fontScale,
      );

  /// A copy with the given fields replaced; fields named in [clear] (by
  /// their Dart name, for example `backgroundColor`) are unset.
  NodeStyle copyWith({
    ArgbColor? backgroundColor,
    ArgbColor? textColor,
    ArgbColor? borderColor,
    NodeShape? shape,
    NodeBorderStyle? border,
    String? icon,
    TextAlignment? textAlign,
    bool? bold,
    bool? italic,
    int? fontScale,
    Set<String> clear = const {},
  }) =>
      NodeStyle(
        backgroundColor: clear.contains('backgroundColor') ? null : backgroundColor ?? this.backgroundColor,
        textColor: clear.contains('textColor') ? null : textColor ?? this.textColor,
        borderColor: clear.contains('borderColor') ? null : borderColor ?? this.borderColor,
        shape: clear.contains('shape') ? null : shape ?? this.shape,
        border: clear.contains('border') ? null : border ?? this.border,
        icon: clear.contains('icon') ? null : icon ?? this.icon,
        textAlign: clear.contains('textAlign') ? null : textAlign ?? this.textAlign,
        bold: clear.contains('bold') ? null : bold ?? this.bold,
        italic: clear.contains('italic') ? null : italic ?? this.italic,
        fontScale: clear.contains('fontScale') ? null : fontScale ?? this.fontScale,
      );

  String? validate() {
    if (icon != null && (icon!.isEmpty || icon!.length > 16)) return 'an icon is 1 to 16 characters';
    if (fontScale != null && (fontScale! < 50 || fontScale! > 400)) return 'the font scale is 50 to 400 percent';
    return null;
  }

  /// Fields in a fixed order; unset fields are left out.
  Map<String, Object?> toJson() => {
        if (backgroundColor != null) 'background': backgroundColor!.toHex(),
        if (textColor != null) 'text': textColor!.toHex(),
        if (borderColor != null) 'borderColor': borderColor!.toHex(),
        if (shape != null) 'shape': shape!.name,
        if (border != null) 'border': border!.name,
        if (icon != null) 'icon': icon,
        if (textAlign != null) 'align': textAlign!.name,
        if (bold != null) 'bold': bold,
        if (italic != null) 'italic': italic,
        if (fontScale != null) 'fontScale': fontScale,
      };

  static const _keys = {'background', 'text', 'borderColor', 'shape', 'border', 'icon', 'align', 'bold', 'italic', 'fontScale'};

  factory NodeStyle.fromJson(Map<String, Object?> json) {
    _onlyKeys(json, _keys, 'a node style');
    Object? typed<T>(String k) {
      final v = json[k];
      if (v != null && v is! T) throw FormatException('$k has the wrong type');
      return v;
    }

    return NodeStyle(
      backgroundColor: _color(json['background'], 'background'),
      textColor: _color(json['text'], 'text'),
      borderColor: _color(json['borderColor'], 'borderColor'),
      shape: _enumByName(NodeShape.values, typed<String>('shape')),
      border: _enumByName(NodeBorderStyle.values, typed<String>('border')),
      icon: typed<String>('icon') as String?,
      textAlign: _enumByName(TextAlignment.values, typed<String>('align')),
      bold: typed<bool>('bold') as bool?,
      italic: typed<bool>('italic') as bool?,
      fontScale: typed<int>('fontScale') as int?,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NodeStyle &&
      other.backgroundColor == backgroundColor &&
      other.textColor == textColor &&
      other.borderColor == borderColor &&
      other.shape == shape &&
      other.border == border &&
      other.icon == icon &&
      other.textAlign == textAlign &&
      other.bold == bold &&
      other.italic == italic &&
      other.fontScale == fontScale;

  @override
  int get hashCode =>
      Object.hash(backgroundColor, textColor, borderColor, shape, border, icon, textAlign, bold, italic, fontScale);
}

/// How a semantic relationship is drawn.
final class RelationshipStyle {
  const RelationshipStyle({this.color, this.line, this.arrow});
  static const empty = RelationshipStyle();

  final ArgbColor? color;
  final LineStyle? line;
  final ArrowStyle? arrow;

  bool get isEmpty => color == null && line == null && arrow == null;

  Map<String, Object?> toJson() => {
        if (color != null) 'color': color!.toHex(),
        if (line != null) 'line': line!.name,
        if (arrow != null) 'arrow': arrow!.name,
      };

  factory RelationshipStyle.fromJson(Map<String, Object?> json) {
    _onlyKeys(json, const {'color', 'line', 'arrow'}, 'a relationship style');
    final line = json['line'], arrow = json['arrow'];
    if (line != null && line is! String || arrow != null && arrow is! String) {
      throw const FormatException('a relationship style has a field of the wrong type');
    }
    return RelationshipStyle(
      color: _color(json['color'], 'color'),
      line: _enumByName(LineStyle.values, line),
      arrow: _enumByName(ArrowStyle.values, arrow),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RelationshipStyle && other.color == color && other.line == line && other.arrow == arrow;
  @override
  int get hashCode => Object.hash(color, line, arrow);
}

/// Shared helpers for the codec (not exported).
T? enumByName<T extends Enum>(List<T> values, Object? name) => _enumByName(values, name);
void onlyKeys(Map<String, Object?> json, Set<String> allowed, String what) => _onlyKeys(json, allowed, what);
ArgbColor? colorOf(Object? v, String key) => _color(v, key);

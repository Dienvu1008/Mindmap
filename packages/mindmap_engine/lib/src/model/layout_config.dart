import 'style.dart' show enumByName, onlyKeys;

/// The built-in layouts.
enum LayoutType {
  /// Root on the left, branches grow to the right.
  leftToRight,

  /// Root on the right, branches grow to the left.
  rightToLeft,

  /// Root at the top, branches grow down.
  topToBottom,

  /// Root in the middle, first-level branches split to both sides.
  balanced,

  /// Root in the middle, levels on rings around it.
  radial,
}

/// Where a parent sits along the band of its children.
enum ParentAlignment {
  /// In the middle of its children.
  center,

  /// Level with its first child.
  start,
}

/// The canonical layout settings stored with a map. Spacing is in logical
/// pixels as integers, so the stored form never depends on float printing.
final class LayoutConfiguration {
  const LayoutConfiguration({
    this.type = LayoutType.leftToRight,
    this.horizontalSpacing = 48,
    this.verticalSpacing = 16,
    this.parentAlignment = ParentAlignment.center,
  });

  static const standard = LayoutConfiguration();

  final LayoutType type;

  /// Gap between a parent and its children (along the growth direction).
  final int horizontalSpacing;

  /// Gap between siblings (across the growth direction).
  final int verticalSpacing;
  final ParentAlignment parentAlignment;

  String? validate() {
    if (horizontalSpacing < 4 || horizontalSpacing > 1000) return 'horizontal spacing is 4 to 1000';
    if (verticalSpacing < 0 || verticalSpacing > 1000) return 'vertical spacing is 0 to 1000';
    return null;
  }

  LayoutConfiguration copyWith({
    LayoutType? type,
    int? horizontalSpacing,
    int? verticalSpacing,
    ParentAlignment? parentAlignment,
  }) =>
      LayoutConfiguration(
        type: type ?? this.type,
        horizontalSpacing: horizontalSpacing ?? this.horizontalSpacing,
        verticalSpacing: verticalSpacing ?? this.verticalSpacing,
        parentAlignment: parentAlignment ?? this.parentAlignment,
      );

  Map<String, Object?> toJson() => {
        'type': type.name,
        'hSpacing': horizontalSpacing,
        'vSpacing': verticalSpacing,
        'parentAlign': parentAlignment.name,
      };

  factory LayoutConfiguration.fromJson(Map<String, Object?> json) {
    onlyKeys(json, const {'type', 'hSpacing', 'vSpacing', 'parentAlign'}, 'the layout');
    final h = json['hSpacing'] ?? 48, v = json['vSpacing'] ?? 16;
    if (h is! int || v is! int) throw const FormatException('layout spacing must be whole numbers');
    return LayoutConfiguration(
      type: enumByName(LayoutType.values, json['type']) ?? LayoutType.leftToRight,
      horizontalSpacing: h,
      verticalSpacing: v,
      parentAlignment: enumByName(ParentAlignment.values, json['parentAlign']) ?? ParentAlignment.center,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LayoutConfiguration &&
      other.type == type &&
      other.horizontalSpacing == horizontalSpacing &&
      other.verticalSpacing == verticalSpacing &&
      other.parentAlignment == parentAlignment;
  @override
  int get hashCode => Object.hash(type, horizontalSpacing, verticalSpacing, parentAlignment);
}

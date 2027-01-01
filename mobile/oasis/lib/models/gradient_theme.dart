import 'package:flutter/material.dart';

class GradientTheme {
  final String? id;
  final Color startColor; // Accent color
  final Color endColor; // Background color
  final Color? surfaceColor;
  final Color? surfaceSoftColor;
  final Color? textPrimaryColor;
  final Color? textSecondaryColor;
  final bool? isDarkOverride;
  final String name;
  final bool isPreset;
  final bool isCurrent;

  const GradientTheme({
    this.id,
    required this.startColor,
    required this.endColor,
    this.surfaceColor,
    this.surfaceSoftColor,
    this.textPrimaryColor,
    this.textSecondaryColor,
    this.isDarkOverride,
    required this.name,
    this.isPreset = false,
    this.isCurrent = false,
  });

  bool get isDark =>
      isDarkOverride ?? endColor.computeLuminance() < 0.35;

  Map<String, dynamic> toJson() => {
        'id': id,
        'startColor': startColor.toARGB32(),
        'endColor': endColor.toARGB32(),
        'surfaceColor': surfaceColor?.toARGB32(),
        'surfaceSoftColor': surfaceSoftColor?.toARGB32(),
        'textPrimaryColor': textPrimaryColor?.toARGB32(),
        'textSecondaryColor': textSecondaryColor?.toARGB32(),
        'isDarkOverride': isDarkOverride,
        'name': name,
        'isPreset': isPreset,
        'isCurrent': isCurrent,
      };

  factory GradientTheme.fromJson(Map<String, dynamic> json) {
    return GradientTheme(
      id: json['id']?.toString(),
      startColor: Color((json['startColor'] as num).toInt()),
      endColor: Color((json['endColor'] as num).toInt()),
      surfaceColor: json['surfaceColor'] != null
          ? Color((json['surfaceColor'] as num).toInt())
          : null,
      surfaceSoftColor: json['surfaceSoftColor'] != null
          ? Color((json['surfaceSoftColor'] as num).toInt())
          : null,
      textPrimaryColor: json['textPrimaryColor'] != null
          ? Color((json['textPrimaryColor'] as num).toInt())
          : null,
      textSecondaryColor: json['textSecondaryColor'] != null
          ? Color((json['textSecondaryColor'] as num).toInt())
          : null,
      isDarkOverride: json['isDarkOverride'] as bool?,
      name: json['name'] as String? ?? 'Custom Theme',
      isPreset: json['isPreset'] as bool? ?? false,
      isCurrent: json['isCurrent'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GradientTheme &&
          runtimeType == other.runtimeType &&
          startColor == other.startColor &&
          endColor == other.endColor &&
          name == other.name;

  @override
  int get hashCode => startColor.hashCode ^ endColor.hashCode ^ name.hashCode;

  GradientTheme copyWith({
    String? id,
    Color? startColor,
    Color? endColor,
    Color? surfaceColor,
    Color? surfaceSoftColor,
    Color? textPrimaryColor,
    Color? textSecondaryColor,
    bool? isDarkOverride,
    String? name,
    bool? isPreset,
    bool? isCurrent,
  }) {
    return GradientTheme(
      id: id ?? this.id,
      startColor: startColor ?? this.startColor,
      endColor: endColor ?? this.endColor,
      surfaceColor: surfaceColor ?? this.surfaceColor,
      surfaceSoftColor: surfaceSoftColor ?? this.surfaceSoftColor,
      textPrimaryColor: textPrimaryColor ?? this.textPrimaryColor,
      textSecondaryColor: textSecondaryColor ?? this.textSecondaryColor,
      isDarkOverride: isDarkOverride ?? this.isDarkOverride,
      name: name ?? this.name,
      isPreset: isPreset ?? this.isPreset,
      isCurrent: isCurrent ?? this.isCurrent,
    );
  }
}

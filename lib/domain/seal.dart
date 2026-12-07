/// Inkrail Letter Seal domain model - immutable with JSON serialization.
///
/// A Seal represents the wax seal on a letter, with color, symbol, and customization.

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:flutter/material.dart';

part 'seal.freezed.dart';
part 'seal.g.dart';

@freezed
abstract class LetterSeal with _$LetterSeal {
  const LetterSeal._();

  const factory LetterSeal({
    required int colorValue,
    required String symbolId,
    @Default(1.0) double rotation,
    @Default(1.0) double scale,
    @Default(false) bool isCustom,
  }) = _LetterSeal;

  factory LetterSeal.fromJson(Map<String, dynamic> json) =>
      _$LetterSealFromJson(json);

  /// Create a default seal
  factory LetterSeal.create({
    Color? color,
    String symbolId = 'classic',
    double rotation = 0.0,
    double scale = 1.0,
    bool isCustom = false,
  }) {
    return LetterSeal(
      colorValue: (color ?? Colors.redAccent).value,
      symbolId: symbolId,
      rotation: rotation,
      scale: scale,
      isCustom: isCustom,
    );
  }

  /// Get color as Flutter Color
  Color get color => Color(colorValue);

  /// Predefined seal colors
  static const List<Color> predefinedColors = [
    Color(0xFFE53935), // Red
    Color(0xFFD81B60), // Pink
    Color(0xFF8E24AA), // Purple
    Color(0xFF5E35B1), // Deep Purple
    Color(0xFF3949AB), // Indigo
    Color(0xFF1E88E5), // Blue
    Color(0xFF039BE5), // Light Blue
    Color(0xFF00ACC1), // Cyan
    Color(0xFF00897B), // Teal
    Color(0xFF43A047), // Green
    Color(0xFF7CB342), // Light Green
    Color(0xFFC0CA33), // Lime
    Color(0xFFFDD835), // Yellow
    Color(0xFFFFB300), // Amber
    Color(0xFFFF8F00), // Orange
    Color(0xFFE65100), // Deep Orange
    Color(0xFF6D4C41), // Brown
    Color(0xFF546E7A), // Blue Grey
    Color(0xFF37474F), // Grey
    Color(0xFF212121), // Black
  ];

  /// Predefined seal symbols
  static const List<String> predefinedSymbols = [
    'classic',
    'heart',
    'star',
    'flower',
    'leaf',
    'crown',
    'moon',
    'sun',
    'feather',
    'anchor',
    'key',
    'quill',
  ];

  /// Get color index in predefined list, or -1 if custom
  int get colorIndex {
    final index = predefinedColors.indexWhere((c) => c.value == colorValue);
    return index >= 0 ? index : -1;
  }

  /// Create copy with new color
  LetterSeal withColor(Color color) => copyWith(
        colorValue: color.value,
        isCustom: !predefinedColors.any((c) => c.value == color.value),
      );

  /// Create copy with new symbol
  LetterSeal withSymbol(String symbolId) => copyWith(symbolId: symbolId);

  /// Create copy with rotation
  LetterSeal withRotation(double rotation) => copyWith(rotation: rotation);

  /// Create copy with scale
  LetterSeal withScale(double scale) => copyWith(scale: scale.clamp(0.5, 2.0));

  @override
  String toString() =>
      'LetterSeal(color: #${colorValue.toRadixString(16).padLeft(8, '0')}, symbol: $symbolId, rotation: $rotation, scale: $scale)';
}
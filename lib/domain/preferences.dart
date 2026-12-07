/// Inkrail Writing Preferences domain model - immutable with JSON serialization.
///
/// Preferences control the writing experience: fonts, paper, sounds, etc.

import 'package:freezed_annotation/freezed_annotation.dart';

part 'preferences.freezed.dart';
part 'preferences.g.dart';

@freezed
abstract class WritingPreferences with _$WritingPreferences {
  const WritingPreferences._();

  const factory WritingPreferences({
    // Font settings
    @Default('Georgia') String fontFamily,
    @Default(18.0) double fontSize,
    @Default(1.5) double lineHeight,

    // Paper settings
    @Default('ivory') String paperTexture, // ivory, white, parchment, graph
    @Default(0xFFFFF8E7) int paperColorValue, // ivory default
    @Default(true) bool showMargins,
    @Default(48.0) double marginHorizontal,
    @Default(64.0) double marginVertical,

    // Typewriter settings
    @Default(true) bool typewriterMode, // carriage follows cursor
    @Default(true) bool typewriterSounds,
    @Default('classic') String soundPack, // classic, modern, mechanical
    @Default(0.5) double soundVolume,

    // Visual effects
    @Default(true) bool inkFlowEffect,
    @Default(true) bool paperTextureEnabled,
    @Default(false) bool vintageMode, // sepia tone, vignette

    // Editor behavior
    @Default(true) bool autoCapitalize,
    @Default(true) bool smartQuotes,
    @Default(true) bool smartDashes,
    @Default(true) bool markdownShortcuts,
    @Default(450) int autosaveDelayMs,
    @Default(2000) int checkpointIntervalMs,

    // Export defaults
    @Default('pdf') String defaultExportFormat, // pdf, markdown, txt
    @Default(true) bool includeSealInExport,
    @Default(true) bool includeMetadataInExport,
  }) = _WritingPreferences;

  factory WritingPreferences.fromJson(Map<String, dynamic> json) =>
      _$WritingPreferencesFromJson(json);

  /// Default preferences
  static const WritingPreferences defaults = WritingPreferences();

  /// Get paper color as int (ARGB)
  int get paperColor => paperColorValue;

  /// Available font families
  static const List<String> availableFonts = [
    'Georgia',
    'Times New Roman',
    'Garamond',
    'Baskerville',
    'Palatino',
    'Cochin',
    'Didot',
    'Courier New',
    'Monospace',
    'Noto Serif',
    'Noto Sans',
    'Roboto Slab',
    'Merriweather',
    'Playfair Display',
    'Libre Baskerville',
  ];

  /// Available paper textures
  static const List<String> availablePaperTextures = [
    'ivory',
    'white',
    'parchment',
    'graph',
    'lined',
  ];

  /// Available sound packs
  static const List<String> availableSoundPacks = [
    'classic',
    'modern',
    'mechanical',
    'silent',
  ];

  /// Available export formats
  static const List<String> availableExportFormats = [
    'pdf',
    'markdown',
    'txt',
  ];

  /// Predefined paper colors (ARGB)
  static const Map<String, int> paperColors = {
    'ivory': 0xFFFFF8E7,
    'white': 0xFFFFFFFF,
    'parchment': 0xFFF5E6D3,
    'graph': 0xFFF0F0F0,
    'lined': 0xFFFAFAFA,
    'dark': 0xFF2D2D2D,
    'sepia': 0xFFF4E4BC,
  };

  /// Create copy with new font family
  WritingPreferences withFontFamily(String fontFamily) =>
      copyWith(fontFamily: fontFamily);

  /// Create copy with new font size
  WritingPreferences withFontSize(double fontSize) =>
      copyWith(fontSize: fontSize.clamp(12.0, 36.0));

  /// Create copy with new line height
  WritingPreferences withLineHeight(double lineHeight) =>
      copyWith(lineHeight: lineHeight.clamp(1.0, 3.0));

  /// Create copy with new paper texture
  WritingPreferences withPaperTexture(String texture) =>
      copyWith(paperTexture: texture);

  /// Create copy with new paper color
  WritingPreferences withPaperColor(int color) =>
      copyWith(paperColorValue: color);

  /// Create copy with new sound pack
  WritingPreferences withSoundPack(String pack) =>
      copyWith(soundPack: pack);

  /// Toggle typewriter mode
  WritingPreferences toggleTypewriterMode() =>
      copyWith(typewriterMode: !typewriterMode);

  /// Toggle typewriter sounds
  WritingPreferences toggleTypewriterSounds() =>
      copyWith(typewriterSounds: !typewriterSounds);

  /// Toggle markdown shortcuts
  WritingPreferences toggleMarkdownShortcuts() =>
      copyWith(markdownShortcuts: !markdownShortcuts);

  /// Update autosave delay
  WritingPreferences withAutosaveDelay(int ms) =>
      copyWith(autosaveDelayMs: ms.clamp(100, 5000));

  @override
  String toString() =>
      'WritingPreferences(font: $fontFamily ${fontSize}pt, paper: $paperTexture, sounds: $typewriterSounds)';
}
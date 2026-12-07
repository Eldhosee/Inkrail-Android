/// Inkrail text formatting types - immutable domain models with serialization.
///
/// Uses UTF-16 code unit offsets (Dart String = UTF-16) for direct compatibility
/// with Flutter's TextPosition and TextRange.

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:flutter/material.dart';

part 'text_format.freezed.dart';
part 'text_format.g.dart';

/// Bitmask representing text emphasis styles.
/// Matches Swift's OptionSet<TextEmphasis> behavior.
@freezed
abstract class TextEmphasis with _$TextEmphasis {
  const TextEmphasis._();

  const factory TextEmphasis({
    @Default(false) @JsonKey(name: 'bold') bool isBold,
    @Default(false) @JsonKey(name: 'italic') bool isItalic,
    @Default(false) @JsonKey(name: 'underline') bool isUnderline,
    @Default(false) @JsonKey(name: 'strikethrough') bool isStrikethrough,
    @Default(false) @JsonKey(name: 'code') bool isCode,
  }) = _TextEmphasis;

  factory TextEmphasis.fromJson(Map<String, dynamic> json) =>
      _$TextEmphasisFromJson(json);

  /// No emphasis
  static const TextEmphasis none = TextEmphasis();

  /// Bold emphasis
  static const TextEmphasis bold = TextEmphasis(isBold: true);

  /// Italic emphasis
  static const TextEmphasis italic = TextEmphasis(isItalic: true);

  /// Underline emphasis
  static const TextEmphasis underline = TextEmphasis(isUnderline: true);

  /// Strikethrough emphasis
  static const TextEmphasis strikethrough = TextEmphasis(isStrikethrough: true);

  /// Inline code emphasis
  static const TextEmphasis code = TextEmphasis(isCode: true);

  /// All emphasis flags
  static const TextEmphasis all = TextEmphasis(
    isBold: true,
    isItalic: true,
    isUnderline: true,
    isStrikethrough: true,
    isCode: true,
  );

  /// Combine multiple emphases
  TextEmphasis insert(TextEmphasis other) => TextEmphasis(
        isBold: isBold || other.isBold,
        isItalic: isItalic || other.isItalic,
        isUnderline: isUnderline || other.isUnderline,
        isStrikethrough: isStrikethrough || other.isStrikethrough,
        isCode: isCode || other.isCode,
      );

  /// Remove emphasis flags
  TextEmphasis subtract(TextEmphasis other) => TextEmphasis(
        isBold: isBold && !other.isBold,
        isItalic: isItalic && !other.isItalic,
        isUnderline: isUnderline && !other.isUnderline,
        isStrikethrough: isStrikethrough && !other.isStrikethrough,
        isCode: isCode && !other.isCode,
      );

  /// Toggle emphasis flags
  TextEmphasis toggle(TextEmphasis other) => TextEmphasis(
        isBold: isBold ^ other.isBold,
        isItalic: isItalic ^ other.isItalic,
        isUnderline: isUnderline ^ other.isUnderline,
        isStrikethrough: isStrikethrough ^ other.isStrikethrough,
        isCode: isCode ^ other.isCode,
      );

  /// Intersection of emphasis flags (for selection emphasis)
  TextEmphasis intersection(TextEmphasis other) => TextEmphasis(
        isBold: isBold && other.isBold,
        isItalic: isItalic && other.isItalic,
        isUnderline: isUnderline && other.isUnderline,
        isStrikethrough: isStrikethrough && other.isStrikethrough,
        isCode: isCode && other.isCode,
      );

  /// Whether any emphasis is set
  bool get isNotEmpty => isBold || isItalic || isUnderline || isStrikethrough || isCode;

  /// Convert to Flutter FontWeight
  FontWeight get fontWeight => isBold ? FontWeight.bold : FontWeight.normal;

  /// Convert to Flutter FontStyle
  FontStyle get fontStyle => isItalic ? FontStyle.italic : FontStyle.normal;

  /// Get TextDecoration combination
  TextDecoration get textDecoration {
    final decorations = <TextDecoration>[];
    if (isUnderline) decorations.add(TextDecoration.underline);
    if (isStrikethrough) decorations.add(TextDecoration.lineThrough);
    if (decorations.isEmpty) return TextDecoration.none;
    return TextDecoration.combine(decorations);
  }

  /// Get TextDecorationStyle (always solid for now)
  TextDecorationStyle get textDecorationStyle => TextDecorationStyle.solid;

  /// Parse markdown-style emphasis markers
  static TextEmphasis parseMarkdown(String marker) {
    switch (marker) {
      case '**':
      case '__':
        return TextEmphasis.bold;
      case '*':
      case '_':
        return TextEmphasis.italic;
      case '~~':
        return TextEmphasis.strikethrough;
      case '`':
        return TextEmphasis.code;
      default:
        return TextEmphasis.none;
    }
  }

  @override
  String toString() {
    final parts = <String>[];
    if (isBold) parts.add('bold');
    if (isItalic) parts.add('italic');
    if (isUnderline) parts.add('underline');
    if (isStrikethrough) parts.add('strikethrough');
    if (isCode) parts.add('code');
    return parts.isEmpty ? 'none' : parts.join(' | ');
  }
}

/// A formatting run representing a contiguous range of text with the same emphasis.
/// Uses UTF-16 code unit offsets (location, length).
///
/// This maps directly to Flutter's TextSpan concept.
@freezed
abstract class TextFormatRun with _$TextFormatRun {
  const TextFormatRun._();

  const factory TextFormatRun({
    required int location,
    required int length,
    required TextEmphasis emphasis,
  }) = _TextFormatRun;

  factory TextFormatRun.fromJson(Map<String, dynamic> json) =>
      _$TextFormatRunFromJson(json);

  /// End offset (exclusive) in UTF-16 code units
  int get end => location + length;

  /// Whether this run has any formatting
  bool get hasFormatting => emphasis.isNotEmpty;

  // copyWith is generated by freezed
}
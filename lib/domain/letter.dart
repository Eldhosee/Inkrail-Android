/// Inkrail Letter domain model - immutable with JSON serialization.
///
/// A Letter represents a single written document with content, formatting,
/// seal, and metadata.

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:inkrail_android/domain/text_format.dart';
import 'package:inkrail_android/domain/seal.dart';
import 'package:inkrail_android/domain/preferences.dart';

part 'letter.freezed.dart';
part 'letter.g.dart';

@freezed
abstract class Letter with _$Letter {
  const Letter._();

  const factory Letter({
    required String id,
    required String title,
    required String content,
    @Default(<TextFormatRun>[]) List<TextFormatRun> formatRuns,
    required LetterSeal seal,
    required WritingPreferences preferences,
    required DateTime createdAt,
    required DateTime updatedAt,
    @Default(0) int wordCount,
    @Default(0) int characterCount,
    @Default(false) bool isFavorite,
  }) = _Letter;

  factory Letter.fromJson(Map<String, dynamic> json) => _$LetterFromJson(json);

  /// Create a new empty letter with default values
  factory Letter.create({
    required String id,
    String title = '',
    String content = '',
    LetterSeal? seal,
    WritingPreferences? preferences,
  }) {
    final now = DateTime.now();
    return Letter(
      id: id,
      title: title,
      content: content,
      formatRuns: [
        TextFormatRun(
          location: 0,
          length: content.length,
          emphasis: TextEmphasis.none,
        ),
      ],
      seal: seal ?? LetterSeal.create(),
      preferences: preferences ?? WritingPreferences.defaults,
      createdAt: now,
      updatedAt: now,
      wordCount: _countWords(content),
      characterCount: content.length,
    );
  }

  /// Update letter content and format runs, returning new instance with updated timestamp
  Letter updateContent({
    required String newContent,
    required List<TextFormatRun> newFormatRuns,
    String? newTitle,
  }) {
    return copyWith(
      content: newContent,
      formatRuns: newFormatRuns,
      title: newTitle ?? title,
      updatedAt: DateTime.now(),
      wordCount: _countWords(newContent),
      characterCount: newContent.length,
    );
  }

  /// Toggle favorite status
  Letter toggleFavorite() => copyWith(
        isFavorite: !isFavorite,
        updatedAt: DateTime.now(),
      );

  /// Update preferences
  Letter updatePreferences(WritingPreferences newPreferences) => copyWith(
        preferences: newPreferences,
        updatedAt: DateTime.now(),
      );

  /// Update seal
  Letter updateSeal(LetterSeal newSeal) => copyWith(
        seal: newSeal,
        updatedAt: DateTime.now(),
      );

  /// Get plain text excerpt for preview (first 150 chars)
  String get excerpt {
    if (content.length <= 150) return content;
    return '${content.substring(0, 147)}...';
  }

  /// Get first line as title if title is empty
  String get effectiveTitle {
    if (title.isNotEmpty) return title;
    final firstLine = content.split('\n').first;
    return firstLine.isEmpty ? 'Untitled' : firstLine;
  }

  static int _countWords(String text) {
    if (text.trim().isEmpty) return 0;
    return text.trim().split(RegExp(r'\s+')).length;
  }
}
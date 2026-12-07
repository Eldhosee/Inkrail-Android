/// File-based letter data source with atomic writes and backup recovery.
///
/// Implements the storage layout from the roadmap:
/// - Letters/ directory with .json (current), .json.bak (backup), .trashinfo (deletion timestamp)
/// - Trash/ directory with deleted letters
/// - preferences.json for user preferences
/// - Atomic write via .tmp → rename
/// - Recovery: try current → try backup → "Damaged letter" UI

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:inkrail_android/domain/letter.dart';
import 'package:inkrail_android/domain/preferences.dart';
import 'package:path_provider/path_provider.dart';

/// Result of a datasource operation
sealed class DataSourceResult<T> {
  const DataSourceResult();
}

class DataSourceSuccess<T> extends DataSourceResult<T> {
  final T value;
  const DataSourceSuccess(this.value);
}

class DataSourceFailure<T> extends DataSourceResult<T> {
  final String message;
  final Object? error;
  final StackTrace? stackTrace;
  const DataSourceFailure(this.message, {this.error, this.stackTrace});
}

/// File-based letter data source
class FileLetterDatasource {
  static const String _lettersDirName = 'Letters';
  static const String _trashDirName = 'Trash';
  static const String _preferencesFileName = 'preferences.json';
  static const String _tempExtension = '.tmp';
  static const String _backupExtension = '.bak';
  static const String _trashInfoExtension = '.trashinfo';

  Directory? _baseDir;
  Directory? _lettersDir;
  Directory? _trashDir;

  /// Initialize the data source (creates directories if needed)
  Future<void> initialize() async {
    _baseDir = await getApplicationDocumentsDirectory();
    _lettersDir = Directory('${_baseDir!.path}/Inkrail/Library/$_lettersDirName');
    _trashDir = Directory('${_baseDir!.path}/Inkrail/Library/$_trashDirName');

    await _lettersDir!.create(recursive: true);
    await _trashDir!.create(recursive: true);
  }

  /// Get the letters directory path
  String get lettersPath => _lettersDir?.path ?? '';

  /// Get the trash directory path
  String get trashPath => _trashDir?.path ?? '';

  // ========== Letter Operations ==========

  /// Save a letter (atomic write with backup)
  Future<DataSourceResult<void>> saveLetter(Letter letter) async {
    try {
      await _ensureInitialized();

      final currentFile = File('${_lettersDir!.path}/${letter.id}.json');
      final backupFile = File('${_lettersDir!.path}/${letter.id}$_backupExtension');
      final tempFile = File('${_lettersDir!.path}/${letter.id}$_tempExtension');

      // Write to temp file first
      final json = _letterToJson(letter);
      await tempFile.writeAsString(json, flush: true, mode: FileMode.writeOnly);

      // If current exists, move it to backup
      if (await currentFile.exists()) {
        await currentFile.rename(backupFile.path);
      }

      // Atomic rename temp → current
      await tempFile.rename(currentFile.path);

      return const DataSourceSuccess<void>(null);
    } catch (e, st) {
      return DataSourceFailure<void>('Failed to save letter', error: e, stackTrace: st);
    }
  }

  /// Load a letter by ID (with backup recovery)
  Future<DataSourceResult<Letter>> loadLetter(String id) async {
    try {
      await _ensureInitialized();

      final currentFile = File('${_lettersDir!.path}/$id.json');
      final backupFile = File('${_lettersDir!.path}/$id$_backupExtension');

      // Try current file first
      Letter? letter;
      if (await currentFile.exists()) {
        try {
          final json = await currentFile.readAsString();
          letter = _letterFromJson(json);
        } catch (e) {
          // Current corrupt, try backup
          if (await backupFile.exists()) {
            try {
              final json = await backupFile.readAsString();
              letter = _letterFromJson(json);
            } catch (_) {
              // Both corrupt
            }
          }
        }
      } else if (await backupFile.exists()) {
        // No current, try backup
        try {
          final json = await backupFile.readAsString();
          letter = _letterFromJson(json);
        } catch (_) {
          // Backup corrupt
        }
      }

      if (letter != null) {
        return DataSourceSuccess<Letter>(letter);
      } else {
        return const DataSourceFailure<Letter>('Letter not found or corrupted');
      }
    } catch (e, st) {
      return DataSourceFailure<Letter>('Failed to load letter', error: e, stackTrace: st);
    }
  }

  /// Delete a letter (move to trash with timestamp)
  Future<DataSourceResult<void>> deleteLetter(String id) async {
    try {
      await _ensureInitialized();

      final currentFile = File('${_lettersDir!.path}/$id.json');
      final backupFile = File('${_lettersDir!.path}/$id$_backupExtension');
      final trashFile = File('${_trashDir!.path}/$id.json');
      final trashInfoFile = File('${_trashDir!.path}/$id$_trashInfoExtension');
      final lettersTrashInfo = File('${_lettersDir!.path}/$id$_trashInfoExtension');

      // Create trash info with deletion timestamp
      final trashInfo = {
        'id': id,
        'deletedAt': DateTime.now().toIso8601String(),
      };
      await trashInfoFile.writeAsString(jsonEncode(trashInfo));

      // Move current to trash if exists
      if (await currentFile.exists()) {
        await currentFile.rename(trashFile.path);
      }

      // Move backup to trash if exists (optional, for recovery)
      if (await backupFile.exists()) {
        await backupFile.delete();
      }

      // Write trash info in letters dir (for quick listing)
      await lettersTrashInfo.writeAsString(jsonEncode(trashInfo));

      return const DataSourceSuccess<void>(null);
    } catch (e, st) {
      return DataSourceFailure<void>('Failed to delete letter', error: e, stackTrace: st);
    }
  }

  /// Restore a letter from trash
  Future<DataSourceResult<Letter>> restoreLetter(String id) async {
    try {
      await _ensureInitialized();

      final trashFile = File('${_trashDir!.path}/$id.json');
      final trashInfoFile = File('${_trashDir!.path}/$id$_trashInfoExtension');
      final lettersTrashInfo = File('${_lettersDir!.path}/$id$_trashInfoExtension');

      if (!await trashFile.exists()) {
        return const DataSourceFailure<Letter>('Letter not in trash');
      }

      // Load letter from trash
      final json = await trashFile.readAsString();
      final letter = _letterFromJson(json);

      // Move back to letters directory
      final currentFile = File('${_lettersDir!.path}/$id.json');
      await trashFile.rename(currentFile.path);

      // Remove trash info files
      await trashInfoFile.delete();
      await lettersTrashInfo.delete();

      return DataSourceSuccess<Letter>(letter);
    } catch (e, st) {
      return DataSourceFailure<Letter>('Failed to restore letter', error: e, stackTrace: st);
    }
  }

  /// List all letters (non-trashed)
  Future<DataSourceResult<List<Letter>>> listLetters() async {
    try {
      await _ensureInitialized();

      final letters = <Letter>[];
      final trashInfoFiles = _lettersDir!
          .listSync()
          .where((f) => f.path.endsWith(_trashInfoExtension))
          .cast<File>()
          .toSet();

      final jsonFiles = _lettersDir!
          .listSync()
          .where((f) => f.path.endsWith('.json') && !f.path.endsWith(_backupExtension))
          .cast<File>();

      for (final file in jsonFiles) {
        // Skip if has trash info (soft deleted)
        final trashInfoPath = '${file.path}$_trashInfoExtension';
        if (trashInfoFiles.any((f) => f.path == trashInfoPath)) {
          continue;
        }

        try {
          final json = await file.readAsString();
          final letter = _letterFromJson(json);
          letters.add(letter);
        } catch (e) {
          // Skip corrupt files, could log here
          continue;
        }
      }

      // Sort by updatedAt descending (newest first)
      letters.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

      return DataSourceSuccess<List<Letter>>(letters);
    } catch (e, st) {
      return DataSourceFailure<List<Letter>>('Failed to list letters', error: e, stackTrace: st);
    }
  }

  /// List trashed letters
  Future<DataSourceResult<List<Letter>>> listTrashedLetters() async {
    try {
      await _ensureInitialized();

      final letters = <Letter>[];
      final jsonFiles = _trashDir!
          .listSync()
          .where((f) => f.path.endsWith('.json'))
          .cast<File>();

      for (final file in jsonFiles) {
        try {
          final json = await file.readAsString();
          final letter = _letterFromJson(json);
          letters.add(letter);
        } catch (e) {
          continue;
        }
      }

      // Sort by deletion time (newest first) - read from trashinfo
      final deletionTimes = <String, DateTime>{};
      for (final letter in letters) {
        final infoFile = File('${_trashDir!.path}/${letter.id}$_trashInfoExtension');
        if (await infoFile.exists()) {
          try {
            final json = await infoFile.readAsString();
            final data = jsonDecode(json) as Map<String, dynamic>;
            deletionTimes[letter.id] = DateTime.parse(data['deletedAt'] as String);
          } catch (_) {
            // Ignore parse errors
          }
        }
      }
      letters.sort((a, b) {
        final aTime = deletionTimes[a.id];
        final bTime = deletionTimes[b.id];
        if (aTime == null && bTime == null) return 0;
        if (aTime == null) return 1;
        if (bTime == null) return -1;
        return bTime.compareTo(aTime);
      });

      return DataSourceSuccess<List<Letter>>(letters);
    } catch (e, st) {
      return DataSourceFailure<List<Letter>>('Failed to list trashed letters', error: e, stackTrace: st);
    }
  }

  /// Permanently delete a letter from trash (30-day cleanup)
  Future<DataSourceResult<void>> permanentlyDeleteLetter(String id) async {
    try {
      await _ensureInitialized();

      final trashFile = File('${_trashDir!.path}/$id.json');
      final trashInfoFile = File('${_trashDir!.path}/$id$_trashInfoExtension');
      final lettersTrashInfo = File('${_lettersDir!.path}/$id$_trashInfoExtension');

      await trashFile.delete();
      await trashInfoFile.delete();
      await lettersTrashInfo.delete();

      return const DataSourceSuccess<void>(null);
    } catch (e, st) {
      return DataSourceFailure<void>('Failed to permanently delete letter', error: e, stackTrace: st);
    }
  }

  /// Clean up trash older than 30 days
  Future<DataSourceResult<int>> cleanupTrash() async {
    try {
      await _ensureInitialized();

      int deletedCount = 0;
      final cutoff = DateTime.now().subtract(const Duration(days: 30));
      final trashInfoFiles = _trashDir!
          .listSync()
          .where((f) => f.path.endsWith(_trashInfoExtension))
          .cast<File>();

      for (final infoFile in trashInfoFiles) {
        try {
          final json = await infoFile.readAsString();
          final data = jsonDecode(json) as Map<String, dynamic>;
          final deletedAt = DateTime.parse(data['deletedAt'] as String);
          if (deletedAt.isBefore(cutoff)) {
            final id = data['id'] as String;
            await permanentlyDeleteLetter(id);
            deletedCount++;
          }
        } catch (_) {
          continue;
        }
      }

      return DataSourceSuccess<int>(deletedCount);
    } catch (e, st) {
      return DataSourceFailure<int>('Failed to cleanup trash', error: e, stackTrace: st);
    }
  }

  // ========== Preferences Operations ==========

  /// Save preferences
  Future<DataSourceResult<void>> savePreferences(WritingPreferences preferences) async {
    try {
      await _ensureInitialized();

      final prefsFile = File('${_baseDir!.path}/Inkrail/Library/$_preferencesFileName');
      final tempFile = File('${prefsFile.path}$_tempExtension');

      final json = _preferencesToJson(preferences);
      await tempFile.writeAsString(json, flush: true, mode: FileMode.writeOnly);
      await tempFile.rename(prefsFile.path);

      return const DataSourceSuccess<void>(null);
    } catch (e, st) {
      return DataSourceFailure<void>('Failed to save preferences', error: e, stackTrace: st);
    }
  }

  /// Load preferences (with defaults fallback)
  Future<DataSourceResult<WritingPreferences>> loadPreferences() async {
    try {
      await _ensureInitialized();

      final prefsFile = File('${_baseDir!.path}/Inkrail/Library/$_preferencesFileName');

      if (await prefsFile.exists()) {
        final json = await prefsFile.readAsString();
        final prefs = _preferencesFromJson(json);
        return DataSourceSuccess<WritingPreferences>(prefs);
      } else {
        return DataSourceSuccess<WritingPreferences>(WritingPreferences.defaults);
      }
    } catch (e, st) {
      return DataSourceFailure<WritingPreferences>('Failed to load preferences', error: e, stackTrace: st);
    }
  }

  // ========== Private Helpers ==========

  Future<void> _ensureInitialized() async {
    if (_baseDir == null) {
      await initialize();
    }
  }

  String _letterToJson(Letter letter) {
    final map = letter.toJson();
    // Ensure DateTime fields are serialized as ISO8601 strings
    map['createdAt'] = letter.createdAt.toIso8601String();
    map['updatedAt'] = letter.updatedAt.toIso8601String();
    // Seal and preferences are already handled by their toJson
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  Letter _letterFromJson(String json) {
    final map = jsonDecode(json) as Map<String, dynamic>;
    // Parse DateTime fields
    map['createdAt'] = DateTime.parse(map['createdAt'] as String);
    map['updatedAt'] = DateTime.parse(map['updatedAt'] as String);
    // Seal and preferences are already handled by fromJson
    return Letter.fromJson(map);
  }

  String _preferencesToJson(WritingPreferences prefs) {
    return const JsonEncoder.withIndent('  ').convert(prefs.toJson());
  }

  WritingPreferences _preferencesFromJson(String json) {
    final map = jsonDecode(json) as Map<String, dynamic>;
    return WritingPreferences.fromJson(map);
  }
}
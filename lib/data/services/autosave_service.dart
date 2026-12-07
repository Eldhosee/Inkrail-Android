/// Autosave service with debounced + periodic saves, error handling, and manual retry.
///
/// Strategy:
/// - Debounced save: 450ms after last change (catches rapid typing)
/// - Periodic save: every 2s as safety net (catches debounce edge cases)
/// - Error banner: UI notified via stream; manual retry available
/// - Only saves when content actually changed (dirty tracking)

import 'dart:async';

import 'package:inkrail_android/data/datasources/file_letter_datasource.dart';
import 'package:inkrail_android/domain/letter.dart';
import 'package:inkrail_android/domain/text_format.dart';
import 'package:inkrail_android/presentation/widgets/editor/inkrail_text_controller.dart';

/// Autosave status for UI
enum AutosaveStatus {
  idle,
  saving,
  saved,
  error,
}

/// Result of an autosave attempt
sealed class AutosaveResult {
  const AutosaveResult();
}

class AutosaveSuccess extends AutosaveResult {
  final DateTime savedAt;
  const AutosaveSuccess(this.savedAt);
}

class AutosaveFailure extends AutosaveResult {
  final String message;
  final Object? error;
  final StackTrace? stackTrace;
  const AutosaveFailure(this.message, {this.error, this.stackTrace});
}

/// Autosave service managing debounced + periodic saves
class AutosaveService {
  // Timing constants
  static const Duration _debounceDelay = Duration(milliseconds: 450);
  static const Duration _periodicInterval = Duration(seconds: 2);

  final FileLetterDatasource _datasource;
  final StreamController<AutosaveStatus> _statusController =
      StreamController<AutosaveStatus>.broadcast();
  final StreamController<AutosaveResult> _resultController =
      StreamController<AutosaveResult>.broadcast();

  Timer? _debounceTimer;
  Timer? _periodicTimer;
  Letter? _currentLetter;
  String? _lastSavedContent;
  List<TextFormatRun>? _lastSavedRuns;
  bool _isDisposed = false;
  bool _hasUnsavedChanges = false;
  AutosaveFailure? _lastError;

  AutosaveService(this._datasource);

  /// Stream of autosave status changes (for UI banner)
  Stream<AutosaveStatus> get statusStream => _statusController.stream;

  /// Stream of autosave results (for detailed error handling)
  Stream<AutosaveResult> get resultStream => _resultController.stream;

  /// Current autosave status
  AutosaveStatus get currentStatus {
    if (_lastError != null) return AutosaveStatus.error;
    if (_hasUnsavedChanges) return AutosaveStatus.saving;
    return AutosaveStatus.saved;
  }

  /// Whether there are unsaved changes
  bool get hasUnsavedChanges => _hasUnsavedChanges;

  /// Last error if any
  AutosaveFailure? get lastError => _lastError;

  /// Start autosave for a letter
  void start(Letter letter) {
    if (_isDisposed) return;

    _currentLetter = letter;
    _lastSavedContent = letter.content;
    _lastSavedRuns = List.from(letter.formatRuns);
    _hasUnsavedChanges = false;
    _lastError = null;

    // Start periodic timer
    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(_periodicInterval, (_) {
      if (!_isDisposed && _hasUnsavedChanges) {
        _save();
      }
    });

    // Notify initial status
    _statusController.add(AutosaveStatus.idle);
  }

  /// Mark content as changed (call from editor on text/format change)
  void markDirty({required String content, required List<TextFormatRun> runs}) {
    if (_isDisposed || _currentLetter == null) return;

    final contentChanged = content != _lastSavedContent;
    final runsChanged = !_runsEqual(runs, _lastSavedRuns ?? []);

    if (contentChanged || runsChanged) {
      _hasUnsavedChanges = true;
      _debounceTimer?.cancel();
      _debounceTimer = Timer(_debounceDelay, () {
        if (!_isDisposed) _save();
      });
      _statusController.add(AutosaveStatus.saving);
    }
  }

  /// Force immediate save (manual retry or app pause)
  Future<AutosaveResult> forceSave() async {
    if (_currentLetter == null) {
      return const AutosaveFailure('No letter loaded');
    }
    return await _save();
  }

  /// Stop autosave (call when closing letter)
  Future<void> stop() async {
    _debounceTimer?.cancel();
    _periodicTimer?.cancel();

    // Final save if dirty
    if (_hasUnsavedChanges && _currentLetter != null) {
      await _save();
    }

    _currentLetter = null;
    _lastSavedContent = null;
    _lastSavedRuns = null;
    _hasUnsavedChanges = false;
    _statusController.add(AutosaveStatus.idle);
  }

  /// Dispose service
  void dispose() {
    _isDisposed = true;
    _debounceTimer?.cancel();
    _periodicTimer?.cancel();
    _statusController.close();
    _resultController.close();
  }

  /// Internal save implementation
  Future<AutosaveResult> _save() async {
    if (_currentLetter == null) {
      return const AutosaveFailure('No letter loaded');
    }

    // Create updated letter with current timestamp
    final updatedLetter = _currentLetter!.updateContent(
      newContent: _currentLetter!.content,
      newFormatRuns: _currentLetter!.formatRuns,
    );

    final result = await _datasource.saveLetter(updatedLetter);

    switch (result) {
      case DataSourceSuccess():
        _hasUnsavedChanges = false;
        _lastSavedContent = _currentLetter!.content;
        _lastSavedRuns = List.from(_currentLetter!.formatRuns);
        _lastError = null;
        final savedAt = DateTime.now();
        _statusController.add(AutosaveStatus.saved);
        _resultController.add(AutosaveSuccess(savedAt));
        // Brief delay then back to idle
        await Future.delayed(const Duration(milliseconds: 500));
        if (!_isDisposed && !_hasUnsavedChanges) {
          _statusController.add(AutosaveStatus.idle);
        }
        return AutosaveSuccess(savedAt);

      case DataSourceFailure():
        _lastError = AutosaveFailure(result.message, error: result.error, stackTrace: result.stackTrace);
        _statusController.add(AutosaveStatus.error);
        _resultController.add(_lastError!);
        return _lastError!;
    }
  }

  /// Compare two run lists for equality
  bool _runsEqual(List<TextFormatRun> a, List<TextFormatRun> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].location != b[i].location ||
          a[i].length != b[i].length ||
          a[i].emphasis != b[i].emphasis) {
        return false;
      }
    }
    return true;
  }
}

/// Extension to make it easier to use with InkrailTextController
extension AutosaveServiceControllerExtension on AutosaveService {
  /// Connect to an InkrailTextController for automatic dirty tracking
  void connectToController(InkrailTextController controller) {
    // This would be called from the UI layer
    // The controller should call markDirty on changes
  }
}
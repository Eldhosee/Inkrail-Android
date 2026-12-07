/// Inkrail custom text editing controller.
///
/// Owns the text content, formatting runs, and TextSpan tree as single source of truth.
/// Extends TextEditingController to integrate with Flutter's editing system.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:inkrail_android/core/text_format.dart';

/// Undo/redo stack entry
class _HistoryEntry {
  final String text;
  final List<TextFormatRun> runs;
  final TextSelection selection;
  final TextRange composing;

  const _HistoryEntry({
    required this.text,
    required this.runs,
    required this.selection,
    required this.composing,
  });
}

/// InkrailTextController - custom rich text editing controller
///
/// Manages:
/// - Plain text content (UTF-16 code units)
/// - Formatting runs (TextFormatRun with UTF-16 offsets)
/// - TextSpan tree for rendering
/// - Undo/redo history
/// - Markdown shortcut expansion
/// - Carriage-follows-cursor position
class InkrailTextController extends TextEditingController {
  // Formatting runs sorted by location
  List<TextFormatRun> _runs = [];

  // Undo/redo stacks
  final List<_HistoryEntry> _undoStack = [];
  final List<_HistoryEntry> _redoStack = [];

  // Maximum history size
  static const int _maxHistorySize = 100;

  // Carriage position (follows cursor)
  int _carriageOffset = 0;

  // Whether we're in an IME composition
  bool _isComposing = false;

  // Debounce timer for markdown shortcut detection
  Timer? _markdownDebounce;

  // Callback for carriage position changes
  VoidCallback? onCarriageChanged;

  // Callback for text/formatting changes
  VoidCallback? onContentChanged;

  // Track last selection to detect changes
  TextSelection? _lastSelection;

  InkrailTextController({super.text}) {
    _initializeFromText(text);
    addListener(_onControllerValueChanged);
  }

  @override
  set value(TextEditingValue newValue) {
    // Check if selection changed
    if (_lastSelection != null && _lastSelection != newValue.selection) {
      _carriageOffset = newValue.selection.start;
      onCarriageChanged?.call();
    }
    _lastSelection = newValue.selection;
    super.value = newValue;
  }

  void _onControllerValueChanged() {
    _checkComposition(value);
    if (!_isComposing) {
      _onTextChanged();
    }
  }

  /// Initialize runs from plain text (no formatting)
  void _initializeFromText(String text) {
    _runs = [
      TextFormatRun(
        location: 0,
        length: text.length,
        emphasis: TextEmphasis.none,
      ),
    ];
    _carriageOffset = text.length;
    // Set initial selection to valid collapsed position
    value = value.copyWith(selection: TextSelection.collapsed(offset: text.length));
    _pushHistory();
  }

  /// Current formatting runs
  List<TextFormatRun> get runs => List.unmodifiable(_runs);

  /// Current carriage offset (UTF-16 code units)
  int get carriageOffset => _carriageOffset;

  /// Whether there's an active IME composition
  bool get isComposing => _isComposing;

  /// Get emphasis at a specific UTF-16 offset
  TextEmphasis emphasisAt(int offset) {
    for (final run in _runs) {
      if (offset >= run.location && offset < run.end) {
        return run.emphasis;
      }
    }
    return TextEmphasis.none;
  }

  /// Get emphasis for a selection range
  TextEmphasis emphasisForSelection(TextSelection selection) {
    if (selection.isCollapsed) {
      return emphasisAt(selection.start);
    }

    TextEmphasis combined = TextEmphasis.none;
    bool first = true;

    for (final run in _runs) {
      if (run.end <= selection.start) continue;
      if (run.location >= selection.end) break;

      if (first) {
        combined = run.emphasis;
        first = false;
      } else {
        combined = combined.intersection(run.emphasis) as TextEmphasis;
      }
    }

    return combined;
  }

  /// Build TextSpan tree for rendering
  List<TextSpan> buildTextSpans(TextStyle baseStyle) {
    if (text.isEmpty) {
      return [TextSpan(text: '', style: baseStyle)];
    }

    final spans = <TextSpan>[];
    int currentOffset = 0;

    for (final run in _runs) {
      // Add unformatted gap if any
      if (run.location > currentOffset) {
        spans.add(TextSpan(
          text: text.substring(currentOffset, run.location),
          style: baseStyle,
        ));
      }

      // Add formatted run
      final runText = text.substring(run.location, run.end);
      spans.add(TextSpan(
        text: runText,
        style: baseStyle.merge(_textStyleFromEmphasis(run.emphasis)),
      ));

      currentOffset = run.end;
    }

    // Add trailing unformatted text
    if (currentOffset < text.length) {
      spans.add(TextSpan(
        text: text.substring(currentOffset),
        style: baseStyle,
      ));
    }

    return spans;
  }

  TextStyle _textStyleFromEmphasis(TextEmphasis emphasis) {
    return TextStyle(
      fontWeight: emphasis.fontWeight,
      fontStyle: emphasis.fontStyle,
      decoration: emphasis.textDecoration,
      decorationStyle: emphasis.textDecorationStyle,
      fontFamily: emphasis.isCode ? 'monospace' : null,
    );
  }

  /// Apply emphasis to current selection or next typed character
  void applyEmphasis(TextEmphasis emphasis, {bool toggle = true}) {
    final selection = this.selection;
    if (selection.isCollapsed) {
      // Apply to next typed character - store as pending (no history push)
      _applyEmphasisToOffset(selection.start, emphasis, toggle: toggle);
      _notifyContentChanged();
    } else {
      // Apply to selection range - this is a user action
      _applyEmphasisToRange(selection.start, selection.end, emphasis, toggle: toggle);
      _pushHistory();
      _notifyContentChanged();
    }
  }

  void _applyEmphasisToOffset(int offset, TextEmphasis emphasis, {bool toggle = true}) {
    // Find or create run at offset
    for (int i = 0; i < _runs.length; i++) {
      final run = _runs[i];
      if (offset >= run.location && offset <= run.end) {
        final TextEmphasis newEmphasis = toggle
          ? run.emphasis.toggle(emphasis)
          : run.emphasis.insert(emphasis);

        if (newEmphasis == run.emphasis) return;

        if (offset == run.location && offset == run.end) {
          // Zero-length run - just update emphasis
          _runs[i] = run.copyWith(emphasis: newEmphasis);
        } else if (offset == run.location) {
          // At start of run - split: new zero-length run at start with new emphasis
          _runs[i] = run.copyWith(emphasis: newEmphasis);
          // Insert zero-length run before if needed for pending emphasis
          _runs.insert(i, TextFormatRun(location: offset, length: 0, emphasis: newEmphasis));
        } else if (offset == run.end) {
          // At end of run - create zero-length run at this position for next character
          _runs.insert(i + 1, TextFormatRun(location: offset, length: 0, emphasis: newEmphasis));
        } else {
          // Split in middle
          final before = TextFormatRun(
            location: run.location,
            length: offset - run.location,
            emphasis: run.emphasis,
          );
          final after = TextFormatRun(
            location: offset,
            length: run.end - offset,
            emphasis: newEmphasis,
          );
          _runs.replaceRange(i, i + 1, [before, after]);
        }
        _mergeAdjacentRuns();
        return;
      }
    }

    // Offset beyond all runs - add new zero-length run
    _runs.add(TextFormatRun(
      location: offset,
      length: 0,
      emphasis: emphasis,
    ));
  }

  void _applyEmphasisToRange(int start, int end, TextEmphasis emphasis, {bool toggle = true}) {
    if (start >= end) return;

    final newRuns = <TextFormatRun>[];

    // Add runs before the range
    for (final run in _runs) {
      if (run.end <= start) {
        newRuns.add(run);
      } else {
        break;
      }
    }

    // Process the range [start, end)
    int rangePos = start;
    for (final run in _runs) {
      if (run.location >= end) break;
      if (run.end <= start) continue;

      // Gap before this run within the range
      if (rangePos < run.location) {
        newRuns.add(TextFormatRun(
          location: rangePos,
          length: (run.location < end ? run.location : end) - rangePos,
          emphasis: emphasis,
        ));
        rangePos = run.location;
      }

      // Part of run before range start
      if (run.location < start) {
        newRuns.add(TextFormatRun(
          location: run.location,
          length: start - run.location,
          emphasis: run.emphasis,
        ));
      }

      // Overlapping part
      final overlapStart = run.location.clamp(start, end);
      final overlapEnd = run.end.clamp(start, end);
      if (overlapStart < overlapEnd) {
        final TextEmphasis newEmphasis = toggle
          ? run.emphasis.toggle(emphasis)
          : run.emphasis.insert(emphasis);
        newRuns.add(TextFormatRun(
          location: overlapStart,
          length: overlapEnd - overlapStart,
          emphasis: newEmphasis,
        ));
        rangePos = overlapEnd;
      }

      // Part of run after range end
      if (run.end > end) {
        newRuns.add(TextFormatRun(
          location: end,
          length: run.end - end,
          emphasis: run.emphasis,
        ));
      }
    }

    // Fill remaining gap in range
    if (rangePos < end) {
      newRuns.add(TextFormatRun(
        location: rangePos,
        length: end - rangePos,
        emphasis: emphasis,
      ));
    }

    // Add runs after the range
    for (final run in _runs) {
      if (run.location >= end) {
        newRuns.add(run);
      }
    }

    _runs = newRuns;
    _mergeAdjacentRuns();
  }

  /// Merge adjacent runs with same emphasis
  void _mergeAdjacentRuns() {
    if (_runs.length <= 1) return;

    final merged = <TextFormatRun>[];
    var current = _runs[0];

    for (int i = 1; i < _runs.length; i++) {
      final next = _runs[i];
      if (current.end == next.location && current.emphasis == next.emphasis) {
        current = current.copyWith(length: current.length + next.length);
      } else {
        merged.add(current);
        current = next;
      }
    }
    merged.add(current);
    _runs = merged;
  }

  /// Handle text changes from TextEditingController
  void _onTextChanged() {
    if (_isComposing) return;

    final newText = text;
    final oldText = _lastKnownText ?? '';
    _lastKnownText = newText;

    if (newText == oldText) return;

    // Calculate diff and adjust runs
    _adjustRunsForTextChange(oldText, newText);

    // Check for markdown shortcuts
    _checkMarkdownShortcuts(newText);

    // Update carriage position
    _carriageOffset = selection.start;
    onCarriageChanged?.call();

    _pushHistory();
    _notifyContentChanged();
  }

  String? _lastKnownText;

  /// Adjust formatting runs after text insertion/deletion
  void _adjustRunsForTextChange(String oldText, String newText) {
    // Find common prefix
    int prefixLen = 0;
    while (prefixLen < oldText.length &&
           prefixLen < newText.length &&
           oldText.codeUnitAt(prefixLen) == newText.codeUnitAt(prefixLen)) {
      prefixLen++;
    }

    // Find common suffix (not overlapping prefix)
    int oldSuffixStart = oldText.length;
    int newSuffixStart = newText.length;
    while (oldSuffixStart > prefixLen &&
           newSuffixStart > prefixLen &&
           oldText.codeUnitAt(oldSuffixStart - 1) == newText.codeUnitAt(newSuffixStart - 1)) {
      oldSuffixStart--;
      newSuffixStart--;
    }

    final deletedLength = oldSuffixStart - prefixLen;
    final insertedLength = newSuffixStart - prefixLen;
    final delta = insertedLength - deletedLength;

    if (delta == 0 && deletedLength == 0) return;

    // Check for zero-length run at insertion point (pending emphasis)
    TextEmphasis? pendingEmphasis;
    for (final run in _runs) {
      if (run.location == prefixLen && run.length == 0 && run.emphasis != TextEmphasis.none) {
        pendingEmphasis = run.emphasis;
        break;
      }
    }

    // Adjust runs after the change position
    final newRuns = <TextFormatRun>[];
    for (final run in _runs) {
      if (run.end <= prefixLen) {
        // Before change - keep as is
        newRuns.add(run);
      } else if (run.location >= oldSuffixStart) {
        // After deleted region - shift by delta
        newRuns.add(run.copyWith(location: run.location + delta));
      } else {
        // Overlaps change region - split and adjust
        if (run.location < prefixLen) {
          newRuns.add(TextFormatRun(
            location: run.location,
            length: prefixLen - run.location,
            emphasis: run.emphasis,
          ));
        }

        if (run.end > oldSuffixStart) {
          final newLocation = prefixLen + insertedLength;
          final newLength = run.end - oldSuffixStart;
          newRuns.add(TextFormatRun(
            location: newLocation,
            length: newLength,
            emphasis: run.emphasis,
          ));
        }
        // Middle portion is deleted - drop it
      }
    }

    _runs = newRuns;
    _mergeAdjacentRuns();

    // If text was inserted at prefixLen, apply pending emphasis or selection emphasis to new text
    if (insertedLength > 0) {
      TextEmphasis emphasisToApply = pendingEmphasis ?? emphasisForSelection(selection);
      if (emphasisToApply != TextEmphasis.none) {
        _applyEmphasisToRange(prefixLen, prefixLen + insertedLength, emphasisToApply, toggle: false);
      }
    }
  }

  /// Check for markdown shortcuts and expand them
  void _checkMarkdownShortcuts(String newText) {
    _markdownDebounce?.cancel();
    _markdownDebounce = Timer(const Duration(milliseconds: 16), () {
      _expandMarkdownShortcuts();
    });
  }

  /// Flush any pending markdown expansions (for testing)
  void flushMarkdownExpansions() {
    _markdownDebounce?.cancel();
    _expandMarkdownShortcuts();
  }

  void _expandMarkdownShortcuts() {
    // Markdown patterns: **bold**, *italic*, ~~strike~~, `code`
    final patterns = [
      (RegExp(r'\*\*(.+?)\*\*'), TextEmphasis.bold),
      (RegExp(r'__(.+?)__'), TextEmphasis.bold),
      (RegExp(r'\*(.+?)\*'), TextEmphasis.italic),
      (RegExp(r'_(.+?)_'), TextEmphasis.italic),
      (RegExp(r'~~(.+?)~~'), TextEmphasis.strikethrough),
      (RegExp(r'`(.+?)`'), TextEmphasis.code),
    ];

    for (final (pattern, emphasis) in patterns) {
      final matches = pattern.allMatches(text).toList();
      for (final match in matches.reversed) {
        // Get content from capture group 1
        final content = match.group(1)!;
        final markerStart = match.start;
        final markerEnd = match.end;

        // Remove markdown markers
        final before = text.substring(0, markerStart);
        final after = text.substring(markerEnd);
        final newText = before + content + after;

        // In the new text, content starts at before.length = markerStart
        final newContentStart = markerStart;
        final newContentEnd = markerStart + content.length;

        // Save old text and selection for run/selection adjustment
        final oldText = text;
        final oldSelectionStart = selection.start;
        final oldSelectionEnd = selection.end;

        // Update text and adjust runs for the change (removing markers)
        _lastKnownText = oldText;
        value = value.copyWith(text: newText);
        text = newText;

        // Adjust runs for the marker removal (this keeps runs in sync with text)
        _adjustRunsForTextChange(oldText, newText);

        // Apply emphasis to content in the new text
        _applyEmphasisToRange(newContentStart, newContentEnd, emphasis, toggle: false);

        // Adjust selection if needed - use saved old selection since current selection may be invalid
        final oldSelection = TextSelection(
          baseOffset: oldSelectionStart,
          extentOffset: oldSelectionEnd,
          affinity: selection.affinity,
          isDirectional: selection.isDirectional,
        );
        final newSelection = _adjustSelectionAfterMarkdownExpansion(
          oldSelection, markerStart, markerEnd, newContentStart, newContentEnd);
        value = value.copyWith(selection: newSelection);
      }
    }
    _mergeAdjacentRuns();
    _notifyContentChanged();
  }

  TextSelection _adjustSelectionAfterMarkdownExpansion(
      TextSelection sel, int markerStart, int markerEnd, int contentStart, int contentEnd) {
    // Characters removed = (markerEnd - markerStart) - content.length
    final contentLength = contentEnd - contentStart;
    final charsRemoved = (markerEnd - markerStart) - contentLength;

    if (sel.isCollapsed) {
      int newOffset = sel.start;
      if (sel.start > markerEnd) {
        // Selection after the match - shift back by removed characters
        newOffset -= charsRemoved;
      } else if (sel.start > contentEnd) {
        // Selection within the trailing markers - move to end of content
        newOffset = contentEnd;
      } else if (sel.start > markerStart) {
        // Selection within the leading markers or content - move to start of content
        newOffset = contentStart;
      }
      // else: selection before match - no change
      return TextSelection.collapsed(offset: newOffset.clamp(0, text.length));
    }
    // For non-collapsed selections, return as-is (could be enhanced later)
    return sel;
  }

  /// Handle paste from clipboard
  Future<void> handlePaste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) {
      // For now, insert as plain text
      // TODO: Handle rich text from HTML/RTF clipboard
      insertText(data!.text!);
    }
  }

  /// Insert text at current selection
  void insertText(String newText) {
    final selection = this.selection;
    // Handle invalid selection (e.g., when not attached to a text field)
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final newSelection = TextSelection.collapsed(offset: start + newText.length);

    final oldText = text;
    final newTextFull = text.replaceRange(start, end, newText);

    // Set _lastKnownText to OLD text so _onTextChanged can detect the change
    _lastKnownText = oldText;
    value = value.copyWith(
      text: newTextFull,
      selection: newSelection,
      composing: TextRange.empty,
    );

    // Manually trigger text change handling since we bypassed the listener
    if (!_isComposing) {
      _onTextChanged();
    }
  }

  /// Check and handle IME composition state
  void _checkComposition(TextEditingValue newValue) {
    final wasComposing = _isComposing;
    _isComposing = newValue.composing.isValid && !newValue.composing.isCollapsed;

    if (wasComposing && !_isComposing) {
      // Composition ended - commit
      _onTextChanged();
    }
  }

  /// Undo last change
  void undo() {
    if (_undoStack.length <= 1) return;

    final current = _undoStack.removeLast();
    _redoStack.add(current);

    final previous = _undoStack.last;
    _restoreState(previous);
  }

  /// Redo last undone change
  void redo() {
    if (_redoStack.isEmpty) return;

    final next = _redoStack.removeLast();
    _undoStack.add(next);
    _restoreState(next);
  }

  bool get canUndo => _undoStack.length > 1;
  bool get canRedo => _redoStack.isNotEmpty;

  void _pushHistory() {
    _undoStack.add(_HistoryEntry(
      text: text,
      runs: List.from(_runs),
      selection: selection,
      composing: value.composing,
    ));

    if (_undoStack.length > _maxHistorySize) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  void _restoreState(_HistoryEntry entry) {
    _lastKnownText = entry.text;
    _runs = List.from(entry.runs);
    _carriageOffset = entry.selection.start;

    // Use the base class value setter
    value = value.copyWith(
      text: entry.text,
      selection: entry.selection,
      composing: entry.composing,
    );

    onCarriageChanged?.call();
    _notifyContentChanged();
  }

  void _notifyContentChanged() {
    onContentChanged?.call();
  }

  @override
  void dispose() {
    _markdownDebounce?.cancel();
    removeListener(_onTextChanged);
    super.dispose();
  }
}
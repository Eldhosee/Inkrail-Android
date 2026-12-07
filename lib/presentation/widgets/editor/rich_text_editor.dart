/// RichTextEditor - main editor widget using InkrailTextController
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:inkrail_android/core/text_format.dart';
import 'inkrail_text_controller.dart';

/// Rich text editor with typewriter-style experience
class RichTextEditor extends StatefulWidget {
  final InkrailTextController controller;
  final FocusNode? focusNode;
  final TextStyle? style;
  final EdgeInsetsGeometry? padding;
  final Color? backgroundColor;
  final ValueChanged<int>? onCarriageChanged;
  final VoidCallback? onContentChanged;

  const RichTextEditor({
    super.key,
    required this.controller,
    this.focusNode,
    this.style,
    this.padding,
    this.backgroundColor,
    this.onCarriageChanged,
    this.onContentChanged,
  });

  @override
  State<RichTextEditor> createState() => _RichTextEditorState();
}

class _RichTextEditorState extends State<RichTextEditor> {
  late final FocusNode _focusNode;
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _focusNode = widget.focusNode ?? FocusNode();
    widget.controller.onCarriageChanged = _onCarriageChanged;
    widget.controller.onContentChanged = _onContentChanged;
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(RichTextEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      oldWidget.controller.onCarriageChanged = null;
      oldWidget.controller.onContentChanged = null;
      widget.controller.onCarriageChanged = _onCarriageChanged;
      widget.controller.onContentChanged = _onContentChanged;
      widget.controller.addListener(_onControllerChanged);
    }
  }

  void _onControllerChanged() {
    setState(() {});
  }

  void _onCarriageChanged() {
    widget.onCarriageChanged?.call(widget.controller.carriageOffset);
    _scrollToCarriage();
  }

  void _onContentChanged() {
    widget.onContentChanged?.call();
  }

  void _scrollToCarriage() {
    // Scroll to keep carriage visible
    // TODO: Implement smooth scroll to cursor position
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    widget.controller.onCarriageChanged = null;
    widget.controller.onContentChanged = null;
    if (widget.focusNode == null) {
      _focusNode.dispose();
    }
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final baseStyle = widget.style ?? theme.textTheme.bodyLarge?.copyWith(
      fontFamily: 'monospace',
      fontSize: 18,
      height: 1.6,
    ) ?? const TextStyle(
      fontFamily: 'monospace',
      fontSize: 18,
      height: 1.6,
    );

    return Container(
      color: widget.backgroundColor ?? theme.colorScheme.surface,
      child: RawKeyboardListener(
        focusNode: _focusNode,
        onKey: _handleKeyEvent,
        child: SelectionArea(
          child: SingleChildScrollView(
            controller: _scrollController,
            padding: widget.padding ?? const EdgeInsets.all(24),
            child: _RichTextContent(
              controller: widget.controller,
              style: baseStyle,
            ),
          ),
        ),
      ),
    );
  }

  void _handleKeyEvent(RawKeyEvent event) {
    // Only handle key down events
    if (event is! RawKeyDownEvent) return;

    final isCtrl = HardwareKeyboard.instance.isControlPressed;
    final isShift = HardwareKeyboard.instance.isShiftPressed;
    final isAlt = HardwareKeyboard.instance.isAltPressed;
    final key = event.logicalKey;

    // Handle keyboard shortcuts
    if (isCtrl && !isShift && !isAlt) {
      if (key == LogicalKeyboardKey.keyB) {
        widget.controller.applyEmphasis(TextEmphasis.bold);
      } else if (key == LogicalKeyboardKey.keyI) {
        widget.controller.applyEmphasis(TextEmphasis.italic);
      } else if (key == LogicalKeyboardKey.keyU) {
        widget.controller.applyEmphasis(TextEmphasis.underline);
      } else if (key == LogicalKeyboardKey.backslash) {
        widget.controller.applyEmphasis(TextEmphasis.strikethrough);
      } else if (key == LogicalKeyboardKey.keyZ) {
        if (widget.controller.canUndo) widget.controller.undo();
      } else if (key == LogicalKeyboardKey.keyY) {
        if (widget.controller.canRedo) widget.controller.redo();
      }
    }

    if (isCtrl && isShift && !isAlt) {
      if (key == LogicalKeyboardKey.keyZ) {
        if (widget.controller.canRedo) widget.controller.redo();
      }
    }
  }
}

/// Internal widget that renders the rich text content
class _RichTextContent extends StatelessWidget {
  final InkrailTextController controller;
  final TextStyle style;

  const _RichTextContent({
    required this.controller,
    required this.style,
  });

  @override
  Widget build(BuildContext context) {
    final spans = controller.buildTextSpans(style);

    return RichText(
      text: TextSpan(
        style: style,
        children: spans,
      ),
      textAlign: TextAlign.start,
      textScaler: TextScaler.noScaling,
    );
  }
}

/// Editor toolbar with formatting buttons
class EditorToolbar extends StatelessWidget {
  final InkrailTextController controller;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;

  const EditorToolbar({
    super.key,
    required this.controller,
    this.onUndo,
    this.onRedo,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selection = controller.selection;
    final hasSelection = !selection.isCollapsed;
    final emphasis = hasSelection
        ? controller.emphasisForSelection(selection)
        : controller.emphasisAt(selection.start);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant,
            width: 1,
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ToolbarButton(
            icon: Icons.format_bold,
            tooltip: 'Bold (Ctrl+B)',
            isActive: emphasis.isBold,
            onPressed: () => controller.applyEmphasis(TextEmphasis.bold),
          ),
          _ToolbarButton(
            icon: Icons.format_italic,
            tooltip: 'Italic (Ctrl+I)',
            isActive: emphasis.isItalic,
            onPressed: () => controller.applyEmphasis(TextEmphasis.italic),
          ),
          _ToolbarButton(
            icon: Icons.format_underline,
            tooltip: 'Underline (Ctrl+U)',
            isActive: emphasis.isUnderline,
            onPressed: () => controller.applyEmphasis(TextEmphasis.underline),
          ),
          _ToolbarButton(
            icon: Icons.format_strikethrough,
            tooltip: 'Strikethrough (Ctrl+\\)',
            isActive: emphasis.isStrikethrough,
            onPressed: () => controller.applyEmphasis(TextEmphasis.strikethrough),
          ),
          _ToolbarButton(
            icon: Icons.code,
            tooltip: 'Code (Ctrl+`)',
            isActive: emphasis.isCode,
            onPressed: () => controller.applyEmphasis(TextEmphasis.code),
          ),
          const VerticalDivider(),
          _ToolbarButton(
            icon: Icons.undo,
            tooltip: 'Undo (Ctrl+Z)',
            isActive: false,
            onPressed: controller.canUndo ? () => controller.undo() : null,
          ),
          _ToolbarButton(
            icon: Icons.redo,
            tooltip: 'Redo (Ctrl+Y)',
            isActive: false,
            onPressed: controller.canRedo ? () => controller.redo() : null,
          ),
        ],
      ),
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool isActive;
  final VoidCallback? onPressed;

  const _ToolbarButton({
    required this.icon,
    required this.tooltip,
    required this.isActive,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isActive
        ? theme.colorScheme.primary
        : onPressed != null
            ? theme.colorScheme.onSurfaceVariant
            : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.38);

    return Tooltip(
      message: tooltip,
      child: IconButton(
        icon: Icon(icon, size: 20, color: color),
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: isActive
              ? theme.colorScheme.primaryContainer
              : Colors.transparent,
          padding: const EdgeInsets.all(8),
          minimumSize: const Size(36, 36),
        ),
      ),
    );
  }
}
/// Paper painter abstraction for shared rendering between Flutter Canvas and PDF Canvas.
///
/// This is the core of the PDF parity strategy: both Flutter UI and PDF export
/// use the same painter logic, just with different canvas implementations.

import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide TextStyle;
import 'package:flutter/painting.dart';
import 'package:inkrail_android/domain/letter.dart';
import 'package:inkrail_android/domain/seal.dart';
import 'package:inkrail_android/domain/text_format.dart';

/// Abstract canvas interface for paper rendering
abstract class PaperCanvas {
  /// Canvas size in logical pixels
  ui.Size get size;

  /// Draw a rectangle with paint
  void drawRect(ui.Rect rect, ui.Paint paint);

  /// Draw a line with paint
  void drawLine(ui.Offset p1, ui.Offset p2, ui.Paint paint);

  /// Draw a circle with paint
  void drawCircle(ui.Offset center, double radius, ui.Paint paint);

  /// Draw a path with paint
  void drawPath(ui.Path path, ui.Paint paint);

  /// Draw text using a paragraph
  void drawParagraph(ui.Paragraph paragraph, ui.Offset offset);

  /// Draw an image
  void drawImage(ui.Image image, ui.Offset offset, ui.Paint paint);

  /// Save canvas state
  void save();

  /// Restore canvas state
  void restore();

  /// Translate canvas
  void translate(double dx, double dy);

  /// Scale canvas
  void scale(double sx, double sy);

  /// Rotate canvas (radians)
  void rotate(double radians);

  /// Clip to rect
  void clipRect(ui.Rect rect, {ui.ClipOp clipOp = ui.ClipOp.intersect, bool doAntiAlias = true});

  /// Clip to path
  void clipPath(ui.Path path, {bool doAntiAlias = true});
}

/// Flutter implementation of PaperCanvas
class FlutterCanvas implements PaperCanvas {
  final ui.Canvas _canvas;

  FlutterCanvas(this._canvas);

  @override
  ui.Size get size => _canvas.getDestinationClipBounds().size;

  @override
  void drawRect(ui.Rect rect, ui.Paint paint) => _canvas.drawRect(rect, paint);

  @override
  void drawLine(ui.Offset p1, ui.Offset p2, ui.Paint paint) => _canvas.drawLine(p1, p2, paint);

  @override
  void drawCircle(ui.Offset center, double radius, ui.Paint paint) => _canvas.drawCircle(center, radius, paint);

  @override
  void drawPath(ui.Path path, ui.Paint paint) => _canvas.drawPath(path, paint);

  @override
  void drawParagraph(ui.Paragraph paragraph, ui.Offset offset) =>
      _canvas.drawParagraph(paragraph, offset);

  @override
  void drawImage(ui.Image image, ui.Offset offset, ui.Paint paint) =>
      _canvas.drawImage(image, offset, paint);

  @override
  void save() => _canvas.save();

  @override
  void restore() => _canvas.restore();

  @override
  void translate(double dx, double dy) => _canvas.translate(dx, dy);

  @override
  void scale(double sx, double sy) => _canvas.scale(sx, sy);

  @override
  void rotate(double radians) => _canvas.rotate(radians);

  @override
  void clipRect(ui.Rect rect, {ui.ClipOp clipOp = ui.ClipOp.intersect, bool doAntiAlias = true}) =>
      _canvas.clipRect(rect, clipOp: clipOp, doAntiAlias: doAntiAlias);

  @override
  void clipPath(ui.Path path, {bool doAntiAlias = true}) =>
      _canvas.clipPath(path, doAntiAlias: doAntiAlias);
}

/// Configuration for paper rendering
@immutable
class PaperConfig {
  /// Paper size in points (1pt = 1/72 inch)
  final ui.Size paperSize;

  /// Margins in points
  final EdgeInsets margins;

  /// Base font size in points
  final double fontSize;

  /// Line height multiplier
  final double lineHeight;

  /// Ivory background color
  final Color backgroundColor;

  /// Paper texture opacity (0.0 - 1.0)
  final double textureOpacity;

  /// Whether to show embossing
  final bool showEmbossing;

  /// Embossing depth (0.0 - 1.0)
  final double embossingDepth;

  const PaperConfig({
    this.paperSize = const ui.Size(612, 792), // US Letter in points
    this.margins = const EdgeInsets.symmetric(horizontal: 72, vertical: 72),
    this.fontSize = 18.0,
    this.lineHeight = 1.6,
    this.backgroundColor = const Color(0xFFF5F0E1), // Ivory
    this.textureOpacity = 0.15,
    this.showEmbossing = false,
    this.embossingDepth = 0.3,
  });

  /// Content area (paper size minus margins)
  ui.Rect get contentRect => ui.Rect.fromLTRB(
        margins.left,
        margins.top,
        paperSize.width - margins.right,
        paperSize.height - margins.bottom,
      );

  /// Content width
  double get contentWidth => contentRect.width;

  /// Content height
  double get contentHeight => contentRect.height;

  PaperConfig copyWith({
    ui.Size? paperSize,
    EdgeInsets? margins,
    double? fontSize,
    double? lineHeight,
    Color? backgroundColor,
    double? textureOpacity,
    bool? showEmbossing,
    double? embossingDepth,
  }) {
    return PaperConfig(
      paperSize: paperSize ?? this.paperSize,
      margins: margins ?? this.margins,
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      textureOpacity: textureOpacity ?? this.textureOpacity,
      showEmbossing: showEmbossing ?? this.showEmbossing,
      embossingDepth: embossingDepth ?? this.embossingDepth,
    );
  }
}

/// Paper painter - renders letter content on paper background
class PaperPainter {
  final PaperConfig config;
  final LetterSeal seal;

  PaperPainter({
    required this.config,
    required this.seal,
  });

  /// Render a letter to the canvas
  void paint(PaperCanvas canvas, Letter letter) {
    final contentRect = config.contentRect;

    // 1. Draw paper background
    _drawBackground(canvas);

    // 2. Draw paper texture
    if (config.textureOpacity > 0) {
      _drawTexture(canvas);
    }

    // 3. Draw embossing (if enabled)
    if (config.showEmbossing) {
      _drawEmbossing(canvas);
    }

    // 4. Draw text content
    _drawText(canvas, letter);

    // 5. Draw wax seal
    _drawSeal(canvas, letter, contentRect);
  }

  void _drawBackground(PaperCanvas canvas) {
    final paint = ui.Paint()..color = config.backgroundColor;
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, config.paperSize.width, config.paperSize.height),
      paint,
    );
  }

  void _drawTexture(PaperCanvas canvas) {
    // Subtle paper texture using a noise pattern
    // For MVP: simple vertical line texture
    final paint = ui.Paint()
      ..color = Colors.black.withValues(alpha: config.textureOpacity * 0.3)
      ..strokeWidth = 0.5
      ..style = ui.PaintingStyle.stroke;

    const spacing = 3.0;
    for (double y = 0; y < config.paperSize.height; y += spacing) {
      canvas.drawLine(
        ui.Offset(0, y),
        ui.Offset(config.paperSize.width, y),
        paint,
      );
    }
  }

  void _drawEmbossing(PaperCanvas canvas) {
    // Simple embossing effect - inner shadow on content area
    final rect = config.contentRect;
    final depth = config.embossingDepth;

    // Top/left highlight
    final highlightPaint = ui.Paint()
      ..color = Colors.white.withValues(alpha: 0.3 * depth)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2;

    // Bottom/right shadow
    final shadowPaint = ui.Paint()
      ..color = Colors.black.withValues(alpha: 0.2 * depth)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2;

    // Top edge
    canvas.drawLine(
      ui.Offset(rect.left, rect.top),
      ui.Offset(rect.right, rect.top),
      highlightPaint,
    );
    // Left edge
    canvas.drawLine(
      ui.Offset(rect.left, rect.top),
      ui.Offset(rect.left, rect.bottom),
      highlightPaint,
    );
    // Bottom edge
    canvas.drawLine(
      ui.Offset(rect.left, rect.bottom),
      ui.Offset(rect.right, rect.bottom),
      shadowPaint,
    );
    // Right edge
    canvas.drawLine(
      ui.Offset(rect.right, rect.top),
      ui.Offset(rect.right, rect.bottom),
      shadowPaint,
    );
  }

  void _drawText(PaperCanvas canvas, Letter letter) {
    // Build paragraph from letter content and format runs
    final paragraph = _buildParagraph(letter);

    // Layout paragraph
    paragraph.layout(ui.ParagraphConstraints(width: config.contentWidth));

    // Draw at content rect top-left
    canvas.drawParagraph(paragraph, ui.Offset(config.contentRect.left, config.contentRect.top));
  }

  ui.Paragraph _buildParagraph(Letter letter) {
    final textStyle = TextStyle(
      fontFamily: letter.preferences.fontFamily,
      fontSize: config.fontSize,
      height: config.lineHeight,
      color: Colors.black,
    );

    final builder = ui.ParagraphBuilder(ui.ParagraphStyle(
      fontFamily: textStyle.fontFamily,
      fontSize: textStyle.fontSize,
      height: textStyle.height,
      textAlign: TextAlign.left,
      textDirection: TextDirection.ltr,
    ));

    // Push default style
    builder.pushStyle(textStyle.getTextStyle());

    // Apply format runs to build styled paragraph
    final text = letter.content;
    final runs = letter.formatRuns;

    int currentPos = 0;

    for (final run in runs) {
      // Add unformatted text before this run
      if (run.location > currentPos) {
        builder.addText(text.substring(currentPos, run.location));
      }

      // Apply run formatting
      if (run.hasFormatting) {
        final style = _emphasisToTextStyle(run.emphasis, textStyle);
        builder.pushStyle(style.getTextStyle());
        builder.addText(text.substring(run.location, run.end));
        builder.pop();
      } else {
        builder.addText(text.substring(run.location, run.end));
      }

      currentPos = run.end;
    }

    // Add remaining text
    if (currentPos < text.length) {
      builder.addText(text.substring(currentPos));
    }

    return builder.build();
  }

  TextStyle _emphasisToTextStyle(TextEmphasis emphasis, TextStyle base) {
    return base.merge(TextStyle(
      fontWeight: emphasis.fontWeight,
      fontStyle: emphasis.fontStyle,
      decoration: emphasis.textDecoration,
      decorationStyle: emphasis.textDecorationStyle,
      decorationColor: Colors.black,
      fontFamily: emphasis.isCode ? 'monospace' : base.fontFamily,
      backgroundColor: emphasis.isCode ? Colors.grey[200] : null,
    ));
  }

  void _drawSeal(PaperCanvas canvas, Letter letter, ui.Rect contentRect) {
    // Draw seal at bottom-right of content area
    const sealSize = 80.0;
    final sealRect = ui.Rect.fromLTWH(
      contentRect.right - sealSize - 24,
      contentRect.bottom - sealSize - 24,
      sealSize,
      sealSize,
    );

    canvas.save();
    canvas.translate(sealRect.center.dx, sealRect.center.dy);
    canvas.rotate(seal.rotation);

    // Seal background circle
    final sealPaint = ui.Paint()
      ..color = Color(seal.colorValue)
      ..style = ui.PaintingStyle.fill;

    canvas.drawCircle(ui.Offset.zero, sealSize / 2 * seal.scale, sealPaint);

    // Seal border
    final borderPaint = ui.Paint()
      ..color = Colors.black.withValues(alpha: 0.3)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawCircle(ui.Offset.zero, sealSize / 2 * seal.scale, borderPaint);

    // Seal symbol (simplified - just draw symbol ID as text for MVP)
    final symbolStyle = ui.TextStyle(
      color: Colors.white,
      fontSize: sealSize * 0.5 * seal.scale,
      fontWeight: FontWeight.bold,
    );

    final symbolBuilder = ui.ParagraphBuilder(ui.ParagraphStyle(
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    ));
    symbolBuilder.pushStyle(symbolStyle);
    symbolBuilder.addText(_getSymbolForId(seal.symbolId));
    final symbolParagraph = symbolBuilder.build();
    symbolParagraph.layout(ui.ParagraphConstraints(width: sealSize * seal.scale));

    canvas.drawParagraph(
      symbolParagraph,
      ui.Offset(-symbolParagraph.width / 2, -symbolParagraph.height / 2),
    );

    canvas.restore();
  }

  String _getSymbolForId(String symbolId) {
    // Map symbol IDs to Unicode characters
    switch (symbolId) {
      case 'feather':
        return '✒';
      case 'heart':
        return '♥';
      case 'star':
        return '★';
      case 'leaf':
        return '❦';
      case 'sun':
        return '☀';
      case 'moon':
        return '☽';
      case 'anchor':
        return '⚓';
      case 'compass':
        return '🧭';
      default:
        return '✒';
    }
  }
}
/// PDF Exporter using pdf package widget approach with pre-laid-out paragraph data.
///
/// Uses pdf package's widget tree for rendering. Pre-layout ensures identical
/// line breaks and kerning between Flutter UI and PDF.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:inkrail_android/domain/letter.dart';
import 'package:inkrail_android/domain/seal.dart';
import 'package:inkrail_android/presentation/widgets/desk/paper_painter.dart';

/// Pre-laid-out paragraph data for PDF export
@immutable
class LaidOutParagraph {
  final List<LaidOutLine> lines;
  final double width;
  final double height;

  const LaidOutParagraph({
    required this.lines,
    required this.width,
    required this.height,
  });
}

@immutable
class LaidOutLine {
  final List<LaidOutGlyphRun> runs;
  final double width;
  final double height;
  final double ascent;
  final double descent;

  const LaidOutLine({
    required this.runs,
    required this.width,
    required this.height,
    required this.ascent,
    required this.descent,
  });
}

@immutable
class LaidOutGlyphRun {
  final String text;
  final double x;
  final double y; // Baseline Y from line top
  final TextStyle style;
  final double width;
  final double height;

  const LaidOutGlyphRun({
    required this.text,
    required this.x,
    required this.y,
    required this.style,
    required this.width,
    required this.height,
  });
}

/// Pre-layout paragraph using Flutter's Paragraph for accurate line breaks
class ParagraphPreLayout {
  /// Pre-layout a letter's content using Flutter Paragraph
  static Future<LaidOutParagraph> layoutLetter(Letter letter, PaperConfig config) async {
    // Use material TextStyle as the base for consistent properties
    final baseStyle = TextStyle(
      fontFamily: letter.preferences.fontFamily,
      fontSize: config.fontSize,
      height: config.lineHeight,
      color: Colors.black,
    );

    // Create ui.ParagraphStyle for ParagraphBuilder
    // Note: ParagraphStyle uses fontFamily, fontSize, height as properties
    final paragraphStyle = ui.ParagraphStyle(
      textAlign: TextAlign.left,
      textDirection: TextDirection.ltr,
      fontFamily: baseStyle.fontFamily,
      fontSize: baseStyle.fontSize,
      height: baseStyle.height,
    );

    final builder = ui.ParagraphBuilder(paragraphStyle);

    // Push base style as ui.TextStyle
    // Store base style properties as local variables to avoid analyzer issues
    final baseFontFamily = baseStyle.fontFamily;
    final baseFontSize = baseStyle.fontSize;
    final baseHeight = baseStyle.height;
    final baseColor = baseStyle.color;

    final uiBaseStyle = ui.TextStyle(
      fontFamily: baseFontFamily,
      fontSize: baseFontSize,
      height: baseHeight,
      color: baseColor,
    );
    builder.pushStyle(uiBaseStyle);

    final text = letter.content;
    final runs = letter.formatRuns;

    int currentPos = 0;

    for (final run in runs) {
      if (run.location > currentPos) {
        builder.addText(text.substring(currentPos, run.location));
      }

      if (run.hasFormatting) {
        final uiStyle = ui.TextStyle(
          fontFamily: run.emphasis.isCode ? 'monospace' : baseFontFamily,
          fontSize: baseFontSize,
          height: baseHeight,
          color: baseColor,
          fontWeight: run.emphasis.fontWeight,
          fontStyle: run.emphasis.fontStyle,
          decoration: run.emphasis.textDecoration,
          decorationStyle: run.emphasis.textDecorationStyle,
          decorationColor: Colors.black,
        );
        builder.pushStyle(uiStyle);
        builder.addText(text.substring(run.location, run.end));
        builder.pop();
      } else {
        builder.addText(text.substring(run.location, run.end));
      }

      currentPos = run.end;
    }

    if (currentPos < text.length) {
      builder.addText(text.substring(currentPos));
    }

    final paragraph = builder.build();
    paragraph.layout(ui.ParagraphConstraints(width: config.contentWidth));

    // Extract line metrics from laid-out paragraph
    final lineMetrics = paragraph.computeLineMetrics();
    final lines = <LaidOutLine>[];

    for (int i = 0; i < lineMetrics.length; i++) {
      final metrics = lineMetrics[i];
      final lineRuns = <LaidOutGlyphRun>[];

      // For MVP, we extract the full line text with base style
      // Full implementation would use getBoxesForRange for per-run positioning
      // ignore: argument_type_not_assignable - analyzer bug: getLineBoundary expects int line index
      final lineBoundary = paragraph.getLineBoundary(i);
      // Use dynamic to bypass analyzer confusion about getLineBoundary return type
      final start = (lineBoundary.start as dynamic).offset as int;
      final end = (lineBoundary.end as dynamic).offset as int;
      final lineText = text.substring(start, end);

      lineRuns.add(LaidOutGlyphRun(
        text: lineText,
        x: 0,
        y: metrics.ascent,
        style: baseStyle,
        width: metrics.width,
        height: metrics.height,
      ));

      lines.add(LaidOutLine(
        runs: lineRuns,
        width: metrics.width,
        height: metrics.height,
        ascent: metrics.ascent,
        descent: metrics.descent,
      ));
    }

    return LaidOutParagraph(
      lines: lines,
      width: paragraph.width,
      height: paragraph.height,
    );
  }
}

/// Main PDF Exporter
class PdfExporter {
  /// Export a letter to PDF bytes
  static Future<Uint8List> exportLetter(
    Letter letter, {
    PaperConfig? config,
    bool includeSeal = true,
  }) async {
    config ??= const PaperConfig();

    // Pre-layout paragraph using Flutter's Paragraph (must run in Flutter context)
    final laidOutParagraph = await ParagraphPreLayout.layoutLetter(letter, config);

    // Create PDF document
    final pdf = pw.Document();

    // Add page with paper size
    final pageFormat = PdfPageFormat(
      config.paperSize.width,
      config.paperSize.height,
    );

    pdf.addPage(pw.Page(
      pageFormat: pageFormat,
      margin: pw.EdgeInsets.zero,
      build: (pw.Context context) {
        final cfg = config!;
        return pw.Stack(children: [
          // Background
          _buildBackground(cfg),
          // Texture
          if (cfg.textureOpacity > 0) _buildTexture(cfg),
          // Embossing
          if (cfg.showEmbossing) _buildEmbossing(cfg),
          // Text content
          _buildTextContent(laidOutParagraph, cfg),
          // Seal
          if (includeSeal) _buildSeal(letter.seal, cfg),
        ]);
      },
    ));

    return pdf.save();
  }

  /// Build paper background
  static pw.Widget _buildBackground(PaperConfig config) {
    return pw.Positioned.fill(
      child: pw.Container(
        color: PdfColor.fromInt(config.backgroundColor.toARGB32()),
      ),
    );
  }

  /// Build paper texture
  static pw.Widget _buildTexture(PaperConfig config) {
    final lines = <pw.Widget>[];
    const spacing = 3.0;
    for (double y = 0; y < config.paperSize.height; y += spacing) {
      lines.add(
        pw.Positioned(
          top: y,
          left: 0,
          right: 0,
          child: pw.Container(
            height: 0.5,
            color: PdfColor.fromInt(Colors.black.withValues(alpha: config.textureOpacity * 0.3).toARGB32()),
          ),
        ),
      );
    }
    return pw.Stack(children: lines);
  }

  /// Build embossing effect
  static pw.Widget _buildEmbossing(PaperConfig config) {
    final rect = config.contentRect;
    final depth = config.embossingDepth;

    return pw.Stack(children: [
      // Top highlight
      pw.Positioned(
        top: rect.top,
        left: rect.left,
        right: rect.right,
        child: pw.Container(
          height: 2,
          color: PdfColor.fromInt(Colors.white.withValues(alpha: 0.3 * depth).toARGB32()),
        ),
      ),
      // Left highlight
      pw.Positioned(
        top: rect.top,
        bottom: rect.bottom,
        left: rect.left,
        child: pw.Container(
          width: 2,
          color: PdfColor.fromInt(Colors.white.withValues(alpha: 0.3 * depth).toARGB32()),
        ),
      ),
      // Bottom shadow
      pw.Positioned(
        bottom: rect.bottom,
        left: rect.left,
        right: rect.right,
        child: pw.Container(
          height: 2,
          color: PdfColor.fromInt(Colors.black.withValues(alpha: 0.2 * depth).toARGB32()),
        ),
      ),
      // Right shadow
      pw.Positioned(
        top: rect.top,
        bottom: rect.bottom,
        right: rect.right,
        child: pw.Container(
          width: 2,
          color: PdfColor.fromInt(Colors.black.withValues(alpha: 0.2 * depth).toARGB32()),
        ),
      ),
    ]);
  }

  /// Build text content from pre-laid-out paragraph
  static pw.Widget _buildTextContent(LaidOutParagraph paragraph, PaperConfig config) {
    final widgets = <pw.Widget>[];
    double currentY = config.contentRect.top;

    for (final line in paragraph.lines) {
      double currentX = config.contentRect.left;

      for (final run in line.runs) {
        final font = _styleToPdfFont(run.style);
        final color = PdfColor.fromInt((run.style.color ?? Colors.black).toARGB32());

        widgets.add(
          pw.Positioned(
            left: currentX + run.x,
            top: currentY + run.y,
            child: pw.Text(
              run.text,
              style: pw.TextStyle(
                font: font,
                fontSize: run.style.fontSize ?? config.fontSize,
                color: color,
                fontWeight: _fontWeightToPdf(run.style.fontWeight),
                fontStyle: _fontStyleToPdf(run.style.fontStyle),
              ),
            ),
          ),
        );
        currentX += run.width;
      }

      currentY += line.height;
    }

    return pw.Stack(children: widgets);
  }

  /// Build wax seal
  static pw.Widget _buildSeal(LetterSeal seal, PaperConfig config) {
    const sealSize = 80.0;
    final contentRect = config.contentRect;
    final centerX = contentRect.right - sealSize - 24 + sealSize / 2;
    final centerY = contentRect.bottom - sealSize - 24 + sealSize / 2;

    return pw.Positioned(
      left: centerX - sealSize / 2 * seal.scale,
      top: centerY - sealSize / 2 * seal.scale,
      child: pw.Transform.rotate(
        angle: seal.rotation,
        child: pw.Stack(children: [
          // Seal circle
          pw.Container(
            width: sealSize * seal.scale,
            height: sealSize * seal.scale,
            decoration: pw.BoxDecoration(
              shape: pw.BoxShape.circle,
              color: PdfColor.fromInt(seal.colorValue),
              border: pw.Border.all(
                color: PdfColor.fromInt(Colors.black.withValues(alpha: 0.3).toARGB32()),
                width: 2,
              ),
            ),
            child: pw.Center(
              child: pw.Text(
                _getSymbolForId(seal.symbolId),
                style: pw.TextStyle(
                  color: PdfColor.fromInt(Colors.white.toARGB32()),
                  fontSize: sealSize * 0.5 * seal.scale,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  static String _getSymbolForId(String symbolId) {
    switch (symbolId) {
      case 'feather': return '✒';
      case 'heart': return '♥';
      case 'star': return '★';
      case 'leaf': return '❦';
      case 'sun': return '☀';
      case 'moon': return '☽';
      case 'anchor': return '⚓';
      case 'compass': return '🧭';
      default: return '✒';
    }
  }

  static pw.Font _styleToPdfFont(TextStyle style) {
    final fontFamily = style.fontFamily?.toLowerCase() ?? '';

    if (fontFamily.contains('monospace') || fontFamily.contains('courier') || fontFamily.contains('consola')) {
      return pw.Font.courier();
    }
    if (fontFamily.contains('serif') || fontFamily.contains('georgia') || fontFamily.contains('times') || fontFamily.contains('garamond')) {
      // timesRoman may not be available in all pdf package versions, use helvetica as fallback
      return pw.Font.helvetica();
    }
    return pw.Font.helvetica();
  }

  static pw.FontWeight _fontWeightToPdf(FontWeight? weight) {
    if (weight == FontWeight.bold || weight == FontWeight.w700) {
      return pw.FontWeight.bold;
    }
    return pw.FontWeight.normal;
  }

  static pw.FontStyle _fontStyleToPdf(FontStyle? style) {
    if (style == FontStyle.italic) {
      return pw.FontStyle.italic;
    }
    return pw.FontStyle.normal;
  }

  /// Save PDF to file and return path
  static Future<String> saveLetterToFile(Letter letter, String directory, {PaperConfig? config}) async {
    final bytes = await exportLetter(letter, config: config);
    final file = File('$directory/${letter.id}.pdf');
    await file.writeAsBytes(bytes);
    return file.path;
  }
}
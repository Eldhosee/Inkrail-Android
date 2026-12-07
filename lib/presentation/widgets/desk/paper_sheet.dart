/// PaperSheet widget - renders a letter as a paper sheet on screen.
///
/// This is the static MVP version: no animation, just text + seal on ivory background.
/// Phase 1 will add paper feed animation, margins, embossing, texture.

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:inkrail_android/domain/letter.dart';
import 'package:inkrail_android/domain/seal.dart';
import 'package:inkrail_android/presentation/widgets/desk/paper_painter.dart';

/// PaperSheet widget for displaying a letter as a paper sheet
class PaperSheet extends SingleChildRenderObjectWidget {
  final Letter letter;
  final PaperConfig config;
  final LetterSeal? overrideSeal;
  final VoidCallback? onTap;

  const PaperSheet({
    super.key,
    required this.letter,
    required this.config,
    this.overrideSeal,
    this.onTap,
  });

  @override
  RenderObject createRenderObject(BuildContext context) {
    return RenderPaperSheet(
      letter: letter,
      config: config,
      seal: overrideSeal ?? letter.seal,
      onTap: onTap,
    );
  }

  @override
  void updateRenderObject(BuildContext context, RenderPaperSheet renderObject) {
    renderObject
      ..letter = letter
      ..config = config
      ..seal = overrideSeal ?? letter.seal
      ..onTap = onTap;
  }
}

/// Render object for PaperSheet
class RenderPaperSheet extends RenderBox {
  Letter letter;
  PaperConfig config;
  LetterSeal seal;
  VoidCallback? onTap;

  RenderPaperSheet({
    required this.letter,
    required this.config,
    required this.seal,
    this.onTap,
  });

  @override
  bool get sizedByParent => false;

  @override
  void performLayout() {
    // Paper size is fixed based on config
    size = Size(config.paperSize.width, config.paperSize.height);
  }

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void handleEvent(PointerEvent event, BoxHitTestEntry entry) {
    if (event is PointerDownEvent && onTap != null) {
      onTap!();
    }
    super.handleEvent(event, entry);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final paperCanvas = FlutterCanvas(canvas);

    // Translate to our position
    canvas.save();
    canvas.translate(offset.dx, offset.dy);

    // Update painter with current config and seal
    final painter = PaperPainter(config: config, seal: seal);
    painter.paint(paperCanvas, letter);

    canvas.restore();
  }
}

/// PaperSheetPreview - a simpler widget for previews (settings, letter box)
class PaperSheetPreview extends StatelessWidget {
  final Letter letter;
  final PaperConfig config;
  final LetterSeal? overrideSeal;
  final double scale;
  final VoidCallback? onTap;

  const PaperSheetPreview({
    super.key,
    required this.letter,
    required this.config,
    this.overrideSeal,
    this.scale = 0.3,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Transform.scale(
        scale: scale,
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: config.paperSize.width,
          height: config.paperSize.height,
          child: CustomPaint(
            painter: _PaperSheetPreviewPainter(
              letter: letter,
              config: config,
              seal: overrideSeal ?? letter.seal,
            ),
            size: config.paperSize,
          ),
        ),
      ),
    );
  }
}

/// Custom painter for preview (lighter weight than render object)
class _PaperSheetPreviewPainter extends CustomPainter {
  final Letter letter;
  final PaperConfig config;
  final LetterSeal seal;

  _PaperSheetPreviewPainter({
    required this.letter,
    required this.config,
    required this.seal,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paperCanvas = FlutterCanvas(canvas);
    final painter = PaperPainter(config: config, seal: seal);
    painter.paint(paperCanvas, letter);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    if (oldDelegate is! _PaperSheetPreviewPainter) return true;
    return oldDelegate.letter != letter ||
        oldDelegate.config != config ||
        oldDelegate.seal != seal;
  }
}
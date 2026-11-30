import 'dart:io';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';

/// Holds the strokes drawn on a [SignaturePad] and saves them as a PNG.
class SignaturePadController extends ChangeNotifier {
  final List<List<Offset>> _strokes = [];
  final GlobalKey _boundary = GlobalKey();

  bool get isEmpty => _strokes.every((stroke) => stroke.isEmpty);

  void clear() {
    _strokes.clear();
    notifyListeners();
  }

  void _start(Offset point) {
    _strokes.add([point]);
    notifyListeners();
  }

  void _extend(Offset point) {
    if (_strokes.isEmpty) return _start(point);
    _strokes.last.add(point);
    notifyListeners();
  }

  /// Saves the signature as a PNG file and returns its path; null when
  /// nothing was drawn or it couldn't be saved.
  Future<String?> saveAsPng() async {
    if (isEmpty) return null;
    final boundary =
        _boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    try {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) return null;
      final file = File(
        '${Directory.systemTemp.path}/'
        'signature_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(bytes.buffer.asUint8List());
      return file.path;
    } catch (_) {
      return null;
    }
  }
}

/// "Sign within box": the receiver signs with a finger.
class SignaturePad extends StatelessWidget {
  const SignaturePad({super.key, required this.controller, this.height = 150});

  final SignaturePadController controller;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('signature-pad'),
    height: height,
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(12),
    ),
    clipBehavior: Clip.antiAlias,
    child: ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              key: controller._boundary,
              child: ColoredBox(
                color: Colors.white,
                child: GestureDetector(
                  onPanStart: (d) => controller._start(d.localPosition),
                  onPanUpdate: (d) => controller._extend(d.localPosition),
                  child: CustomPaint(
                    painter: _SignaturePainter(controller._strokes),
                    size: Size.infinite,
                  ),
                ),
              ),
            ),
          ),
          if (controller.isEmpty)
            IgnorePointer(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.draw_outlined,
                      color: colorRegularSubText,
                      size: 26,
                    ),
                    const SizedBox(height: 6),
                    AppLocalizedText(
                      'delivery_sign_within_box'.tr(),
                      translate: false,
                      style: TextStyle(
                        fontSize: Fonts.sizeRegular,
                        color: colorRegularSubText,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Positioned(
              right: 4,
              top: 4,
              child: TextButton(
                key: const ValueKey('signature-clear'),
                onPressed: controller.clear,
                child: AppLocalizedText(
                  'delivery_sign_clear'.tr(),
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    color: colorsecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _SignaturePainter extends CustomPainter {
  _SignaturePainter(this.strokes);

  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF111111)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 1.3, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  // Strokes are edited in place; repaint on every notification.
  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}

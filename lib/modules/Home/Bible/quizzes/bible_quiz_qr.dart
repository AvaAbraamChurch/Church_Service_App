import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:church/core/models/bible/bible_quiz_model.dart';
import 'package:file_saver/file_saver.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Builds the printable QR card (QR + quiz title) and saves or prints it.
class BibleQuizQrExport {
  BibleQuizQrExport._();

  /// A white PNG: the quiz title on top, the QR in the middle and a short
  /// instruction underneath. Text is drawn by Flutter so Arabic shapes and
  /// flows right-to-left correctly.
  static Future<Uint8List> renderPng({
    required String title,
    required BibleQuizQrPayload payload,
  }) async {
    const double width = 900;
    const double qrSize = 720;
    const double pad = 90;

    final titlePara = _paragraph(title, 52, width - 2 * pad, bold: true);
    final hintPara = _paragraph(
      'افتح التطبيق ← الكتاب المقدس ← امسح كود المسابقة',
      30,
      width - 2 * pad,
    );

    final height =
        pad + titlePara.height + 50 + qrSize + 50 + hintPara.height + pad;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, width, height),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );

    var y = pad;
    canvas.drawParagraph(titlePara, ui.Offset(pad, y));
    y += titlePara.height + 50;

    canvas.save();
    canvas.translate((width - qrSize) / 2, y);
    QrPainter(
      data: payload.encode(),
      version: QrVersions.auto,
      errorCorrectionLevel: QrErrorCorrectLevel.M,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: ui.Color(0xFF003844),
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: ui.Color(0xFF000000),
      ),
    ).paint(canvas, const ui.Size(qrSize, qrSize));
    canvas.restore();
    y += qrSize + 50;

    canvas.drawParagraph(hintPara, ui.Offset(pad, y));

    final image = await recorder.endRecording().toImage(
      width.toInt(),
      height.ceil(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw Exception('Failed to encode QR to PNG');
    return bytes.buffer.asUint8List();
  }

  static ui.Paragraph _paragraph(
    String text,
    double size,
    double width, {
    bool bold = false,
  }) {
    final b =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              fontFamily: 'Alexandria',
              fontSize: size,
              maxLines: 3,
              ellipsis: '…',
            ),
          )
          ..pushStyle(
            ui.TextStyle(
              color: const ui.Color(0xFF003844),
              fontFamily: 'Alexandria',
              fontSize: size,
              fontWeight: bold ? ui.FontWeight.bold : ui.FontWeight.normal,
            ),
          )
          ..addText(text);
    return b.build()..layout(ui.ParagraphConstraints(width: width));
  }

  static String _fileName(String title) {
    final safe = title.trim().replaceAll(RegExp(r'[^\w؀-ۿ]+'), '_');
    return 'quiz_qr_${safe.isEmpty ? 'bible' : safe}';
  }

  static Future<void> savePng({
    required String title,
    required BibleQuizQrPayload payload,
  }) async {
    final png = await renderPng(title: title, payload: payload);
    await FileSaver.instance.saveFile(
      name: _fileName(title),
      bytes: png,
      fileExtension: 'png',
      mimeType: MimeType.png,
    );
  }

  /// Opens the system print dialog with the QR card centred on an A4 page.
  static Future<void> printCard({
    required String title,
    required BibleQuizQrPayload payload,
  }) async {
    final png = await renderPng(title: title, payload: payload);
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) =>
            pw.Center(child: pw.Image(pw.MemoryImage(png), width: 420)),
      ),
    );
    await Printing.layoutPdf(
      name: _fileName(title),
      onLayout: (_) async => doc.save(),
    );
  }
}

/// On-screen QR (white tile so it scans well against the dark theme).
class BibleQuizQrView extends StatelessWidget {
  final BibleQuizQrPayload payload;
  final double size;
  const BibleQuizQrView({super.key, required this.payload, this.size = 220});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: QrImageView(
        data: payload.encode(),
        version: QrVersions.auto,
        size: size,
        backgroundColor: Colors.white,
      ),
    );
  }
}

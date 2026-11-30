import 'package:church/core/statistics/statistics_calculator.dart';
import 'package:church/modules/Statistics/widgets/month_bar.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Exports the selected family's month KPIs and detail table as an Arabic
/// (RTL) PDF and opens the system share/print sheet.
class StatisticsPdfExporter {
  static Future<void> export({
    required String familyLabel,
    required int year,
    required int month,
    required MonthStats stats,
    bool servants = false,
  }) async {
    final doc = await build(
      familyLabel: familyLabel,
      year: year,
      month: month,
      stats: stats,
      servants: servants,
      regular: await PdfGoogleFonts.alexandriaRegular(),
      bold: await PdfGoogleFonts.alexandriaBold(),
    );
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => doc.save(),
      name:
          'إحصائيات_${familyLabel}_$year-${month.toString().padLeft(2, '0')}.pdf',
    );
  }

  static Future<pw.Document> build({
    required String familyLabel,
    required int year,
    required int month,
    required MonthStats stats,
    bool servants = false,
    required pw.Font regular,
    required pw.Font bold,
  }) async {
    final kpis = kpiItems(stats, servants: servants);
    final headers = ['الاسم', ...kStatsAttendanceTypes, 'افتقاد'];

    pw.Widget cell(String t, {bool isBold = false}) => pw.Container(
      padding: const pw.EdgeInsets.all(6),
      alignment: pw.Alignment.center,
      child: pw.Text(
        t,
        textDirection: pw.TextDirection.rtl,
        style: pw.TextStyle(fontSize: 10, font: isBold ? bold : regular),
      ),
    );

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        build: (_) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              color: PdfColors.teal700,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'إحصائيات الأسرة',
                  style: pw.TextStyle(
                    fontSize: 20,
                    color: PdfColors.white,
                    font: bold,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  '$familyLabel — ${monthLabel(year, month)}'
                  '${servants ? ' — الخدام' : ''}',
                  style: const pw.TextStyle(
                    fontSize: 12,
                    color: PdfColors.white,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final k in kpis)
                pw.Container(
                  width: 240,
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        k.$1,
                        style: const pw.TextStyle(
                          fontSize: 10,
                          color: PdfColors.grey700,
                        ),
                      ),
                      pw.Text(
                        k.$2,
                        style: pw.TextStyle(fontSize: 14, font: bold),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text('التفاصيل', style: pw.TextStyle(fontSize: 14, font: bold)),
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey400),
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [for (final h in headers) cell(h, isBold: true)],
              ),
              for (final r in stats.rows)
                pw.TableRow(
                  children: [
                    cell(r.child.fullName),
                    for (final t in kStatsAttendanceTypes)
                      cell('${r.presentByType[t] ?? 0}'),
                    cell('${r.visits}'),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
    return doc;
  }
}

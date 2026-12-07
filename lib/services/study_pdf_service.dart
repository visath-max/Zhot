import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:photo_manager/photo_manager.dart';
import 'package:share_plus/share_plus.dart';
import 'package:zhot/data/models/screenshot_record.dart';
import 'package:zhot/data/models/study_pack.dart';

/// Generates a clean, print-ready offline Study Pack PDF (Short Notes +
/// chronologically ordered board/slide photos) and opens Android Share Sheet.
class StudyPdfService {
  const StudyPdfService();

  Future<File> buildStudyPdf({
    required StudyPack pack,
    required ShortNotesSummary summary,
    required List<ScreenshotRecord> pages,
  }) async {
    final doc = pw.Document(
      title: pack.title,
      author: 'Zhot by ThePhylax',
    );

    final dateLabel = DateFormat('MMM d, yyyy • h:mm a').format(pack.createdAt);

    // Page 1: Cover Header + Auto-Generated Short Notes + Custom Notes
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        footer: (context) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Generated offline by Zhot • ThePhylax (thephylax.com)',
              style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600),
            ),
            pw.Text(
              'Page ${context.pageNumber} of ${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600),
            ),
          ],
        ),
        build: (context) {
          final widgets = <pw.Widget>[
            pw.Container(
              padding: const pw.EdgeInsets.all(18),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F1F2F4'),
                borderRadius: pw.BorderRadius.circular(12),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    pack.subject.toUpperCase(),
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromHex('#4E6072'),
                      letterSpacing: 1.0,
                    ),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Text(
                    pack.title,
                    style: pw.TextStyle(
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromHex('#0F1115'),
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    '$dateLabel  |  ${pages.length} ${pages.length == 1 ? 'Board Page' : 'Board Pages'}',
                    style: const pw.TextStyle(
                      fontSize: 10,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 18),
          ];

          if (pack.customNotes.trim().isNotEmpty) {
            widgets.addAll([
              _pdfSectionTitle('MY REVISION NOTES'),
              pw.SizedBox(height: 6),
              pw.Text(
                pack.customNotes.trim(),
                style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 4),
              ),
              pw.SizedBox(height: 16),
            ]);
          }

          if (summary.definitions.isNotEmpty) {
            widgets.add(_pdfSectionTitle('KEY DEFINITIONS & FORMULAS'));
            widgets.add(pw.SizedBox(height: 6));
            for (final def in summary.definitions) {
              widgets.add(_pdfBullet(def));
            }
            widgets.add(pw.SizedBox(height: 14));
          }

          if (summary.bulletPoints.isNotEmpty) {
            widgets.add(_pdfSectionTitle('SHORT REVISION POINTS'));
            widgets.add(pw.SizedBox(height: 6));
            for (final bullet in summary.bulletPoints) {
              widgets.add(_pdfBullet(bullet));
            }
            widgets.add(pw.SizedBox(height: 14));
          }

          if (summary.keyTerms.isNotEmpty) {
            widgets.add(_pdfSectionTitle('KEY TERMS'));
            widgets.add(pw.SizedBox(height: 6));
            widgets.add(
              pw.Text(
                summary.keyTerms.join('  •  '),
                style: const pw.TextStyle(
                  fontSize: 10,
                  color: PdfColors.grey800,
                ),
              ),
            );
          }

          return widgets;
        },
      ),
    );

    // Following pages: Full-width Board / Slide Photos (chronological order)
    for (int i = 0; i < pages.length; i++) {
      final record = pages[i];
      final entity = await AssetEntity.fromId(record.assetId);
      final bytes = await entity?.thumbnailDataWithSize(
        const ThumbnailSize(1400, 1400),
        quality: 85,
      );
      if (bytes == null || bytes.isEmpty) continue;

      final image = pw.MemoryImage(bytes);
      final timeLabel = DateFormat('h:mm a').format(record.createdAt);

      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (context) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Board Photo ${i + 1} of ${pages.length}',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromHex('#0F1115'),
                    ),
                  ),
                  pw.Text(
                    timeLabel,
                    style: const pw.TextStyle(
                      fontSize: 9.5,
                      color: PdfColors.grey600,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Expanded(
                child: pw.Center(
                  child: pw.Image(image, fit: pw.BoxFit.contain),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final tempDir = await getTemporaryDirectory();
    final safeTitle = pack.title
        .replaceAll(RegExp(r'[^A-Za-z0-9_\- ]'), '')
        .trim()
        .replaceAll(' ', '_');
    final fileName =
        'Zhot_${safeTitle.isEmpty ? 'StudyPack' : safeTitle}.pdf';
    final file = File(p.join(tempDir.path, fileName));
    await file.writeAsBytes(await doc.save());
    return file;
  }

  Future<void> exportAndShare({
    required StudyPack pack,
    required ShortNotesSummary summary,
    required List<ScreenshotRecord> pages,
  }) async {
    final pdfFile = await buildStudyPdf(
      pack: pack,
      summary: summary,
      pages: pages,
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(pdfFile.path)],
        text: '${pack.title} (${pack.subject}) — Study Notes PDF via Zhot',
      ),
    );
  }

  pw.Widget _pdfSectionTitle(String title) {
    return pw.Text(
      title,
      style: pw.TextStyle(
        fontSize: 10,
        fontWeight: pw.FontWeight.bold,
        color: PdfColor.fromHex('#4E6072'),
        letterSpacing: 0.8,
      ),
    );
  }

  pw.Widget _pdfBullet(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('•  ', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.Expanded(
            child: pw.Text(
              text,
              style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 3),
            ),
          ),
        ],
      ),
    );
  }
}

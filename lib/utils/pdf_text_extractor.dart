import 'dart:io';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart' as pdfx;
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Output of reading a PDF on the device.
class PdfExtractionOutput {
  final String text;
  final bool usedOcr;

  const PdfExtractionOutput({
    required this.text,
    required this.usedOcr,
  });
}

/// Extracts real text from a PDF on the device (100% offline & free).
///
/// Strategy:
///   1. Try direct PDF text extraction with `syncfusion_flutter_pdf`
///      (free Community License for students/small teams).
///   2. If the PDF has almost no embedded text (e.g. a scanned photo PDF),
///      render up to [maxOcrPages] pages to PNG using `pdfx` (MIT) and run
///      on-device OCR with `google_mlkit_text_recognition` (Apache 2.0).
Future<PdfExtractionOutput> extractTextFromPdf(
  String filePath, {
  int maxOcrPages = 3,
}) async {
  // Step 1: Direct embedded text extraction.
  String directText = '';
  try {
    final bytes = await File(filePath).readAsBytes();
    final document = PdfDocument(inputBytes: bytes);
    try {
      directText = PdfTextExtractor(document).extractText().trim();
    } finally {
      document.dispose();
    }
  } catch (_) {
    // Fall through to OCR if direct parsing fails.
  }

  final meaningfulChars = directText.replaceAll(RegExp(r'\s+'), '').length;
  if (meaningfulChars >= 30) {
    return PdfExtractionOutput(text: directText, usedOcr: false);
  }

  // Step 2: OCR fallback for scanned / image-only PDFs (Android & iOS only).
  if (!Platform.isAndroid && !Platform.isIOS) {
    return PdfExtractionOutput(text: directText, usedOcr: false);
  }

  final tempDir = await getTemporaryDirectory();
  final ocrDir = Directory(
    p.join(tempDir.path, 'medicare_ocr_${DateTime.now().millisecondsSinceEpoch}'),
  );
  await ocrDir.create(recursive: true);

  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  final buffer = StringBuffer();
  pdfx.PdfDocument? doc;

  try {
    doc = await pdfx.PdfDocument.openFile(filePath);
    final pagesToScan = doc.pagesCount < maxOcrPages ? doc.pagesCount : maxOcrPages;
    for (var i = 1; i <= pagesToScan; i++) {
      final page = await doc.getPage(i);
      try {
        final image = await page.render(
          width: page.width * 2,
          height: page.height * 2,
          format: pdfx.PdfPageImageFormat.png,
        );
        if (image == null) continue;
        final imgFile = File(p.join(ocrDir.path, 'page_$i.png'));
        await imgFile.writeAsBytes(image.bytes, flush: true);

        final input = InputImage.fromFilePath(imgFile.path);
        final recognized = await recognizer.processImage(input);
        if (recognized.text.trim().isNotEmpty) {
          buffer.writeln(recognized.text);
        }
      } finally {
        await page.close();
      }
    }
  } catch (_) {
    // Return whatever text we have; low confidence will prompt the user.
  } finally {
    await doc?.close();
    await recognizer.close();
    try {
      if (ocrDir.existsSync()) await ocrDir.delete(recursive: true);
    } catch (_) {}
  }

  final ocrText = buffer.toString().trim();
  if (ocrText.isNotEmpty) {
    return PdfExtractionOutput(text: ocrText, usedOcr: true);
  }
  return PdfExtractionOutput(text: directText, usedOcr: false);
}

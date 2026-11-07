import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:excel_plus/excel_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:powerlifting_tracker/core/documents/document_import_service.dart';
import 'package:powerlifting_tracker/core/storage/app_paths.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

void main() {
  late Directory temp;
  late LocalDatabase database;
  late DocumentImportService service;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('powerbit-doc-import');
    database = await LocalDatabase.openAt(await AppPaths.create(temp));
    service = DocumentImportService(database);
  });

  tearDown(() async {
    database.close();
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('extracts text from TXT, CSV, DOCX, XLSX and PDF', () async {
    final txt = await _write(temp, 'notes.txt', utf8.encode('深蹲 100kg 5次'));
    final csv = await _write(temp, 'plan.csv', utf8.encode('动作,组数\n卧推,5'));
    final docx = await _write(temp, 'plan.docx', _docxBytes('深蹲低杆\n卧推宽握'));
    final xlsx = await _write(temp, 'plan.xlsx', _xlsxBytes());
    final pdf = await _write(temp, 'plan.pdf', _pdfBytes('Bench Press 5x5'));

    final imported = [
      await service.importFile(txt.path),
      await service.importFile(csv.path),
      await service.importFile(docx.path),
      await service.importFile(xlsx.path),
      await service.importFile(pdf.path),
    ];

    expect(imported[0].extractedText, contains('深蹲'));
    expect(imported[1].extractedText, contains('卧推'));
    expect(imported[2].extractedText, contains('低杆'));
    expect(imported[3].extractedText, contains('深蹲'));
    expect(imported[4].extractedText, contains('Bench'));
    expect(imported.every((file) => file.extractionError == null), isTrue);
    expect(imported.every((file) => File(file.path).existsSync()), isTrue);
  });

  test('keeps scanned PDFs but reports that no text was extracted', () async {
    final blankPdf = PdfDocument();
    blankPdf.pages.add();
    final bytes = blankPdf.saveSync();
    blankPdf.dispose();
    final path = await _write(temp, 'scan.pdf', bytes);

    final imported = await service.importFile(path.path);

    expect(imported.extractedText, isEmpty);
    expect(imported.extractionError, '没有提取到可用文字');
    expect(File(imported.path).existsSync(), isTrue);
  });

  test('imports supported images without local OCR', () async {
    final path = await _write(
      temp,
      'pixel.png',
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/p9sAAAAASUVORK5CYII=',
      ),
    );

    final imported = await service.importFile(path.path);

    expect(imported.isImage, isTrue);
    expect(imported.extractedText, isEmpty);
    expect(imported.extractionError, isNull);
  });
}

Future<File> _write(Directory directory, String name, List<int> bytes) async {
  final file = File(p.join(directory.path, name));
  await file.writeAsBytes(bytes, flush: true);
  return file;
}

Uint8List _docxBytes(String text) {
  final xml =
      '''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    ${text.split('\n').map((line) => '<w:p><w:r><w:t>$line</w:t></w:r></w:p>').join()}
  </w:body>
</w:document>
''';
  final data = utf8.encode(xml);
  final archive = Archive()
    ..addFile(ArchiveFile('word/document.xml', data.length, data));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Uint8List _xlsxBytes() {
  final excel = Excel.createExcel();
  final sheet = excel['Sheet1'];
  sheet.appendRow([TextCellValue('深蹲'), IntCellValue(5)]);
  return Uint8List.fromList(excel.save()!);
}

Uint8List _pdfBytes(String text) {
  final document = PdfDocument();
  final page = document.pages.add();
  page.graphics.drawString(
    text,
    PdfStandardFont(PdfFontFamily.helvetica, 12),
    bounds: const Rect.fromLTWH(20, 20, 400, 40),
  );
  final bytes = document.saveSync();
  document.dispose();
  return Uint8List.fromList(bytes);
}

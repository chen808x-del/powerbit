import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:excel_plus/excel_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:uuid/uuid.dart';
import 'package:xml/xml.dart';

import '../storage/local_database.dart';

final documentImportServiceProvider = Provider<DocumentImportService>((ref) {
  return DocumentImportService(ref.watch(databaseProvider));
});

enum TemplateFileKind { image, document }

class ImportedTemplateFile {
  const ImportedTemplateFile({
    required this.id,
    required this.path,
    required this.name,
    required this.extension,
    required this.kind,
    required this.extractedText,
    this.extractionError,
  });

  final String id;
  final String path;
  final String name;
  final String extension;
  final TemplateFileKind kind;
  final String extractedText;
  final String? extractionError;

  bool get isImage => kind == TemplateFileKind.image;

  Map<String, dynamic> toJson() => {
    'id': id,
    'path': path,
    'name': name,
    'extension': extension,
    'kind': kind.name,
    'extractedText': extractedText,
    'extractionError': extractionError,
  };

  factory ImportedTemplateFile.fromJson(Map<String, dynamic> json) {
    return ImportedTemplateFile(
      id: json['id'] as String,
      path: json['path'] as String,
      name: json['name'] as String? ?? p.basename(json['path'] as String),
      extension: json['extension'] as String? ?? '',
      kind: TemplateFileKind.values.byName(
        json['kind'] as String? ?? TemplateFileKind.document.name,
      ),
      extractedText: json['extractedText'] as String? ?? '',
      extractionError: json['extractionError'] as String?,
    );
  }
}

class DocumentImportException implements Exception {
  const DocumentImportException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DocumentImportService {
  const DocumentImportService(this.database);

  static const maxFileBytes = 20 * 1024 * 1024;
  static const maxFiles = 5;
  static const _maxExtractedCharacters = 200000;
  static const _imageExtensions = {'jpg', 'jpeg', 'png', 'gif', 'webp'};
  static const _documentExtensions = {'pdf', 'txt', 'csv', 'xlsx', 'docx'};

  final LocalDatabase database;

  bool isSupportedImage(String extension) {
    return _imageExtensions.contains(extension.toLowerCase());
  }

  bool isSupportedDocument(String extension) {
    return _documentExtensions.contains(extension.toLowerCase());
  }

  Future<ImportedTemplateFile> importFile(String sourcePath) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw const DocumentImportException('找不到所选文件');
    }
    final length = await source.length();
    if (length > maxFileBytes) {
      throw DocumentImportException('“${p.basename(sourcePath)}”超过20MB');
    }

    final extension = p
        .extension(sourcePath)
        .replaceFirst('.', '')
        .toLowerCase();
    final image = isSupportedImage(extension);
    if (!image && !isSupportedDocument(extension)) {
      throw DocumentImportException(
        '不支持 ${extension.isEmpty ? '未知' : extension} 文件',
      );
    }

    final importDirectory = Directory(
      p.join(database.paths.attachments.path, 'template_imports'),
    );
    await importDirectory.create(recursive: true);
    final id = const Uuid().v4();
    final safeName = p
        .basename(sourcePath)
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final targetPath = p.isWithin(database.paths.attachments.path, sourcePath)
        ? sourcePath
        : p.join(importDirectory.path, '${id}_$safeName');
    if (targetPath != sourcePath) {
      await source.copy(targetPath);
    }

    var extractedText = '';
    String? extractionError;
    if (!image) {
      try {
        extractedText = await _extractDocumentText(targetPath, extension);
        if (extractedText.trim().isEmpty) {
          extractionError = '没有提取到可用文字';
        }
      } on Object catch (error) {
        extractionError = '文字提取失败：$error';
      }
    }

    return ImportedTemplateFile(
      id: id,
      path: targetPath,
      name: p.basename(sourcePath),
      extension: extension,
      kind: image ? TemplateFileKind.image : TemplateFileKind.document,
      extractedText: _bounded(extractedText),
      extractionError: extractionError,
    );
  }

  Future<String> _extractDocumentText(String path, String extension) async {
    final file = File(path);
    final bytes = await file.readAsBytes();
    return switch (extension) {
      'txt' || 'csv' => utf8.decode(bytes, allowMalformed: true),
      'pdf' => _extractPdf(bytes),
      'docx' => _extractDocx(bytes),
      'xlsx' => _extractXlsx(bytes),
      _ => throw DocumentImportException('暂不支持 $extension 格式'),
    };
  }

  String _extractPdf(Uint8List bytes) {
    final document = PdfDocument(inputBytes: bytes);
    try {
      return PdfTextExtractor(document).extractText();
    } finally {
      document.dispose();
    }
  }

  String _extractDocx(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final documentFile = archive.findFile('word/document.xml');
    if (documentFile == null) {
      throw const DocumentImportException('DOCX 中缺少正文内容');
    }
    final xml = XmlDocument.parse(utf8.decode(documentFile.content));
    final buffer = StringBuffer();
    for (final paragraph in xml.descendants.whereType<XmlElement>().where(
      (element) => element.name.local == 'p',
    )) {
      final text = StringBuffer();
      for (final element in paragraph.descendants.whereType<XmlElement>()) {
        switch (element.name.local) {
          case 't':
            text.write(element.innerText);
          case 'tab':
            text.write('\t');
          case 'br':
            text.write('\n');
        }
      }
      final value = text.toString().trimRight();
      if (value.isNotEmpty) buffer.writeln(value);
    }
    return buffer.toString();
  }

  Future<String> _extractXlsx(Uint8List bytes) async {
    final excel = await Excel.decodeBytesAsync(bytes);
    final buffer = StringBuffer();
    for (final entry in excel.tables.entries) {
      buffer.writeln('工作表：${entry.key}');
      for (final row in entry.value.rows) {
        final cells = row
            .map((cell) => cell?.value?.toString().trim() ?? '')
            .toList(growable: false);
        if (cells.any((value) => value.isNotEmpty)) {
          buffer.writeln(cells.join('\t'));
        }
      }
      buffer.writeln();
    }
    return buffer.toString();
  }

  String _bounded(String value) {
    if (value.length <= _maxExtractedCharacters) return value;
    return '${value.substring(0, _maxExtractedCharacters)}\n\n[内容过长，已截取前20万字符]';
  }
}

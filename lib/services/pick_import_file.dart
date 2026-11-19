import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

const _documents = MethodChannel('quiz_trainer/documents');
const _bankExtensions = ['txt', 'json', 'pdf'];

Future<PlatformFile?> pickBankFile({bool explanations = false}) async {
  if (Platform.isAndroid) {
    final file = await _documents.invokeMapMethod<String, dynamic>(
      'pickBankFile',
      {'explanations': explanations},
    );
    return file == null
        ? null
        : PlatformFile(
            name: file['name'] as String,
            path: file['path'] as String,
            size: file['size'] as int,
          );
  }
  final result = await FilePicker.platform.pickFiles(
    dialogTitle: '选择题库文档',
    type: FileType.custom,
    allowedExtensions: [..._bankExtensions, if (explanations) 'docx'],
    lockParentWindow: true,
  );
  return result?.files.single;
}

Future<String> readBankFile(PlatformFile selected) async {
  final path = selected.path;
  if (path == null) throw const FormatException('无法读取所选文件。');
  if (selected.size > 50 * 1024 * 1024) {
    throw const FormatException('题库文件超过 50 MB。');
  }
  final extension = selected.extension?.toLowerCase();
  if (extension == 'docx') {
    return readWordText(await File(path).readAsBytes());
  }
  if (!_bankExtensions.contains(extension)) {
    throw const FormatException('请选择 TXT、JSON 或 PDF 题库文件。');
  }
  if (extension != 'pdf') {
    return utf8.decode(await File(path).readAsBytes());
  }

  await pdfrxFlutterInitialize();
  final document = await PdfDocument.openFile(path);
  try {
    final pages = <String>[];
    for (final page in document.pages) {
      final text = await page.loadText();
      pages.add(text?.fullText ?? '');
    }
    if (pages.every((page) => page.trim().isEmpty)) {
      throw const FormatException('PDF 没有可提取的文字，请先转换成推荐的 TXT 模板。');
    }
    return pages.join('\u000c');
  } finally {
    await document.dispose();
  }
}

String readWordText(List<int> bytes) {
  const ns = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
  final archive = ZipDecoder().decodeBytes(bytes);
  final body = archive.findFile('word/document.xml');
  if (body == null || body.size > 16 * 1024 * 1024) {
    throw const FormatException('Word 正文缺失或超过 16 MB。');
  }
  if (archive.files.any((file) => file.name.startsWith('word/media/'))) {
    throw const FormatException('该 Word 含图片。请将文字和解析图片分别导入，以保留图文对应。');
  }
  final xml = XmlDocument.parse(utf8.decode(body.content));
  return xml
      .findAllElements('p', namespaceUri: ns)
      .map(
        (p) => p
            .findAllElements('*', namespaceUri: ns)
            .map(
              (node) => switch (node.name.local) {
                't' => node.innerText,
                'br' || 'cr' || 'tab' => ' ',
                _ => '',
              },
            )
            .join(),
      )
      .join('\n');
}

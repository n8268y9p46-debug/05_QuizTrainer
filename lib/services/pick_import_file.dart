import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

const _documents = MethodChannel('quiz_trainer/documents');
const _bankExtensions = ['txt', 'json', 'pdf'];

Future<PlatformFile?> pickBankFile() async {
  if (Platform.isAndroid) {
    final file = await _documents.invokeMapMethod<String, dynamic>(
      'pickBankFile',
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
    allowedExtensions: _bankExtensions,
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

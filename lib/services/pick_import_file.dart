import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:pdfrx/pdfrx.dart';

Future<String> readBankFile(PlatformFile selected) async {
  final path = selected.path;
  if (path == null) throw const FormatException('无法读取所选文件。');
  if (selected.size > 50 * 1024 * 1024) {
    throw const FormatException('题库文件超过 50 MB。');
  }
  if (selected.extension?.toLowerCase() != 'pdf') {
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

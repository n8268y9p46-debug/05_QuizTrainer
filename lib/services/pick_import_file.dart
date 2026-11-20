import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

const _documents = MethodChannel('quiz_trainer/documents');
const maxBankFileBytes = 50 * 1024 * 1024;
const _bankExtensions = ['txt', 'json', 'pdf', 'docx', 'csv', 'tsv'];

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
    allowedExtensions: _bankExtensions,
    lockParentWindow: true,
  );
  return result?.files.single;
}

Future<String> readBankFile(PlatformFile selected) async {
  final path = selected.path;
  if (path == null) throw const FormatException('无法读取所选文件。');
  if (selected.size > maxBankFileBytes) {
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
    final text = utf8.decode(await File(path).readAsBytes());
    if (extension == 'csv' || extension == 'tsv') {
      return tableToJson(text, extension == 'csv' ? ',' : '\t');
    }
    return text;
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
      .map((p) {
        final paragraph = p
            .findAllElements('*', namespaceUri: ns)
            .map(
              (node) => switch (node.name.local) {
                't' => node.innerText,
                'br' || 'cr' => '\n',
                'tab' => ' ',
                _ => '',
              },
            )
            .join();
        final joined = paragraph.replaceAll('\n', ' ');
        return RegExp(r'^[A-Za-z]+[\d-]+\s+.*[（(【](?:参考答案|正确答案|答案)\s*[:：]')
                .hasMatch(joined)
            ? joined
            : paragraph;
      })
      .join('\n');
}

String tableToJson(String input, String separator) {
  final rows = <List<String>>[];
  var row = <String>[];
  var cell = StringBuffer();
  var quoted = false;
  input = input
      .replaceFirst('\uFEFF', '')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n');
  for (var i = 0; i <= input.length; i++) {
    final c = i == input.length ? '\n' : input[i];
    if (c == '"') {
      if (quoted && i + 1 < input.length && input[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (!quoted && (c == separator || c == '\n')) {
      row.add(cell.toString().trim());
      cell = StringBuffer();
      if (c == '\n') {
        if (row.any((v) => v.isNotEmpty)) rows.add(row);
        row = [];
      }
    } else {
      cell.write(c);
    }
  }
  if (quoted || rows.isEmpty) throw const FormatException('表格为空或引号未闭合。');
  const aliases = {
    '题号': 'id',
    '题型': 'type',
    '题干': 'stem',
    '题目': 'stem',
    '答案': 'answer',
    '正确答案': 'answer',
    '解析': 'explanation',
    '章节': 'category',
  };
  final keys = rows
      .removeAt(0)
      .map((v) => aliases[v] ?? v.replaceFirst(RegExp(r'^选项(?=[A-H]$)'), ''))
      .toList();
  if (!keys.contains('id') || keys.toSet().length != keys.length)
    throw const FormatException('表头需要题号或 id，且列名不能重复。');
  return jsonEncode(
    rows.map((r) {
      if (r.length != keys.length) return {'conflict': '表格列数与表头不一致', '原文': r};
      final fields = Map.fromIterables(keys, r);
      final labels = 'ABCDEFGH'
          .split('')
          .where((k) => fields[k]?.isNotEmpty == true);
      return {
        ...fields,
        'labels': labels.toList(),
        'options': [for (final k in labels) fields[k]],
      };
    }).toList(),
  );
}

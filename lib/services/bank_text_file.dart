import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'pick_import_file.dart';

enum BankTextFormat { txt, docx }

Future<PlatformFile> cacheBankText(String text) async {
  final bytes = utf8.encode(text);
  if (bytes.length > maxBankFileBytes) {
    throw const FormatException('粘贴文字超过 50 MB。');
  }
  final temporary = await getTemporaryDirectory();
  final directory = await temporary.createTemp('quiz_bank_text_');
  const name = '粘贴文字.txt';
  final file = File.fromUri(directory.uri.resolve(name));
  await file.writeAsBytes(bytes, flush: true);
  return PlatformFile(name: name, path: file.path, size: bytes.length);
}

String pastedBankTextForRecognition(String text) {
  // Some assistants wrap their entire answer in a single Markdown code block.
  final match = RegExp(
    r'^\x60{3}(?:txt|text|plaintext|json)?[ \t]*\r?\n([\s\S]+?)\r?\n\x60{3}$',
    caseSensitive: false,
  ).firstMatch(text.trim());
  if (match == null ||
      const LineSplitter()
          .convert(match[1]!)
          .any((line) => line.trimLeft().startsWith('\x60\x60\x60'))) {
    return text;
  }
  return match[1]!;
}

Future<bool> exportBankText(PlatformFile draft, BankTextFormat format) async {
  final original = await File(draft.path!).readAsBytes();
  final Uint8List bytes;
  switch (format) {
    case BankTextFormat.txt:
      bytes = original;
    case BankTextFormat.docx:
      bytes = await Isolate.run(() => _encodeDocx(utf8.decode(original)));
  }

  final stamp = DateTime.now().microsecondsSinceEpoch;
  final extension = format.name;
  final name = '题库原文-$stamp.$extension';
  final staging = Platform.isIOS
      ? File.fromUri(
          (await getApplicationDocumentsDirectory()).uri.resolve(name),
        )
      : null;
  String? destination;
  try {
    destination = await FilePicker.platform.saveFile(
      dialogTitle: '保存题库原文',
      fileName: name,
      type: FileType.custom,
      allowedExtensions: [extension],
      bytes: bytes,
      lockParentWindow: true,
    );
    return destination != null;
  } finally {
    // file_picker stages iOS exports in Documents. Remove its source copy after
    // export or cancellation, unless the picker chose that very same location.
    if (staging != null && destination != staging.path) {
      try {
        if (await staging.exists() &&
            (destination == null ||
                !await FileSystemEntity.identical(staging.path, destination))) {
          await staging.delete();
        }
      } on FileSystemException {
        // The picker or the OS can remove the staging file first.
      }
    }
  }
}

Uint8List _encodeDocx(String text) {
  if (RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\uFFFE\uFFFF]').hasMatch(text)) {
    throw const FormatException('原文含有 Word 不支持的控制字符，请选择 TXT。');
  }

  const escape = HtmlEscape(HtmlEscapeMode.element);
  final body = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>',
  );
  for (final line in text.split(RegExp(r'\r\n|\r|\n'))) {
    body.write('<w:p><w:r>');
    final runs = line.split('\t');
    for (var i = 0; i < runs.length; i++) {
      if (i > 0) body.write('<w:tab/>');
      body
        ..write('<w:t xml:space="preserve">')
        ..write(escape.convert(runs[i]))
        ..write('</w:t>');
    }
    body.write('</w:r></w:p>');
  }
  body.write('</w:body></w:document>');

  final archive = Archive();
  for (final entry in {
    '[Content_Types].xml':
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '</Types>',
    '_rels/.rels':
        '<?xml version="1.0" encoding="UTF-8"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>',
    'word/document.xml': body.toString(),
  }.entries) {
    final bytes = utf8.encode(entry.value);
    archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
  }
  return ZipEncoder().encodeBytes(archive);
}

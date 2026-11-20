import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

/// Both engines receive extracted document text and run in a worker isolate.
Future<String> applyBankRule(
  String script,
  String text, {
  bool javascript = false,
}) async {
  if (script.trim().isEmpty) return text;
  if (script.length > 32768 ||
      text.length > 8 * 1024 * 1024 ||
      script.contains('\u0000') ||
      text.contains('\u0000')) {
    throw const FormatException('规则或输入过长，或包含无效字符。');
  }
  return Isolate.run(() {
    final lib = Platform.isIOS
        ? DynamicLibrary.process()
        : DynamicLibrary.open(
            Platform.isWindows ? 'quiz_rules.dll' : 'libquiz_rules.so',
          );
    final run = lib
        .lookupFunction<
          Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Int32>),
          Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Int32>)
        >(javascript ? 'quiz_js_rule' : 'quiz_rule');
    final release = lib
        .lookupFunction<
          Void Function(Pointer<Utf8>),
          void Function(Pointer<Utf8>)
        >('quiz_rule_free');
    return using((arena) {
      final ok = arena<Int32>();
      final output = run(
        (javascript ? '(function(text){\n"use strict";\n$script\n})' : script)
            .toNativeUtf8(allocator: arena),
        text.toNativeUtf8(allocator: arena),
        ok,
      );
      if (output == nullptr) throw const FormatException('运行规则时内存不足。');
      try {
        final value = output.toDartString();
        if (ok.value == 0) {
          throw FormatException(
            '${javascript ? "JavaScript" : "Lua"} 规则执行失败：$value',
          );
        }
        return value;
      } finally {
        release(output);
      }
    });
  });
}

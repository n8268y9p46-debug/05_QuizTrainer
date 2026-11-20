import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

/// Input and output are document text. No host callbacks are exposed to Lua.
Future<String> applyBankRule(String script, String text) async {
  if (script.trim().isEmpty) return text;
  if (script.length > 32768 ||
      text.length > 8 * 1024 * 1024 ||
      script.contains('\u0000') ||
      text.contains('\u0000')) {
    throw const FormatException('规则或输入过长，或包含无效字符。');
  }
  return Isolate.run(() {
    final lib = DynamicLibrary.open(
      Platform.isWindows ? 'quiz_rules.dll' : 'libquiz_rules.so',
    );
    final run = lib
        .lookupFunction<
          Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Int32>),
          Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Int32>)
        >('quiz_rule');
    final release = lib
        .lookupFunction<
          Void Function(Pointer<Utf8>),
          void Function(Pointer<Utf8>)
        >('quiz_rule_free');
    return using((arena) {
      final ok = arena<Int32>();
      final output = run(
        script.toNativeUtf8(allocator: arena),
        text.toNativeUtf8(allocator: arena),
        ok,
      );
      if (output == nullptr) throw const FormatException('运行规则时内存不足。');
      try {
        final value = output.toDartString();
        if (ok.value == 0) throw FormatException('Lua 规则执行失败：$value');
        return value;
      } finally {
        release(output);
      }
    });
  });
}

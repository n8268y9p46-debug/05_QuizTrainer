// ============================================================================
// recognition/diagnostics.dart —— 未知桶 / 句式统计 / 导入报告
//
// 旧项目里最有用的一个工具：把所有没认出来的行做「形状归一化」，
// 按次数排序，就知道该补哪条规则。11 万条未识别，往往只要改前 3 个模板。
//
// 用法：
//   final diag = RecognitionDiagnostics();
//   for (final line in lines) diag.record(line, pipe.classify(line));
//   print(diag.report());
// ============================================================================

import 'rule.dart';

class RecognitionDiagnostics {
  int total = 0;
  int matched = 0;
  int repaired = 0;
  int unmatched = 0;

  /// 各类别命中数（题干 / 选项 / 答案 …）。
  final Map<String, int> byCategory = {};

  /// 未识别行的「形状」计数，用来定位该补哪条规则。
  final Map<String, int> shapes = {};

  /// 保留几条原始样例，方便对照形状。
  final List<String> samples = [];
  static const int maxSamples = 20;

  /// 记录一行。
  void record(String line, Recognition? r) {
    total++;
    if (r == null) {
      unmatched++;
      final s = shapeOf(line);
      shapes[s] = (shapes[s] ?? 0) + 1;
      if (samples.length < maxSamples) samples.add(line.trim());
      return;
    }
    if (r.repaired) {
      repaired++;
    } else {
      matched++;
    }
    byCategory[r.category] = (byCategory[r.category] ?? 0) + 1;
  }

  /// 形状归一化：数字 → #，中文串 → 中，英文词 → A，空白折叠。
  ///
  /// 目的不是精确，而是让「同一种坏行」聚在一起。
  static String shapeOf(String line) {
    var s = line.trim();
    s = s.replaceAll(RegExp(r'\d+'), '#');
    s = s.replaceAll(RegExp(r'[\u4e00-\u9fff]+'), '中');
    s = s.replaceAll(RegExp(r"[A-Za-z][A-Za-z'’\-]*"), 'A');
    s = s.replaceAll(RegExp(r'\s+'), ' ');
    if (s.length > 80) s = '${s.substring(0, 80)}…';
    return s;
  }

  /// 命中率（0~1）。未识别为 0 时为 1。
  double get hitRate => total == 0 ? 1 : (total - unmatched) / total;

  /// 未识别行里最常见的 N 种形状，用于决定下一步补什么。
  List<MapEntry<String, int>> topShapes({int n = 12}) {
    final list = shapes.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return list.take(n).toList();
  }

  /// 生成一份可以直接给用户看的报告。
  String report({int top = 12}) {
    final b = StringBuffer();
    b.writeln('识别情况：共 $total 行');
    b.writeln('  · 规则命中：$matched');
    b.writeln('  · 修复命中：$repaired（数据已标记为「推断」）');
    b.writeln('  · 未识别：$unmatched（${(hitRate * 100).toStringAsFixed(1)}% 命中率）');
    if (byCategory.isNotEmpty) {
      b.writeln('  类别分布：');
      final cats = byCategory.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      for (final e in cats.take(8)) {
        b.writeln('    ${e.key}: ${e.value}');
      }
    }
    if (shapes.isNotEmpty) {
      b.writeln('  未识别最多的形状（补规则优先看这里）：');
      for (final e in topShapes(n: top)) {
        b.writeln('    ${e.value.toString().padLeft(6)}  ${e.key}');
      }
    }
    return b.toString();
  }
}

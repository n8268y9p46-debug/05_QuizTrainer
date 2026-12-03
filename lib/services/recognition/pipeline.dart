// ============================================================================
// recognition/pipeline.dart —— 两段式识别流水线
//
// 用法：
//   final pipe = RecognitionPipeline(rules: [...], repairs: [...]);
//   final r = pipe.classify('A. 选项一');
//   if (r == null) { /* 进未知桶 */ } else { /* r.category / r.text('...') */ }
//
// 流水线顺序（不要调换）：
//   1. 预筛：取「含关键字」的候选规则，按注册顺序排列；
//   2. 严格规则逐条 firstMatch，命中即返回；
//   3. 全部落空 → 依次尝试修复步骤，命中则标记 repaired；
//   4. 仍未命中 → 返回 null，由调用方放进未知桶。
//
// 为什么修复必须放最后：宽松规则会抢走本该由严格规则处理的行，
// 导致字段解析错误却不易察觉（旧项目踩过）。
// ============================================================================

import 'rule.dart';

class RecognitionPipeline {
  final List<Rule> rules;
  final List<RepairStep> repairs;

  /// 关键字 → 规则下标（可能有多个规则共用同一关键字）。
  final Map<String, List<int>> _byKeyword = {};

  /// 没有关键字的规则：每次都要试。
  final List<int> _always = [];

  RecognitionPipeline({
    required this.rules,
    this.repairs = const [],
  }) {
    for (var i = 0; i < rules.length; i++) {
      final kws = rules[i].keywords;
      if (kws.isEmpty) {
        _always.add(i);
      } else {
        for (final k in kws) {
          _byKeyword.putIfAbsent(k, () => []).add(i);
        }
      }
    }
  }

  /// 识别一行。返回 null 表示未识别。
  Recognition? classify(String raw) {
    final line = raw.trim();
    if (line.isEmpty) return null;

    // 1) 严格规则（按注册顺序 = 优先级）
    for (final i in _candidates(line)) {
      final m = rules[i].pattern.firstMatch(line);
      if (m != null) {
        return Recognition(
          category: rules[i].category,
          ruleId: rules[i].id,
          match: m,
        );
      }
    }

    // 2) 修复步骤（永远在最后）
    for (final r in repairs) {
      final m = r.pattern.firstMatch(line);
      if (m != null) {
        return Recognition(
          category: r.category,
          ruleId: r.id,
          match: m,
          repaired: true,
          note: r.note,
        );
      }
    }
    return null;
  }

  /// 批量识别，返回与输入等长的结果数组（未识别为 null）。
  List<Recognition?> classifyAll(Iterable<String> lines) =>
      lines.map(classify).toList();

  /// 候选规则下标：包含关键字的规则 + 无关键字规则，按注册顺序排序。
  ///
  /// 这里是「关键字预筛」的核心：一条 20 条规则的流水线，每行平均只试
  /// 2～3 条正则。规则多了以后收益更明显。
  List<int> _candidates(String line) {
    final set = <int>{..._always};
    for (final entry in _byKeyword.entries) {
      if (line.contains(entry.key)) {
        set.addAll(entry.value);
      }
    }
    final list = set.toList()..sort();
    return list;
  }
}

// ============================================================================
// recognition/rule.dart —— 识别规则与修复步骤
//
// 设计要点（来自旧项目的经验）：
//   1. 规则带「关键字」用于预筛：一行里没有关键字就不去试这条规则，
//      避免每条正则都跑一遍；
//   2. 规则按列表顺序即优先级，严格规则放前面；
//   3. 修复步骤（RepairStep）单独一类，永远排在全部规则之后跑，
//      命中后必须记录 note，用于给数据打「推断」标记。
// ============================================================================

/// 一条识别规则。
class Rule {
  /// 规则的唯一名，用于统计与调试（例如 "question_no"）。
  final String id;

  /// 命中后归入的类别（例如 "题干" / "选项" / "答案"）。
  final String category;

  /// 预筛关键字：为空表示「所有行都试」。
  final List<String> keywords;

  /// 锚定正则，建议 ^...$。
  final RegExp pattern;

  const Rule({
    required this.id,
    required this.category,
    required this.pattern,
    this.keywords = const [],
  });
}

/// 修复步骤：主规则都没命中时才尝试的宽松规则。
class RepairStep {
  final String id;
  final String category;

  /// 宽松正则（允许缺字段、乱空格、中文标点等）。
  final RegExp pattern;

  /// 命中后写在数据上的说明，例如「选项缺少字母前缀，按行序推断」。
  final String note;

  const RepairStep({
    required this.id,
    required this.category,
    required this.pattern,
    required this.note,
  });
}

/// 一次识别的结果。
class Recognition {
  final String category;
  final String ruleId;

  /// 命中的 Match，调用方用它取分组。
  final RegExpMatch match;

  /// true 表示来自修复步骤（宽松规则），应当被标记为「推断」。
  final bool repaired;

  /// 修复时的说明；正常命中为 null。
  final String? note;

  const Recognition({
    required this.category,
    required this.ruleId,
    required this.match,
    this.repaired = false,
    this.note,
  });

  /// 安全取命名分组：不存在时返回 null，不抛异常。
  String? text(String name) {
    try {
      return match.namedGroup(name);
    } catch (_) {
      return null;
    }
  }

  /// 安全取位置分组。
  String? group(int index) {
    try {
      return match.group(index);
    } catch (_) {
      return null;
    }
  }

  @override
  String toString() =>
      'Recognition($category, rule=$ruleId${repaired ? ", repaired" : ""})';
}

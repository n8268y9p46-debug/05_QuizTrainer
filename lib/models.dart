// ============================================================================
// models.dart —— 核心数据模型
//
// 这里只放「数据结构」，不放业务逻辑；业务逻辑在 exam_engine.dart。
// 扩展方式：
//   · 新增字段 → 在 Question 里加 final 字段，并在 fromMap/toMap 里补一行；
//   · 新增题型 → 扩展 QuestionType，然后到 exam_engine.dart 里处理判分；
//   · 新增题库来源 → 到 services/bank_repository.dart 里加导入器。
// ============================================================================

/// 题型。目前只区分单选/多选，后续如需判断、填空、主观题，在这里追加。
enum QuestionType {
  single('单选题'),
  multiple('多选题'),
  judgment('判断题');

  final String label;
  const QuestionType(this.label);
}

QuestionType questionTypeFromString(String? s) {
  final v = (s ?? '').trim().toLowerCase();
  if (v.contains('多选') || v == 'multiple' || v == 'multi') {
    return QuestionType.multiple;
  }
  if (v.contains('判断') ||
      v == 'judgment' ||
      v == 'judge' ||
      v == 'true_false' ||
      v == 'true-false' ||
      v == 'tf' ||
      v == 'boolean') {
    return QuestionType.judgment;
  }
  return QuestionType.single;
}

/// 一道题。
class Question {
  /// 题号：优先用题库里的原始编号，没有就用「题库id#序号」。
  final String id;

  final QuestionType type;

  /// 题干（不含选项）。
  final String stem;

  /// 选项文本，按原始顺序（A、B、C、D ...）。打乱发生在展示层，不改这里。
  final List<String> options;

  /// 正确选项的**原始下标**集合，例如 {0, 2} 表示 A、C。
  final Set<int> answer;

  /// 原题解析，可为空（导入时未必带解析）。
  final String? explanation;
  final List<String> explanationImages;
  final int? sourcePage;

  final String? subject; // 科目
  final String? category; // 章节 / 知识点分类

  const Question({
    required this.id,
    required this.type,
    required this.stem,
    required this.options,
    required this.answer,
    this.explanation,
    this.explanationImages = const [],
    this.sourcePage,
    this.subject,
    this.category,
  });

  /// 从通用 Map 构造。导入器把各种格式先转成这个 Map，再统一走这里。
  factory Question.fromMap(Map<String, dynamic> m, {String fallbackId = ''}) {
    final rawOptions = (m['options'] as List?) ?? const [];
    final options = rawOptions.map((e) => e.toString()).toList();

    // 答案支持三种写法：["A","C"]、["0","2"]、"{0,2}"
    final rawAnswer = m['answer'];
    final Set<int> answer = {};
    if (rawAnswer is List) {
      for (final a in rawAnswer) {
        final idx = _optionIndex(a.toString(), options.length);
        if (idx >= 0) answer.add(idx);
      }
    } else if (rawAnswer is String) {
      for (final ch in rawAnswer.toUpperCase().split('')) {
        final idx = _optionIndex(ch, options.length);
        if (idx >= 0) answer.add(idx);
      }
    }

    return Question(
      id: (m['id'] ?? fallbackId).toString(),
      type: m['type'] is QuestionType
          ? m['type'] as QuestionType
          : m['type'] == 'judgment'
          ? QuestionType.judgment
          : questionTypeFromString(m['type']?.toString()),
      stem: (m['stem'] ?? m['question'] ?? '').toString(),
      options: options,
      answer: answer,
      explanation: m['explanation']?.toString(),
      explanationImages:
          (m['explanationImages'] as List?)?.cast<String>() ?? const [],
      sourcePage: m['sourcePage'] as int?,
      subject: m['subject']?.toString(),
      category: m['category']?.toString(),
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'type': type.name,
    'stem': stem,
    'options': options,
    'answer': answer.toList()..sort(),
    'explanation': explanation,
    'explanationImages': explanationImages,
    'sourcePage': sourcePage,
    'subject': subject,
    'category': category,
  };

  Question copyWith({
    String? id,
    QuestionType? type,
    String? stem,
    List<String>? options,
    Set<int>? answer,
    String? explanation,
    List<String>? explanationImages,
    String? subject,
    String? category,
  }) {
    return Question(
      id: id ?? this.id,
      type: type ?? this.type,
      stem: stem ?? this.stem,
      options: options ?? this.options,
      answer: answer ?? this.answer,
      explanation: explanation ?? this.explanation,
      explanationImages: explanationImages ?? this.explanationImages,
      sourcePage: sourcePage,
      subject: subject ?? this.subject,
      category: category ?? this.category,
    );
  }

  /// "A"/"B"/"0"/"1" → 下标；无法识别返回 -1。
  static int _optionIndex(String token, int length) {
    final t = token.trim().toUpperCase();
    if (t.isEmpty) return -1;
    final code = t.codeUnitAt(0);
    if (code >= 65 && code <= 90) {
      final idx = code - 65; // A → 0
      return idx < length ? idx : -1;
    }
    final n = int.tryParse(t);
    if (n != null && n >= 0 && n < length) return n;
    return -1;
  }
}

class ImportIssue {
  final String source, kind, reason, raw;
  final Map<String, dynamic> fields;
  final bool pending;
  const ImportIssue(
    this.source,
    this.kind,
    this.reason,
    this.raw,
    this.fields, {
    this.pending = false,
  });
  Map<String, dynamic> toMap() => {
    'source': source,
    'kind': kind,
    'reason': reason,
    'raw': raw,
    'fields': fields,
    'pending': pending,
  };
  factory ImportIssue.fromMap(Map m) => ImportIssue(
    m['source'],
    m['kind'],
    m['reason'],
    m['raw'],
    Map<String, dynamic>.from(m['fields']),
    pending: m['pending'] == true,
  );
}

/// 一个题库。
class QuestionBank {
  final String id;
  final String name;

  /// 题库来源说明，导入时填写（文件路径、来源网站等），仅用于展示。
  final String? source;

  final List<Question> questions;
  final Map<String, Object?> pendingAnswers;
  final Map<String, String> pendingExplanations;
  final String explanationRule;
  final Map<String, String> javascriptRules;
  String ruleFor(String purpose) =>
      javascriptRules[purpose] ??
      (purpose == 'explanations' ? explanationRule : '');
  final List<ImportIssue> importIssues;
  QuestionBank revised({
    List<Question>? questions,
    List<ImportIssue>? importIssues,
    Map<String, Object?>? pendingAnswers,
    Map<String, String>? pendingExplanations,
    String? source,
    String? explanationRule,
    Map<String, String>? javascriptRules,
  }) => QuestionBank(
    id: id,
    name: name,
    source: source ?? this.source,
    explanationRule: explanationRule ?? this.explanationRule,
    javascriptRules: javascriptRules ?? this.javascriptRules,
    questions: questions ?? this.questions,
    importIssues: importIssues ?? this.importIssues,
    pendingAnswers: pendingAnswers ?? this.pendingAnswers,
    pendingExplanations: pendingExplanations ?? this.pendingExplanations,
  );

  const QuestionBank({
    required this.id,
    required this.name,
    required this.questions,
    this.source,
    this.pendingAnswers = const {},
    this.pendingExplanations = const {},
    this.explanationRule = '',
    this.javascriptRules = const {},
    this.importIssues = const [],
  });

  int get length => questions.length;

  int get singleCount =>
      questions.where((q) => q.type != QuestionType.multiple).length;

  int get multipleCount =>
      questions.where((q) => q.type == QuestionType.multiple).length;

  List<Question> byType(QuestionType t) => questions
      .where(
        (q) =>
            q.type == t ||
            (t == QuestionType.single && q.type == QuestionType.judgment),
      )
      .toList();

  int get readyCount => questions.where((q) => q.answer.isNotEmpty).length;
}

/// 抽题的两种口径：按比例 / 按绝对数量。
enum SelectionMode { ratio, absolute }

/// 考试模式：考卷模式（交卷后统一出答案）/ 纠错模式（选完立刻出答案）。
enum ExamMode { exam, practice }

extension ExamModeLabel on ExamMode {
  String get label => this == ExamMode.exam ? '考卷模式' : '纠错模式';
  String get description =>
      this == ExamMode.exam ? '交卷后统一查看答案与解析' : '每答一题立刻显示对错';
}

/// 本场考试的配置。
class ExamConfig {
  String bankId;
  bool customScore;
  int maximumUnits;
  int passUnits;
  int? multiplePercent;

  // Scores use half-point units. A null plan means the chosen split
  // cannot give every question of a type the same positive unit value.
  ({int single, int multiple})? pointPlan(int singles, int multiples) {
    final total = singles + multiples;
    if (total == 0 ||
        maximumUnits <= 0 ||
        passUnits < 0 ||
        passUnits > maximumUnits) {
      return null;
    }
    final share = multiplePercent;
    if (share == null) {
      if (maximumUnits % total != 0) return null;
      final units = maximumUnits ~/ total;
      return (single: units, multiple: units);
    }
    if (share < 0 || share > 100 || maximumUnits * share % 100 != 0) {
      return null;
    }
    final multiUnits = maximumUnits * share ~/ 100;
    final singleUnits = maximumUnits - multiUnits;
    bool fits(int count, int units) =>
        count == 0 ? units == 0 : units >= count && units % count == 0;
    if (!fits(singles, singleUnits) || !fits(multiples, multiUnits)) {
      return null;
    }
    return (
      single: singles == 0 ? 0 : singleUnits ~/ singles,
      multiple: multiples == 0 ? 0 : multiUnits ~/ multiples,
    );
  }

  /// 总题数（绝对数量模式下由单选+多选自动求和，这里仍保留以便界面显示）。
  int totalCount;

  SelectionMode selectionMode;

  /// ratio 模式：单选占比 0~1，多选为剩余部分。
  double singleRatio;

  /// absolute 模式：单选、多选各多少题。
  int singleCount;
  int multipleCount;

  /// 考试时长（分钟），到点自动交卷。
  int durationMinutes;

  /// 是否打乱选项顺序。学习/复盘时可关闭，模拟考建议开启。
  bool shuffleOptions;

  ExamMode mode;

  ExamConfig({
    required this.bankId,
    this.customScore = false,
    this.maximumUnits = 200,
    this.passUnits = 120,
    this.multiplePercent,
    this.totalCount = 40,
    this.selectionMode = SelectionMode.ratio,
    this.singleRatio = 0.5,
    this.singleCount = 20,
    this.multipleCount = 20,
    this.durationMinutes = 60,
    this.shuffleOptions = true,
    this.mode = ExamMode.exam,
  });

  Map<String, dynamic> toMap() => {
    'bankId': bankId,
    'customScore': customScore,
    'maximumUnits': maximumUnits,
    'passUnits': passUnits,
    'multiplePercent': multiplePercent,
    'totalCount': totalCount,
    'selectionMode': selectionMode.name,
    'singleRatio': singleRatio,
    'singleCount': singleCount,
    'multipleCount': multipleCount,
    'durationMinutes': durationMinutes,
    'shuffleOptions': shuffleOptions,
    'mode': mode.name,
  };

  factory ExamConfig.fromMap(Map<String, dynamic> m) => ExamConfig(
    customScore: m['customScore'] == true,
    maximumUnits: m['maximumUnits'] as int? ?? 200,
    passUnits: m['passUnits'] as int? ?? 120,
    multiplePercent: m['multiplePercent'] as int?,
    bankId: (m['bankId'] ?? '').toString(),
    totalCount: (m['totalCount'] as num?)?.toInt() ?? 40,
    selectionMode: m['selectionMode'] == 'absolute'
        ? SelectionMode.absolute
        : SelectionMode.ratio,
    singleRatio: (m['singleRatio'] as num?)?.toDouble() ?? 0.5,
    singleCount: (m['singleCount'] as num?)?.toInt() ?? 20,
    multipleCount: (m['multipleCount'] as num?)?.toInt() ?? 20,
    durationMinutes: (m['durationMinutes'] as num?)?.toInt() ?? 60,
    shuffleOptions: m['shuffleOptions'] as bool? ?? true,
    mode: m['mode'] == 'practice' ? ExamMode.practice : ExamMode.exam,
  );
}

/// 一道「已准备好展示」的题：包含选项的展示顺序。
class PreparedQuestion {
  final Question question;

  /// displayOrder[i] = 展示在第 i 位的选项的**原始下标**。
  /// 未打乱时就是 [0,1,2,...]。
  final List<int> displayOrder;

  const PreparedQuestion({required this.question, required this.displayOrder});

  /// 按展示顺序排列后的选项文本。
  List<String> get options =>
      displayOrder.map((i) => question.options[i]).toList();

  /// 正确选项在**展示顺序**中的下标集合。
  Set<int> get correctDisplayIndices {
    final out = <int>{};
    for (var i = 0; i < displayOrder.length; i++) {
      if (question.answer.contains(displayOrder[i])) out.add(i);
    }
    return out;
  }

  bool get isMultiple => question.type == QuestionType.multiple;
}

/// 一场考试（或练习）的运行时状态。
class ExamSession {
  final ExamConfig config;
  final List<PreparedQuestion> questions;

  /// key = 题目在 questions 中的下标；value = 用户选择的展示顺序下标集合。
  final Map<int, Set<int>> answers = {};

  /// 每题作答时间点，用于复盘排序（可为空）。
  final Map<int, DateTime> answeredAt = {};

  final DateTime startedAt;

  ExamSession({
    required this.config,
    required this.questions,
    DateTime? startedAt,
  }) : startedAt = startedAt ?? DateTime.now();

  DateTime get deadline =>
      startedAt.add(Duration(minutes: config.durationMinutes));

  Duration get remaining {
    final left = deadline.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  int get answeredCount => answers.values.where((v) => v.isNotEmpty).length;

  void answer(int index, Set<int> selected) {
    answers[index] = selected;
    answeredAt[index] = DateTime.now();
  }

  void clearAnswer(int index) {
    answers[index] = {};
  }
}

/// 一次判分的结果。
class ScoreResult {
  final int total;
  final int correct;
  final int wrong;
  final int blank;
  final int? earnedUnits;
  final int maximumUnits;
  final int passUnits;
  int get displayedUnits => earnedUnits ?? score100 * 2;
  bool get passed => total > 0 && displayedUnits >= passUnits;
  static String points(int units) =>
      units.isEven ? (units ~/ 2).toString() : (units / 2).toString();

  const ScoreResult({
    required this.total,
    required this.correct,
    required this.wrong,
    required this.blank,
    this.earnedUnits,
    this.maximumUnits = 200,
    this.passUnits = 120,
  });

  double get accuracy => total == 0 ? 0 : correct / total;

  int get score100 => (accuracy * 100).round();
}

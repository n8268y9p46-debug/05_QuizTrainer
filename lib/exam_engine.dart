// ============================================================================
// exam_engine.dart —— 抽题、打乱、判分
//
// 这一层是纯函数（除了随机数），不碰 UI、不碰存储，方便单元测试。
// 想改抽题策略，只改 selectQuestions()；想改打乱规则，只改 prepare()。
// ============================================================================

import 'dart:math';

import 'models.dart';

class ExamEngine {
  final Random _rng;

  ExamEngine({Random? rng}) : _rng = rng ?? Random();

  // --------------------------------------------------------------------------
  // 抽题
  // --------------------------------------------------------------------------
  /// 按配置从题库里抽题。
  ///
  /// 规则：
  ///   1. ratio 模式：单选 = round(总数 × 单选占比)，多选 = 总数 - 单选；
  ///   2. absolute 模式：直接取设定的单选/多选数量；
  ///   3. 某类题不够时，缺口自动由另一类补足（保证总题数尽量达标）；
  ///   4. 题库总量不足时，返回题库里所有题。
  List<Question> selectQuestions(QuestionBank bank, ExamConfig config) {
    final singles = bank.byType(QuestionType.single);
    final multiples = bank.byType(QuestionType.multiple);

    int wantSingle;
    int wantMulti;

    if (config.selectionMode == SelectionMode.absolute) {
      wantSingle = config.singleCount;
      wantMulti = config.multipleCount;
    } else {
      final total = config.totalCount;
      wantSingle = (total * config.singleRatio).round();
      if (wantSingle < 0) wantSingle = 0;
      if (wantSingle > total) wantSingle = total;
      wantMulti = total - wantSingle;
    }

    // 缺口互补：单选不够拿多选顶，反之亦然。
    wantSingle = wantSingle.clamp(0, singles.length + multiples.length).toInt();
    wantMulti = wantMulti.clamp(0, singles.length + multiples.length).toInt();

    if (wantSingle > singles.length) {
      wantMulti += wantSingle - singles.length;
      wantSingle = singles.length;
    }
    if (wantMulti > multiples.length) {
      wantSingle += wantMulti - multiples.length;
      wantMulti = multiples.length;
    }
    wantSingle = wantSingle.clamp(0, singles.length).toInt();
    wantMulti = wantMulti.clamp(0, multiples.length).toInt();

    final picked = <Question>[
      ..._sample(singles, wantSingle),
      ..._sample(multiples, wantMulti),
    ];

    // 整卷再洗一次，避免单选总在前、多选总在后。
    picked.shuffle(_rng);
    return picked;
  }

  /// 从 [pool] 里随机取 [n] 个（不重复）。
  List<Question> _sample(List<Question> pool, int n) {
    if (n <= 0 || pool.isEmpty) return const [];
    if (n >= pool.length) return List.of(pool);
    final copy = List<Question>.of(pool);
    copy.shuffle(_rng);
    return copy.take(n).toList();
  }

  // --------------------------------------------------------------------------
  // 选项打乱
  // --------------------------------------------------------------------------
  /// 为每道题生成展示顺序。
  ///
  /// · shuffle == false → 原顺序（学习/复盘时保持 A/B/C/D 不变）
  /// · shuffle == true  → 每个选项随机换位（题干里的「选项 A」文字不会被改）
  List<PreparedQuestion> prepare(
    List<Question> questions, {
    required bool shuffle,
  }) {
    return questions.map((q) {
      final order = List<int>.generate(q.options.length, (i) => i);
      if (shuffle && order.length > 1) {
        order.shuffle(_rng);
      }
      return PreparedQuestion(question: q, displayOrder: order);
    }).toList();
  }

  // --------------------------------------------------------------------------
  // 判分
  // --------------------------------------------------------------------------
  /// 判一道题：多选题必须完全一致才算对。
  bool isCorrect(PreparedQuestion pq, Set<int> selected) {
    final correct = pq.correctDisplayIndices;
    if (correct.length != selected.length) return false;
    for (final c in correct) {
      if (!selected.contains(c)) return false;
    }
    return true;
  }

  ScoreResult score(ExamSession session) {
    final config = session.config;
    final multiples = session.questions
        .where((pq) => pq.question.type == QuestionType.multiple)
        .length;
    final plan = config.pointPlan(
      session.questions.length - multiples,
      multiples,
    );
    if (config.customScore && plan == null) throw StateError('本卷分值设置无效');
    var earned = 0;
    var correct = 0;
    var wrong = 0;
    var blank = 0;
    for (var i = 0; i < session.questions.length; i++) {
      final sel = session.answers[i] ?? const <int>{};
      if (sel.isEmpty) {
        blank++;
      } else if (isCorrect(session.questions[i], sel)) {
        correct++;
        if (config.customScore) {
          earned += session.questions[i].question.type == QuestionType.multiple
              ? plan!.multiple
              : plan!.single;
        }
      } else {
        wrong++;
      }
    }
    return ScoreResult(
      total: session.questions.length,
      correct: correct,
      wrong: wrong,
      blank: blank,
      earnedUnits: config.customScore ? earned : null,
      maximumUnits: config.customScore ? config.maximumUnits : 200,
      passUnits: config.customScore ? config.passUnits : 120,
    );
  }

  /// 把展示顺序的下标集合转回选项字母，便于展示与 AI 分析。
  /// 返回例如 "A、C"。
  static String lettersOf(Set<int> displayIndices) {
    if (displayIndices.isEmpty) return '';
    final list = displayIndices.toList()..sort();
    return list.map((i) => String.fromCharCode(65 + i)).join('、');
  }
}

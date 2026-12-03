// ============================================================================
// test/exam_engine_test.dart —— 抽题与打乱的单元测试
//
// 骨架阶段先放几条最基本的用例，保证核心逻辑（比例抽题、选项打乱、判分）
// 改动时不会悄悄坏掉。后续加功能请继续往这里加用例。
//
// 运行： flutter test
// ============================================================================

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:quiz_trainer/exam_engine.dart';
import 'package:quiz_trainer/models.dart';

QuestionBank _bank() {
  final qs = <Question>[];
  for (var i = 0; i < 30; i++) {
    qs.add(Question(
      id: 's$i',
      type: QuestionType.single,
      stem: '单选 $i',
      options: const ['A1', 'B1', 'C1', 'D1'],
      answer: {i % 4},
    ));
  }
  for (var i = 0; i < 10; i++) {
    qs.add(Question(
      id: 'm$i',
      type: QuestionType.multiple,
      stem: '多选 $i',
      options: const ['A1', 'B1', 'C1', 'D1'],
      answer: {0, 2},
    ));
  }
  return QuestionBank(id: 't', name: '测试题库', questions: qs);
}

void main() {
  test('加权半分按实际卷型判分，恰好及格', () {
    final engine = ExamEngine();
    final cfg = ExamConfig(bankId:'t', customScore:true, maximumUnits:10, passUnits:3, multiplePercent:70);
    final questions = _bank().questions;
    final session = ExamSession(config:cfg, questions:engine.prepare([questions.first,questions.last],shuffle:true));
    session.answer(0,session.questions.first.correctDisplayIndices);
    final result = engine.score(session);
    expect(result.displayedUnits,3);
    expect(result.blank,1);
    expect(result.passed,true);
    expect(ScoreResult.points(result.displayedUnits),'1.5');
    expect(cfg.pointPlan(2,1),isNull);
    expect(ExamConfig.fromMap(cfg.toMap()).pointPlan(1,1),cfg.pointPlan(1,1));
    expect(ExamConfig.fromMap({'bankId':'old'}).customScore,false);
  });
  test('均分与题型缺额按最终题数校验', () {
    final cfg=ExamConfig(bankId:'t',customScore:true, maximumUnits:200);
    expect(cfg.pointPlan(30,0),isNull);
    expect(cfg.pointPlan(20,20)?.single,5);
    cfg.multiplePercent=100;
    expect(cfg.pointPlan(0,20)?.multiple,10);
    expect(cfg.pointPlan(1,19),isNull);
  });
  test('比例抽题：50/50 应各取一半', () {
    final e = ExamEngine(rng: Random(1));
    final cfg = ExamConfig(
      bankId: 't',
      totalCount: 20,
      selectionMode: SelectionMode.ratio,
      singleRatio: 0.5,
    );
    final picked = e.selectQuestions(_bank(), cfg);
    expect(picked.length, 20);
    expect(picked.where((q) => q.type == QuestionType.single).length, 10);
    expect(picked.where((q) => q.type == QuestionType.multiple).length, 10);
  });

  test('绝对数量抽题：单选 5、多选 3', () {
    final e = ExamEngine(rng: Random(2));
    final cfg = ExamConfig(
      bankId: 't',
      selectionMode: SelectionMode.absolute,
      singleCount: 5,
      multipleCount: 3,
    );
    final picked = e.selectQuestions(_bank(), cfg);
    expect(picked.length, 8);
    expect(picked.where((q) => q.type == QuestionType.single).length, 5);
    expect(picked.where((q) => q.type == QuestionType.multiple).length, 3);
  });

  test('某类不够时由另一类补足', () {
    final e = ExamEngine(rng: Random(3));
    final cfg = ExamConfig(
      bankId: 't',
      selectionMode: SelectionMode.absolute,
      singleCount: 25,
      multipleCount: 10, // 题库只有 10 道多选
    );
    final picked = e.selectQuestions(_bank(), cfg);
    // 单选最多 30，多选最多 10 → 总数 35 仍可满足（25+10）
    expect(picked.length, 35);
  });

  test('不打乱时选项顺序与题库一致', () {
    final e = ExamEngine(rng: Random(4));
    final pq = e.prepare(_bank().questions.take(1).toList(), shuffle: false).first;
    expect(pq.displayOrder, [0, 1, 2, 3]);
    expect(pq.options.first, 'A1');
  });

  test('打乱后选项内容不丢失，答案映射正确', () {
    final e = ExamEngine(rng: Random(5));
    final q = _bank().questions.last; // 多选，答案 {0,2}
    for (var i = 0; i < 20; i++) {
      final pq = e.prepare([q], shuffle: true).first;
      expect(pq.options.toSet(), q.options.toSet());
      expect(pq.correctDisplayIndices.length, 2);
      // 映射回原始下标应当仍是 {0,2}
      final back = pq.correctDisplayIndices.map((d) => pq.displayOrder[d]).toSet();
      expect(back, {0, 2});
    }
  });

  test('判分：多选必须完全一致', () {
    final e = ExamEngine(rng: Random(6));
    final pq = e.prepare([_bank().questions.last], shuffle: false).first;
    expect(e.isCorrect(pq, {0, 2}), isTrue);
    expect(e.isCorrect(pq, {0}), isFalse);
    expect(e.isCorrect(pq, {0, 1, 2}), isFalse);
  });

  test('判分统计：对/错/未答', () {
    final e = ExamEngine(rng: Random(7));
    final picked = _bank().questions.take(3).toList();
    final session = ExamSession(
      config: ExamConfig(bankId: 't'),
      questions: e.prepare(picked, shuffle: false),
    );
    session.answer(0, picked[0].answer); // 对
    session.answer(1, {99}); // 错
    final r = e.score(session);
    expect(r.correct, 1);
    expect(r.wrong, 1);
    expect(r.blank, 1);
    expect(r.total, 3);
  });
}

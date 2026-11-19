// ============================================================================
// test/recognition_test.dart —— 识别流水线的最小回归示例
//
// 这里用一个「题库纯文本」的小场景演示三件事：
//   1. 严格规则按优先级命中；
//   2. 宽松修复只在前者全部落空时生效，并且带 note；
//   3. 未识别行走未知桶，并能统计出「形状」，指导下一步补规则。
//
// 运行： flutter test test/recognition_test.dart
// ============================================================================

import 'package:flutter_test/flutter_test.dart';
import 'package:quiz_trainer/services/recognition/diagnostics.dart';
import 'package:quiz_trainer/services/recognition/pipeline.dart';
import 'package:quiz_trainer/services/recognition/rule.dart';

RecognitionPipeline _pipeline() {
  return RecognitionPipeline(
    rules: [
      // 题号：1. / 1、 / 1)
      Rule(
        id: 'q_no',
        category: '题号',
        keywords: ['.', '、', ')', '）'],
        pattern: RegExp(r'^(\d{1,4})\s*[.、)）]\s*(.*)$'),
      ),
      // 选项：A. / A、 / A)
      Rule(
        id: 'opt',
        category: '选项',
        pattern: RegExp(r'^([A-Ha-h])\s*[.、)）]\s*(.+)$'),
      ),
      // 答案：答案：B / 答案 B
      Rule(
        id: 'ans',
        category: '答案',
        keywords: ['答案'],
        pattern: RegExp(r'^答案\s*[:：]?\s*([A-Ha-h]+)\s*$'),
      ),
      // 解析
      Rule(
        id: 'exp',
        category: '解析',
        keywords: ['解析'],
        pattern: RegExp(r'^解析\s*[:：]\s*(.+)$'),
      ),
    ],
    repairs: [
      // 修复：中文括号题号「（3）题干」
      RepairStep(
        id: 'q_no_fullwidth',
        category: '题号',
        pattern: RegExp(r'^[（(]\s*(\d{1,4})\s*[)）]\s*(.*)$'),
        note: '题号使用中文括号，按推断处理',
      ),
      // 修复：没有字母前缀、但以「选项」开头的行
      RepairStep(
        id: 'opt_plain',
        category: '选项',
        pattern: RegExp(r'^选项\s*[:：]\s*(.+)$'),
        note: '选项缺少字母前缀，按行序推断',
      ),
    ],
  );
}

void main() {
  group('严格规则', () {
    test('题号行', () {
      final r = _pipeline().classify('12. 以下哪个是正确的？');
      expect(r, isNotNull);
      expect(r!.category, '题号');
      expect(r.group(1), '12');
      expect(r.group(2), '以下哪个是正确的？');
      expect(r.repaired, isFalse);
    });

    test('选项行', () {
      final r = _pipeline().classify('B、选项二');
      expect(r!.category, '选项');
      expect(r.group(1), 'B');
      expect(r.group(2), '选项二');
    });

    test('答案行（中文冒号）', () {
      final r = _pipeline().classify('答案：AC');
      expect(r!.category, '答案');
      expect(r.group(1)!.toUpperCase(), 'AC');
    });
  });

  group('修复步骤', () {
    test('中文括号题号走修复，并带 note', () {
      final r = _pipeline().classify('（3）题干文字');
      expect(r!.category, '题号');
      expect(r.repaired, isTrue);
      expect(r.note, contains('中文括号'));
      expect(r.group(1), '3');
    });

    test('普通文本不会被宽松规则误吞', () {
      expect(_pipeline().classify('这是一个普通句子，没有任何标记'), isNull);
    });
  });

  group('未知桶与统计', () {
    test('未识别的行进入未知桶，形状可聚合', () {
      final pipe = _pipeline();
      final diag = RecognitionDiagnostics();
      final lines = [
        '1. 题干一',
        'A. 选项甲',
        '答案：A',
        '这是一段没有格式的说明文字',
        '另一段说明文字',
      ];
      for (final l in lines) {
        diag.record(l, pipe.classify(l));
      }
      expect(diag.total, 5);
      expect(diag.matched, 3);
      expect(diag.unmatched, 2);
      expect(diag.hitRate, closeTo(0.6, 0.001));
      // 两行文字形状相同（都是「中，中」这种），应聚合到同一条
      expect(diag.topShapes(n: 1).first.value, 2);
      expect(diag.report(), contains('未识别'));
    });

    test('修复命中也计入统计', () {
      final pipe = _pipeline();
      final diag = RecognitionDiagnostics();
      diag.record('（1）题干', pipe.classify('（1）题干'));
      expect(diag.repaired, 1);
      expect(diag.matched, 0);
      expect(diag.unmatched, 0);
    });
  });
}

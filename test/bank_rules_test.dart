import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quiz_trainer/models.dart';
import 'package:quiz_trainer/services/bank_import.dart';
import 'package:quiz_trainer/services/bank_repository.dart';
import 'package:quiz_trainer/services/bank_rule.dart';

void main() {
  test('题库规则按用途保存，旧版解析继续用 Lua', () async {
    final dir = await Directory.systemTemp.createTemp('quiz-rules');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/banks.json');
    await file.writeAsString(
      '[{"id":"a","name":"a","explanationRule":"return text","questions":[]}]',
    );
    final repo = BankRepository(file: file);
    await repo.load();
    final old = repo.banks.single;
    expect(old.ruleFor('explanations'), 'return text');
    expect(old.ruleFor('answers'), '');
    final bank = old.revised(javascriptRules: {'answers': 'return [];'});
    final next = previewImport('题号：Q1\n答案：A', bank, ImportKind.answers);
    await repo.addBank(next.bank);
    final restored = BankRepository(file: file);
    await restored.load();
    expect(restored.banks.single.ruleFor('answers'), 'return [];');
    expect(restored.banks.single.ruleFor('explanations'), 'return text');
  });
  test(
    'JavaScript 输出进入答案导入，文本作为数据传入',
    () async {
      final output = await applyBankRule(
        'return [{id:"Q1", answer:text.trim().toUpperCase()}];',
        ' ac ',
        javascript: true,
      );
      final p = previewImport(
        output,
        const QuestionBank(id: 'b', name: 'b', questions: []),
        ImportKind.answers,
      );
      expect(p.bank.pendingAnswers, {'Q1': 'AC'});
      await expectLater(
        applyBankRule('throw new Error("行格式错误");', 'x', javascript: true),
        throwsFormatException,
      );
    },
    skip: Platform.environment['QUIZ_TEST_NATIVE'] != '1'
        ? '需要已构建的 quiz_rules 动态库'
        : false,
  );
}

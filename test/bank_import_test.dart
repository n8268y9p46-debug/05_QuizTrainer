import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quiz_trainer/exam_engine.dart';
import 'package:quiz_trainer/main.dart';
import 'package:quiz_trainer/models.dart';
import 'package:quiz_trainer/services/bank_import.dart';
import 'package:quiz_trainer/services/bank_repository.dart';
import 'package:quiz_trainer/services/explanation_service.dart';
import 'package:quiz_trainer/services/pick_import_file.dart';
import 'package:quiz_trainer/services/settings_service.dart';

const _bank = QuestionBank(id: 'bank', name: '无线电', questions: []);

void main() {
  test(
    'loose explanations use only current-bank evidence and check answers',
    () {
      final bank = previewImport(
        '题号：BIO-17\n题干：植物的颜色？\nA. 绿\nB. 红\n答案：A\n'
        '题号：3\n题干：Which color?\nA. 蓝\nB. 红\n答案：B',
        _bank,
        ImportKind.complete,
      ).bank;
      ImportPreview read(String text) =>
          previewImport(text, bank, ImportKind.explanations);
      final result = read(
        '章节导言\nbio-17 简称（参考答案：A）：文内提及 BIO-18。\nWhich color? (答案:B): Red',
      );
      expect(result.changed, 2);
      expect(result.notes, hasLength(1));
      expect(result.bank.questions.first.explanation, '文内提及 BIO-18。');
      for (final text in [
        'BIO-17 简称（答案：B）：矛盾',
        '3 其他题（答案：B）：同序号',
        'BIO-17 Which color?（答案：A）：题干冲突',
        'OTHER-17 简称（答案：A）：其他库',
        'BIO-17 简称（答案：A）：一次\nBIO-17 简称（答案：A）：重复',
      ]) {
        expect(read(text).changed, 0, reason: text);
        expect(read(text).bank.pendingExplanations, isEmpty);
      }
    },
  );

  test('a PNG selected as a bank gets a document format error', () async {
    await expectLater(
      readBankFile(
        PlatformFile(name: 'image.png', size: 10, path: 'image.png'),
      ),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('TXT、JSON 或 PDF'),
        ),
      ),
    );
  });

  testWidgets('the bank import can be canceled before opening a picker', (
    tester,
  ) async {
    final repo = BankRepository();
    await repo.addBank(_bank);
    await tester.pumpWidget(
      QuizTrainerApp(
        repo: repo,
        settings: SettingsService(),
        explanations: ExplanationService(),
      ),
    );
    expect(find.text('下载题库模板'), findsOneWidget);
    await tester.tap(find.text('管理题库'));
    await tester.pumpAndSettle();
    final import = find.text('整体导入');
    await tester.tap(import);
    await tester.pumpAndSettle();
    expect(find.text('浏览文件'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('浏览文件'), findsNothing);
    await tester.tap(import);
    await tester.pumpAndSettle();
    expect(find.text('浏览文件'), findsOneWidget);
    expect(repo.banks.single.questions, isEmpty);
  });

  test('answers and explanations can arrive before questions', () {
    final answers = previewImport('题号：Q2\n答案：AC', _bank, ImportKind.answers);
    final explanations = previewImport(
      '题号：Q2\n解析：保留原题解释。',
      answers.bank,
      ImportKind.explanations,
    );
    expect(explanations.bank.readyCount, 0);
    final questions = previewImport(
      '题号：Q2\n题型：多选\n题干：选择两项。\nA. 甲\nB. 乙\nC. 丙',
      explanations.bank,
      ImportKind.questions,
    );
    expect(questions.bank.questions.single.answer, {0, 2});
    expect(questions.bank.questions.single.explanation, '保留原题解释。');
    expect(questions.bank.pendingAnswers, isEmpty);
    expect(questions.bank.pendingExplanations, isEmpty);
  });

  test('separate imports preserve question IDs and validate answers', () {
    final questions = previewImport(
      '''
题号：Q3
题型：判断
题干：这是判断题。

题号：Q9
题型：多选
题干：选择两项。
A. 第一项
B. 第二项
C. 第三项
答案：AC
''',
      _bank,
      ImportKind.questions,
    );
    expect(questions.bank.readyCount, 0);
    final answers = previewImport(
      '''
题号：Q9
答案：AZ

题号：Q3
答案：正确
''',
      questions.bank,
      ImportKind.answers,
    );
    expect(answers.changed, 1);
    expect(answers.issues.single, contains('Q9'));
    expect(answers.bank.readyCount, 1);
    expect(answers.bank.questions.first.id, 'Q3');
    final prepared = ExamEngine().prepare([
      answers.bank.questions.first,
    ], shuffle: false).single;
    expect(ExamEngine().isCorrect(prepared, {0}), isTrue);
    expect(ExamEngine().isCorrect(prepared, {1}), isFalse);
  });

  test('PDF-style text keeps source IDs, pages and answer validation', () {
    final preview = previewImport(
      '封面\f'
      '章节 1.1.1\n57. [LY0014、[J]LY0017] (MC2-0059)\n多行题干\n续行\n'
      'A. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：AC （多选）\n'
      '58. [LX] (MC1-0060)\n图题\nA. 对\nB. 错\nF. fig.jpg\n答案：A\n'
      '59. [LX] (MC1-0061)\n冲突\nA. 甲\nB. 乙\n答案：AB\n',
      _bank,
      ImportKind.complete,
    );
    final question = preview.bank.questions.single;
    expect(question.id, 'MC2-0059');
    expect(question.sourcePage, 2);
    expect(question.category, '1.1.1');
    expect(question.stem, '多行题干\n续行');
    expect(question.answer, {0, 2});
    expect(preview.issues, hasLength(2));
  });

  test('subjective questions and duplicate IDs are rejected', () {
    final preview = previewImport(
      '''
[
  {"id":"a","type":"essay","stem":"写解题过程"},
  {"id":"b","stem":"重复一","options":["对","错"],"answer":"A"},
  {"id":"b","stem":"重复二","options":["对","错"],"answer":"B"}
]
''',
      _bank,
      ImportKind.complete,
    );
    expect(preview.changed, 0);
    expect(preview.issues, hasLength(3));
  });

  test(
    'bank isolation and original images survive repository restart',
    () async {
      final temp = await Directory.systemTemp.createTemp('quiz_banks');
      addTearDown(() => temp.delete(recursive: true));
      final file = File('${temp.path}/banks.json');
      final repo = BankRepository(file: file);
      const q = Question(
        id: 'Q1',
        type: QuestionType.judgment,
        stem: '题干',
        options: ['正确', '错误'],
        answer: {1},
        explanationImages: ['aW1hZ2U='],
      );
      await repo.addBank(
        const QuestionBank(id: 'one', name: '驾照', questions: [q]),
      );
      await repo.addBank(
        const QuestionBank(id: 'two', name: '无线电', questions: [q]),
      );
      await repo.removeBank('one');
      final restored = BankRepository(file: file);
      await restored.load();
      expect(restored.banks.single.id, 'two');
      final question = restored.banks.single.questions.single;
      expect(question.type, QuestionType.judgment);
      expect(question.explanationImages, q.explanationImages);
      expect(question.answer, q.answer);
    },
  );

  testWidgets('home requires a valid answer to launch practice', (
    tester,
  ) async {
    final repo = BankRepository();
    final pending = previewImport(
      '题号：X\n题干：题干\nA. 正确\nB. 错误',
      _bank,
      ImportKind.questions,
    );
    await repo.addBank(pending.bank);
    await tester.pumpWidget(
      QuizTrainerApp(
        repo: repo,
        settings: SettingsService(),
        explanations: ExplanationService(),
      ),
    );
    await tester.tap(find.text('开始练习'));
    await tester.pumpAndSettle();
    expect(find.text('我的题库'), findsOneWidget);
    expect(find.text('可练习 0 / 1 题'), findsOneWidget);
    final ready = previewImport('题号：X\n答案：B', pending.bank, ImportKind.answers);
    await repo.addBank(ready.bank);
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始练习'));
    await tester.pumpAndSettle();
    expect(find.text('我的题库'), findsNothing);
    final start = find.textContaining('开始（');
    await tester.scrollUntilVisible(start.hitTestable(), 180);
    await tester.tap(start);
    await tester.pumpAndSettle();
    await tester.tap(find.text('错误'));
    await tester.pump();
    await tester.tap(find.text('交卷'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('交卷').last);
    await tester.pumpAndSettle();
    final review = find.text('查看解析与错题');
    await tester.scrollUntilVisible(review.hitTestable(), 180);
    await tester.tap(review);
    await tester.pumpAndSettle();
    final explanation = find.text('查看本题解析');
    await tester.ensureVisible(explanation);
    await tester.tap(explanation);
    await tester.pumpAndSettle();
    expect(find.text('题库未提供本题解析。'), findsOneWidget);
  });
}

import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_trainer/models.dart';
import 'package:quiz_trainer/pages/bank_page.dart';
import 'package:quiz_trainer/services/bank_import.dart';
import 'package:quiz_trainer/services/bank_repository.dart';
import 'package:quiz_trainer/services/import_repair.dart';

const bank = QuestionBank(id: 'test', name: '测试', questions: []);
void main() {
  test('再次检查以答案题型标注修复编码冲突，只移除成功条目', () {
    String block(String id, String answer) =>
        '14. [LX] ($id)\n关于业务（原文）？\nA. 甲\nB. 乙\nC. 丙\nD. 丁\n答案：$answer';
    final first = previewImport(
      [
        block('MC1-0014', 'AB （多选）'),
        block('MC1-0015', 'AC (多选题)'),
        block('MC1-0016', 'AB （参考）'),
        block('MC1-0017', 'AZ （多选）'),
      ].join('\n'),
      bank,
      ImportKind.complete,
      normalize: false,
    );
    expect(first.changed, 0);
    final result = recheckAnnotations(first.bank);
    expect(result.added, 2);
    expect(result.bank.questions.first.type, QuestionType.multiple);
    expect(result.bank.questions.first.answer, {0, 1});
    expect(result.bank.questions.first.stem, '关于业务（原文）？');
    expect(result.bank.importIssues.length, 2);
    expect(recheckAnnotations(result.bank).added, 0);
  });
  test('原文、来源、待核对和人工修正一起持久化', () async {
    final dir = await Directory.systemTemp.createTemp('quiz-review');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/banks.json');
    final repo = BankRepository(file: file);
    const raw = '题号：Q1\n题干：颜色？\nA. 红\nB. 蓝\n答案：Z';
    final p = previewImport(
      '卷首前注\n$raw',
      bank,
      ImportKind.complete,
      source: 'bank.txt',
    );
    expect(p.changed, 0);
    expect(p.bank.importIssues.map((i) => i.raw), ['卷首前注', raw]);
    final repeat = previewImport(
      '卷首前注\n$raw',
      p.bank,
      ImportKind.complete,
      source: 'bank.txt',
    );
    expect(repeat.bank.importIssues, hasLength(2));
    await repo.addBank(p.bank);
    final next = BankRepository(file: file);
    await next.load();
    final b = next.banks.single;
    final issue = b.importIssues.last;
    expect(issue.source, 'bank.txt');
    expect(
      () => repairRecord(b, issue, {...issue.fields, 'answer': 'Z'}),
      throwsFormatException,
    );
    final fixed = repairRecord(b, issue, {...issue.fields, 'answer': 'A'});
    await next.addBank(fixed);
    final reread = BankRepository(file: file);
    await reread.load();
    expect(reread.banks.single.questions.single.answer, {0});
    expect(reread.banks.single.importIssues.single.raw, '卷首前注');
  });
  test('匹配另一题会移除原待匹配项并保留图片', () {
    final ready = bank.revised(
      questions: [
        const Question(
          id: 'B',
          type: QuestionType.single,
          stem: '题干',
          options: ['甲', '乙'],
          answer: {0},
          explanationImages: ['image'],
        ),
      ],
    );
    final preview = previewImport(
      '题号：X\n解析：参考',
      ready,
      ImportKind.explanations,
      source: '解析.txt',
    );
    final issue = reviewItems(preview.bank).single;
    expect(issue.raw, '题号：X\n解析：参考');
    final q = ready.questions.single;
    final repaired = repairRecord(preview.bank, issue, {
      ...q.toMap(),
      'explanation': '参考',
    }, target: q);
    expect(repaired.questions.single.explanationImages, ['image']);
    expect(repaired.questions.single.explanation, '参考');
    expect(reviewItems(repaired), isEmpty);
    expect(repaired.pendingExplanations, isEmpty);
  });
  testWidgets('竖屏打开原文、修改并新增识别失败的题目', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repo = BankRepository();
    final b = previewImport(
      '题号：Q\n题干：选一个\nA. 一\nB. 二\n答案：Z',
      bank,
      ImportKind.complete,
    ).bank;
    await repo.addBank(b);
    await tester.pumpWidget(
      MaterialApp(
        home: BankPage(repo: repo, initialBank: b),
      ),
    );
    expect(find.byType(DropTarget), findsNothing);
    await tester.tap(find.text('识别待核对（1）'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(find.text('识别原文'), findsOneWidget);
    final answer = find.widgetWithText(TextField, '答案（例如 A 或 AC）');
    await tester.ensureVisible(answer);
    await tester.enterText(answer, 'B');
    final save = find.text('添加至题库');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(repo.banks.single.questions.single.answer, {1});
    expect(find.text('当前题库没有待核对内容'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Windows 仅在选择导入用途后接收文件', (tester) async {
    if (!Platform.isWindows) return;
    final repo = BankRepository();
    await repo.addBank(bank);
    final dir = Directory.systemTemp.createTempSync('quiz-drop');
    addTearDown(() => dir.delete(recursive: true));
    final f = File('${dir.path}/answers.txt');
    f.writeAsStringSync('题号：Q1\n答案：A');
    await tester.pumpWidget(
      MaterialApp(
        home: BankPage(repo: repo, initialBank: bank),
      ),
    );
    expect(find.byType(DropTarget), findsNothing);
    await tester.tap(find.text('导入答案'));
    await tester.pumpAndSettle();
    final target = tester.widget<DropTarget>(find.byType(DropTarget));
    target.onDragDone!(
      DropDoneDetails(
        files: [DropItemFile(f.path)],
        localPosition: Offset.zero,
        globalPosition: Offset.zero,
      ),
    );
    for (var i = 0; i < 30 && find.text('导入预览').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('导入预览'), findsOneWidget);
    await tester.tap(find.text('保存记录'));
    await tester.pumpAndSettle();
    expect(repo.banks.single.pendingAnswers['Q1'], 'A');
    expect(f.existsSync(), true);
  });
}

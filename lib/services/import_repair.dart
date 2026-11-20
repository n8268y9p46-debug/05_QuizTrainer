import 'dart:convert';

import '../models.dart';
import 'bank_import.dart';

/// A local model may propose form values. Only the editor can apply them.
abstract interface class LocalRepairAdvisor {
  Future<Map<String, dynamic>> suggest(ImportIssue issue, QuestionBank bank);
}

List<ImportIssue> reviewItems(QuestionBank bank) {
  final stored = {
    for (final i in bank.importIssues.where((i) => i.pending))
      (i.kind, i.fields['id']),
  };
  return [
    ...bank.importIssues,
    for (final e in bank.pendingAnswers.entries)
      if (!stored.contains(('answers', e.key)))
        ImportIssue(
          '',
          'answers',
          '待匹配或核对的答案',
          jsonEncode({'id': e.key, 'answer': e.value}),
          {'id': e.key, 'answer': e.value},
        ),
    for (final e in bank.pendingExplanations.entries)
      if (!stored.contains(('explanations', e.key)))
        ImportIssue('', 'explanations', '待匹配的解析', e.value, {
          'id': e.key,
          'explanation': e.value,
        }),
  ];
}

QuestionBank removeReviewItem(QuestionBank bank, ImportIssue issue) {
  if (bank.importIssues.contains(issue)) {
    bank = bank.revised(
      importIssues: bank.importIssues.where((item) => item != issue).toList(),
    );
    if (!issue.pending) return bank;
  }
  final id = issue.fields['id'];
  return issue.kind == 'answers'
      ? bank.revised(pendingAnswers: {...bank.pendingAnswers}..remove(id))
      : bank.revised(
          pendingExplanations: {...bank.pendingExplanations}..remove(id),
        );
}

/// Retry only answer-field annotations. Parentheses in question text or options
/// are part of the question and are never removed.
({QuestionBank bank, int added}) recheckAnnotations(QuestionBank bank) {
  final suffix = RegExp(
    r'^\s*(.+?)\s*(?:（\s*(单选题?|多选题?|判断题?)\s*）|\(\s*(单选题?|多选题?|判断题?)\s*\))\s*$',
  );
  final idCounts = <String, int>{};
  for (final item in bank.importIssues.where((i) => i.kind == 'complete')) {
    final id = item.fields['id'].toString();
    idCounts.update(id, (v) => v + 1, ifAbsent: () => 1);
  }
  final occupied = {
    for (final q in bank.questions) q.id,
    ...bank.pendingAnswers.keys,
  };
  final rows = <Map<String, dynamic>>[];
  final candidates = <String, ImportIssue>{};
  for (final item in bank.importIssues) {
    if (item.kind != 'complete' ||
        !{'答案格式有误', '答案数量与题型不符', '答案数量与题目编码不符'}.contains(item.reason)) {
      continue;
    }
    final fields = item.fields;
    final id = fields['id']?.toString() ?? '';
    final answer = fields['answer'];
    if (id.isEmpty ||
        occupied.contains(id) ||
        idCounts[id] != 1 ||
        answer is! String) {
      continue;
    }
    final match = suffix.firstMatch(answer);
    if (match == null || RegExp(r'[()（）]').hasMatch(match[1]!)) continue;
    final tag = (match[2] ?? match[3]!).replaceAll('题', '');
    final type = {'多选': 'multiple', '单选': 'single', '判断': 'judgment'}[tag]!;
    final declared = fields['type']?.toString();
    final coded =
        fields['expectedAnswers'] != null &&
        RegExp(r'^MC[1-4]-\d+$').hasMatch(id);
    if (declared != null &&
        !coded &&
        !{type, tag, '$tag题'}.contains(declared)) {
      continue;
    }
    final row = Map<String, dynamic>.from(fields)..remove('expectedAnswers');
    row['type'] = type;
    row['answer'] = match[1]!.trim();
    rows.add(row);
    candidates[id] = item;
  }
  if (rows.isEmpty) return (bank: bank, added: 0);
  final preview = previewImport(jsonEncode(rows), bank, ImportKind.complete);
  final resolved = {
    for (final q in preview.bank.questions)
      if (candidates.containsKey(q.id) && q.answer.isNotEmpty)
        candidates[q.id]!,
  };
  if (resolved.isEmpty) return (bank: bank, added: 0);
  return (
    bank: preview.bank.revised(
      importIssues: bank.importIssues
          .where(
            (i) =>
                !resolved.contains(i) &&
                (!i.pending ||
                    (i.kind == 'answers'
                            ? preview.bank.pendingAnswers
                            : preview.bank.pendingExplanations)
                        .containsKey(i.fields['id'])),
          )
          .toList(),
    ),
    added: resolved.length,
  );
}

QuestionBank repairRecord(
  QuestionBank bank,
  ImportIssue issue,
  Map<String, dynamic> draft, {
  Question? target,
}) {
  final id = draft['id'] as String;
  if (target == null && bank.questions.any((q) => q.id == id)) {
    throw const FormatException('此题号已存在，请选择「匹配已有题目」。');
  }
  if (target != null && id != target.id) {
    throw const FormatException('匹配时请保留目标题号。');
  }
  final base = removeReviewItem(bank, issue);
  // Run the same type, option and answer checks as a normal import.
  final probe = previewImport(
    jsonEncode([draft]),
    QuestionBank(
      id: bank.id,
      name: bank.name,
      questions: const [],
      pendingAnswers: base.pendingAnswers,
      pendingExplanations: base.pendingExplanations,
    ),
    ImportKind.complete,
  );
  if (probe.issues.isNotEmpty || probe.changed != 1) {
    throw FormatException(probe.issues.join('\n'));
  }
  final checked = probe.bank.questions.single;
  final q = Question(
    id: id,
    type: checked.type,
    stem: checked.stem,
    options: checked.options,
    answer: checked.answer,
    explanation: checked.explanation,
    explanationImages: target?.explanationImages ?? const [],
    category: target?.category ?? issue.fields['category']?.toString(),
    subject: target?.subject,
    sourcePage:
        target?.sourcePage ??
        (issue.fields['sourcePage'] is int
            ? issue.fields['sourcePage'] as int
            : null),
  );
  return base.revised(
    questions: [
      for (final old in base.questions) old.id == id ? q : old,
      if (target == null) q,
    ],
    importIssues: base.importIssues
        .where(
          (i) =>
              !i.pending ||
              (i.kind == 'answers'
                      ? probe.bank.pendingAnswers
                      : probe.bank.pendingExplanations)
                  .containsKey(i.fields['id']),
        )
        .toList(),
    pendingAnswers: probe.bank.pendingAnswers,
    pendingExplanations: probe.bank.pendingExplanations,
  );
}

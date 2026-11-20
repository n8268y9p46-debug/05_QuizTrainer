import 'dart:convert';

import '../models.dart';
import 'recognition/pipeline.dart';
import 'recognition/rule.dart';

enum ImportKind { complete, questions, answers, explanations }

class ImportPreview {
  final QuestionBank bank;
  final List<String> issues;
  final int changed;
  final List<String> notes;

  const ImportPreview(
    this.bank,
    this.issues,
    this.changed, [
    this.notes = const [],
  ]);
}

const _codedHeader = r'^(\d+)[.、]\s*\[(.*)\]\s*\((MC[1-4]-\d+)([^)]*)\)$';

final _markers = RecognitionPipeline(
  rules: [
    for (final entry in {
      'id': r'^题号\s*[:：]\s*(.+)$',
      'coded': _codedHeader,
      'number': r'^(\d+)[.、]\s*(.+)$',
      'category': r'^章节\s*[:：]?\s*(.+)$',
      'type': r'^题型\s*[:：]\s*(.+)$',
      'stem': r'^题干\s*[:：]\s*(.*)$',
      'option': r'^([A-Ha-h])[.、)）]\s*(.+)$',
      'answer': r'^答案\s*[:：]\s*(.*)$',
      'explanation': r'^解析\s*[:：]\s*(.*)$',
      'figure': r'^附件\s*[:：]\s*(.*)$',
    }.entries)
      Rule(id: entry.key, category: entry.key, pattern: RegExp(entry.value)),
  ],
);

List<Map<String, dynamic>> _rows(String input) {
  final text = input.replaceFirst('\uFEFF', '').trim();
  if (text.startsWith('[') || text.startsWith('{')) {
    final decoded = jsonDecode(text);
    final list = decoded is Map ? decoded['questions'] : decoded;
    if (list is! List || list.any((v) => v is! Map<String, dynamic>)) {
      throw const FormatException('需要题目数组或 questions 字段。');
    }
    return list.cast<Map<String, dynamic>>();
  }
  final rows = <Map<String, dynamic>>[];
  final codedDocument = RegExp(
    _codedHeader,
    multiLine: true,
  ).hasMatch(text.replaceAll('\r', '').replaceAll('\u000c', '\n'));
  Map<String, dynamic>? row;
  String? category;
  var field = '';
  var page = 0;
  for (final segment in input.split('\u000c')) {
    page++;
    for (final raw in const LineSplitter().convert(segment)) {
      final line = raw.trim();
      if (line.isEmpty ||
          RegExp(r'^—\s*\d+\s*—$').hasMatch(line) ||
          line == '中国业余无线电' ||
          line.startsWith('业余无线电台操作技术能力验证题库')) {
        continue;
      }
      if (line.contains('题库结束')) break;
      final match = _markers.classify(line);
      // Numbered measurements can occur inside a coded question's stem.
      final m = codedDocument && match?.category == 'number' ? null : match;
      if (m?.category == 'category') {
        category = m!.group(1);
        if (row != null && field == 'stem' && row['stem'] == '') {
          row['category'] = category;
          continue;
        }
        row = null;
      } else if (m?.category == 'id' ||
          m?.category == 'number' ||
          m?.category == 'coded') {
        final numbered = m!.category == 'number';
        final code = m.category == 'coded' ? m.group(3) : null;
        row = {
          'id': code ?? m.group(1)!,
          'category': category,
          'sourcePage': input.contains('\u000c') ? page : null,
          'stem': numbered ? m.group(2)! : '',
          'options': <String>[],
          'labels': <String>[],
          if (code != null)
            'type': code.startsWith('MC1-') ? 'single' : 'multiple',
          if (code != null) 'expectedAnswers': int.parse(code[2]),
          if (code != null && m.group(4)!.trim().isNotEmpty)
            'brokenHeader': true,
        };
        rows.add(row);
        field = 'stem';
      } else if (row != null && m?.category == 'option') {
        row['labels'].add(m!.group(1)!.toUpperCase());
        row['options'].add(m.group(2)!);
        field = 'option';
      } else if (row != null && m != null) {
        field = m.category;
        if (field == 'answer' && row.containsKey(field)) {
          row['duplicateAnswer'] = true;
        }
        row[field] = m.group(1);
      } else if (row != null) {
        if ({'stem', 'explanation'}.contains(field)) {
          final previous = row[field] as String;
          row[field] = previous.isEmpty ? line : '$previous\n$line';
        } else if (field == 'option') {
          final options = row['options'] as List<String>;
          options.last += '\n$line';
        }
      }
    }
  }
  return rows;
}

Set<int> _answer(Object? raw, Question question) {
  if (raw == null || raw == '') return {};
  Iterable<Object?> tokens;
  if (raw is List) {
    tokens = raw;
  } else if (raw is String || raw is bool) {
    var value = raw.toString().trim().toUpperCase();
    if (question.type == QuestionType.judgment) {
      value = switch (value) {
        '正确' ||
        '对' ||
        'TRUE' ||
        '√' => String.fromCharCode(65 + question.options.indexOf('正确')),
        '错误' ||
        '错' ||
        'FALSE' ||
        '×' => String.fromCharCode(65 + question.options.indexOf('错误')),
        _ => value,
      };
    }
    value = value.replaceFirst(RegExp(r'\s*[（(]多选[）)]$'), '');
    if (!RegExp(r'^[A-H](?:[\s,，、]*[A-H])*$').hasMatch(value)) {
      throw const FormatException('答案格式有误');
    }
    tokens = RegExp(r'[A-H]').allMatches(value).map((match) => match[0]);
  } else {
    throw const FormatException('答案格式有误');
  }

  final result = <int>{};
  for (final token in tokens) {
    final text = token.toString().trim().toUpperCase();
    final index = RegExp(r'^[A-H]$').hasMatch(text)
        ? text.codeUnitAt(0) - 65
        : int.tryParse(text) ?? -1;
    if (index < 0 || index >= question.options.length || !result.add(index)) {
      throw const FormatException('答案含无效或重复的选项');
    }
  }
  if (result.isNotEmpty &&
      (question.type == QuestionType.multiple
          ? result.length < 2
          : result.length != 1)) {
    throw const FormatException('答案数量与题型不符');
  }
  return result;
}

QuestionType _type(Object? raw, Object? answer) {
  return switch (raw?.toString().trim().toLowerCase()) {
    'single' || '单选' || '单选题' => QuestionType.single,
    'multiple' || 'multi' || '多选' || '多选题' => QuestionType.multiple,
    'judgment' || 'true_false' || '判断' || '判断题' => QuestionType.judgment,
    null || '' =>
      (answer is List && answer.length > 1) ||
              (answer is String &&
                  RegExp(
                    r'^[A-H]{2,}$',
                    caseSensitive: false,
                  ).hasMatch(answer.trim()))
          ? QuestionType.multiple
          : QuestionType.single,
    _ => throw const FormatException('仅支持单选、多选和判断题'),
  };
}

String _matchKey(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[\s，。！？：；、,.!?:;（）()“”"]'), '');

List<Map<String, dynamic>> _explanationRows(
  String input,
  QuestionBank bank,
  List<String> notes,
) {
  final text = input.trimLeft();
  if (text.startsWith('{') || text.startsWith('[') && !text.startsWith('[答案')) {
    try {
      return _rows(input);
    } on FormatException {
      // Human-readable headings may also use square brackets.
    }
  }
  final header = RegExp(
    r'^(.+?)\s*[(（【]\s*(?:参考答案|正确答案|答案)\s*[:：]\s*([^）)】]+)[）)】]\s*[:：]?\s*(.*)$',
  );
  final lines = const LineSplitter().convert(input);
  if (!lines.any((line) => header.hasMatch(line.trim()))) return _rows(input);
  final byId = {for (final q in bank.questions) q.id.toLowerCase(): q};
  final byStem = <String, List<Question>>{};
  for (final q in bank.questions) {
    byStem.putIfAbsent(_matchKey(q.stem), () => []).add(q);
  }
  final rows = <Map<String, dynamic>>[];
  var unassigned = 0;
  for (final line in lines) {
    final match = header.firstMatch(line.trim());
    if (match == null) {
      if (line.trim().isNotEmpty) unassigned++;
      continue;
    }
    final heading = match[1]!.trim();
    final token = RegExp(
      r'^(?:题号\s*[:：]\s*|第\s*)?([a-zA-Z0-9_-]+)(?:\s*题)?(?:\s+|[.、：:]\s*|$)(.*)$',
    ).firstMatch(heading);
    final fullStemMatches = byStem[_matchKey(heading)];
    final id = fullStemMatches == null && token != null ? token[1] : null;
    final title = id == null ? heading : token![2]!.trim();
    final candidate = id == null ? null : byId[id.toLowerCase()];
    final stemMatches = byStem[_matchKey(title)] ?? const <Question>[];
    final question =
        candidate ??
        (id == null && stemMatches.length == 1 ? stemMatches.single : null);
    final row = <String, dynamic>{
      'id': question?.id ?? id ?? heading,
      'answer': match[2],
      'explanation': match[3],
    };
    if (question == null) {
      row['conflict'] = '当前题库中未找到唯一对应题目';
    } else if (stemMatches.isNotEmpty && !stemMatches.contains(question)) {
      row['conflict'] = '题号与题干指向不同题目';
    } else if (id != null &&
        RegExp(r'^\d+$').hasMatch(id) &&
        !stemMatches.contains(question)) {
      row['conflict'] = '仅有顺序号，题干未能核实';
    } else if (question.answer.isEmpty) {
      row['conflict'] = '请先补齐本题答案再核对解析';
    }
    rows.add(row);
  }
  if (unassigned > 0) notes.add('另有 $unassigned 行未归入单题（章节、表格或续段），请核对原文。');
  return rows;
}

ImportPreview previewImport(String text, QuestionBank bank, ImportKind kind) {
  final issues = <String>[];
  final notes = <String>[];
  final rows = kind == ImportKind.explanations
      ? _explanationRows(text, bank, notes)
      : _rows(text);
  if (rows.isEmpty) throw const FormatException('没有找到题号记录，请查看导入格式。');
  final ids = <String, int>{};
  for (final row in rows) {
    final id = (row['id']?.toString() ?? '').trim();
    ids.update(id, (count) => count + 1, ifAbsent: () => 1);
  }
  final result = {for (final q in bank.questions) q.id: q};
  final pendingAnswers = Map<String, Object?>.of(bank.pendingAnswers);
  final pendingExplanations = Map<String, String>.of(bank.pendingExplanations);
  var changed = 0;
  for (final row in rows) {
    final id = (row['id']?.toString() ?? '').trim();
    final page = row['sourcePage'];
    final location = page == null ? id : '$id（第 $page 页）';
    try {
      if (id.isEmpty || ids[id]! > 1) throw const FormatException('题号缺失或重复');
      if (row['conflict'] != null) {
        throw FormatException(row['conflict'] as String);
      }
      if (row['brokenHeader'] == true) {
        throw const FormatException('题号行混入正文，请核对原文');
      }
      if (row['duplicateAnswer'] == true && kind != ImportKind.questions) {
        throw const FormatException('有多行答案');
      }
      final previous = result[id];
      if (kind == ImportKind.answers || kind == ImportKind.explanations) {
        if (kind == ImportKind.answers) {
          final raw = row['answer'];
          if (raw == null || raw == '' || (raw is List && raw.isEmpty)) {
            throw const FormatException('缺少答案');
          }
          if (previous == null) {
            pendingAnswers[id] = raw;
          } else {
            final answer = _answer(raw, previous);
            if (answer.isEmpty) throw const FormatException('缺少答案');
            result[id] = previous.copyWith(answer: answer);
            pendingAnswers.remove(id);
          }
        } else {
          if (previous != null && row['answer'] != null) {
            final supplied = _answer(row['answer'], previous);
            if (supplied.length != previous.answer.length ||
                !supplied.containsAll(previous.answer)) {
              throw const FormatException('解析标注答案与题库答案不一致');
            }
          }
          final explanation = row['explanation'] as String?;
          if (explanation == null || explanation.trim().isEmpty) {
            throw const FormatException('缺少解析文字；图片可在题库内单独添加');
          }
          if (previous == null) {
            if (bank.explanationRule.isNotEmpty) {
              throw const FormatException('规则输出的题号不在当前题库');
            }
            pendingExplanations[id] = explanation;
          } else {
            if ((previous.explanation ?? '').isNotEmpty &&
                previous.explanation != explanation) {
              throw const FormatException('已有不同解析，请人工核对');
            }
            result[id] = previous.copyWith(explanation: explanation);
            pendingExplanations.remove(id);
          }
        }
      } else {
        if (previous != null) throw const FormatException('题号已存在，请用答案或解析入口补录');
        final type = _type(row['type'], row['answer']);
        final rawOptions = (row['options'] as List?) ?? [];
        final options = type == QuestionType.judgment && rawOptions.isEmpty
            ? ['正确', '错误']
            : rawOptions.map((value) => (value as String).trim()).toList();
        final labels = row['labels'] as List?;
        if (labels != null &&
            labels.isNotEmpty &&
            (labels.length > 8 ||
                labels.join() != 'ABCDEFGH'.substring(0, labels.length))) {
          throw const FormatException('选项字母缺失、重复或顺序异常');
        }
        final stem = ((row['stem'] ?? row['question']) as String? ?? '').trim();
        if (stem.isEmpty ||
            options.length < 2 ||
            options.length > 8 ||
            options.any((option) => option.isEmpty) ||
            options.toSet().length != options.length ||
            (type == QuestionType.judgment && options.length != 2)) {
          throw const FormatException('题干或选项不完整');
        }
        if (row['figure'] != null ||
            options.any(
              (value) => RegExp(
                r'^[\w.-]+\.(png|jpe?g|webp)$',
                caseSensitive: false,
              ).hasMatch(value),
            )) {
          throw const FormatException('题干依赖图片，请补齐图题资料后重导');
        }
        final q = Question(
          id: id,
          type: type,
          stem: stem,
          options: options,
          answer: {},
          category: row['category'] as String?,
          sourcePage: page as int?,
          explanation:
              (kind == ImportKind.questions
                  ? null
                  : row['explanation'] as String?) ??
              pendingExplanations[id],
        );
        final expected = row['expectedAnswers'];
        final supplied = kind == ImportKind.questions ? null : row['answer'];
        var answer = _answer(supplied, q);
        if (answer.isEmpty && pendingAnswers.containsKey(id)) {
          try {
            answer = _answer(pendingAnswers[id], q);
            if (expected != null && answer.length != expected) {
              throw const FormatException('答案数量与题目编码不符');
            }
          } on FormatException catch (error) {
            answer = {};
            issues.add('$location：待匹配答案未通过校验（${error.message}）');
          }
        }
        if (answer.isNotEmpty &&
            expected != null &&
            answer.length != expected) {
          throw const FormatException('答案数量与题目编码不符');
        }
        result[id] = q.copyWith(answer: answer);
        if (answer.isNotEmpty) pendingAnswers.remove(id);
        pendingExplanations.remove(id);
      }
      changed++;
    } on FormatException catch (error) {
      issues.add('$location：${error.message}');
    } on TypeError {
      issues.add('$location：字段格式无效');
    }
  }
  return ImportPreview(
    QuestionBank(
      id: bank.id,
      name: bank.name,
      source: bank.source,
      explanationRule: bank.explanationRule,
      questions: result.values.toList(),
      pendingAnswers: pendingAnswers,
      pendingExplanations: pendingExplanations,
    ),
    issues,
    changed,
    notes,
  );
}

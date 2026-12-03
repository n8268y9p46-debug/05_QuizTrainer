import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models.dart';

class BankRepository extends ChangeNotifier {
  final File? file;
  final List<QuestionBank> _banks = [];
  Future<void> _pending = Future.value();

  BankRepository({this.file});

  List<QuestionBank> get banks => List.unmodifiable(_banks);

  QuestionBank? byId(String id) {
    for (final bank in _banks) {
      if (bank.id == id) return bank;
    }
    return null;
  }

  Future<void> load() async {
    final storage = file;
    if (storage == null || !await storage.exists()) return;
    final rows = jsonDecode(await storage.readAsString()) as List;
    final banks = rows
        .map(
          (row) => QuestionBank(
            id: row['id'] as String,
            name: row['name'] as String,
            javascriptRules:
                (row['javascriptRules'] as Map?)?.cast<String, String>() ??
                const {},
            explanationRule: row['explanationRule'] as String? ?? '',
            source: row['source'] as String?,
            importIssues: (row['importIssues'] as List? ?? [])
                .cast<Map>()
                .map(ImportIssue.fromMap)
                .toList(),
            pendingAnswers:
                (row['pendingAnswers'] as Map?)?.cast<String, Object?>() ??
                const {},
            pendingExplanations:
                (row['pendingExplanations'] as Map?)?.cast<String, String>() ??
                const {},
            questions: (row['questions'] as List)
                .map((q) => Question.fromMap(q as Map<String, dynamic>))
                .toList(),
          ),
        )
        .toList();
    _banks.addAll(banks);
  }

  Future<void> addBank(QuestionBank bank) => _update((banks) {
    final index = banks.indexWhere((entry) => entry.id == bank.id);
    if (index < 0) {
      banks.add(bank);
    } else {
      banks[index] = bank;
    }
  });

  Future<void> removeBank(String id) =>
      _update((banks) => banks.removeWhere((bank) => bank.id == id));

  Future<void> _update(void Function(List<QuestionBank>) operation) {
    final write = _pending.then((_) async {
      final next = List<QuestionBank>.of(_banks);
      operation(next);
      final storage = file;
      if (storage != null) {
        final temporary = File('${storage.path}.tmp');
        await temporary.writeAsString(
          jsonEncode([
            for (final bank in next)
              {
                'id': bank.id,
                'name': bank.name,
                'explanationRule': bank.explanationRule,
                'javascriptRules': bank.javascriptRules,
                'source': bank.source,
                'importIssues': bank.importIssues
                    .map((i) => i.toMap())
                    .toList(),
                'pendingAnswers': bank.pendingAnswers,
                'pendingExplanations': bank.pendingExplanations,
                'questions': bank.questions.map((q) => q.toMap()).toList(),
              },
          ]),
          flush: true,
        );
        await temporary.rename(storage.path);
      }
      _banks
        ..clear()
        ..addAll(next);
      notifyListeners();
    });
    _pending = write.catchError((Object _) {});
    return write;
  }
}

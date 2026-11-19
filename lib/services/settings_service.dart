import 'dart:convert';
import 'dart:io';

import '../models.dart';

class SettingsService {
  final File? file;
  ExamConfig? lastConfig;

  SettingsService({this.file});

  ExamConfig configFor(QuestionBank bank) {
    final config = lastConfig;
    if (config != null && config.bankId == bank.id) return config;
    return ExamConfig(bankId: bank.id);
  }

  Future<void> load() async {
    final storage = file;
    if (storage == null || !await storage.exists()) return;
    final json =
        jsonDecode(await storage.readAsString()) as Map<String, dynamic>;
    final config = json['lastConfig'] as Map<String, dynamic>?;
    if (config != null) lastConfig = ExamConfig.fromMap(config);
  }

  Future<void> save() async {
    final storage = file;
    if (storage == null) return;
    final temporary = File('${storage.path}.tmp');
    await temporary.writeAsString(
      jsonEncode({'lastConfig': lastConfig?.toMap()}),
      flush: true,
    );
    await temporary.rename(storage.path);
  }
}

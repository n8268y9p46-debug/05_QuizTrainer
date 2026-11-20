import 'dart:convert';
import 'dart:io';

import '../models.dart';

import 'package:material_ui/material_ui.dart';

import 'import_repair.dart';

class SettingsService extends ChangeNotifier {
  ThemeMode themeMode = ThemeMode.system;
  bool localModelEnabled = false;
  final LocalRepairAdvisor? localModel;
  LocalRepairAdvisor? get activeAdvisor =>
      localModelEnabled ? localModel : null;
  Future<void> _pending = Future.value();
  Future<void> setPreferences({ThemeMode? theme, bool? enableModel}) async {
    final oldTheme = themeMode, oldEnabled = localModelEnabled;
    themeMode = theme ?? themeMode;
    localModelEnabled = enableModel ?? localModelEnabled;
    notifyListeners();
    try {
      await save();
    } catch (_) {
      themeMode = oldTheme;
      localModelEnabled = oldEnabled;
      notifyListeners();
      rethrow;
    }
  }

  final File? file;
  ExamConfig? lastConfig;

  SettingsService({this.file, this.localModel});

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
    themeMode =
        ThemeMode.values.where((v) => v.name == json['theme']).firstOrNull ??
        ThemeMode.system;
    localModelEnabled = json['enableLocalModel'] == true;
    final config = json['lastConfig'] as Map<String, dynamic>?;
    if (config != null) lastConfig = ExamConfig.fromMap(config);
  }

  Future<void> save() async {
    final storage = file;
    if (storage == null) return;
    final data = jsonEncode({
      'lastConfig': lastConfig?.toMap(),
      'theme': themeMode.name,
      'enableLocalModel': localModelEnabled,
    });
    final write = _pending.then((_) async {
      final temporary = File('${storage.path}.tmp');
      await temporary.writeAsString(data, flush: true);
      await temporary.rename(storage.path);
    });
    _pending = write.catchError((Object _) {});
    await write;
  }
}

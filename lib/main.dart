import 'dart:io';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'pages/home_page.dart';
import 'services/bank_repository.dart';
import 'services/explanation_service.dart';
import 'services/settings_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Lua 5.4.8',
    ], await rootBundle.loadString('assets/licenses/Lua.txt'));
    yield LicenseEntryWithLineBreaks([
      'QuickJS-ng 0.18.0',
    ], await rootBundle.loadString('assets/licenses/QuickJS.txt'));
    if (!Platform.isAndroid) return;
    final data = jsonDecode(
      await rootBundle.loadString('assets/licenses/android.json'),
    ) as Map;
    for (final library in data['libraries'] as List) {
      final ids = library['licenses'] as List;
      final notices = ids.map(
        (id) =>
            data['licenses'][id]?['content'] ??
            data['licenses'][id]?['url'] ??
            id,
      );
      yield LicenseEntryWithLineBreaks([
        '${library["uniqueId"]} ${library["artifactVersion"]}',
      ], notices.isEmpty ? '构建清单未提供许可信息。' : notices.join('\n\n'));
    }
  });
  try {
    final directory = await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    final repo = BankRepository(file: File('${directory.path}/banks.json'));
    final settings = SettingsService(
      file: File('${directory.path}/settings.json'),
    );
    final explanations = ExplanationService(
      file: File('${directory.path}/explanations.json'),
    );
    await repo.load();
    await settings.load();
    await explanations.load();
    runApp(
      QuizTrainerApp(
        repo: repo,
        settings: settings,
        explanations: explanations,
      ),
    );
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(body: Center(child: Text('无法读取本地题库数据，请检查应用存储后重启。'))),
      ),
    );
  }
}

class QuizTrainerApp extends StatelessWidget {
  final BankRepository repo;
  final SettingsService settings;
  final ExplanationService explanations;

  const QuizTrainerApp({
    super.key,
    required this.repo,
    required this.settings,
    required this.explanations,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) => MaterialApp(
      themeMode: settings.themeMode,
      title: 'QuizTrainer · 题库训练器',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(red: settings.red),
      darkTheme: AppTheme.build(red: settings.red, brightness: Brightness.dark),
      home: HomePage(
        repo: repo,
        settings: settings,
        explanations: explanations,
      ),
    ),
  );
}

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'pages/home_page.dart';
import 'services/bank_repository.dart';
import 'services/explanation_service.dart';
import 'services/settings_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  Widget build(BuildContext context) => MaterialApp(
    title: 'QuizTrainer · 题库训练器',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.build(),
    darkTheme: AppTheme.build(brightness: Brightness.dark),
    home: HomePage(repo: repo, settings: settings, explanations: explanations),
  );
}

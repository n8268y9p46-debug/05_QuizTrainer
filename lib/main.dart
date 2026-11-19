// ============================================================================
// main.dart —— 程序入口
//
// 目前是纯本地模式：题库、设置都放在内存里（BankRepository 用 ChangeNotifier）。
// 想加持久化，只需要在 main() 里 await settings.load()，
// 再把 BankRepository 换成带本地存储的实现，页面代码不用改。
//
// 平台说明：
//   · Windows / macOS / Linux：flutter build windows（或 macos / linux）
//   · Android：flutter build apk --release
//   · iOS：预留（需要 macOS + Xcode），代码层无需改动，见 docs/EXTENDING.md
// ============================================================================

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'pages/home_page.dart';
import 'services/bank_repository.dart';
import 'services/settings_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final repo = BankRepository();
  final settings = SettingsService();
  await settings.load(); // 目前是空实现，接持久化后才有意义

  runApp(QuizTrainerApp(repo: repo, settings: settings));
}

class QuizTrainerApp extends StatelessWidget {
  final BankRepository repo;
  final SettingsService settings;

  const QuizTrainerApp({
    super.key,
    required this.repo,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'QuizTrainer · 题库训练器',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(),
      darkTheme: AppTheme.build(brightness: Brightness.dark),
      themeMode: ThemeMode.system, // 预留：settings.themeMode 接进来即可
      home: HomePage(repo: repo, settings: settings),
    );
  }
}

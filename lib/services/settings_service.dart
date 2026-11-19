// ============================================================================
// services/settings_service.dart —— 用户设置与上次考试配置（空壳 + 内存实现）
//
// 目前只保存在内存里（重启即丢），持久化位置留了 TODO：
//   · 桌面端：可以写到应用目录下的 settings.json；
//   · Android：建议用 shared_preferences 或 path_provider + 文件。
// 因为骨架阶段不想引入第三方依赖，这里先用内存实现，接口保持不变即可替换。
// ============================================================================

import '../models.dart';

class SettingsService {
  /// 上次使用的配置：再次进入设置页时直接回填。
  ExamConfig? lastConfig;

  /// 界面语言（预留）：'zh' / 'en'。
  String language = 'zh';

  /// 主题模式（预留）：'system' / 'light' / 'dark'。
  String themeMode = 'system';

  /// 是否在启动时自动载入示例题库（正式版可关掉）。
  bool loadDemoBank = true;

  /// 最近打开过的题库 id 列表（预留）。
  final List<String> recentBanks = [];

  ExamConfig configFor(QuestionBank bank) {
    final cfg = lastConfig;
    if (cfg != null && cfg.bankId == bank.id) return cfg;
    return ExamConfig(bankId: bank.id);
  }

  /// TODO(settings): 读取本地配置。建议在 main() 里 await 后注入。
  Future<void> load() async {
    // 例：
    // final file = File(await _settingsPath());
    // if (await file.exists()) { final m = jsonDecode(await file.readAsString()); ... }
  }

  /// TODO(settings): 保存本地配置。
  Future<void> save() async {
    // 例：await File(path).writeAsString(jsonEncode({...}));
  }
}

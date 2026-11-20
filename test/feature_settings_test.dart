import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quiz_trainer/main.dart';
import 'package:quiz_trainer/services/bank_repository.dart';
import 'package:quiz_trainer/services/settings_service.dart';
import 'package:quiz_trainer/services/explanation_service.dart';

void main() {
  test('保存外观、本地模型偏好并兼容旧设置', () async {
    final dir = await Directory.systemTemp.createTemp('quiz-settings');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/settings.json')
      ..writeAsStringSync('{"lastConfig":{"bankId":"old"}}');
    final service = SettingsService(file: file);
    await service.load();
    expect(service.themeMode, ThemeMode.system);
    await service.setPreferences(theme: ThemeMode.dark, enableModel: true);
    final restored = SettingsService(file: file);
    await restored.load();
    expect(restored.themeMode, ThemeMode.dark);
    expect(restored.localModelEnabled, true);
    expect(restored.activeAdvisor, isNull);
    expect(restored.lastConfig!.bankId, 'old');
  });
  testWidgets('设置独有的反馈入口和单独的教程页', (tester) async {
    await tester.pumpWidget(
      QuizTrainerApp(
        repo: BankRepository(),
        settings: SettingsService(),
        explanations: ExplanationService(),
      ),
    );
    expect(find.text('有问题？'), findsNothing);
    await tester.tap(find.byTooltip('功能设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('使用教程'));
    await tester.pumpAndSettle();
    expect(find.text('为自己的格式编写识别脚本'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('有问题？'));
    await tester.pumpAndSettle();
    expect(find.text('打开邮件草稿'), findsOneWidget);
  });
}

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
            source: row['source'] as String?,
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

  void addDemo() => _banks.add(demoBank());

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
                'source': bank.source,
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

  QuestionBank demoBank() {
    return const QuestionBank(
      id: 'demo',
      name: '示例题库（10 题）',
      source: '内置',
      questions: [
        Question(
          id: 'd1',
          type: QuestionType.single,
          stem: '演示：Flutter 中用于描述界面结构的是？',
          options: ['Widget', 'Intent', 'Gradle', 'Podfile'],
          answer: {0},
          explanation: 'Widget 是 Flutter 界面的基本构建块。',
          subject: '示例',
          category: '基础',
        ),
        Question(
          id: 'd2',
          type: QuestionType.single,
          stem: '演示：Android 安装包的后缀通常是？',
          options: ['exe', 'apk', 'ipa', 'msi'],
          answer: {1},
          explanation: 'Android 使用 apk，iOS 使用 ipa。',
          subject: '示例',
          category: '基础',
        ),
        Question(
          id: 'd3',
          type: QuestionType.multiple,
          stem: '演示：以下哪些属于移动端操作系统？（多选）',
          options: ['Android', 'iOS', 'Windows Server', 'HarmonyOS'],
          answer: {0, 1, 3},
          explanation: 'Windows Server 是服务器系统。',
          subject: '示例',
          category: '基础',
        ),
        Question(
          id: 'd4',
          type: QuestionType.single,
          stem: '演示：Dart 中用于声明不可变变量的是？',
          options: ['var', 'final', 'dynamic', 'late'],
          answer: {1},
          explanation: 'final 只能赋值一次，const 用于编译期常量。',
        ),
        Question(
          id: 'd5',
          type: QuestionType.multiple,
          stem: '演示：以下属于 Material 组件的有哪些？（多选）',
          options: ['Scaffold', 'AppBar', 'UITabBar', 'FloatingActionButton'],
          answer: {0, 1, 3},
          explanation: 'UITabBar 属于 Cupertino（iOS 风格）。',
        ),
        Question(
          id: 'd6',
          type: QuestionType.single,
          stem: '演示：把 Flutter 项目编译成 Windows 程序，使用的命令是？',
          options: [
            'flutter build windows',
            'flutter build exe',
            'flutter make win',
            'flutter run desktop',
          ],
          answer: {0},
        ),
        Question(
          id: 'd7',
          type: QuestionType.single,
          stem: '演示：Flutter 生成 Android 安装包的命令是？',
          options: [
            'flutter build apk',
            'flutter build android',
            'flutter apk',
            'flutter package',
          ],
          answer: {0},
        ),
        Question(
          id: 'd8',
          type: QuestionType.multiple,
          stem: '演示：以下哪些可以作为题库导入格式？（多选）',
          options: ['JSON', 'CSV', '纯文本', 'APK'],
          answer: {0, 1, 2},
        ),
        Question(
          id: 'd9',
          type: QuestionType.single,
          stem: '演示：多选题判分时，正确做法是？',
          options: ['选中任意一个正确项即得分', '必须与正确答案完全一致', '选多了也算对', '不选算对'],
          answer: {1},
        ),
        Question(
          id: 'd10',
          type: QuestionType.single,
          stem: '演示：本项目允许的用途是？',
          options: ['商业售卖', '个人学习等非商业用途', '二次销售', '付费课程分发'],
          answer: {1},
          explanation: '见根目录 LICENSE：允许修改，禁止商用。',
        ),
      ],
    );
  }
}

// ============================================================================
// services/bank_repository.dart —— 题库仓库与导入器（空壳）
//
// 目前只提供：
//   · 内存中的题库列表 + 变更通知；
//   · 三个导入入口的**空实现**（题目 / 答案 / 解析分别导入，或单文件导入）；
//   · 一个内置的示例题库，方便先把界面跑起来。
//
// 你只需要补 parseXxx()：把文件内容转成 List<Question> 即可，其余不用动。
// ============================================================================

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models.dart';

class BankRepository extends ChangeNotifier {
  final List<QuestionBank> _banks = [];

  List<QuestionBank> get banks => List.unmodifiable(_banks);

  QuestionBank? byId(String id) {
    for (final b in _banks) {
      if (b.id == id) return b;
    }
    return null;
  }

  void addBank(QuestionBank bank) {
    _banks.removeWhere((b) => b.id == bank.id);
    _banks.add(bank);
    notifyListeners();
  }

  void removeBank(String id) {
    _banks.removeWhere((b) => b.id == id);
    notifyListeners();
  }

  // --------------------------------------------------------------------------
  // 导入入口（三个都是空壳，按需实现）
  // --------------------------------------------------------------------------

  /// 只导入题目（没有答案时，题目只能用来背题，不能判分）。
  ///
  /// 典型做法：
  ///   1. 读取文件（txt / csv / json / xlsx 皆可，看你的题库格式）；
  ///   2. 逐行/逐条解析成 Map；
  ///   3. 调用 parseQuestions() 转成 Question；
  ///   4. addBank()。
  Future<QuestionBank?> importQuestionsOnly(File file, {String? name}) async {
    // TODO(import): 解析题干与选项，答案留空。
    final text = await file.readAsString();
    final questions = parseQuestions(text, answerKey: null);
    if (questions.isEmpty) return null;
    final bank = QuestionBank(
      id: 'bank_${DateTime.now().millisecondsSinceEpoch}',
      name: name ?? _baseName(file),
      source: file.path,
      questions: questions,
    );
    addBank(bank);
    return bank;
  }

  /// 导入「答案文件」，按题号合并到指定题库。
  ///
  /// 常见格式就是一行一个「题号,答案」，例如：1,A ；2,BC。
  Future<int> importAnswerKey(File file, String bankId) async {
    // TODO(import): 解析答案文件，把答案合并进已有题库。
    return 0;
  }

  /// 导入「解析文件」，按题号合并到指定题库。
  Future<int> importExplanations(File file, String bankId) async {
    // TODO(import): 解析解析文件，合并进已有题库的 explanation 字段。
    return 0;
  }

  /// 单文件导入：题目 + 答案 + 解析在同一个文件里。
  ///
  /// 这是最省事的方式，建议优先实现。
  /// 支持 json 与「纯文本分块」两种写法，见 docs/EXTENDING.md。
  Future<QuestionBank?> importSingleFile(File file, {String? name}) async {
    final text = await file.readAsString();
    List<Question> questions;
    if (text.trimLeft().startsWith('[') || text.trimLeft().startsWith('{')) {
      // JSON： [{ "stem": ..., "options": [...], "answer": ["A"] }, ...]
      final data = jsonDecode(text);
      final list = data is List ? data : (data['questions'] as List? ?? const []);
      questions = [
        for (var i = 0; i < list.length; i++)
          Question.fromMap((list[i] as Map).cast<String, dynamic>(),
              fallbackId: 'q${i + 1}'),
      ];
    } else {
      questions = parseQuestions(text);
    }
    if (questions.isEmpty) return null;
    final bank = QuestionBank(
      id: 'bank_${DateTime.now().millisecondsSinceEpoch}',
      name: name ?? _baseName(file),
      source: file.path,
      questions: questions,
    );
    addBank(bank);
    return bank;
  }

  // --------------------------------------------------------------------------
  // 解析器（空壳）
  // --------------------------------------------------------------------------

  /// 把纯文本转成题目列表。
  ///
  /// 约定一个「最短可用」的格式，剩下的按你的题库调整：
  ///
  ///     1. 以下哪个是正确的？
  ///     A. 选项一
  ///     B. 选项二
  ///     C. 选项三
  ///     D. 选项四
  ///     答案：B
  ///     解析：因为……
  ///
  /// 这里先只实现这个最小格式，其他格式请自行扩展。
  List<Question> parseQuestions(String text, {Map<String, String>? answerKey}) {
    // TODO(import): 换行符、全角空格、题号格式都可能不同，按实际题库完善。
    final lines = const LineSplitter().convert(text);
    final out = <Question>[];
    String? stem;
    final options = <String>[];
    String? answer;
    String? explanation;
    var seq = 0;

    void flush() {
      if (stem == null || options.isEmpty) {
        stem = null;
        options.clear();
        answer = null;
        explanation = null;
        return;
      }
      seq++;
      final a = answer ?? answerKey?[seq.toString()];
      out.add(Question(
        id: 'q$seq',
        type: (a ?? '').length > 1 ? QuestionType.multiple : QuestionType.single,
        stem: stem!.trim(),
        options: List.of(options),
        answer: _lettersToIndices(a),
        explanation: explanation,
      ));
      stem = null;
      options.clear();
      answer = null;
      explanation = null;
    }

    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (_isOptionLine(line)) {
        options.add(_stripOptionPrefix(line));
      } else if (line.startsWith('答案') || line.startsWith('Answer')) {
        answer = line.split(RegExp('[:：]')).last.trim();
      } else if (line.startsWith('解析') || line.startsWith('Explanation')) {
        explanation = line.split(RegExp('[:：]')).last.trim();
      } else {
        flush();
        stem = line;
      }
    }
    flush();
    return out;
  }

  static bool _isOptionLine(String line) =>
      RegExp(r'^[A-Ha-h][\.、\)）]\s*').hasMatch(line);

  static String _stripOptionPrefix(String line) =>
      line.replaceFirst(RegExp(r'^[A-Ha-h][\.、\)）]\s*'), '');

  static Set<int> _lettersToIndices(String? letters) {
    if (letters == null) return {};
    final out = <int>{};
    for (final ch in letters.toUpperCase().split('')) {
      final c = ch.codeUnitAt(0);
      if (c >= 65 && c <= 72) out.add(c - 65);
    }
    return out;
  }

  static String _baseName(File f) {
    final p = f.path.replaceAll('\\', '/').split('/');
    var n = p.isEmpty ? '未命名题库' : p.last;
    final dot = n.lastIndexOf('.');
    if (dot > 0) n = n.substring(0, dot);
    return n;
  }

  // --------------------------------------------------------------------------
  // 示例题库：只为让界面有东西可看，正式使用请删掉或用真实导入替换。
  // --------------------------------------------------------------------------
  QuestionBank demoBank() {
    return QuestionBank(
      id: 'demo',
      name: '示例题库（10 题）',
      source: '内置',
      questions: const [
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
          options: [
            '选中任意一个正确项即得分',
            '必须与正确答案完全一致',
            '选多了也算对',
            '不选算对',
          ],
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

import 'dart:math';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../notice_data.dart';
import '../services/bank_repository.dart';
import '../services/settings_service.dart';
import '../services/explanation_service.dart';
import '../widgets/bank_template_button.dart';
import 'ai_settings_page.dart';
import 'bank_page.dart';
import 'feature_settings_page.dart';
import 'exam_page.dart';
import 'setup_page.dart';

class HomePage extends StatefulWidget {
  final BankRepository repo;
  final SettingsService settings;

  final ExplanationService explanations;
  const HomePage({
    super.key,
    required this.repo,
    required this.settings,
    required this.explanations,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const documents = MethodChannel('quiz_trainer/documents');
  bool handling = false;
  bool notified = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      documents.setMethodCallHandler((call) async {
        if (call.method == 'incoming') await _incoming();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _incoming());
    }
  }

  @override
  void dispose() {
    if (Platform.isAndroid) documents.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _incoming() async {
    if (!mounted) return;
    if (handling) {
      notified = true;
      return;
    }
    handling = true;
    try {
      final data = await documents.invokeMapMethod<String, dynamic>(
        'takeIncoming',
      );
      if (data == null) return;
      final file = PlatformFile(
        name: data['name'],
        path: data['path'],
        size: data['size'],
      );
      var transferred = false;
      try {
        if (!mounted) return;
        final banks = widget.repo.banks;
        if (banks.isEmpty) {
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              content: const Text('请先创建题库再试'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('确定'),
                ),
              ],
            ),
          );
          return;
        }
        final bank = banks.length == 1
            ? banks.single
            : await showDialog<QuestionBank>(
                context: context,
                builder: (ctx) => SimpleDialog(
                  title: const Text('选择目标题库'),
                  children: [
                    for (final b in banks)
                      SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, b),
                        child: Text(b.name),
                      ),
                  ],
                ),
              );
        if (bank == null || !mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => BankPage(
              repo: widget.repo,
              initialBank: bank,
              advisor: widget.settings.activeAdvisor,
              incoming: file,
            ),
          ),
        );
        transferred = true;
      } finally {
        if (!transferred) await File(file.path!).delete();
      }
    } on PlatformException catch (e) {
      _message(e.message ?? '无法读取文件');
    } finally {
      handling = false;
      if (notified) {
        notified = false;
        _incoming();
      }
    }
  }

  Future<void> _study(QuestionBank bank, {bool mistakes = false}) async {
    final ids = widget.settings.examMistakes[bank.id] ?? const <String>{};
    final questions = bank.questions
        .where((q) => q.answer.isNotEmpty && (!mistakes || ids.contains(q.id)))
        .toList();
    if (questions.isEmpty) {
      _message(mistakes ? '这份题库还没有考试错题。' : '先导入题目和答案。');
      return;
    }
    String? resume;
    final saved = widget.settings.studyPositions[bank.id];
    if (!mistakes && saved != null && questions.any((q) => q.id == saved)) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('学习模式'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('从头开始'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('从上一次开始'),
            ),
          ],
        ),
      );
      if (choice == null || !mounted) return;
      if (choice) resume = saved;
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExamPage(
          bank: bank,
          config: widget.settings.configFor(bank),
          settings: widget.settings,
          explanations: widget.explanations,
          studyQuestions: questions,
          resumeQuestion: resume,
          mistakesOnly: mistakes,
        ),
      ),
    );
  }

  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _manage(QuestionBank bank) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BankPage(
        repo: widget.repo,
        initialBank: bank,
        advisor: widget.settings.activeAdvisor,
      ),
    ),
  );

  Future<void> _create() async {
    var name = '';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('新建题库'),
        content: TextField(
          autofocus: true,
          maxLength: 80,
          decoration: const InputDecoration(labelText: '题库名称'),
          onChanged: (value) => name = value.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              if (name.isNotEmpty) Navigator.pop(context, true);
            },
            child: const Text('创建'),
          ),
        ],
      ),
    );
    if (accepted != true) return;
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final bank = QuestionBank(id: id, name: name, questions: const []);
    try {
      await widget.repo.addBank(bank);
      if (mounted) _manage(bank);
    } catch (_) {
      _message('创建题库失败，请检查设备存储。');
    }
  }

  Future<void> _delete(QuestionBank bank) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除题库？'),
        content: Text(bank.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.repo.removeBank(bank.id);
    } catch (_) {
      _message('删除题库失败。');
    }
  }

  Future<void> _start(QuestionBank bank) async {
    final ready = QuestionBank(
      id: bank.id,
      name: bank.name,
      source: bank.source,
      questions: bank.questions.where((q) => q.answer.isNotEmpty).toList(),
    );
    final navigator = Navigator.of(context);
    final config = await navigator.push<ExamConfig>(
      MaterialPageRoute(
        builder: (_) =>
            SetupPage(bank: ready, config: widget.settings.configFor(ready)),
      ),
    );
    if (config == null || !mounted) return;
    widget.settings.lastConfig = config;
    try {
      await widget.settings.save();
    } catch (_) {
      _message('上次考试设置未能保存。');
    }
    if (!mounted) return;
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => ExamPage(
          settings: widget.settings,
          bank: ready,
          config: config,
          explanations: widget.explanations,
        ),
      ),
    );
  }

  Future<void> _about() async {
    final manifest = await rootBundle.loadString('pubspec.yaml');
    final version = RegExp(
      r'^version:\s*(\S+)',
      multiLine: true,
    ).firstMatch(manifest)?.group(1);
    if (!mounted) return;
    showAboutDialog(
      context: context,
      applicationName: 'QuizTrainer · 题库训练器',
      applicationVersion: version,
      applicationLegalese: NoticeData.aboutLine,
      children: const [
        Text('支持单选、多选和判断题。大题及主观题暂不支持作答和判分。'),
        SizedBox(height: 8),
        Text('导入的题库版权归其权利人所有。'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('题库训练器'),
      actions: [
        IconButton(
          tooltip: 'AI 设置',
          icon: const Icon(Icons.auto_awesome_outlined),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AiSettingsPage(service: widget.explanations),
            ),
          ),
        ),
        IconButton(
          tooltip: '功能设置',
          icon: const Icon(Icons.settings_outlined),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => FeatureSettingsPage(
                settings: widget.settings,
                repo: widget.repo,
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: '关于',
          onPressed: _about,
          icon: const Icon(Icons.info_outline),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListenableBuilder(
            listenable: widget.repo,
            builder: (context, child) {
              final banks = widget.repo.banks;
              return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '我的题库',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _create,
                        icon: const Icon(Icons.add),
                        label: const Text('新建题库'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: BankTemplateButton(),
                  ),
                  const SizedBox(height: 12),
                  if (banks.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('把下载的模板和原始题库一起交给 AI。新建题库后，导入整理好的文件。'),
                      ),
                    ),
                  for (final bank in banks)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              bank.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text('可练习 ${bank.readyCount} / ${bank.length} 题'),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                FilledButton(
                                  onPressed: bank.readyCount == 0
                                      ? null
                                      : () => _start(bank),
                                  child: const Text('开始练习'),
                                ),
                                OutlinedButton(
                                  onPressed: bank.readyCount == 0
                                      ? null
                                      : () => _study(bank),
                                  child: const Text('学习模式'),
                                ),
                                OutlinedButton(
                                  onPressed: () => _study(bank, mistakes: true),
                                  child: const Text('错题模式'),
                                ),
                                OutlinedButton(
                                  onPressed: () => _manage(bank),
                                  child: const Text('管理题库'),
                                ),
                                IconButton(
                                  tooltip: '删除题库',
                                  onPressed: () => _delete(bank),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

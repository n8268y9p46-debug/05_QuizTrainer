import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/bank_repository.dart';
import '../services/settings_service.dart';
import '../services/explanation_service.dart';
import 'ai_settings_page.dart';
import 'bank_page.dart';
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
  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _manage(QuestionBank bank) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BankPage(repo: widget.repo, initialBank: bank),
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
          bank: ready,
          config: config,
          explanations: widget.explanations,
        ),
      ),
    );
  }

  void _about() => showAboutDialog(
    context: context,
    applicationName: 'QuizTrainer · 题库训练器',
    applicationVersion: '0.1.0',
    applicationLegalese:
        '非商业许可：可修改、可分享，禁止商用。\n'
        'Copyright (C) 2026 Hull City Chinese Supporters Network',
    children: const [
      Text('支持单选、多选和判断题。大题及主观题暂不支持作答和判分。'),
      SizedBox(height: 8),
      Text('导入的题库版权归其权利人所有。'),
    ],
  );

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
                  const SizedBox(height: 18),
                  if (banks.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('新建题库后，进入题库导入题目、答案和解析。'),
                            TextButton(
                              onPressed: () async {
                                try {
                                  await widget.repo.addBank(
                                    widget.repo.demoBank(),
                                  );
                                } catch (_) {
                                  _message('添加示例题库失败。');
                                }
                              },
                              child: const Text('添加示例题库'),
                            ),
                          ],
                        ),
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

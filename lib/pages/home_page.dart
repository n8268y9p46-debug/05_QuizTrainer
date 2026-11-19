// ============================================================================
// pages/home_page.dart —— 首页：题库列表 + 导入入口
//
// 结构：
//   AppBar（标题 / 关于）
//   └ 题库存放区（卡片列表，点击选中，右侧「开始」进入设置页）
//   └ 导入区（三个按钮，接 BankRepository 的空壳方法）
// ============================================================================

import 'dart:io';

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../models.dart';
import '../services/bank_repository.dart';
import '../services/settings_service.dart';
import 'exam_page.dart';
import 'setup_page.dart';

class HomePage extends StatefulWidget {
  final BankRepository repo;
  final SettingsService settings;

  const HomePage({super.key, required this.repo, required this.settings});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    widget.repo.addListener(_onRepoChanged);
    if (widget.repo.banks.isEmpty && widget.settings.loadDemoBank) {
      widget.repo.addBank(widget.repo.demoBank());
    }
    _selectedId = widget.repo.banks.isEmpty ? null : widget.repo.banks.first.id;
  }

  @override
  void dispose() {
    widget.repo.removeListener(_onRepoChanged);
    super.dispose();
  }

  void _onRepoChanged() {
    if (!mounted) return;
    setState(() {
      if (_selectedId == null || widget.repo.byId(_selectedId!) == null) {
        _selectedId = widget.repo.banks.isEmpty ? null : widget.repo.banks.first.id;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final banks = widget.repo.banks;
    return Scaffold(
      appBar: AppBar(
        title: const Text('题库训练器 · QuizTrainer'),
        actions: [
          IconButton(
            tooltip: '关于',
            icon: const Icon(Icons.info_outline),
            onPressed: () => _showAbout(context),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth > 900;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1040),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: [
                    _Header(stats: _stats(banks)),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        const Text('我的题库',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        const Spacer(),
                        Text('${banks.length} 个',
                            style: const TextStyle(color: AppColors.inkSoft)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (banks.isEmpty)
                      _EmptyHint(onImport: () => _import(context))
                    else
                      for (final b in banks)
                        _BankCard(
                          bank: b,
                          selected: b.id == _selectedId,
                          onSelect: () => setState(() => _selectedId = b.id),
                          onStart: () => _start(context, b),
                          onDelete: () => widget.repo.removeBank(b.id),
                        ),
                    const SizedBox(height: 18),
                    _ImportPanel(
                      wide: wide,
                      onImport: () => _import(context),
                      onImportAnswers: () => _todo(context, '导入答案文件'),
                      onImportExplanations: () => _todo(context, '导入解析文件'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Map<String, int> _stats(List<QuestionBank> banks) {
    var q = 0;
    for (final b in banks) {
      q += b.length;
    }
    return {'banks': banks.length, 'questions': q};
  }

  Future<void> _start(BuildContext context, QuestionBank b) async {
    final cfg = await Navigator.of(context).push<ExamConfig>(
      MaterialPageRoute(
        builder: (_) => SetupPage(bank: b, config: widget.settings.configFor(b)),
      ),
    );
    if (cfg == null || !mounted) return;
    widget.settings.lastConfig = cfg;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ExamPage(bank: b, config: cfg)),
    );
  }

  /// 导入入口：真正实现时换成 file_picker 之类的选择器。
  Future<void> _import(BuildContext context) async {
    // TODO(import): 用 file_picker 选择文件，再调用
    //   repo.importSingleFile(file) / importQuestionsOnly(file)。
    // 桌面端也可以直接拖拽文件进来（Flutter Desktop 支持 DragTarget）。
    final file = File(''); // 占位
    if (file.path.isEmpty) {
      _todo(context, '选择题库文件');
      return;
    }
  }

  void _todo(BuildContext context, String what) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$what：功能待接入（见 docs/EXTENDING.md）')),
    );
  }

  void _showAbout(BuildContext context) {
    showAboutDialog(
      context: context,
      applicationName: 'QuizTrainer · 题库训练器',
      applicationVersion: '0.1.0',
      applicationLegalese: '非商业许可：可修改、可分享，禁止商用。\n'
          'Copyright (C) 2026 Hull City Chinese Supporters Network\n'
          '反馈：GitHub Issues',
      children: const [
        SizedBox(height: 12),
        Text('本软件不内置任何题库；导入的题库版权归其权利人所有。'),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 顶部横幅
// ---------------------------------------------------------------------------
class _Header extends StatelessWidget {
  final Map<String, int> stats;
  const _Header({required this.stats});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        gradient: const LinearGradient(
          colors: [Color(0xFF3F51B5), Color(0xFF5C6BC0)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('把题库变成你的练习场',
              style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('导入题目 / 答案 / 解析，按比例抽题，模拟考与纠错模式随手切换',
              style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 13, height: 1.5)),
          const SizedBox(height: 18),
          Row(
            children: [
              _StatChip(label: '题库', value: '${stats['banks'] ?? 0}'),
              const SizedBox(width: 10),
              _StatChip(label: '题目', value: '${stats['questions'] ?? 0}'),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;
  const _StatChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value,
              style: const TextStyle(
                  color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 12)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 题库卡片
// ---------------------------------------------------------------------------
class _BankCard extends StatelessWidget {
  final QuestionBank bank;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onStart;
  final VoidCallback onDelete;

  const _BankCard({
    required this.bank,
    required this.selected,
    required this.onSelect,
    required this.onStart,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        onTap: onSelect,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.divider,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.library_books_outlined, color: AppColors.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(bank.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(
                      '共 ${bank.length} 题 · 单选 ${bank.singleCount} · 多选 ${bank.multipleCount}',
                      style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '删除题库',
                icon: const Icon(Icons.delete_outline, color: AppColors.inkSoft),
                onPressed: onDelete,
              ),
              const SizedBox(width: 4),
              FilledButton(onPressed: onStart, child: const Text('开始')),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 导入面板
// ---------------------------------------------------------------------------
class _ImportPanel extends StatelessWidget {
  final bool wide;
  final VoidCallback onImport;
  final VoidCallback onImportAnswers;
  final VoidCallback onImportExplanations;

  const _ImportPanel({
    required this.wide,
    required this.onImport,
    required this.onImportAnswers,
    required this.onImportExplanations,
  });

  @override
  Widget build(BuildContext context) {
    final buttons = [
      _ImportButton(
        icon: Icons.upload_file,
        title: '导入题库文件',
        subtitle: '题目 + 答案 + 解析写在同一个文件里',
        primary: true,
        onTap: onImport,
      ),
      _ImportButton(
        icon: Icons.playlist_add_check,
        title: '导入答案文件',
        subtitle: '按题号匹配已有题库',
        onTap: onImportAnswers,
      ),
      _ImportButton(
        icon: Icons.menu_book_outlined,
        title: '导入解析文件',
        subtitle: '补充每道题的解析文本',
        onTap: onImportExplanations,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('导入',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        if (wide)
          Row(
            children: [
              for (var i = 0; i < buttons.length; i++) ...[
                Expanded(child: buttons[i]),
                if (i != buttons.length - 1) const SizedBox(width: 12),
              ],
            ],
          )
        else
          Column(
            children: [
              for (final b in buttons) ...[b, const SizedBox(height: 10)],
            ],
          ),
      ],
    );
  }
}

class _ImportButton extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool primary;
  final VoidCallback onTap;

  const _ImportButton({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.primary = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppTheme.radius),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: primary ? AppColors.primarySoft : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(AppTheme.radius),
          border: Border.all(
            color: primary ? AppColors.primary.withOpacity(0.4) : AppColors.divider,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: primary ? AppColors.primary : AppColors.inkSoft),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  final VoidCallback onImport;
  const _EmptyHint({required this.onImport});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        children: [
          const Icon(Icons.inbox_outlined, size: 40, color: AppColors.inkSoft),
          const SizedBox(height: 12),
          const Text('还没有题库', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          const Text('先导入一个题库文件，或使用内置示例题库练手',
              style: TextStyle(fontSize: 12, color: AppColors.inkSoft)),
          const SizedBox(height: 14),
          OutlinedButton(onPressed: onImport, child: const Text('导入题库')),
        ],
      ),
    );
  }
}

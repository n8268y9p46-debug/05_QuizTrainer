import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/bank_repository.dart';
import '../services/import_repair.dart';
import '../services/bank_import.dart';

class ImportReviewPage extends StatefulWidget {
  const ImportReviewPage({
    super.key,
    required this.repo,
    required this.bankId,
    this.advisor,
  });
  final BankRepository repo;
  final String bankId;
  final LocalRepairAdvisor? advisor;

  @override
  State<ImportReviewPage> createState() => _ImportReviewPageState();
}

class _ImportReviewPageState extends State<ImportReviewPage> {
  bool busy = false;
  Future<void> recheck() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final original = widget.repo.byId(widget.bankId)!;
      final remaining = original.importIssues
          .where(
            (issue) =>
                !(issue.kind == 'explanations' &&
                    issue.reason == '未归入单题' &&
                    isExplanationDocumentNote(issue.raw)),
          )
          .toList();
      final discarded = original.importIssues.length - remaining.length;
      final result = recheckAnnotations(
        original.revised(importIssues: remaining),
      );
      if (result.added > 0 || discarded > 0)
        await widget.repo.addBank(result.bank);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '再次检查完成，自动入库 ${result.added} 道，忽略 $discarded 条文档说明，剩余 ${reviewItems(result.bank).length} 项待核对。',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('保存失败，可再次检查。')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('识别待核对'),
      actions: [
        TextButton(onPressed: busy ? null : recheck, child: const Text('再次检查')),
      ],
    ),
    body: ListenableBuilder(
      listenable: widget.repo,
      builder: (context, _) {
        final bank = widget.repo.byId(widget.bankId)!;
        final items = reviewItems(bank);
        if (items.isEmpty) return const Center(child: Text('当前题库没有待核对内容'));
        return ListView.separated(
          itemCount: items.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final item = items[i];
            return ListTile(
              title: Text('${item.fields["id"] ?? "未识别片段"} · ${item.reason}'),
              subtitle: Text(
                [if (item.source.isNotEmpty) item.source, item.raw].join('\n'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: busy
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => _Editor(
                          repo: widget.repo,
                          bank: bank,
                          item: item,
                          advisor: widget.advisor,
                        ),
                      ),
                    ),
            );
          },
        );
      },
    ),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({
    required this.repo,
    required this.bank,
    required this.item,
    this.advisor,
  });
  final BankRepository repo;
  final QuestionBank bank;
  final ImportIssue item;
  final LocalRepairAdvisor? advisor;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final id = TextEditingController(),
      stem = TextEditingController(),
      options = TextEditingController(),
      answer = TextEditingController(),
      explanation = TextEditingController();
  QuestionType type = QuestionType.single;
  Question? target;
  bool busy = false;
  String? error;
  ImportIssue get item => widget.item;
  @override
  void initState() {
    super.initState();
    _fill(
      item.kind == 'manual'
          ? widget.bank.questions
                .where((q) => q.id == item.fields['id'])
                .firstOrNull
          : null,
    );
  }

  String _letters(dynamic value) {
    if (value is List) {
      return value
          .map(
            (v) => v is int && v >= 0 && v < 8
                ? String.fromCharCode(65 + v)
                : v.toString(),
          )
          .join();
    }
    return value?.toString() ?? '';
  }

  void _fill(Question? q) {
    target = q;
    final f = item.fields;
    id.text = q?.id ?? f['id']?.toString() ?? '';
    type =
        q?.type ??
        QuestionType.values
            .where((t) => t.name == f['type'] || t.label == f['type'])
            .firstOrNull ??
        QuestionType.single;
    stem.text = q?.stem ?? (f['stem'] ?? f['question'] ?? '').toString();
    final entries =
        q?.options ?? (f['options'] is List ? f['options'] as List : []);
    options.text = entries
        .map((s) => s.toString().replaceAll('\n', ' '))
        .join('\n');
    final original = q == null ? '' : _letters(q.answer.toList()..sort());
    answer.text = q != null && item.kind != 'answers'
        ? original
        : _letters(f['answer'] ?? original);
    explanation.text =
        (f['explanation'] ??
                (item.kind == 'explanations' ? item.raw : q?.explanation) ??
                '')
            .toString();
    error = null;
  }

  Future<void> _pick() async {
    var search = '';
    final q = await showDialog<Question>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final matches = widget.bank.questions
              .where(
                (q) => ('${q.id} ${q.stem}').toLowerCase().contains(search),
              )
              .toList();
          return AlertDialog(
            title: const Text('匹配本题库中的题目'),
            content: SizedBox(
              width: 500,
              height: 400,
              child: Column(
                children: [
                  TextField(
                    decoration: const InputDecoration(labelText: '搜索题号或题干'),
                    onChanged: (v) =>
                        update(() => search = v.trim().toLowerCase()),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: matches.length,
                      itemBuilder: (_, i) => ListTile(
                        title: Text(matches[i].id),
                        subtitle: Text(
                          matches[i].stem,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => Navigator.pop(ctx, matches[i]),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('取消'),
              ),
            ],
          );
        },
      ),
    );
    if (q != null && mounted) setState(() => _fill(q));
  }

  Future<void> _suggest() async {
    setState(() => busy = true);
    try {
      final proposal = await widget.advisor!.suggest(item, widget.bank);
      if (!mounted) return;
      setState(() {
        if (target == null && proposal['id'] is String) {
          id.text = proposal['id'];
        }
        for (final field in {
          'stem': stem,
          'answer': answer,
          'explanation': explanation,
        }.entries) {
          if (proposal[field.key] is String) {
            field.value.text = proposal[field.key];
          }
        }
        if (proposal['options'] is List) {
          options.text = (proposal['options'] as List).join('\n');
        }
        type =
            QuestionType.values
                .where((t) => t.name == proposal['type'])
                .firstOrNull ??
            type;
        error = null;
      });
    } catch (_) {
      if (mounted) setState(() => error = '无法生成本地建议');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _ignore() async {
    final agreed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('从待核对列表移除？'),
        content: const Text('适用于章节标题、目录等无需归入题目的内容。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('移除'),
          ),
        ],
      ),
    );
    if (agreed != true || !mounted) return;
    setState(() => busy = true);
    try {
      await widget.repo.addBank(
        removeReviewItem(widget.repo.byId(widget.bank.id)!, item),
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => error = '保存失败，请重试。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final bank = widget.repo.byId(widget.bank.id)!;
      final originalOptions = target?.options;
      final unchangedOptions =
          originalOptions != null &&
          originalOptions.map((s) => s.replaceAll('\n', ' ')).join('\n') ==
              options.text;
      final revised = repairRecord(bank, item, {
        'id': id.text.trim(),
        'type': type.name,
        'stem': stem.text.trim(),
        'options': unchangedOptions
            ? originalOptions
            : options.text
                  .split('\n')
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList(),
        'answer': answer.text.trim(),
        'explanation': explanation.text.trim(),
      }, target: target);
      await widget.repo.addBank(revised);
      if (mounted) Navigator.pop(context);
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = '保存失败，请重试。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    for (final c in [id, stem, options, answer, explanation]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget field(
    String label,
    TextEditingController c, {
    int lines = 1,
    bool locked = false,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextField(
      controller: c,
      readOnly: locked,
      minLines: lines,
      maxLines: lines == 1 ? 1 : null,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('人工核对')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            [item.source, item.reason].where((s) => s.isNotEmpty).join(' · '),
          ),
          ExpansionTile(
            title: const Text('识别原文'),
            initiallyExpanded: true,
            children: [
              SelectableText(
                item.raw.isEmpty ? '文件没有可显示的文字，请对照源文件补录。' : item.raw,
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: busy || widget.bank.questions.isEmpty ? null : _pick,
                child: const Text('匹配已有题目'),
              ),
              if (widget.advisor != null)
                OutlinedButton(
                  onPressed: busy ? null : _suggest,
                  child: const Text('本地 AI 建议'),
                ),
              TextButton(
                onPressed: busy ? null : _ignore,
                child: const Text('忽略此项'),
              ),
              if (target != null)
                TextButton(
                  onPressed: busy ? null : () => setState(() => _fill(null)),
                  child: const Text('改为新增题目'),
                ),
            ],
          ),
          if (target != null) Text('将更新 ${target!.id} · ${target!.stem}'),
          if (target?.explanation?.isNotEmpty == true)
            ExpansionTile(
              title: const Text('查看题库中原有解析'),
              children: [SelectableText(target!.explanation!)],
            ),
          field('题号', id, locked: target != null),
          DropdownButton<QuestionType>(
            value: type,
            isExpanded: true,
            items: [
              for (final t in QuestionType.values)
                DropdownMenuItem(value: t, child: Text(t.label)),
            ],
            onChanged: (t) => setState(() => type = t!),
          ),
          field('题干', stem, lines: 2),
          field('选项（每行一个，按 A、B、C 顺序）', options, lines: 2),
          field('答案（例如 A 或 AC）', answer),
          field('解析', explanation, lines: 3),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          FilledButton(
            onPressed: busy ? null : _save,
            child: Text(target == null ? '添加至题库' : '保存到匹配题目'),
          ),
        ],
      ),
    ),
  );
}

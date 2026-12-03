import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/bank_import.dart';
import '../services/bank_rule.dart';

typedef BankRulesDraft = ({String lua, Map<String, String> js});

class BankRulesPage extends StatefulWidget {
  final QuestionBank bank;
  const BankRulesPage({super.key, required this.bank});
  @override
  State<BankRulesPage> createState() => _BankRulesPageState();
}

class _BankRulesPageState extends State<BankRulesPage> {
  static const purposes = {
    ImportKind.complete: '整体导入',
    ImportKind.questions: '仅导入题目',
    ImportKind.answers: '导入答案',
    ImportKind.explanations: '导入文字解析',
  };
  late final scripts = Map<String, String>.of(widget.bank.javascriptRules);
  late String lua = widget.bank.explanationRule;
  late ImportKind purpose =
      lua.isNotEmpty || scripts.containsKey('explanations')
      ? ImportKind.explanations
      : ImportKind.complete;
  late bool jsExplanation = scripts.containsKey('explanations') || lua.isEmpty;
  bool get javascript => purpose != ImportKind.explanations || jsExplanation;
  final code = TextEditingController(), sample = TextEditingController();
  String? output;
  bool running = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    code.text = javascript ? scripts[purpose.name] ?? '' : lua;
    output = null;
  }

  void _store() {
    if (javascript) {
      scripts[purpose.name] = code.text.trim();
    } else {
      lua = code.text.trim();
    }
  }

  @override
  void dispose() {
    code.dispose();
    sample.dispose();
    super.dispose();
  }

  Future<void> _try() async {
    setState(() => running = true);
    try {
      final transformed = await applyBankRule(
        code.text,
        sample.text,
        javascript: javascript,
      );
      if (mounted) {
        setState(
          () => output = transformed.length > 4000
              ? '${transformed.substring(0, 4000)}…'
              : transformed,
        );
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => output = e.message);
    } catch (_) {
      if (mounted) setState(() => output = '无法启动脚本引擎');
    } finally {
      if (mounted) setState(() => running = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('识别脚本 · ${widget.bank.name}')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<ImportKind>(
            initialValue: purpose,
            decoration: const InputDecoration(labelText: '导入用途'),
            items: [
              for (final entry in purposes.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: running
                ? null
                : (v) => setState(() {
                    _store();
                    purpose = v!;
                    _load();
                  }),
          ),
          if (purpose == ImportKind.explanations)
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('JavaScript')),
                ButtonSegment(value: false, label: Text('Lua')),
              ],
              selected: {javascript},
              onSelectionChanged: running
                  ? null
                  : (v) => setState(() {
                      _store();
                      jsExplanation = v.first;
                      _load();
                    }),
            ),
          const SizedBox(height: 12),
          Text(
            javascript
                ? 'JavaScript · 输入 text 为文件提取的全文。返回整理后的文本、题目数组或含 questions 的对象。留空使用内置识别。'
                : 'Lua 5.4 · 使用 text、string 和 table，返回整理后的文本或 JSON 字符串。',
          ),
          SelectableText(
            javascript
                ? '示例：return text.replaceAll("【详解】", "解析：");'
                : '示例：return (text:gsub("【详解】", "解析："))',
          ),
          TextField(
            controller: code,
            enabled: !running,
            minLines: 5,
            maxLines: 14,
            maxLength: 32768,
            decoration: const InputDecoration(labelText: '脚本'),
          ),
          TextField(
            controller: sample,
            enabled: !running,
            minLines: 2,
            maxLines: 6,
            decoration: const InputDecoration(labelText: '试运行样本文本'),
          ),
          OutlinedButton(
            onPressed: running ? null : _try,
            child: Text(running ? '正在运行…' : '试运行'),
          ),
          if (output != null)
            SelectableText(output!.isEmpty ? '输出为空' : output!),
          FilledButton(
            onPressed: running
                ? null
                : () {
                    _store();
                    final saved = Map<String, String>.of(scripts)
                      ..removeWhere((k, v) => v.isEmpty);
                    if (!jsExplanation) {
                      saved.remove('explanations');
                    } else if (lua.isNotEmpty) {
                      saved.putIfAbsent('explanations', () => '');
                    }
                    Navigator.pop<BankRulesDraft>(context, (
                      lua: lua,
                      js: saved,
                    ));
                  },
            child: const Text('保存当前题库规则'),
          ),
        ],
      ),
    ),
  );
}

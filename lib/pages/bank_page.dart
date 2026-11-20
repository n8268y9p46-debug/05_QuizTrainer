import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/bank_import.dart';
import '../services/bank_repository.dart';
import '../services/bank_rule.dart';
import '../services/bank_text_file.dart';
import 'receive_page.dart';
import 'import_review_page.dart';
import '../services/import_repair.dart';
import 'bank_rules_page.dart';
import '../widgets/import_file_dialog.dart';
import '../services/pick_import_file.dart';
import '../widgets/explanation_media.dart';
import '../widgets/bank_template_button.dart';

class BankPage extends StatefulWidget {
  final PlatformFile? incoming;
  final BankRepository repo;
  final QuestionBank initialBank;

  final LocalRepairAdvisor? advisor;
  const BankPage({
    super.key,
    required this.repo,
    required this.initialBank,
    this.advisor,
    this.incoming,
  });

  @override
  State<BankPage> createState() => _BankPageState();
}

class _BankPageState extends State<BankPage> {
  QuestionBank get bank =>
      widget.repo.byId(widget.initialBank.id) ?? widget.initialBank;
  bool _busy = false;
  String _filter = '';

  @override
  void initState() {
    super.initState();
    final file = widget.incoming;
    if (file != null)
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final kind = mounted
            ? await showDialog<ImportKind>(
                context: context,
                builder: (ctx) => SimpleDialog(
                  title: Text('将 ${file.name} 导入「${bank.name}」'),
                  children: [
                    for (final entry in {
                      ImportKind.complete: '整体导入',
                      ImportKind.questions: '仅导入题目',
                      ImportKind.answers: '导入答案',
                      ImportKind.explanations: '导入文字解析',
                    }.entries)
                      SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, entry.key),
                        child: Text(entry.value),
                      ),
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('取消'),
                    ),
                  ],
                ),
              )
            : null;
        if (kind == null || !mounted) {
          await File(file.path!).delete();
          return;
        }
        await _import(kind, upload: file);
      });
  }

  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _editRule() async {
    final rules = await Navigator.push<BankRulesDraft>(
      context,
      MaterialPageRoute(builder: (_) => BankRulesPage(bank: bank)),
    );
    if (rules == null || !mounted) return;
    try {
      await widget.repo.addBank(
        bank.revised(explanationRule: rules.lua, javascriptRules: rules.js),
      );
      _message('当前题库规则已保存');
    } catch (_) {
      _message('规则保存失败');
    }
  }

  Future<void> _receive() async {
    final upload = await Navigator.push<BankUpload>(
      context,
      MaterialPageRoute(builder: (_) => ReceivePage(bankName: bank.name)),
    );
    if (upload == null) return;
    if (!mounted) {
      await File(upload.file.path!).delete();
      return;
    }
    await _import(upload.kind, upload: upload.file);
  }

  Future<void> _offerTextExport(PlatformFile draft) async {
    final format = await showDialog<BankTextFormat>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('保留原文文件？'),
        content: const Text('可以另存一份原文。选择「不保留」时，只在缓存中留一份临时 TXT。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('不保留'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, BankTextFormat.txt),
            child: const Text('保存为 TXT'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, BankTextFormat.docx),
            child: const Text('保存为 DOCX'),
          ),
        ],
      ),
    );
    if (format == null || !mounted) return;
    try {
      if (await exportBankText(draft, format)) _message('已保留原文文件');
    } on FormatException catch (error) {
      _message(error.message.toString());
    } catch (_) {
      _message('原文文件保存失败，可以继续导入题库。');
    }
  }

  Future<void> _import(ImportKind kind, {PlatformFile? upload}) async {
    final title = switch (kind) {
      ImportKind.complete => '整体导入',
      ImportKind.questions => '仅导入题目',
      ImportKind.answers => '导入答案',
      ImportKind.explanations => '导入文字解析',
    };
    final choice = upload != null
        ? null
        : await showDialog<ImportInput>(
            context: context,
            builder: (_) => ImportFileDialog(
              title: title,
              explanations: kind == ImportKind.explanations,
              hint: '支持 DOCX、CSV、TSV、TXT、JSON 和文字 PDF。表格按题号匹配到当前题库。',
            ),
          );
    if (!mounted || (upload == null && choice == null)) return;
    final path = choice?.path;
    final pastedText = choice?.text;
    setState(() => _busy = true);
    PlatformFile? selected;
    try {
      final file =
          upload ??
          (pastedText != null
              ? await cacheBankText(pastedText)
              : path == null || path.isEmpty
              ? await pickBankFile(
                  explanations: kind == ImportKind.explanations,
                )
              : PlatformFile(
                  path: path,
                  name: File(path).uri.pathSegments.last,
                  size: await File(path).length(),
                ));
      selected = file;
      if (file == null || !mounted) return;
      var text = '';
      final current = bank;
      final base = current.revised(source: current.source ?? file.name);
      late ImportPreview preview;
      try {
        text = await readBankFile(file);
        if (pastedText != null && mounted) await _offerTextExport(file);
        if (!mounted) return;
        final input = await applyBankRule(
          current.ruleFor(kind.name),
          pastedText == null ? text : pastedBankTextForRecognition(text),
          javascript: current.javascriptRules.containsKey(kind.name),
        );
        preview = previewImport(input, base, kind, source: file.name);
      } on FormatException catch (e) {
        final issue = ImportIssue(file.name, kind.name, e.message, text, {});
        preview = ImportPreview(
          base.revised(importIssues: [...base.importIssues, issue]),
          [e.message],
          0,
        );
      }
      if (!mounted) return;
      final agreed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('导入预览'),
          content: SizedBox(
            width: 500,
            child: ListView(
              shrinkWrap: true,
              children: [
                Text(
                  '可保存 ${preview.changed} 条记录 · 待核对 ${preview.issues.length} 条',
                ),
                const SizedBox(height: 6),
                Text(
                  '保存后可练习 ${preview.bank.readyCount} 道，待补答案 ${preview.bank.length - preview.bank.readyCount} 道。',
                ),
                if (preview.bank.importIssues.length >
                    current.importIssues.length)
                  const Text('保存后可在「识别待核对」查看原文并修正。'),
                for (final note in preview.notes) Text(note),
                if (preview.bank.pendingAnswers.isNotEmpty ||
                    preview.bank.pendingExplanations.isNotEmpty)
                  const Text('尚未匹配的答案或解析会保留，导入对应题目时自动匹配。'),
                if (preview.issues.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('以下记录需要人工核对。'),
                  for (final issue in preview.issues) Text(issue),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消导入'),
            ),
            if (preview.changed > 0 ||
                preview.bank.importIssues.length > current.importIssues.length)
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(preview.changed == 0 ? '保存待核对内容' : '保存记录'),
              ),
          ],
        ),
      );
      if (agreed != true) return;
      await widget.repo.addBank(preview.bank);
      _message('已保存导入记录');
    } on FormatException catch (error) {
      _message(error.message.toString());
    } on PlatformException catch (error) {
      _message(error.message ?? '无法打开所选文件。');
    } catch (_) {
      _message('读取或保存失败，请检查文件和设备存储。');
    } finally {
      final temporary = selected?.path;
      if (pastedText == null && Platform.isAndroid && temporary != null) {
        try {
          await File(temporary).delete();
        } on FileSystemException {
          // Android may already have cleared its cache.
        }
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _images(Question question) async {
    setState(() => _busy = true);
    try {
      final selection = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpeg', 'jpg', 'webp'],
        allowMultiple: true,
      );
      if (selection == null) return;
      final images = [...question.explanationImages];
      for (final file in selection.files) {
        final path = file.path;
        if (path == null || file.size > 5 * 1024 * 1024 || images.length >= 8) {
          throw const FormatException('每题最多 8 张解析图片，每张最大 5 MB。');
        }
        images.add(base64Encode(await File(path).readAsBytes()));
      }
      await _replaceQuestion(question.copyWith(explanationImages: images));
      _message('解析图片已保存');
    } on FormatException catch (error) {
      _message(error.message.toString());
    } catch (_) {
      _message('保存图片失败');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _replaceQuestion(Question question) async {
    final current = bank;
    await widget.repo.addBank(
      QuestionBank(
        id: current.id,
        name: current.name,
        source: current.source,
        explanationRule: current.explanationRule,
        javascriptRules: current.javascriptRules,
        importIssues: current.importIssues,
        pendingAnswers: current.pendingAnswers,
        pendingExplanations: current.pendingExplanations,
        questions: [
          for (final item in current.questions)
            if (item.id == question.id) question else item,
        ],
      ),
    );
  }

  void _format() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('推荐导入格式'),
        content: const SingleChildScrollView(
          child: SelectableText(
            '使用 UTF-8 TXT。整体导入示例：\n\n题号：Q001\n题型：多选\n题干：以下哪些是偶数？\n'
            'A. 2\nB. 3\nC. 4\nD. 5\n答案：AC\n解析：能被 2 整除。\n\n'
            '分别补录时保留题号，只写需要导入的字段。'
            '判断题可写「题型：判断」和「答案：正确」，选项自动设为正确和错误。\n\n'
            '支持单选、多选、判断。大题及主观题暂不支持作答和判分。'
            'PDF 可识别文字层，解析图片可以在题目右侧添加。',
          ),
        ),
        actions: [
          const BankTemplateButton(),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = bank;
    final questions = current.questions
        .where(
          (q) =>
              q.id.toLowerCase().contains(_filter) ||
              q.stem.toLowerCase().contains(_filter),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(current.name),
        actions: [
          if (Platform.isAndroid)
            IconButton(
              onPressed: _busy ? null : _receive,
              icon: const Icon(Icons.wifi),
              tooltip: '从电脑导入',
            ),
          IconButton(
            onPressed: _busy ? null : _editRule,
            icon: const Icon(Icons.code),
            tooltip: '识别脚本',
          ),
          IconButton(
            onPressed: _format,
            icon: const Icon(Icons.help_outline),
            tooltip: '导入格式',
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final review = OutlinedButton.icon(
                          onPressed: _busy
                              ? null
                              : () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => ImportReviewPage(
                                        advisor: widget.advisor,
                                        repo: widget.repo,
                                        bankId: bank.id,
                                      ),
                                    ),
                                  );
                                  if (mounted) setState(() {});
                                },
                          icon: const Icon(Icons.fact_check_outlined),
                          label: Text(
                            '识别待核对（${current.importIssues.where((i) => !i.pending).length + current.pendingAnswers.length + current.pendingExplanations.length}）',
                          ),
                        );
                        final buttons = <Widget>[
                          FilledButton(
                            onPressed: _busy
                                ? null
                                : () => _import(ImportKind.complete),
                            child: const Text('整体导入'),
                          ),
                          OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => _import(ImportKind.questions),
                            child: const Text('仅导入题目'),
                          ),
                          OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => _import(ImportKind.answers),
                            child: const Text('导入答案'),
                          ),
                          OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => _import(ImportKind.explanations),
                            child: const Text('导入文字解析'),
                          ),
                        ];
                        if (constraints.maxWidth >= 780) {
                          return Row(
                            children: [
                              review,
                              const Spacer(),
                              Flexible(
                                flex: 8,
                                child: Wrap(
                                  alignment: WrapAlignment.end,
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: buttons,
                                ),
                              ),
                            ],
                          );
                        }
                        return Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [review, ...buttons],
                        );
                      },
                    ),
                    if (_busy) const LinearProgressIndicator(),
                    const SizedBox(height: 12),
                    Text(
                      '可练习 ${current.readyCount} 道 · 待补答案 ${current.length - current.readyCount} 道',
                    ),
                    if (current.pendingAnswers.isNotEmpty ||
                        current.pendingExplanations.isNotEmpty)
                      Text(
                        '待匹配答案 ${current.pendingAnswers.length} 条 · 待匹配解析 ${current.pendingExplanations.length} 条',
                      ),
                    const SizedBox(height: 8),
                    TextField(
                      decoration: const InputDecoration(
                        labelText: '搜索题号或题干',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (value) =>
                          setState(() => _filter = value.trim().toLowerCase()),
                    ),
                  ],
                ),
              ),
              SliverList.builder(
                itemCount: questions.length,
                itemBuilder: (context, index) {
                  final q = questions[index];
                  return ListTile(
                    title: Text(
                      q.stem,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      q.id +
                          (q.answer.isEmpty ? ' · 缺答案' : '') +
                          (q.explanationImages.isEmpty ? '' : ' · 有解析图片'),
                    ),
                    onTap: () => _showQuestion(q),
                    trailing: IconButton(
                      onPressed: _busy ? null : () => _images(q),
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      tooltip: '添加解析图片',
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showQuestion(Question question) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(question.id),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(question.stem),
                for (final indexed in question.options.indexed)
                  Text(
                    '${String.fromCharCode(65 + indexed.$1)}. ${indexed.$2}',
                  ),
                const SizedBox(height: 8),
                Text(
                  question.answer.isEmpty
                      ? '待补答案'
                      : '答案：${question.answer.map((i) => String.fromCharCode(65 + i)).join('、')}',
                ),
                if (question.explanation != null)
                  SelectableText(question.explanation!),
                ExplanationMedia(question: question),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              final bank = this.bank;
              final fields = question.toMap()..remove('explanationImages');
              final issue = ImportIssue(
                bank.source ?? '',
                'manual',
                '手动标记识别错误',
                jsonEncode(fields),
                fields,
              );
              try {
                if (!bank.importIssues.any(
                  (i) => i.kind == 'manual' && i.fields['id'] == question.id,
                )) {
                  await widget.repo.addBank(
                    bank.revised(importIssues: [...bank.importIssues, issue]),
                  );
                }
                if (mounted) setState(() {});
                _message('已加入本题库的识别待核对列表');
              } catch (_) {
                _message('无法保存标记');
              }
            },
            child: const Text('标记识别错误'),
          ),

          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}

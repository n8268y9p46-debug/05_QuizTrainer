import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const bankTemplateName = 'QuizTrainer-题库整理模板.txt';

class BankTemplateButton extends StatefulWidget {
  const BankTemplateButton({super.key});

  @override
  State<BankTemplateButton> createState() => _BankTemplateButtonState();
}

class _BankTemplateButtonState extends State<BankTemplateButton> {
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final data = await rootBundle.load('assets/samples/$bankTemplateName');
      await FilePicker.platform.saveFile(
        dialogTitle: '保存题库整理模板',
        fileName: bankTemplateName,
        initialDirectory: Platform.isAndroid
            ? 'content://com.android.externalstorage.documents/document/primary%3ADownload'
            : null,
        bytes: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        lockParentWindow: true,
      );
      if (!mounted) return;
      const prompt =
          '请把我提供的原始题库按附件《QuizTrainer-题库整理模板》整理成可导入的 UTF-8 TXT。默认按整体导入输出；如果我指定仅题目、答案或解析，请使用对应格式。保留原题号、题干、选项和已有解析，保持题目与答案对应。只整理单选、多选、判断题。缺失答案留空，冲突和图片依赖另列清单，不要猜答案。题库文件只包含正文，不要添加 Markdown 围栏或示例题。';
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('交给 AI 的整理提示词'),
          content: const SingleChildScrollView(child: SelectableText(prompt)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('关闭'),
            ),
            FilledButton(
              onPressed: () async {
                await Clipboard.setData(const ClipboardData(text: prompt));
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('复制提示词'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('模板保存失败，请重新选择位置。')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: _saving ? null : _save,
    icon: const Icon(Icons.download_outlined),
    label: const Text('下载题库模板'),
  );
}

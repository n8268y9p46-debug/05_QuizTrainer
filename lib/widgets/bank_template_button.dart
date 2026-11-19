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
      final destination = await FilePicker.platform.saveFile(
        dialogTitle: '保存题库整理模板',
        fileName: bankTemplateName,
        initialDirectory: Platform.isAndroid
            ? 'content://com.android.externalstorage.documents/document/primary%3ADownload'
            : null,
        bytes: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        lockParentWindow: true,
      );
      if (destination != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('模板已保存。可以把它和原始题库一起交给 AI。')),
        );
      }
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

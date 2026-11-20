import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:material_ui/material_ui.dart';

typedef ImportInput = ({String? path, String? text});

class ImportFileDialog extends StatefulWidget {
  final String title, hint;
  final bool explanations;
  const ImportFileDialog({
    super.key,
    required this.title,
    required this.hint,
    required this.explanations,
  });
  @override
  State<ImportFileDialog> createState() => _ImportFileDialogState();
}

class _ImportFileDialogState extends State<ImportFileDialog> {
  final _text = TextEditingController();
  bool over = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String? error;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.hint),
          const SizedBox(height: 12),
          SizedBox(
            width: 500,
            child: TextField(
              controller: _text,
              minLines: 3,
              maxLines: 6,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                labelText: '粘贴或输入文字',
                hintText: '可以直接粘贴 AI 返回的题库内容',
                alignLabelWithHint: true,
              ),
            ),
          ),
          if (Platform.isWindows)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: DropTarget(
                onDragEntered: (_) => setState(() => over = true),
                onDragExited: (_) => setState(() => over = false),
                onDragDone: (details) async {
                  if (ModalRoute.of(context)?.isCurrent != true) return;
                  final item = details.files.length == 1
                      ? details.files.single
                      : null;
                  final ext = item?.name.split('.').last.toLowerCase();
                  if (item == null ||
                      !{
                        'txt',
                        'json',
                        'pdf',
                        'docx',
                        'csv',
                        'tsv',
                      }.contains(ext) ||
                      !await File(item.path).exists()) {
                    if (mounted) {
                      setState(() {
                        over = false;
                        error = '请拖入一个符合当前导入用途的文件。';
                      });
                    }
                    return;
                  }
                  if (context.mounted &&
                      ModalRoute.of(context)?.isCurrent == true) {
                    Navigator.pop<ImportInput>(context, (
                      path: item.path,
                      text: null,
                    ));
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Theme.of(context).colorScheme.primary,
                      width: over ? 3 : 1,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(error ?? '将一个文件拖到这里'),
                ),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      OutlinedButton(
        onPressed: () =>
            Navigator.pop<ImportInput>(context, (path: '', text: null)),
        child: const Text('浏览文件'),
      ),
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: _text,
        builder: (context, value, _) => FilledButton(
          onPressed: value.text.trim().isEmpty
              ? null
              : () => Navigator.pop<ImportInput>(context, (
                  path: null,
                  text: value.text,
                )),
          child: const Text('识别文字'),
        ),
      ),
    ],
  );
}

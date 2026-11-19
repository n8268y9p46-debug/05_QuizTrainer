import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../models.dart';

class ExplanationMedia extends StatelessWidget {
  final Question question;

  const ExplanationMedia({super.key, required this.question});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final encoded in question.explanationImages)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: InkWell(
            onTap: () => showDialog<void>(
              context: context,
              builder: (context) => Dialog(
                child: Column(
                  children: [
                    Align(
                      alignment: Alignment.topRight,
                      child: IconButton(
                        tooltip: '关闭图片',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                    Expanded(child: InteractiveViewer(child: _image(encoded))),
                  ],
                ),
              ),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: _image(encoded),
            ),
          ),
        ),
    ],
  );

  Widget _image(String encoded) => Image.memory(
    base64Decode(encoded),
    fit: BoxFit.contain,
    errorBuilder: (context, error, stack) => const Text('这张解析图片无法打开。'),
  );
}

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/explanation_service.dart';
import 'explanation_media.dart';

class AiExplanation extends StatefulWidget {
  final ExplanationService? service;
  final String bankId;
  final Question question;

  const AiExplanation({
    super.key,
    required this.service,
    required this.bankId,
    required this.question,
  });

  @override
  State<AiExplanation> createState() => _AiExplanationState();
}

class _AiExplanationState extends State<AiExplanation> {
  String? _answer;
  String? _error;
  bool _busy = false;

  bool get _hasOriginal =>
      (widget.question.explanation ?? '').trim().isNotEmpty ||
      widget.question.explanationImages.isNotEmpty;

  @override
  void initState() {
    super.initState();
    final service = widget.service;
    if (service == null || service.mode == ExplanationMode.original) return;
    if (service.mode == ExplanationMode.ai || !_hasOriginal) {
      _answer = service.cached(widget.bankId, widget.question);
      if (_answer == null && service.configured && service.autoGenerate) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _answer == null && !_busy) _generate();
        });
      }
    }
  }

  Future<void> _generate({String? followUp}) async {
    final service = widget.service;
    if (service == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final answer = await service.explain(
        widget.bankId,
        widget.question,
        followUp: followUp,
      );
      if (mounted) setState(() => _answer = answer);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _ask() async {
    var question = '';
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('向 AI 追问'),
        content: TextField(
          autofocus: true,
          maxLines: 3,
          maxLength: 1000,
          decoration: const InputDecoration(hintText: '哪里没看懂？'),
          onChanged: (value) => question = value.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              if (question.isNotEmpty) Navigator.pop(context, true);
            },
            child: const Text('发送'),
          ),
        ],
      ),
    );
    if (accepted == true && mounted) await _generate(followUp: question);
  }

  @override
  Widget build(BuildContext context) {
    final service = widget.service;
    final mode = service?.mode ?? ExplanationMode.original;
    final showOriginal =
        mode != ExplanationMode.ai ||
        widget.question.explanationImages.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showOriginal && _hasOriginal) ...[
          const SizedBox(height: 8),
          const Text('原题解析', style: TextStyle(fontWeight: FontWeight.bold)),
          if (widget.question.explanation != null)
            SelectableText(widget.question.explanation!),
          ExplanationMedia(question: widget.question),
        ],
        if (!_hasOriginal && mode == ExplanationMode.original)
          const Text('题库未提供本题解析。'),
        if (mode != ExplanationMode.original) ...[
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Text(_error!),
          if (_answer != null) ...[
            const SizedBox(height: 8),
            const Text('AI 解析', style: TextStyle(fontWeight: FontWeight.bold)),
            SelectableText(_answer!),
          ],
          if (service?.configured == true)
            TextButton(
              onPressed: _busy
                  ? null
                  : (mode == ExplanationMode.mixed && _hasOriginal ||
                        _answer != null)
                  ? _ask
                  : () => _generate(),
              child: Text(
                (mode == ExplanationMode.mixed && _hasOriginal) ||
                        _answer != null
                    ? '没看懂，问 AI'
                    : '生成 AI 解析',
              ),
            )
          else if (_answer == null)
            const Text('可在首页 AI 设置中配置服务。'),
        ],
      ],
    );
  }
}

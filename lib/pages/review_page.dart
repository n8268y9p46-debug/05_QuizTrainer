// ============================================================================
// pages/review_page.dart —— 逐题复盘
//
// 每题展示：题干、你的选择、正确答案、原题解析。
// 右下角「AI 解析」按钮调用 services/ai_service.dart，目前是空壳（点了会提示）。
//
// 接 AI 时只需要：
//   1. 把 StubAiService 换成你的实现（保持 AiService 接口）；
//   2. 这里 await service.analyze(pq: ..., selected: ...)；
//   3. 用 AiAnalysis 渲染。
// ============================================================================

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../exam_engine.dart';
import '../models.dart';
import '../services/ai_service.dart';
import '../widgets/option_tile.dart';

class ReviewPage extends StatefulWidget {
  final QuestionBank bank;
  final ExamSession session;
  final ExamEngine engine;

  const ReviewPage({
    super.key,
    required this.bank,
    required this.session,
    required this.engine,
  });

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  bool _onlyWrong = false;
  final AiService _ai = StubAiService();

  @override
  Widget build(BuildContext context) {
    final all = widget.session.questions;
    final items = <int>[
      for (var i = 0; i < all.length; i++)
        if (!_onlyWrong ||
            !widget.engine.isCorrect(all[i], widget.session.answers[i] ?? const {}))
          i,
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('解析与错题'),
        actions: [
          Row(
            children: [
              const Text('只看错题', style: TextStyle(fontSize: 12)),
              Switch(
                value: _onlyWrong,
                onChanged: (v) => setState(() => _onlyWrong = v),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: items.length,
              itemBuilder: (_, n) => _QuestionCard(
                index: items[n],
                pq: all[items[n]],
                selected: widget.session.answers[items[n]] ?? const {},
                engine: widget.engine,
                ai: _ai,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  final int index;
  final PreparedQuestion pq;
  final Set<int> selected;
  final ExamEngine engine;
  final AiService ai;

  const _QuestionCard({
    required this.index,
    required this.pq,
    required this.selected,
    required this.engine,
    required this.ai,
  });

  @override
  Widget build(BuildContext context) {
    final correct = engine.isCorrect(pq, selected);
    final blank = selected.isEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: blank
                      ? AppColors.primarySoft
                      : correct
                          ? AppColors.okSoft
                          : AppColors.badSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  blank ? '未作答' : (correct ? '答对' : '答错'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: blank
                        ? AppColors.primary
                        : correct
                            ? AppColors.ok
                            : AppColors.bad,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text('第 ${index + 1} 题 · ${pq.isMultiple ? "多选" : "单选"}',
                  style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
            ],
          ),
          const SizedBox(height: 10),
          Text(pq.question.stem, style: const TextStyle(fontSize: 15, height: 1.6)),
          const SizedBox(height: 12),
          for (var i = 0; i < pq.options.length; i++)
            OptionTile(
              index: i,
              text: pq.options[i],
              isMultiple: pq.isMultiple,
              state: pq.correctDisplayIndices.contains(i)
                  ? OptionState.correct
                  : selected.contains(i)
                      ? OptionState.wrong
                      : OptionState.normal,
            ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text('你的答案：${ExamEngine.lettersOf(selected)}',
                  style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
              const SizedBox(width: 14),
              Text('正确答案：${ExamEngine.lettersOf(pq.correctDisplayIndices)}',
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.ok, fontWeight: FontWeight.w600)),
            ],
          ),
          if ((pq.question.explanation ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('原题解析',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text(pq.question.explanation!,
                      style: const TextStyle(fontSize: 13, height: 1.65)),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => _showAi(context),
              icon: const Icon(Icons.auto_awesome, size: 18),
              label: const Text('AI 解析'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAi(BuildContext context) async {
    if (!ai.isConfigured) {
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('AI 解析'),
          content: const Text('接口尚未接入。\n\n'
              '接入方式见 lib/services/ai_service.dart：\n'
              '实现 AiService.analyze() 后，这里会自动展示分析结果。'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('知道了')),
          ],
        ),
      );
      return;
    }
    final result = await ai.analyze(pq: pq, selected: selected);
    if (!context.mounted) return;
    if (result == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('暂时无法解析，请稍后再试')));
    }
  }
}

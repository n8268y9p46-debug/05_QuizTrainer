import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../exam_engine.dart';
import '../models.dart';
import '../services/explanation_service.dart';
import '../widgets/ai_explanation.dart';
import '../widgets/option_tile.dart';

class ReviewPage extends StatefulWidget {
  final QuestionBank bank;
  final ExamSession session;
  final ExamEngine engine;
  final ExplanationService? explanations;

  const ReviewPage({
    super.key,
    required this.bank,
    required this.session,
    required this.engine,
    this.explanations,
  });

  @override
  State<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends State<ReviewPage> {
  bool _onlyWrong = false;

  @override
  Widget build(BuildContext context) {
    final all = widget.session.questions;
    final items = <int>[
      for (var i = 0; i < all.length; i++)
        if (!_onlyWrong ||
            !widget.engine.isCorrect(
              all[i],
              widget.session.answers[i] ?? const {},
            ))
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
                explanations: widget.explanations,
                bankId: widget.bank.id,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  final String bankId;
  final int index;
  final PreparedQuestion pq;
  final Set<int> selected;
  final ExamEngine engine;
  final ExplanationService? explanations;

  const _QuestionCard({
    required this.index,
    required this.pq,
    required this.selected,
    required this.engine,
    this.explanations,
    required this.bankId,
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
                      ? Theme.of(context).colorScheme.primaryContainer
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
                        ? Theme.of(context).colorScheme.primary
                        : correct
                        ? AppColors.ok
                        : AppColors.bad,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '第 ${index + 1} 题 · ${pq.question.type.label}',
                style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            pq.question.stem,
            style: const TextStyle(fontSize: 15, height: 1.6),
          ),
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
              Text(
                '你的答案：${ExamEngine.lettersOf(selected)}',
                style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
              ),
              const SizedBox(width: 14),
              Text(
                '正确答案：${ExamEngine.lettersOf(pq.correctDisplayIndices)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.ok,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Material(
            type: MaterialType.transparency,
            child: ExpansionTile(
              key: ValueKey(pq.question.id),
              title: const Text('查看本题解析'),
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: AiExplanation(
                      service: explanations,
                      bankId: bankId,
                      question: pq.question,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

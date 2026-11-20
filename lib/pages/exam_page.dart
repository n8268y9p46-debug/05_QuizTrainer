// ============================================================================
// pages/exam_page.dart —— 答题页
//
// 两种模式共用这一页：
//   · ExamMode.exam     —— 只记录选择，交卷后统一看答案；
//   · ExamMode.practice —— 选完立刻判对错并显示解析。
//
// 计时器在 initState 里启动，到点自动交卷。
// 想加「暂停」「标记本题」之类的功能，在这里加状态即可。
// ============================================================================

import 'dart:async';

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../exam_engine.dart';
import '../models.dart';
import '../services/settings_service.dart';
import '../services/explanation_service.dart';
import '../widgets/ai_explanation.dart';
import '../widgets/option_tile.dart';
import 'result_page.dart';

class ExamPage extends StatefulWidget {
  final QuestionBank bank;
  final ExamConfig config;

  final SettingsService? settings;
  final List<Question>? studyQuestions;
  final String? resumeQuestion;
  final bool mistakesOnly;
  final ExplanationService? explanations;
  const ExamPage({
    super.key,
    required this.bank,
    required this.config,
    this.settings,
    this.studyQuestions,
    this.resumeQuestion,
    this.mistakesOnly = false,
    this.explanations,
  });

  @override
  State<ExamPage> createState() => _ExamPageState();
}

class _ExamPageState extends State<ExamPage> {
  late final ExamEngine _engine;
  late final ExamSession _session;

  int _index = 0;
  Timer? _ticker;
  final Set<int> _revealed = {}; // 纠错模式下已揭晓的题号
  bool _submitting = false;
  bool _confirming = false;

  bool get _study => widget.studyQuestions != null;

  bool get _practice => _study || _session.config.mode == ExamMode.practice;

  @override
  void initState() {
    super.initState();
    _engine = ExamEngine(rng: Random());
    final picked =
        widget.studyQuestions ??
        _engine.selectQuestions(widget.bank, widget.config);
    final prepared = _engine.prepare(
      picked,
      shuffle: !_study && widget.config.shuffleOptions,
    );
    _session = ExamSession(config: widget.config, questions: prepared);
    if (_study) {
      final savedIndex = picked.indexWhere(
        (q) => q.id == widget.resumeQuestion,
      );
      if (savedIndex >= 0) _index = savedIndex;
      _remember();
      return;
    }
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (_session.remaining == Duration.zero) {
        _submit(auto: true);
      }
    });
  }

  void _remember() {
    if (!_study || widget.mistakesOnly) return;
    widget.settings
        ?.rememberStudy(widget.bank.id, _session.questions[_index].question.id)
        .catchError((Object _) {
          if (mounted)
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('学习进度保存失败。')));
        });
  }

  void _goTo(int index) {
    setState(() => _index = index);
    _remember();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _session.questions[_index];
    final selected = _session.answers[_index] ?? const <int>{};
    final showAnswer = _practice && _revealed.contains(_index);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _confirming || _submitting) return;
        if (_study) {
          _remember();
          Navigator.of(context).pop();
          return;
        }
        _confirming = true;
        final leave = await _confirmLeave();
        _confirming = false;
        if (leave == true && mounted && !_submitting) {
          Navigator.of(this.context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _study
                ? (widget.mistakesOnly ? '错题模式' : '学习模式')
                : (_practice ? '纠错模式' : '考卷模式'),
          ),
          actions: [
            if (!_study) _TimerChip(remaining: _session.remaining),
            const SizedBox(width: 12),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: Column(
                children: [
                  _progressBar(),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _questionHeader(q),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: AppTheme.cardDecoration(context),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  q.question.stem,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    height: 1.6,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                for (var i = 0; i < q.options.length; i++)
                                  OptionTile(
                                    index: i,
                                    text: q.options[i],
                                    isMultiple: q.isMultiple,
                                    state: _optionState(
                                      q,
                                      i,
                                      selected,
                                      showAnswer,
                                    ),
                                    onTap: showAnswer
                                        ? null
                                        : () => _toggle(i, q),
                                  ),
                                if (_practice && !showAnswer)
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: FilledButton(
                                      onPressed: !_study && selected.isEmpty
                                          ? null
                                          : () => setState(
                                              () => _revealed.add(_index),
                                            ),
                                      child: Text(
                                        selected.isEmpty ? '查看答案' : '确认本题',
                                      ),
                                    ),
                                  ),
                                if (showAnswer) _answerPanel(q, selected),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  _bottomBar(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------------------
  OptionState _optionState(
    PreparedQuestion q,
    int i,
    Set<int> selected,
    bool reveal,
  ) {
    if (reveal) {
      final correct = q.correctDisplayIndices;
      if (correct.contains(i)) return OptionState.correct;
      if (selected.contains(i)) return OptionState.wrong;
      return OptionState.normal;
    }
    return selected.contains(i) ? OptionState.selected : OptionState.normal;
  }

  void _toggle(int i, PreparedQuestion q) {
    final cur = Set<int>.of(_session.answers[_index] ?? <int>{});
    if (q.isMultiple) {
      cur.contains(i) ? cur.remove(i) : cur.add(i);
    } else {
      cur
        ..clear()
        ..add(i);
    }
    _session.answer(_index, cur);
    setState(() {});
    // 单选在纠错模式下直接揭晓，多选等用户点「确认本题」。
    if (_practice && !q.isMultiple) {
      _revealed.add(_index);
    }
  }

  Widget _answerPanel(PreparedQuestion q, Set<int> selected) {
    final ok = _engine.isCorrect(q, selected);
    final revealedOnly = _study && selected.isEmpty;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: revealedOnly
            ? AppColors.surface
            : (ok ? AppColors.okSoft : AppColors.badSoft),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                revealedOnly
                    ? Icons.lightbulb_outline
                    : (ok ? Icons.check_circle : Icons.cancel),
                color: revealedOnly
                    ? AppColors.ink
                    : (ok ? AppColors.ok : AppColors.bad),
                size: 18,
              ),
              const SizedBox(width: 6),
              Text(
                revealedOnly ? '答案与解析' : (ok ? '回答正确' : '回答错误'),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: revealedOnly
                      ? AppColors.ink
                      : (ok ? AppColors.ok : AppColors.bad),
                ),
              ),
              const Spacer(),
              Text(
                '正确答案：${ExamEngine.lettersOf(q.correctDisplayIndices)}',
                style: const TextStyle(fontSize: 12, color: AppColors.ink),
              ),
            ],
          ),
          DefaultTextStyle.merge(
            style: const TextStyle(color: AppColors.ink),
            child: AiExplanation(
              key: ValueKey(_index),
              service: widget.explanations,
              bankId: widget.bank.id,
              question: q.question,
            ),
          ),
        ],
      ),
    );
  }

  Widget _questionHeader(PreparedQuestion q) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            q.question.type.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '第 ${_index + 1} / ${_session.questions.length} 题',
          style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
        ),
      ],
    );
  }

  Widget _progressBar() {
    final total = _session.questions.length;
    final done = _session.answeredCount;
    return Column(
      children: [
        LinearProgressIndicator(
          value: total == 0 ? 0 : done / total,
          minHeight: 3,
          backgroundColor: Colors.transparent,
          color: Theme.of(context).colorScheme.primary,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            children: [
              Text(
                '已答 $done / $total',
                style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _showCard,
                icon: const Icon(Icons.grid_view_rounded, size: 18),
                label: const Text('题卡'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _bottomBar() {
    final last = _index == _session.questions.length - 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: const Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: Row(
        children: [
          OutlinedButton.icon(
            onPressed: _index == 0 ? null : () => _goTo(_index - 1),
            icon: const Icon(Icons.chevron_left),
            label: const Text('上一题'),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              onPressed: last
                  ? () => _study ? Navigator.of(context).pop() : _submit()
                  : () => _goTo(_index + 1),
              child: Text(last ? (_study ? '完成' : '交卷') : '下一题'),
            ),
          ),
        ],
      ),
    );
  }

  void _showCard() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: GridView.builder(
          shrinkWrap: true,
          itemCount: _session.questions.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 8,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          itemBuilder: (_, i) {
            final answered = (_session.answers[i] ?? const <int>{}).isNotEmpty;
            final current = i == _index;
            return InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                Navigator.of(context).pop();
                _goTo(i);
              },
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: current
                      ? Theme.of(context).colorScheme.primary
                      : answered
                      ? Theme.of(context).colorScheme.primaryContainer
                      : Colors.transparent,
                  border: Border.all(
                    color: current
                        ? Theme.of(context).colorScheme.primary
                        : AppColors.divider,
                  ),
                ),
                child: Text(
                  '${i + 1}',
                  style: TextStyle(
                    fontSize: 12,
                    color: current ? Colors.white : AppColors.ink,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<bool?> _confirmLeave() {
    return showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('要离开吗？'),
        content: const Text('当前作答不会被保存。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('继续答题'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('离开'),
          ),
        ],
      ),
    );
  }

  Future<void> _submit({bool auto = false}) async {
    if (_submitting || (!auto && _confirming)) return;
    if (!auto) {
      _confirming = true;
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('确认交卷'),
          content: Text(
            '已答 ${_session.answeredCount} / ${_session.questions.length} 题，'
            '未作答的题将计为未答。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('再检查一下'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('交卷'),
            ),
          ],
        ),
      );
      _confirming = false;
      if (ok != true || _submitting || !mounted) return;
    }
    _submitting = true;
    _ticker?.cancel();
    final result = _engine.score(_session);
    if (_session.config.mode == ExamMode.exam) {
      final wrong = _session.answers.entries.where(
        (entry) =>
            entry.value.isNotEmpty &&
            !_engine.isCorrect(_session.questions[entry.key], entry.value),
      );
      try {
        await widget.settings?.recordExamMistakes(
          widget.bank.id,
          wrong.map((entry) => _session.questions[entry.key].question.id),
        );
      } catch (_) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('错题记录保存失败。')));
      }
    }
    if (!mounted) return;
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      navigator.popUntil((item) => item == route);
    }
    final now = DateTime.now();
    final ended = now.isAfter(_session.deadline) ? _session.deadline : now;
    navigator.pushReplacement(
      MaterialPageRoute(
        builder: (_) => ResultPage(
          settings: widget.settings,
          bank: widget.bank,
          session: _session,
          result: result,
          engine: _engine,
          used: ended.difference(_session.startedAt),
          explanations: widget.explanations,
        ),
      ),
    );
  }
}

class _TimerChip extends StatelessWidget {
  final Duration remaining;
  const _TimerChip({required this.remaining});

  @override
  Widget build(BuildContext context) {
    final total = remaining.inSeconds;
    final mm = (total ~/ 60).toString().padLeft(2, '0');
    final ss = (total % 60).toString().padLeft(2, '0');
    final low = total <= 60;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: low
            ? AppColors.badSoft
            : Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          Icon(
            Icons.timer_outlined,
            size: 16,
            color: low ? AppColors.bad : Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 6),
          Text(
            '$mm:$ss',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: low
                  ? AppColors.bad
                  : Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// pages/result_page.dart —— 交卷结果
//
// 展示得分、正确率与三类统计，并给出「查看解析」入口。
// 想加「错题自动收藏」「成绩曲线」，在这个页面加按钮与数据即可。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../exam_engine.dart';
import '../models.dart';
import '../services/settings_service.dart';
import '../widgets/pass_confetti.dart';
import '../services/explanation_service.dart';
import 'review_page.dart';

class ResultPage extends StatelessWidget {
  final QuestionBank bank;
  final ExamSession session;
  final ScoreResult result;
  final ExamEngine engine;
  final Duration used;
  final SettingsService? settings;
  final ExplanationService? explanations;

  const ResultPage({
    super.key,
    required this.bank,
    required this.session,
    required this.result,
    required this.engine,
    required this.used,
    this.settings,
    this.explanations,
  });

  @override
  Widget build(BuildContext context) {
    final mm = used.inMinutes;
    final ss = used.inSeconds % 60;

    return Scaffold(
      appBar: AppBar(
        title: const Text('本场结果'),
        automaticallyImplyLeading: false,
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppTheme.radius),
                          gradient: LinearGradient(
                            colors: [
                              Theme.of(context).colorScheme.primary,
                              Theme.of(context).colorScheme.primary,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: AppTheme.cardShadow,
                        ),
                        child: Column(
                          children: [
                            Text(
                              ScoreResult.points(result.displayedUnits),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 56,
                                fontWeight: FontWeight.w800,
                                height: 1,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${result.passed ? '合格' : '未达及格线'} · 满分 ${ScoreResult.points(result.maximumUnits)} · 及格线 ${ScoreResult.points(result.passUnits)}',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              '正确率 ${(result.accuracy * 100).toStringAsFixed(1)}%  ·  用时 $mm 分 $ss 秒',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _Stat(
                              label: '答对',
                              value: result.correct,
                              color: AppColors.ok,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _Stat(
                              label: '答错',
                              value: result.wrong,
                              color: AppColors.bad,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _Stat(
                              label: '未答',
                              value: result.blank,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: AppTheme.cardDecoration(context),
                        child: Column(
                          children: [
                            _row('题库', bank.name),
                            const Divider(height: 20),
                            _row('模式', session.config.mode.label),
                            const Divider(height: 20),
                            _row('题数', '${result.total} 题'),
                            const Divider(height: 20),
                            _row(
                              '选项打乱',
                              session.config.shuffleOptions ? '已打乱' : '未打乱',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 52,
                        child: FilledButton.icon(
                          onPressed: () =>
                              Navigator.of(context).pushReplacement(
                                MaterialPageRoute(
                                  builder: (_) => ReviewPage(
                                    bank: bank,
                                    session: session,
                                    engine: engine,
                                    explanations: explanations,
                                  ),
                                ),
                              ),
                          icon: const Icon(Icons.fact_check_outlined),
                          label: const Text('查看解析与错题'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  Navigator.of(context)
                                      .popUntil((route) => route.isFirst),
                              child: const Text('返回首页'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (result.passed && (settings?.confettiEnabled ?? true))
            Positioned.fill(
              child: PassConfetti(
                onStarted: () async {
                  if (settings != null && !settings!.confettiSeen) {
                    try {
                      await settings!.setPreferences(seen: true);
                    } catch (_) {
                      if (context.mounted)
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('礼花设置解锁状态保存失败')),
                        );
                    }
                  }
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(String k, String v) {
    return Row(
      children: [
        Text(k, style: const TextStyle(color: AppColors.inkSoft, fontSize: 13)),
        const Spacer(),
        Flexible(
          child: Text(
            v,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _Stat({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: AppTheme.cardDecoration(context),
      child: Column(
        children: [
          Text(
            '$value',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
          ),
        ],
      ),
    );
  }
}

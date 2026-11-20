// ============================================================================
// pages/setup_page.dart —— 本场考试设置
//
// 这里负责把用户在界面上的选择收集成一个 ExamConfig，然后通过
// Navigator.pop(config) 交回首页；真正的抽题逻辑在 exam_engine.dart。
//
// 可扩展点（都留了注释）：
//   · 想加「按章节抽题」「按科目抽题」→ 在 ExamConfig 里加字段，这里加控件；
//   · 想做「历史配置记忆」→ 已经通过 SettingsService 回填。
// ============================================================================

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../models.dart';

class SetupPage extends StatefulWidget {
  final QuestionBank bank;
  final ExamConfig config;

  const SetupPage({super.key, required this.bank, required this.config});

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  late ExamMode _mode;
  late SelectionMode _selMode;
  late double _singleRatio;
  late int _singleCount;
  late int _multiCount;
  late int _duration;
  late bool _shuffle;
  late int _total;
  late bool _custom, _weighted;
  late String _maximum, _pass, _percent;
  int _units(String input) {
    if (!RegExp(r'^\d{1,7}(?:\.[05])?$').hasMatch(input)) return -1;
    return (double.parse(input) * 2).round();
  }

  ExamConfig get _grading => ExamConfig(
    bankId: widget.bank.id,
    customScore: _custom,
    maximumUnits: _units(_maximum),
    passUnits: _units(_pass),
    multiplePercent: _weighted ? int.tryParse(_percent) ?? -1 : null,
  );

  @override
  void initState() {
    super.initState();
    final c = widget.config;
    _custom = c.customScore;
    _weighted = c.multiplePercent != null;
    _maximum = ScoreResult.points(c.maximumUnits);
    _pass = ScoreResult.points(c.passUnits);
    _percent = (c.multiplePercent ?? 50).toString();
    _mode = c.mode;
    _selMode = c.selectionMode;
    _singleRatio = c.singleRatio;
    _singleCount = c.singleCount;
    _multiCount = c.multipleCount;
    _duration = c.durationMinutes;
    _shuffle = c.shuffleOptions;
    _total = c.totalCount;
  }

  int get _bankSingle => widget.bank.singleCount;
  int get _bankMulti => widget.bank.multipleCount;

  int get _requestedTotal {
    if (_selMode == SelectionMode.absolute) return _singleCount + _multiCount;
    return _total;
  }

  int get _effectiveTotal => min(_requestedTotal, _bankSingle + _bankMulti);

  int get _effectiveSingle {
    final wanted = _selMode == SelectionMode.absolute
        ? _singleCount
        : (_total * _singleRatio).round();
    return wanted.clamp(
      max(0, _effectiveTotal - _bankMulti),
      min(_effectiveTotal, _bankSingle),
    );
  }

  int get _effectiveMulti => _effectiveTotal - _effectiveSingle;

  bool get _valid {
    if (_effectiveTotal <= 0) return false;
    if (_duration <= 0) return false;
    if (_bankSingle == 0 && _bankMulti == 0) return false;
    return !_custom ||
        _grading.pointPlan(_effectiveSingle, _effectiveMulti) != null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('本场设置')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
              children: [
                _bankSummary(),
                const SizedBox(height: 16),
                _section('考试模式', [
                  Row(
                    children: [
                      for (final m in ExamMode.values) ...[
                        Expanded(
                          child: _ModeCard(
                            mode: m,
                            selected: _mode == m,
                            onTap: () => setState(() => _mode = m),
                          ),
                        ),
                        if (m != ExamMode.values.last)
                          const SizedBox(width: 12),
                      ],
                    ],
                  ),
                ]),
                _section('抽题方式', [
                  SegmentedButton<SelectionMode>(
                    segments: const [
                      ButtonSegment(
                        value: SelectionMode.ratio,
                        label: Text('按比例'),
                        icon: Icon(Icons.pie_chart_outline),
                      ),
                      ButtonSegment(
                        value: SelectionMode.absolute,
                        label: Text('按数量'),
                        icon: Icon(Icons.format_list_numbered),
                      ),
                    ],
                    selected: {_selMode},
                    onSelectionChanged: (s) =>
                        setState(() => _selMode = s.first),
                  ),
                  const SizedBox(height: 16),
                  if (_selMode == SelectionMode.ratio)
                    _ratioControls()
                  else
                    _absoluteControls(),
                  const SizedBox(height: 12),
                  _hint(
                    '本场将抽取：单选 $_effectiveSingle 题 · 多选 $_effectiveMulti 题 '
                    '（共 $_effectiveTotal 题）',
                  ),
                ]),
                _section('计分', [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('自定义满分与及格线'),
                    subtitle: const Text('默认百分制，60 分及格；判断题与单选题同分。'),
                    value: _custom,
                    onChanged: (v) => setState(() => _custom = v),
                  ),
                  if (_custom) ...[
                    _scoreField('满分', _maximum, (v) => _maximum = v),
                    _scoreField('及格线', _pass, (v) => _pass = v),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('按题型分配总分'),
                      value: _weighted,
                      onChanged: (v) => setState(() => _weighted = v),
                    ),
                    if (_weighted)
                      _scoreField(
                        '多选占总分（0–100%）',
                        _percent,
                        (v) => _percent = v,
                      ),
                    _hint(_scoreHint()),
                  ],
                ]),
                _section('考试时长', [
                  Row(
                    children: [
                      Expanded(
                        child: Slider(
                          value: _duration.toDouble(),
                          min: 5,
                          max: 240,
                          divisions: 47,
                          label: '$_duration 分钟',
                          onChanged: (v) =>
                              setState(() => _duration = v.round()),
                        ),
                      ),
                      SizedBox(
                        width: 96,
                        child: Text(
                          '$_duration 分钟',
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  _hint('到点自动交卷，未作答的题按未答计。'),
                ]),
                _section('选项顺序', [
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _shuffle,
                      onChanged: (v) => setState(() => _shuffle = v),
                      title: const Text('打乱选项顺序'),
                      subtitle: Text(
                        _shuffle
                            ? '模拟考建议开启：原本 A/B/C/D 会随机换位'
                            : '保持题库原始顺序，适合背题与复盘',
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    onPressed: _valid ? _submit : null,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(
                      _valid
                          ? '开始（$_effectiveTotal 题 / $_duration 分钟）'
                          : '请检查题数、时长与分值',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    '题库：${widget.bank.name}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bankSummary() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(context),
      child: Row(
        children: [
          Icon(Icons.folder_open, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.bank.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '题库内：单选 $_bankSingle · 多选 $_bankMulti · 合计 ${widget.bank.length}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ratioControls() {
    final single = _effectiveSingle;
    final multi = _effectiveMulti;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('总题数'),
            const Spacer(),
            Text(
              '$_total',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        Slider(
          value: _total.clamp(1, 200).toDouble(),
          min: 1,
          max: 200,
          divisions: 199,
          label: '$_total 题',
          onChanged: (v) => setState(() => _total = v.round()),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            const Text('单选 / 多选 比例'),
            const Spacer(),
            Text(
              '$single : $multi',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        Slider(
          value: _singleRatio,
          divisions: 20,
          label: '单选 ${(_singleRatio * 100).round()}%',
          onChanged: (v) => setState(() => _singleRatio = v),
        ),
      ],
    );
  }

  Widget _absoluteControls() {
    return Row(
      children: [
        Expanded(
          child: _countField(
            '单选数量',
            _singleCount,
            _bankSingle,
            (v) => _singleCount = v,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _countField(
            '多选数量',
            _multiCount,
            _bankMulti,
            (v) => _multiCount = v,
          ),
        ),
      ],
    );
  }

  Widget _countField(
    String label,
    int value,
    int max,
    ValueChanged<int> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: AppColors.inkSoft),
        ),
        const SizedBox(height: 6),
        TextFormField(
          initialValue: '$value',
          keyboardType: TextInputType.number,
          decoration: InputDecoration(suffixText: '最多 $max', isDense: true),
          onChanged: (s) {
            final n = int.tryParse(s) ?? 0;
            setState(() => onChanged(n.clamp(0, max).toInt()));
          },
        ),
      ],
    );
  }

  Widget _section(String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: AppTheme.cardDecoration(context),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _hint(String text) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
    ),
  );

  Widget _scoreField(String label, String value, ValueChanged<String> change) =>
      TextFormField(
        initialValue: value,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label),
        onChanged: (v) => setState(() => change(v.trim())),
      );
  String _scoreHint() {
    final grading = _grading;
    final plan = grading.pointPlan(_effectiveSingle, _effectiveMulti);
    if (plan != null) {
      return '单选及判断每题 ${ScoreResult.points(plan.single)} 分，多选每题 ${ScoreResult.points(plan.multiple)} 分。';
    }
    if (grading.passUnits < 0 || grading.passUnits > grading.maximumUnits) {
      return '及格线须在零分至满分之间，以半分为单位。';
    }
    if (!_weighted && _effectiveTotal > 0 && grading.maximumUnits > 0) {
      final next =
          ((grading.maximumUnits + _effectiveTotal - 1) ~/ _effectiveTotal) *
          _effectiveTotal;
      return '每题须为 0.5 分的正整数倍。按实际题数，满分可设为 ${ScoreResult.points(next)}。';
    }
    return '请调整满分、占比或题数，使每道题的分值为 0.5 分的正整数倍。';
  }

  void _submit() {
    final cfg = ExamConfig(
      bankId: widget.bank.id,
      totalCount: _selMode == SelectionMode.ratio
          ? _total
          : _singleCount + _multiCount,
      selectionMode: _selMode,
      singleRatio: _singleRatio,
      singleCount: _effectiveSingle,
      multipleCount: _effectiveMulti,
      durationMinutes: _duration,
      shuffleOptions: _shuffle,
      mode: _mode,
      customScore: _custom,
      maximumUnits: _custom ? _grading.maximumUnits : 200,
      passUnits: _custom ? _grading.passUnits : 120,
      multiplePercent: _custom ? _grading.multiplePercent : null,
    );
    Navigator.of(context).pop(cfg);
  }
}

class _ModeCard extends StatelessWidget {
  final ExamMode mode;
  final bool selected;
  final VoidCallback onTap;

  const _ModeCard({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          color: selected
              ? Theme.of(context).colorScheme.primaryContainer
              : Colors.transparent,
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : AppColors.divider,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  mode == ExamMode.exam
                      ? Icons.assignment_outlined
                      : Icons.rule,
                  size: 20,
                  color: selected
                      ? Theme.of(context).colorScheme.primary
                      : AppColors.inkSoft,
                ),
                const SizedBox(width: 8),
                Text(
                  mode.label,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? Theme.of(context).colorScheme.primary
                        : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              mode.description,
              style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
            ),
          ],
        ),
      ),
    );
  }
}

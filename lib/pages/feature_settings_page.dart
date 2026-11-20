import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../services/bank_repository.dart';
import '../services/settings_service.dart';
import 'bank_rules_page.dart';

class FeatureSettingsPage extends StatefulWidget {
  final SettingsService settings;
  final BankRepository repo;
  const FeatureSettingsPage({
    super.key,
    required this.settings,
    required this.repo,
  });
  @override
  State<FeatureSettingsPage> createState() => _FeatureSettingsPageState();
}

class _FeatureSettingsPageState extends State<FeatureSettingsPage> {
  bool saving = false;
  void message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> change({
    ThemeMode? theme,
    bool? model,
    bool? red,
    bool? confetti,
  }) async {
    setState(() => saving = true);
    try {
      await widget.settings.setPreferences(
        theme: theme,
        enableModel: model,
        redAccent: red,
        confetti: confetti,
      );
    } catch (_) {
      message('设置保存失败，请重试。');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> edit() async {
    final banks = widget.repo.banks;
    if (banks.isEmpty) {
      message('请先在首页新建题库，再为它编写识别脚本。');
      return;
    }
    final bank = await showDialog<QuestionBank>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('选择脚本适用的题库'),
        children: [
          for (final b in banks)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, b),
              child: Text(b.name),
            ),
        ],
      ),
    );
    if (bank == null || !mounted) return;
    final rules = await Navigator.push<BankRulesDraft>(
      context,
      MaterialPageRoute(builder: (_) => BankRulesPage(bank: bank)),
    );
    if (rules == null || !mounted) return;
    final current = widget.repo.byId(bank.id);
    if (current == null) return;
    try {
      await widget.repo.addBank(
        current.revised(explanationRule: rules.lua, javascriptRules: rules.js),
      );
      message('已应用到「${current.name}」');
    } catch (_) {
      message('脚本保存失败');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('功能设置')),
    body: SafeArea(
      child: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.code),
            title: const Text('识别脚本'),
            subtitle: const Text('选择题库，编写、试运行并应用规则'),
            onTap: edit,
          ),
          ListTile(
            leading: const Icon(Icons.brightness_6_outlined),
            title: const Text('外观'),
            trailing: DropdownButton<ThemeMode>(
              value: widget.settings.themeMode,
              onChanged: saving ? null : (v) => change(theme: v),
              items: const [
                DropdownMenuItem(value: ThemeMode.system, child: Text('随设备')),
                DropdownMenuItem(value: ThemeMode.light, child: Text('浅色')),
                DropdownMenuItem(value: ThemeMode.dark, child: Text('深色')),
              ],
            ),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.memory),
            title: const Text('启用本地模型'),
            value: widget.settings.localModelEnabled,
            subtitle: Text(
              widget.settings.localModel == null
                  ? '当前版本尚未接入模型。此开关保存启用偏好。'
                  : '人工核对时提供本地修正建议',
            ),
            onChanged: saving ? null : (v) => change(model: v),
          ),
          const ListTile(leading: Icon(Icons.sentiment_satisfied_alt_outlined), title: Text('趣味功能')),
          SwitchListTile(
            title: const Text('我讨厌蓝色!'),
            value: widget.settings.red,
            onChanged: saving ? null : (v) => change(red: v),
          ),
          if (widget.settings.confettiSeen)
            SwitchListTile(
              title: const Text('小孩子才需要礼花'),
              subtitle: const Text('合格时播放礼花'),
              value: widget.settings.confettiEnabled,
              onChanged: saving ? null : (v) => change(confetti: v),
            ),
          ListTile(
            leading: const Icon(Icons.menu_book_outlined),
            title: const Text('使用教程'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _Guide()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.bug_report_outlined),
            title: const Text('有问题？'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _Feedback()),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Guide extends StatelessWidget {
  const _Guide();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('使用教程')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          Text(
            '从建库到练习',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          Text(
            '首页新建题库。题目与答案在同一份资料时点「整体导入」；分开时分别导入，并保留相同题号。可以先下载首页的模板交给 AI 整理。核对导入预览后保存，题目有了有效答案就能练习。',
          ),
          SizedBox(height: 16),
          Text(
            '无线传输（Android）',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          Text(
            '手机和电脑连接同一局域网。在手机首页选择目标题库，点「管理题库」，再点右上角「从电脑导入」。保持接收页打开，在电脑浏览器输入手机显示的网址，填写配对码、选择导入类型和文件，点击发送。回到手机核对导入预览并保存。',
          ),
          SizedBox(height: 16),
          Text(
            '为自己的格式编写识别脚本',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          Text(
            '1. 在功能设置点「识别脚本」，选中题库，再选导入用途。每个题库的四种用途可以各用一条 JavaScript 规则。解析导入也支持 Lua。',
          ),
          Text(
            '2. 脚本读取变量 text，它是文件提取出的全文。例如答案文件每行都是 Q001 | AC，可以在「导入答案」中使用下面的 JavaScript。长按或拖选即可复制。',
          ),
          Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: SelectableText(
              r"""return text.trim().split(/\r?\n/).map((line, i) => {
  const m = /^\s*([^|]+?)\s*\|\s*([A-H]+)\s*$/i.exec(line);
  if (!m) throw new Error("请检查第 " + (i + 1) + " 行");
  return { id: m[1], answer: m[2].toUpperCase() };
});""",
            ),
          ),
          Text(
            '3. 在样本框输入 Q001 | AC，点「试运行」，应看到含 Q001 和 AC 的数组。再点「保存当前题库规则」。回到同一题库，点「导入答案」选择实际文件。',
          ),
          Text('4. 检查预览再保存。如果只想替换解析标记，可在「导入文字解析」写下面这一行。清空所选用途的脚本并保存，即可恢复内置识别。'),
          SelectableText('return text.replaceAll("【详解】", "解析：");'),
          SizedBox(height: 16),
          Text(
            '处理错误与复盘',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          Text(
            '保存预览后，从「识别待核对」查看原文，修改后新增题目，或匹配已有题目。开始练习前可设置题数、计分与及格线。交卷后点「查看解析与错题」复盘。',
          ),
        ],
      ),
    ),
  );
}

class _Feedback extends StatefulWidget {
  const _Feedback();
  @override
  State<_Feedback> createState() => _FeedbackState();
}

class _FeedbackState extends State<_Feedback> {
  static const email = 'debug@hullcity.org.uk';
  final report = TextEditingController();
  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    final manifest = await rootBundle.loadString('pubspec.yaml');
    if (!mounted) return;
    final version =
        RegExp(
          r'^version:\s*(\S+)',
          multiLine: true,
        ).firstMatch(manifest)?.group(1) ??
        '';
    setState(
      () => report.text =
          '版本：$version\n系统：${Platform.operatingSystem} ${Platform.operatingSystemVersion}\n所在页面：\n题库格式与题数：\n复现步骤：\n预期结果：\n实际结果与错误提示：\n出现频率：',
    );
  }

  @override
  void dispose() {
    report.dispose();
    super.dispose();
  }

  Future<void> compose() async {
    try {
      final uri = Uri(
        scheme: 'mailto',
        path: email,
        query:
            'subject=${Uri.encodeComponent("QuizTrainer 问题反馈")}&body=${Uri.encodeComponent(report.text)}',
      );
      if (await launchUrl(uri)) return;
    } catch (_) {}
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('未能打开邮件应用，可复制反馈内容后自行发送。')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('问题反馈')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SelectableText('反馈邮箱  $email'),
          const Text('请描述复现步骤，可在邮件里附截图。请先删去 API Key、个人信息和不便分享的题目。'),
          TextField(
            controller: report,
            minLines: 8,
            maxLines: null,
            enabled: report.text.isNotEmpty || report.selection.isValid,
            decoration: const InputDecoration(labelText: '反馈内容'),
          ),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(onPressed: compose, child: const Text('打开邮件草稿')),
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: report.text));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(const SnackBar(content: Text('已复制反馈内容')));
                  }
                },
                child: const Text('复制反馈内容'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

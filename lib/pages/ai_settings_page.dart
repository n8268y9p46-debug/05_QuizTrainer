import 'package:material_ui/material_ui.dart';

import '../services/explanation_service.dart';

class AiSettingsPage extends StatefulWidget {
  final ExplanationService service;

  const AiSettingsPage({super.key, required this.service});

  @override
  State<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends State<AiSettingsPage> {
  late final _endpoint = TextEditingController(
    text: widget.service.endpoint?.toString(),
  );
  late final _model = TextEditingController(text: widget.service.model);
  late final _key = TextEditingController(text: widget.service.apiKey);
  late var _mode = widget.service.mode;
  late var _auto = widget.service.autoGenerate;
  late var _save = widget.service.saveGenerated;
  bool _busy = false;

  @override
  void dispose() {
    _endpoint.dispose();
    _model.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final address = _endpoint.text.trim();
    final uri = Uri.tryParse(address);
    if (address.isNotEmpty &&
        (uri == null ||
            uri.scheme != 'https' ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty ||
            uri.hasQuery ||
            uri.hasFragment)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请填写有效的 HTTPS 接口地址。')));
      return;
    }
    setState(() => _busy = true);
    widget.service
      ..mode = _mode
      ..endpoint = address.isEmpty ? null : uri
      ..model = _model.text.trim()
      ..apiKey = _key.text.trim()
      ..autoGenerate = _auto
      ..saveGenerated = _save;
    try {
      await widget.service.save();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('无法保存 AI 设置。')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('AI 设置')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              DropdownButtonFormField<ExplanationMode>(
                initialValue: _mode,
                decoration: const InputDecoration(labelText: '解析模式'),
                items: [
                  for (final mode in ExplanationMode.values)
                    DropdownMenuItem(value: mode, child: Text(mode.label)),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _mode = value!),
              ),
              const SizedBox(height: 8),
              const Text('原题解析可离线查看。混合模式优先显示原题解析，缺解析时可生成，也可主动追问。'),
              const SizedBox(height: 16),
              TextField(
                controller: _endpoint,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'OpenAI 兼容接口完整地址',
                  hintText: 'https://api.example.com/v1/chat/completions',
                ),
              ),
              TextField(
                controller: _model,
                decoration: const InputDecoration(labelText: '模型名称'),
              ),
              TextField(
                controller: _key,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'API Key',
                  helperText: '仅在本次运行中记住',
                ),
              ),
              const SizedBox(height: 8),
              const Text('调用时，题目、答案、原题解析文字和追问内容会发送到所选服务商，服务商可能收费。'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('查看缺失解析时自动调用 AI'),
                value: _auto,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _auto = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('保存生成的 AI 解析到本地'),
                value: _save,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _save = value),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: const Text('保存设置'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

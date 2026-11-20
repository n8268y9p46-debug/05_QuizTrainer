import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../services/bank_import.dart';

typedef BankUpload = ({PlatformFile file, ImportKind kind});

const _page = '''<!doctype html><html lang="zh"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>发送题库文件</title><style>body{font:17px system-ui;max-width:32em;margin:8vh auto;padding:1em}label,button,output{display:block;margin:1em 0}input,select,button{font:inherit;padding:.4em}</style>
<h1>发送题库文件</h1><form><label>手机上的配对码 <input id="pin" required autocomplete="off"></label>
<label>文件用途 <select id="kind"><option value="complete">整体导入</option><option value="questions">仅题目</option><option value="answers">仅答案</option><option value="explanations">仅解析</option></select></label>
<input id="file" type="file" accept=".txt,.json,.pdf,.docx" required><button>发送到手机</button></form><output></output>
<script>const form=document.querySelector('form'),out=document.querySelector('output');
form.onsubmit=async e=>{e.preventDefault();const f=document.querySelector('#file').files[0],button=form.querySelector('button');
button.disabled=true;out.textContent='正在发送…';try{const res=await fetch('/upload?'+new URLSearchParams({name:f.name,kind:document.querySelector('#kind').value}),{method:'POST',headers:{'X-Pair-Code':document.querySelector('#pin').value.trim()},body:f});out.textContent=await res.text()}
catch(e){out.textContent='连接中断，请查看手机接收页后重试。'}finally{button.disabled=false}}</script></html>''';

class ReceivePage extends StatefulWidget {
  final String bankName;
  const ReceivePage({super.key, required this.bankName});
  @override
  State<ReceivePage> createState() => _ReceivePageState();
}

class _ReceivePageState extends State<ReceivePage> with WidgetsBindingObserver {
  HttpServer? _server;
  final _code = List.generate(8, (_) => Random.secure().nextInt(10)).join();
  String _addresses = '';
  String _status = '正在开启接收…';
  bool _receiving = false;
  bool _closing = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && mounted && !_closing) {
      _closing = true;
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _closing = true;
    WidgetsBinding.instance.removeObserver(this);
    _server?.close(force: true);
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      final addresses = interfaces
          .expand((i) => i.addresses)
          .where((ip) => !ip.isLoopback)
          .toList();
      if (addresses.isEmpty) throw const SocketException('没有局域网地址');
      final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      if (!mounted || _closing) {
        await server.close(force: true);
        return;
      }
      _server = server;
      server.idleTimeout = const Duration(seconds: 30);
      server.listen(
        _request,
        onError: (Object e) {
          if (mounted) setState(() => _status = '连接失败，请重新打开接收页。');
        },
      );
      setState(() {
        _addresses = addresses
            .map((ip) => 'http://${ip.address}:${server.port}')
            .join('\n');
        _status = '等待电脑上传';
      });
    } on SocketException {
      if (mounted) setState(() => _status = '无法开启接收。请连接 Wi-Fi 后重试。');
    }
  }

  Future<void> _request(HttpRequest req) async {
    final response = req.response;
    response.headers.contentType = ContentType.text;
    response.headers.set('Cache-Control', 'no-store');
    File? temporary;
    var ownsSlot = false;
    try {
      if (req.method == 'GET' && req.uri.path == '/') {
        response.headers.contentType = ContentType.html;
        response.write(_page);
        return;
      }
      if (req.method != 'POST' || req.uri.path != '/upload') {
        response.statusCode = 404;
        return;
      }
      if (req.headers.value('X-Pair-Code') != _code) {
        response.statusCode = 403;
        response.write('配对码不正确');
        return;
      }
      if (_receiving || _closing) {
        response.statusCode = 409;
        response.write('手机正在接收文件');
        return;
      }
      final name = req.uri.queryParameters['name'] ?? '';
      final kind = ImportKind.values
          .where((v) => v.name == req.uri.queryParameters['kind'])
          .firstOrNull;
      final extension = name.split('.').last.toLowerCase();
      if (kind == null ||
          name.length > 240 ||
          !{
            'txt',
            'json',
            'pdf',
            if (kind == ImportKind.explanations) 'docx',
          }.contains(extension)) {
        response.statusCode = 400;
        response.write('请选择支持的格式，Word 仅用于解析。');
        return;
      }
      const limit = 50 * 1024 * 1024;
      if (req.contentLength > limit) {
        response.statusCode = 413;
        response.write('文件超过 50 MB');
        return;
      }
      _receiving = true;
      ownsSlot = true;
      if (mounted) setState(() => _status = '正在接收 $name');
      final path =
          '${Directory.systemTemp.path}/quiz-upload-${DateTime.now().microsecondsSinceEpoch}.$extension';
      temporary = File(path);
      final writer = await temporary.open(mode: FileMode.write);
      var size = 0;
      try {
        await for (final chunk in req.timeout(const Duration(seconds: 30))) {
          size += chunk.length;
          if (size > limit) {
            response.statusCode = 413;
            response.write('文件超过 50 MB');
            return;
          }
          await writer.writeFrom(chunk);
        }
      } finally {
        await writer.close();
      }
      if (size == 0) {
        response.statusCode = 400;
        response.write('文件为空');
        return;
      }
      response.write('已送达。请在手机上核对预览并保存。');
      await response.close();
      if (!mounted || _closing || ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      _closing = true;
      Navigator.pop<BankUpload>(context, (
        file: PlatformFile(name: name, path: path, size: size),
        kind: kind,
      ));
      temporary = null;
    } catch (_) {
      try {
        response.statusCode = 400;
        response.write('接收中断，请重试。');
      } catch (_) {}
    } finally {
      try {
        await response.close();
      } catch (_) {}
      if (temporary != null && await temporary.exists()) {
        await temporary.delete();
      }
      if (ownsSlot) {
        _receiving = false;
        if (mounted && !_closing) setState(() => _status = '等待电脑重新上传');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('从电脑导入')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            '接收到「${widget.bankName}」',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          const Text('请在同一局域网的电脑浏览器中打开以下地址，输入配对码并选择文件。'),
          SelectableText(_addresses),
          if (_addresses.isNotEmpty)
            SelectableText(
              '配对码 $_code',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          const SizedBox(height: 16),
          Text(_status),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('结束接收'),
          ),
        ],
      ),
    ),
  );
}

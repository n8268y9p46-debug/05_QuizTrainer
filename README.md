# QuizTrainer 题库训练器

将自己的题库保存在设备上，按题库独立抽题练习。支持单选、多选和判断，判断题计入单选题数。大题和主观题暂不支持作答或判分。

## 使用

1. 首页点「下载题库模板」，把保存的 UTF-8 TXT 模板和原始题库一起交给 AI 整理。随后新建题库，进入题库后选择「整体导入」或「仅导入题目」。应用支持 UTF-8 TXT、JSON 和有文字层的 PDF。
2. 分别导入题目、答案或解析时使用相同题号，顺序不限。暂时无法匹配的答案和解析会保留在该题库。导入预览会显示异常，确认后保存记录。题目有有效答案后才参与练习。
3. 在题目右侧可以添加 PNG、JPEG 或 WebP 解析图片。原图随题库存在设备上，纠错和复盘都能查看。
4. 默认显示原题解析并离线运行。AI 设置提供原题解析、AI 解析、混合三种模式。云端需填写 OpenAI 兼容的 HTTPS Chat Completions 接口、模型和自己的 API Key。自动调用和保存解析可分别设置，API Key 只在运行期间保留。

5. 在「本场设置」中启用自定义计分，填写满分和及格线，也可填写多选题占总分的百分比。系统按实际抽取的题数校验每题分值，判断题与单选题同分。达到及格线时，结果页播放一次礼花。
6. Android 题库管理页右上角的 Wi-Fi 图标可以接收电脑上传。让两台设备连接同一局域网，电脑浏览器输入手机显示的地址，填写配对码并选择文件用途。手机预览并确认保存，退出接收页面后地址失效。Word（DOCX）用于导入文字解析。
7. 在题库管理页点 `<>` 打开「识别脚本」，为四种导入用途分别编写 JavaScript。输入 `text` 是 TXT、JSON、文字 PDF 或受支持 DOCX 提取的文本。返回规范文本、题目数组或 `{questions: [...]}`。可先粘贴少量原文点「试运行」，查看转换结果，再保存规则。解析导入也支持原有 Lua 规则。

8. Windows 先点「整体导入」「仅导入题目」「导入答案」或「导入文字解析」，然后浏览文件或把单个文件拖进对话框。点击「保存记录」也会保留本次的异常原文；整份资料均需修正时可点「保存待核对内容」。
9. 从当前题库的「识别待核对」查看来源、原文和原因。可补全字段新增题目，或搜索题号、题干后匹配已有题目，再检查并保存。章节前言等可单独忽略。已入库的题目如有识别错误，在题目详情点「标记识别错误」。旧版没有保存的异常原文需要重新导入才会出现在列表里。

推荐 TXT 格式：

~~~text
题号：Q001
章节：算术
题型：多选
题干：以下哪些是偶数？
A. 2
B. 3
C. 4
D. 5
答案：AC
解析：偶数能被 2 整除。
~~~

分别补录时写同样的「题号：Q001」，下一行写「答案：AC」或「解析：……」。JSON 支持题目对象数组或带 `questions` 的对象，记录使用 `id`、`stem`、`type`、`options`、`answer` 和 `explanation`。题型为 `single`、`multiple`、`judgment`。判断题可省略选项并使用「正确」「错误」。PDF 导入使用正文文字层，导入后可按题加解析图。缺图或不规则的题目需对照原始材料核对。

## JavaScript 识别脚本示例

对于每行形如 `Q001 | AC` 的答案表，在「导入答案」填写以下脚本。试运行得到题号和答案的数组，正式导入时仍须核对预览。脚本在本地同步执行，运行时内存上限 64 MiB，中断检查时限 2 秒。

~~~javascript
return text.trim().split(/\r?\n/).map((line, index) => {
  const match = /^\s*([^|]+?)\s*\|\s*([A-H]+)\s*$/i.exec(line);
  if (!match) throw new Error("第 " + (index + 1) + " 行格式不符");
  return { id: match[1], answer: match[2].toUpperCase() };
});
~~~

## 构建

使用 Flutter 3.50.0 和 Dart 3.14。Windows 需要 Visual Studio C++ 桌面工具链，Android 需要可用的 JDK 和 Android SDK。

~~~powershell
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter build windows --release
flutter build apk --release
~~~

Android 依赖发生变化后，在 `android` 目录运行 `.\gradlew.bat :app:exportLibraryDefinitions -PaboutLibraries.outputFile=../../assets/licenses/android.json -PaboutLibraries.exportVariant=release` 以更新 AboutLibraries 清单。两端的 Lua 5.4.8 和 QuickJS-ng 0.18.0 引擎由 CMake 从仓库中固定版本并校验 SHA-256 的上游源码构建；Android 需要 SDK CMake 3.22.1 和 NDK。第三方组件许可可从「关于」查看。

Windows 运行目录为 `build/windows/x64/runner/Release/`，分发时保留目录内的依赖文件。Android 内测 APK 位于 `build/app/outputs/flutter-apk/app-release.apk`，由模板的调试密钥签名。正式分发需要配置正式签名。

仓库内提供 Windows 和 Android 的 GitHub Actions 构建流程。许可见 [LICENSE](LICENSE)，版权声明见 [COPYRIGHT.md](COPYRIGHT.md)。


## 变更记录（2026-12-26）

- **`lib/services/bank_import.dart`**：判断题答案映射改按真/假语义集合匹配选项文本（回退选项 `0`/`1`），修复自定义选项文本时 `indexOf('正确') == -1` 导致崩成 `'@'` 的问题；`题库结束` 标记改为跳出外层整份 PDF 页循环（`break pages;`）。
- **`lib/models.dart`**：`questionTypeFromString` 增加识别 `judgment`/`judge`/`判断`/`true_false`/`true-false`/`tf`/`boolean`。
- **`lib/services/settings_service.dart` & `explanation_service.dart`**：原子写临时文件前先 `await storage.parent.create(recursive: true)` 确保父目录存在。

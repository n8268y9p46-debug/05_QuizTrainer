# QuizTrainer 题库训练器

将自己的题库保存在设备上，按题库独立抽题练习。支持单选、多选和判断，判断题计入单选题数。大题和主观题暂不支持作答或判分。

## 使用

1. 首页点「下载题库模板」，把保存的 UTF-8 TXT 模板和原始题库一起交给 AI 整理。随后新建题库，进入题库后选择「整体导入」或「仅导入题目」。应用支持 UTF-8 TXT、JSON 和有文字层的 PDF。
2. 分别导入题目、答案或解析时使用相同题号，顺序不限。暂时无法匹配的答案和解析会保留在该题库。导入预览会显示异常，确认后保存记录。题目有有效答案后才参与练习。
3. 在题目右侧可以添加 PNG、JPEG 或 WebP 解析图片。原图随题库存在设备上，纠错和复盘都能查看。
4. 默认显示原题解析并离线运行。AI 设置提供原题解析、AI 解析、混合三种模式。云端需填写 OpenAI 兼容的 HTTPS Chat Completions 接口、模型和自己的 API Key。自动调用和保存解析可分别设置，API Key 只在运行期间保留。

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

## 构建

使用 Flutter 3.50.0 和 Dart 3.14。Windows 需要 Visual Studio C++ 桌面工具链，Android 需要可用的 JDK 和 Android SDK。

~~~powershell
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter build windows --release
flutter build apk --release
~~~

Windows 运行目录为 `build/windows/x64/runner/Release/`，分发时保留目录内的依赖文件。Android 内测 APK 位于 `build/app/outputs/flutter-apk/app-release.apk`，由模板的调试密钥签名。正式分发需要配置正式签名。

仓库内提供 Windows 和 Android 的 GitHub Actions 构建流程。许可见 [LICENSE](LICENSE)，版权声明见 [COPYRIGHT.md](COPYRIGHT.md)。

# 扩展题库导入与解析

- `bank_import.dart` 将 TXT 和 JSON 读成题块，检查题号、题型、选项和答案，并生成导入预览。用于直接导入时，PDF 先由 `pick_import_file.dart` 提取文字。为其他 PDF 版式增加适配时，保留原题号、页码和对人工核对有用的信息。
- `recognition/` 提供逐行分类。主观题或无法校验的记录在导入时提示用户。分别导入的资料按同一题库内的题号匹配。未匹配的答案和解析保留到题目导入，缺有效答案的题目在抽题前排除。
- `bank_repository.dart` 将题库和图片保存在应用数据目录的 `banks.json`。解析图片通过题库管理页附到对应题目，保留原图。
- `explanation_service.dart` 实现兼容 Chat Completions 的云端解析接口。参考答案由题库管理。云端解析可在本机缓存。用户输入的 API Key 只在进程内保留。
- 运行 `flutter test` 验证解析、判分、本地保存和首页练习入口。打包见 [README](../README.md)。

## 本地 AI 修正建议

在 `lib/services/import_repair.dart` 实现 `LocalRepairAdvisor.suggest`，并把实例传给当前题库的 `ImportReviewPage.advisor`。输入为异常记录及当前题库。返回的候选字段可包含 id、type（single / multiple / judgment）、stem、options（字符串列表）、answer 和 explanation。编辑页仅在有实现时显示按钮，建议填入表单，用户检查后手动保存。保存统一经过题目与答案校验。

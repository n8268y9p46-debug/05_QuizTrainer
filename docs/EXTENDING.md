# 扩展指南 · EXTENDING

本文说明每个「空壳」在哪里、怎么补，以及三条主线的接入方式：
题库导入、AI 解析、设置持久化。最后附 iOS 与平台相关的注意事项。

---

## 1. 题库导入

入口：`lib/services/bank_repository.dart`

三个方法都已有签名与调用点，只差解析：

| 方法 | 用途 | 现状 |
|---|---|---|
| `importSingleFile(file)` | 一个文件里同时有题目/答案/解析 | 支持 JSON 与最小文本格式 |
| `importQuestionsOnly(file)` | 只有题目（用于背题） | 调 `parseQuestions()` |
| `importAnswerKey(file, bankId)` | 单独一份答案，按题号合并 | 空壳，返回 0 |
| `importExplanations(file, bankId)` | 单独一份解析，按题号合并 | 空壳，返回 0 |

### 1.1 最小文本格式（已实现）

```
1. 以下哪个是正确的？
A. 选项一
B. 选项二
C. 选项三
D. 选项四
答案：B
解析：因为……
```

- 选项行以 `A.` / `A、` / `A)` 开头；
- `答案：` 后面填字母，多选连写，如 `AC`；
- `解析：` 之后都算解析内容（单行）。

### 1.2 JSON 格式（已实现）

```json
[
  {
    "id": "q1",
    "type": "single",
    "stem": "题干",
    "options": ["选项一", "选项二", "选项三", "选项四"],
    "answer": ["A"],
    "explanation": "解析文字",
    "subject": "科目",
    "category": "章节"
  }
]
```

`answer` 支持 `["A","C"]`、`["0","2"]`、`"AC"` 三种写法。


> 提示：lib/services/recognition/ 里已经放了一套「两段式识别 + 未知桶统计」
> 的小框架（从旧项目迁移的经验，见 docs/PATTERNS_RECOGNITION.md）。
> 如果你要处理多种格式的题库，建议直接用这套流水线，而不是在
> parseQuestions() 里手写一堆 if/else。

### 1.3 你要自己加的格式

改 `parseQuestions()` 即可。建议：

1. 先把文件内容切成「块」，再逐块解析；
2. 统一产出 `Map<String, dynamic>`，最后交给 `Question.fromMap()`；
3. 解析失败的行要跳过并计数，不要整份文件报错；
4. 大文件（上万题）请用 `compute()` 放到 isolate，避免界面卡住。

### 1.4 选择文件

骨架里没有引入 `file_picker`（保持零依赖）。两种做法：

- 加依赖：`flutter pub add file_picker`，然后
  `final r = await FilePicker.platform.pickFiles();`
- 桌面端拖拽：用 `DragTarget` + `onAcceptWithDetails`，把 `File` 交给上面的方法。

---

## 2. AI 错题解析

入口：`lib/services/ai_service.dart`

- 提示词已完整内嵌在 `kAnalyzePrompt`，占位符 `{{question}}` 等由
  `StubAiService.buildUserPrompt()` 填充，可以直接复用；
- 你只需要实现 `AiService.analyze()`，返回 `AiAnalysis` 或 `null`。

推荐做法：

1. 客户端**不要**硬编码 API Key；
2. 自己搭一个中转服务（Key 放服务端），客户端只带用户 token；
3. 请求体就是 `buildUserPrompt()` 的字符串；
4. 回复按 JSON 解析，用 `AiAnalysis.fromJson()`；
5. 超时/失败返回 `null`，UI 会提示「暂时无法解析」。

接好之后，`review_page.dart` 的「AI 解析」按钮会自动走真实逻辑
（判断条件就是 `ai.isConfigured`）。

---

## 3. 设置持久化

入口：`lib/services/settings_service.dart`，目前是内存实现。

- 桌面端：写 `settings.json` 到应用目录（可用 `path_provider` 拿路径）；
- Android：`shared_preferences` 最省事；
- 需要跨端一致就用文件 + `path_provider`。

`main()` 里已经 `await settings.load()`，你补实现即可生效。

---

## 4. 抽题与打乱（已实现，可改）

`lib/exam_engine.dart`

- `selectQuestions()`：按 `ExamConfig` 抽题。
  - 比例模式：单选 = round(总数 × 单选占比)，多选 = 剩余；
  - 数量模式：直接用设定值；
  - 某一类不够时自动由另一类补足。
- `prepare()`：生成展示顺序。
  - `shuffle=false` → 原顺序（学习/复盘）；
  - `shuffle=true` → 每个选项随机换位，答案下标同步映射。

注意：打乱只改**展示顺序**，`Question.answer` 始终是原始下标，
`PreparedQuestion.correctDisplayIndices` 负责换算，所以判分不会错。

想加「按章节/科目筛选」「错题优先」：
在 `ExamConfig` 里加字段 → `selectQuestions()` 里先过滤再抽样。

---

## 5. iOS 预留

代码层不需要任何改动（Flutter 一套 UI 通吃）。
需要做的只有工程侧：

1. 在 macOS 上执行 `flutter create . --platforms=ios`；
2. 用 Xcode 打开 `ios/Runner.xcworkspace`，配置 Bundle ID 与签名；
3. `flutter build ios --release`。

若将来要做「iPad 分屏」「Apple Pencil 手写」，在 `pages/` 下加独立页面，
用 `Platform.isIOS` 做入口区分即可。

---

## 6. 平台注意事项

| 事项 | Windows | Android | iOS |
|---|---|---|---|
| 文件选择 | 原生对话框（file_picker） | SAF（file_picker 已封装） | UIDocumentPicker |
| 本地存储 | 应用目录 | 应用私有目录 | 沙盒目录 |
| 字体 | 微软雅黑 | 系统字体 | 苹方 |
| 打包 | `flutter build windows` | `flutter build apk` | `flutter build ios` |

字体：`app_theme.dart` 里写了 `fontFamily: 'Microsoft YaHei'`。
在 Android/iOS 上这个字体不存在，会自动回退到系统字体，不会报错；
如果想更精细，可以按平台设置：

```dart
fontFamily: Platform.isWindows ? 'Microsoft YaHei' : null,
```

---

## 7. 版权与再分发

- 代码：非商业许可，允许修改与分发，禁止商用（见 LICENSE）；
- 分发修改版时请保留 `COPYRIGHT.md` 与关于对话框里的版权声明；
- 本项目不内置题库，导入内容的版权归其权利人所有。

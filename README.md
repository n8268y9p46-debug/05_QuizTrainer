QuizTrainer · 题库训练器
============================================================

一个跨平台的做题工具：导入题库 / 答案 / 解析，按比例或绝对数量抽题，
支持模拟考（交卷后统一出答案）与纠错模式（选完立刻出答案），
模拟考时选项顺序会被打乱，并预留了 AI 错题解析接口。

技术栈：Flutter + Dart（一套代码 → Windows EXE / Android APK / 预留 iOS）
许可：非商业许可（可修改、可分发，禁止商用），详见 LICENSE 与 COPYRIGHT.md。

------------------------------------------------------------
一、当前状态：骨架（可运行的最小闭环）
------------------------------------------------------------
已经能跑通：
  · 首页题库列表（内置 10 题示例题库）
  · 本场设置：模式 / 抽题方式（比例 or 数量）/ 时长 / 是否打乱
  · 答题页：计时、题卡、上下题、交卷
  · 结果页：得分、正确率、答对/答错/未答
  · 复盘页：逐题解析、「只看错题」

还只是空壳（有界面与接口，逻辑待补）：
  · 题库导入（三种入口都在，解析器只实现了最小文本格式）
  · AI 错题解析（提示词已内嵌，网络请求未实现）
  · 设置持久化（内存实现）
  · iOS 工程（预留，见 docs/EXTENDING.md）

------------------------------------------------------------
二、第一次运行
------------------------------------------------------------
本项目只提交了 lib/ 与配置文件，Android / Windows / iOS 的平台目录
用一条命令生成（Flutter 官方做法，避免把生成文件塞进仓库）：

    cd 05_QuizTrainer
    flutter create . --platforms=windows,android,ios
    flutter pub get
    flutter run -d windows      # 或 -d chrome 先看效果

如果只想先看界面，也可以：

    flutter run -d windows      # 桌面
    flutter run -d <android设备>

------------------------------------------------------------
三、打包
------------------------------------------------------------
Windows（EXE 目录，含 exe 与依赖 dll）：

    flutter build windows --release
    # 产物：build\windows\x64\runner\Release\

Android（APK）：

    flutter build apk --release
    # 产物：build\app\outputs\flutter-apk\app-release.apk
    # 需要 Android SDK 与 JDK；签名配置见官方文档

iOS（预留，必须在 macOS 上）：

    flutter build ios --release
    # 需要 Xcode 与开发者账号；代码层无需改动

------------------------------------------------------------
四、目录说明
------------------------------------------------------------
    lib/
      main.dart              入口与主题装配
      app_theme.dart         配色、圆角、阴影（换肤只改这里）
      models.dart            Question / QuestionBank / ExamConfig / ExamSession
      exam_engine.dart       抽题、选项打乱、判分（纯逻辑，可单测）
      services/
        recognition/         两段式识别框架（规则 + 修复 + 未知桶统计）
        bank_repository.dart 题库仓库 + 三个导入入口（空壳）
        ai_service.dart      AI 提示词 + 接口定义（空壳）
        settings_service.dart 设置与上次配置（内存实现）
      pages/
        home_page.dart       题库列表与导入
        setup_page.dart      本场设置
        exam_page.dart       答题
        result_page.dart     成绩
        review_page.dart     复盘 + AI 按钮
      widgets/
        option_tile.dart     选项行（四种状态）
    docs/EXTENDING.md        扩展点清单（改哪里、怎么改）
    docs/PATTERNS_RECOGNITION.md  从旧项目迁移的识别与错误隔离经验
    assets/samples/          示例题库格式说明

------------------------------------------------------------
五、改哪里（速查）
------------------------------------------------------------
想改题库格式            → services/bank_repository.dart 的 parseQuestions()
想接 AI                 → services/ai_service.dart 实现 AiService.analyze()
想改抽题规则            → exam_engine.dart 的 selectQuestions()
想改打乱规则            → exam_engine.dart 的 prepare()
想改配色与圆角          → app_theme.dart
想加新页面              → pages/ 下新建，再在 home_page.dart 里 push
想加设置持久化          → services/settings_service.dart 的 load()/save()

详细说明见 docs/EXTENDING.md。

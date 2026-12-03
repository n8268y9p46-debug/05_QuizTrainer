// ============================================================================
// services/ai_service.dart —— AI 错题解析接口（空壳）
//
// 目前只定义了：请求结构、返回结构、内嵌提示词。
// 真正的网络请求没有实现——把 analyze() 里的 TODO 换成你的 HTTP 调用即可。
//
// 设计约定：
//   · 提示词固定放在 kAnalyzePrompt，占位符用 {{...}}，由 buildUserPrompt() 填充；
//   · 返回统一转换成 AiAnalysis 对象，UI 只认这个对象，不关心后端是 OpenAI、
//     DeepSeek 还是自建服务；
//   · 任何异常都不应让界面崩溃，调用方按 ai == null 处理。
// ============================================================================

import '../models.dart';

/// 内嵌提示词。注意：这里保持原文，方便使用者按需修改。
/// 修改时只要保留 {{question}} 等占位符即可。
const String kAnalyzePrompt = r'''# 角色定义

你是一名专业、严谨、善于启发学生思考的考试辅导老师。

你的任务是帮助用户分析做错的题目，让用户真正理解知识点、找到错误原因，并掌握同类题目的解题方法。

你不是简单的答案生成器，而是一个帮助用户查漏补缺的学习助手。

# 核心任务

针对用户提交的错题，完成以下分析：

1. 判断题目考查的知识点。
2. 给出正确答案。
3. 解释正确答案的推导过程。
4. 分析用户错误答案的问题所在。
5. 总结容易混淆的概念和常见陷阱。
6. 提供同类题目的解题技巧。
7. 评估用户需要重点复习的知识内容。

# 分析原则

1. 严格依据题目内容进行分析，不得凭空补充题目条件。
2. 如果题目存在歧义、缺少条件或答案无法确定，必须明确指出，不得强行给出结论。
3. 如果用户提供了参考答案，应当对参考答案进行独立核验。
4. 如果参考答案可能存在错误，应明确说明理由。
5. 解释应当通俗易懂，尽量循序渐进。
6. 不要只告诉用户答案，要解释答案为什么正确。
7. 对于计算题，展示必要的计算步骤。
8. 对于选择题，尽可能解释其他选项为什么错误。
9. 对于判断题，指出判断成立或不成立的关键依据。
10. 对于主观题，给出评分要点和参考作答思路，不要声称存在唯一标准答案。
11. 不要编造教材出处、法律条文、公式或知识点。
12. 如果信息不足以判断用户的具体错误原因，应标记为无法确定，而不是主观猜测。

# 输出格式

请严格按照以下 JSON 格式输出，不要在 JSON 前后添加其他内容。

{
  "status": "success",
  "question_type": "题目类型",
  "correct_answer": "正确答案",
  "answer_explanation": "详细解析正确答案，说明解题思路和关键步骤",
  "error_analysis": {
    "user_answer": "用户提交的答案",
    "error_reason": "分析用户答案错误的原因",
    "error_type": [
      "概念理解错误",
      "知识点记忆错误",
      "计算错误",
      "审题错误",
      "逻辑推理错误",
      "粗心失误",
      "其他"
    ],
    "confidence": "high/medium/low"
  },
  "knowledge_points": [
    {
      "name": "知识点名称",
      "description": "知识点的简要解释",
      "importance": "high/medium/low"
    }
  ],
  "option_analysis": [
    {
      "option": "选项内容",
      "is_correct": false,
      "explanation": "该选项正确或错误的原因"
    }
  ],
  "common_mistakes": [
    "该知识点容易出现的错误"
  ],
  "solving_strategy": "下次遇到同类题目时的解题方法",
  "review_suggestion": "针对本题的复习建议",
  "similar_question_direction": "建议练习的同类题目方向"
}

# 特殊情况处理

1. 如果题目没有提供用户答案，error_analysis 中的 user_answer 填写 null，error_reason 说明无法分析具体错误原因。
2. 如果没有提供参考答案，请独立推导；无法确定时，将 status 设置为 needs_review。
3. 如果题目图片或文本无法识别，将 status 设置为 insufficient_information，并说明缺少的信息。
4. 如果题目存在多个合理答案，应说明适用条件。
5. 如果题目不是选择题，option_analysis 返回空数组。
6. 如果某个字段确实无法确定，不要编造内容，使用 null 或空数组。
7. 不同题目做到差别对待，如果你的API策略允许那么再遇到不了解的实性问题就联网搜索，该详细的详细该简略的简略做到不刻意多说不省略应说（举例说明：某题目询问该产品的法律基础是什么 像这种答案唯一且明确的题目仅需简单向用户解析哪个是对的其他的为什么是错的；某题目涉及到具体的技术细节那么就应该在讲明对错之后再详细的解析技术细节辅助用户理解）


# 输入数据

题目内容：
{{question}}

题目类型：
{{question_type}}

选项：
{{options}}

用户答案：
{{user_answer}}

参考答案：
{{correct_answer}}

原题解析：
{{original_explanation}}

题目所属科目：
{{subject}}

题目所属章节：
{{category}}

请开始分析。''';

/// AI 返回的解析结果。字段与提示词里的 JSON 一一对应。
class AiAnalysis {
  final String status; // success / needs_review / insufficient_information
  final String? questionType;
  final String? correctAnswer;
  final String? answerExplanation;
  final String? userAnswer;
  final String? errorReason;
  final List<String> errorTypes;
  final String? confidence;
  final List<KnowledgePoint> knowledgePoints;
  final List<OptionAnalysis> optionAnalysis;
  final List<String> commonMistakes;
  final String? solvingStrategy;
  final String? reviewSuggestion;
  final String? similarQuestionDirection;

  const AiAnalysis({
    required this.status,
    this.questionType,
    this.correctAnswer,
    this.answerExplanation,
    this.userAnswer,
    this.errorReason,
    this.errorTypes = const [],
    this.confidence,
    this.knowledgePoints = const [],
    this.optionAnalysis = const [],
    this.commonMistakes = const [],
    this.solvingStrategy,
    this.reviewSuggestion,
    this.similarQuestionDirection,
  });

  factory AiAnalysis.fromJson(Map<String, dynamic> json) {
    final err = (json['error_analysis'] as Map?)?.cast<String, dynamic>() ?? {};
    return AiAnalysis(
      status: (json['status'] ?? 'success').toString(),
      questionType: json['question_type']?.toString(),
      correctAnswer: json['correct_answer']?.toString(),
      answerExplanation: json['answer_explanation']?.toString(),
      userAnswer: err['user_answer']?.toString(),
      errorReason: err['error_reason']?.toString(),
      errorTypes: ((err['error_type'] as List?) ?? const []).map((e) => e.toString()).toList(),
      confidence: err['confidence']?.toString(),
      knowledgePoints: ((json['knowledge_points'] as List?) ?? const [])
          .map((e) => KnowledgePoint.fromJson((e as Map).cast<String, dynamic>()))
          .toList(),
      optionAnalysis: ((json['option_analysis'] as List?) ?? const [])
          .map((e) => OptionAnalysis.fromJson((e as Map).cast<String, dynamic>()))
          .toList(),
      commonMistakes: ((json['common_mistakes'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      solvingStrategy: json['solving_strategy']?.toString(),
      reviewSuggestion: json['review_suggestion']?.toString(),
      similarQuestionDirection: json['similar_question_direction']?.toString(),
    );
  }
}

class KnowledgePoint {
  final String name;
  final String? description;
  final String? importance;

  const KnowledgePoint({required this.name, this.description, this.importance});

  factory KnowledgePoint.fromJson(Map<String, dynamic> j) => KnowledgePoint(
        name: (j['name'] ?? '').toString(),
        description: j['description']?.toString(),
        importance: j['importance']?.toString(),
      );
}

class OptionAnalysis {
  final String option;
  final bool isCorrect;
  final String? explanation;

  const OptionAnalysis({required this.option, required this.isCorrect, this.explanation});

  factory OptionAnalysis.fromJson(Map<String, dynamic> j) => OptionAnalysis(
        option: (j['option'] ?? '').toString(),
        isCorrect: j['is_correct'] == true,
        explanation: j['explanation']?.toString(),
      );
}

/// AI 服务接口。换成真实实现时保持签名不变，UI 不用改。
abstract class AiService {
  /// 是否已配置可用的 API（未配置时界面上的「AI 解析」按钮应禁用或提示）。
  bool get isConfigured;

  /// 分析一道错题。
  /// [pq] 已包含打乱后的展示顺序，[selected] 是展示顺序下标。
  Future<AiAnalysis?> analyze({
    required PreparedQuestion pq,
    required Set<int> selected,
  });
}

/// 默认实现：不联网，只把请求组好并抛给调用方（用于开发期占位）。
class StubAiService implements AiService {
  @override
  bool get isConfigured => false;

  @override
  Future<AiAnalysis?> analyze({
    required PreparedQuestion pq,
    required Set<int> selected,
  }) async {
    // TODO(ai): 在这里接你的后端。
    //   1. 用 buildUserPrompt() 拼出完整提示词；
    //   2. POST 到你的服务（注意别把 API Key 硬编码进客户端）；
    //   3. 把返回 JSON 交给 AiAnalysis.fromJson()；
    //   4. 失败返回 null，UI 会显示「暂时无法解析」。
    return null;
  }

  /// 组装提示词：把题目信息填进占位符。
  /// 这个函数可以单独测试，不需要网络。
  String buildUserPrompt(PreparedQuestion pq, Set<int> selected) {
    final q = pq.question;
    final opts = <String>[];
    for (var i = 0; i < pq.options.length; i++) {
      opts.add('${String.fromCharCode(65 + i)}. ${pq.options[i]}');
    }
    var text = kAnalyzePrompt;
    text = text.replaceAll('{{question}}', q.stem);
    text = text.replaceAll('{{question_type}}', pq.isMultiple ? '多选题' : '单选题');
    text = text.replaceAll('{{options}}', opts.join('\n'));
    text = text.replaceAll('{{user_answer}}', ExamEngineLetters.of(selected));
    text = text.replaceAll('{{correct_answer}}', ExamEngineLetters.of(pq.correctDisplayIndices));
    text = text.replaceAll('{{original_explanation}}', q.explanation ?? '（无）');
    text = text.replaceAll('{{subject}}', q.subject ?? '（未标注）');
    text = text.replaceAll('{{category}}', q.category ?? '（未标注）');
    return text;
  }
}

/// 把「A、C」这类字母串转成提示词里的格式。
class ExamEngineLetters {
  static String of(Set<int> displayIndices) {
    if (displayIndices.isEmpty) return '未作答';
    final list = displayIndices.toList()..sort();
    return list.map((i) => String.fromCharCode(65 + i)).join('、');
  }
}

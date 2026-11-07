import 'dart:convert';

enum ClarificationQuestionType { yesNo, singleChoice, multipleChoice, text }

class ClarificationQuestion {
  const ClarificationQuestion({
    required this.id,
    required this.prompt,
    required this.type,
    this.options = const [],
    this.selectedOptions = const [],
    this.customText = '',
  });

  final String id;
  final String prompt;
  final ClarificationQuestionType type;
  final List<String> options;
  final List<String> selectedOptions;
  final String customText;

  bool get isAnswered =>
      selectedOptions.isNotEmpty || customText.trim().isNotEmpty;

  ClarificationQuestion copyWithAnswer({
    List<String>? selectedOptions,
    String? customText,
  }) {
    return ClarificationQuestion(
      id: id,
      prompt: prompt,
      type: type,
      options: options,
      selectedOptions: selectedOptions ?? this.selectedOptions,
      customText: customText ?? this.customText,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'prompt': prompt,
    'type': type.name,
    'options': options,
    'selectedOptions': selectedOptions,
    'customText': customText,
  };

  factory ClarificationQuestion.fromJson(Map<String, dynamic> json) {
    return ClarificationQuestion(
      id: json['id'] as String,
      prompt: json['prompt'] as String? ?? json['question'] as String? ?? '',
      type: _parseType(json['type'] as String?),
      options: List<String>.from(json['options'] as List? ?? const []),
      selectedOptions: List<String>.from(
        json['selectedOptions'] as List? ?? const [],
      ),
      customText: json['customText'] as String? ?? '',
    );
  }

  factory ClarificationQuestion.fromAiJson(Map<String, dynamic> json) {
    final prompt = json['question'] as String? ?? '';
    return ClarificationQuestion(
      id: json['id'] as String? ?? '',
      prompt: prompt.trim(),
      type: _parseType(json['type'] as String?),
      options: List<String>.from(json['options'] as List? ?? const []),
    );
  }

  String get answerSummary {
    final parts = [
      ...selectedOptions,
      if (customText.trim().isNotEmpty) '补充：${customText.trim()}',
    ];
    return parts.join('；');
  }

  static ClarificationQuestionType _parseType(String? raw) {
    return switch (raw) {
      'yes_no' || 'yesNo' => ClarificationQuestionType.yesNo,
      'multi' ||
      'multiple' ||
      'multipleChoice' ||
      'multiple_choice' => ClarificationQuestionType.multipleChoice,
      'text' => ClarificationQuestionType.text,
      _ => ClarificationQuestionType.singleChoice,
    };
  }
}

class ClarificationRound {
  const ClarificationRound({required this.analysis, required this.questions});

  final String analysis;
  final List<ClarificationQuestion> questions;

  Map<String, dynamic> toJson() => {
    'analysis': analysis,
    'questions': questions.map((question) => question.toJson()).toList(),
  };

  factory ClarificationRound.fromJson(Map<String, dynamic> json) {
    return ClarificationRound(
      analysis: json['analysis'] as String? ?? '',
      questions: (json['questions'] as List? ?? const [])
          .map(
            (item) => ClarificationQuestion.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
    );
  }
}

class ClarificationSummary {
  const ClarificationSummary({
    required this.goal,
    required this.changes,
    required this.preserved,
    required this.risks,
    this.raw = '',
  });

  final String goal;
  final List<String> changes;
  final List<String> preserved;
  final List<String> risks;
  final String raw;

  String get promptText {
    final buffer = StringBuffer();
    if (goal.trim().isNotEmpty) buffer.writeln('目标：${goal.trim()}');
    _writeList(buffer, '将修改', changes);
    _writeList(buffer, '保持不变', preserved);
    _writeList(buffer, '注意事项', risks);
    if (buffer.isEmpty && raw.trim().isNotEmpty) buffer.write(raw.trim());
    return buffer.toString().trim();
  }

  Map<String, dynamic> toJson() => {
    'goal': goal,
    'changes': changes,
    'preserved': preserved,
    'risks': risks,
    'raw': raw,
  };

  factory ClarificationSummary.fromJson(Map<String, dynamic> json) {
    return ClarificationSummary(
      goal: json['goal'] as String? ?? '',
      changes: List<String>.from(json['changes'] as List? ?? const []),
      preserved: List<String>.from(json['preserved'] as List? ?? const []),
      risks: List<String>.from(json['risks'] as List? ?? const []),
      raw: json['raw'] as String? ?? '',
    );
  }

  factory ClarificationSummary.fromAiJson(Map<String, dynamic> json) {
    return ClarificationSummary(
      goal: json['goal'] as String? ?? json['summary'] as String? ?? '',
      changes: List<String>.from(
        json['changes'] as List? ?? json['modifications'] as List? ?? const [],
      ),
      preserved: List<String>.from(
        json['preserved'] as List? ?? json['unchanged'] as List? ?? const [],
      ),
      risks: List<String>.from(
        json['risks'] as List? ?? json['notes'] as List? ?? const [],
      ),
      raw: json['summary'] as String? ?? '',
    );
  }

  factory ClarificationSummary.fromLegacy(String value) {
    return ClarificationSummary(
      goal: '',
      changes: const [],
      preserved: const [],
      risks: const [],
      raw: value,
    );
  }

  static void _writeList(
    StringBuffer buffer,
    String title,
    List<String> values,
  ) {
    if (values.isEmpty) return;
    buffer.writeln('$title：');
    for (final value in values) {
      buffer.writeln('- $value');
    }
  }
}

class ClarificationSession {
  const ClarificationSession({
    this.rounds = const [],
    this.summary,
    this.supplementalText = '',
  });

  final List<ClarificationRound> rounds;
  final ClarificationSummary? summary;
  final String supplementalText;

  ClarificationSession addRound(ClarificationRound round) {
    return ClarificationSession(
      rounds: [...rounds, round],
      summary: null,
      supplementalText: supplementalText,
    );
  }

  ClarificationSession replaceQuestion(
    int roundIndex,
    int questionIndex,
    ClarificationQuestion question,
  ) {
    final updatedRounds = [...rounds];
    final round = updatedRounds[roundIndex];
    final questions = [...round.questions];
    questions[questionIndex] = question;
    updatedRounds[roundIndex] = ClarificationRound(
      analysis: round.analysis,
      questions: questions,
    );
    return ClarificationSession(
      rounds: updatedRounds,
      summary: null,
      supplementalText: supplementalText,
    );
  }

  ClarificationSession withSummary(ClarificationSummary value) {
    return ClarificationSession(
      rounds: rounds,
      summary: value,
      supplementalText: supplementalText,
    );
  }

  ClarificationSession withSupplement(String value) {
    return ClarificationSession(
      rounds: rounds,
      summary: null,
      supplementalText: value.trim(),
    );
  }

  bool get allQuestionsAnswered => rounds
      .expand((round) => round.questions)
      .every((question) => question.isAnswered);

  String get promptTranscript {
    final buffer = StringBuffer();
    for (var roundIndex = 0; roundIndex < rounds.length; roundIndex++) {
      final round = rounds[roundIndex];
      if (round.analysis.trim().isNotEmpty) {
        buffer.writeln('第${roundIndex + 1}轮分析：${round.analysis.trim()}');
      }
      for (final question in round.questions) {
        buffer.writeln('问题：${question.prompt}\n回答：${question.answerSummary}');
      }
    }
    if (supplementalText.isNotEmpty) {
      buffer.writeln('用户补充信息：$supplementalText');
    }
    return buffer.toString().trim();
  }

  Map<String, dynamic> toJson() => {
    'rounds': rounds.map((round) => round.toJson()).toList(),
    'summary': summary?.toJson(),
    'supplementalText': supplementalText,
  };

  factory ClarificationSession.fromJson(Map<String, dynamic> json) {
    return ClarificationSession(
      rounds: (json['rounds'] as List? ?? const [])
          .map(
            (item) => ClarificationRound.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(),
      summary: _parseSummary(json['summary']),
      supplementalText: json['supplementalText'] as String? ?? '',
    );
  }

  String encode() => jsonEncode(toJson());

  factory ClarificationSession.decode(String? value) {
    if (value == null || value.isEmpty) return const ClarificationSession();
    return ClarificationSession.fromJson(
      jsonDecode(value) as Map<String, dynamic>,
    );
  }

  static ClarificationSummary? _parseSummary(Object? value) {
    if (value is Map) {
      return ClarificationSummary.fromJson(Map<String, dynamic>.from(value));
    }
    if (value is String && value.isNotEmpty) {
      return ClarificationSummary.fromLegacy(value);
    }
    return null;
  }
}

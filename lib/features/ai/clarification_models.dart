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

class ClarificationSession {
  const ClarificationSession({
    this.rounds = const [],
    this.summary,
    this.supplementalText = '',
  });

  final List<ClarificationRound> rounds;
  final String? summary;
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

  ClarificationSession withSummary(String value) {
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
    'summary': summary,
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
      summary: json['summary'] as String?,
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
}

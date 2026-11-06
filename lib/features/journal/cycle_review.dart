class CycleReview {
  const CycleReview({
    required this.planId,
    required this.summary,
    required this.generatedAt,
  });

  final String planId;
  final String summary;
  final DateTime generatedAt;

  Map<String, dynamic> toJson() => {
    'planId': planId,
    'summary': summary,
    'generatedAt': generatedAt.toIso8601String(),
  };

  factory CycleReview.fromJson(Map<String, dynamic> json) {
    return CycleReview(
      planId: json['planId'] as String,
      summary: json['summary'] as String,
      generatedAt: DateTime.parse(json['generatedAt'] as String),
    );
  }
}

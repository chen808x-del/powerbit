class CustomTemplate {
  const CustomTemplate({
    required this.id,
    required this.name,
    required this.description,
    required this.content,
    required this.imagePaths,
    required this.aiSummary,
    required this.confirmed,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String description;
  final String content;
  final List<String> imagePaths;
  final String aiSummary;
  final bool confirmed;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'content': content,
    'imagePaths': imagePaths,
    'aiSummary': aiSummary,
    'confirmed': confirmed,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory CustomTemplate.fromJson(Map<String, dynamic> json) {
    return CustomTemplate(
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String? ?? '',
      content: json['content'] as String? ?? '',
      imagePaths: List<String>.from(json['imagePaths'] as List? ?? const []),
      aiSummary: json['aiSummary'] as String? ?? '',
      confirmed: json['confirmed'] as bool? ?? false,
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }
}

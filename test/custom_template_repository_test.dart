import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/core/storage/local_database.dart';
import 'package:powerlifting_tracker/features/templates/custom_template.dart';
import 'package:powerlifting_tracker/features/templates/custom_template_repository.dart';

void main() {
  test('confirmed custom templates are persisted and listed by name', () {
    final database = LocalDatabase.inMemory();
    addTearDown(database.close);
    final repository = CustomTemplateRepository(database);
    final now = DateTime(2026, 11, 6);
    repository.save(
      CustomTemplate(
        id: 'template-1',
        name: '老牛计划',
        description: '每周三次',
        content: '深蹲 5x5',
        imagePaths: const [],
        aiSummary: '每周三次全身训练',
        confirmed: true,
        createdAt: now,
        updatedAt: now,
      ),
    );

    final templates = repository.list();

    expect(templates, hasLength(1));
    expect(templates.single.name, '老牛计划');
    expect(templates.single.aiSummary, '每周三次全身训练');
  });
}

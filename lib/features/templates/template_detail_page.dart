import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/design/load_system.dart';
import '../../core/theme/app_theme.dart';
import 'custom_template.dart';

class TemplateDetailPage extends StatelessWidget {
  const TemplateDetailPage({super.key, required this.template});

  final CustomTemplate template;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(template.name)),
      body: ListView(
        padding: appPagePadding(context),
        children: [
          SleeveSurface(
            color: AppColors.carbon,
            accent: AppColors.plateGreen,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const LoadPill(label: '已解析模板', color: AppColors.plateGreen),
                const SizedBox(height: 14),
                Text(
                  template.name,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (template.description.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    template.description,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  '最近更新：${_date(template.updatedAt)}',
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ),
          ),
          if (template.aiSummary.isNotEmpty) ...[
            const SizedBox(height: 18),
            const _SectionTitle(title: 'AI 解析内容'),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: SelectableText(
                  template.aiSummary,
                  style: const TextStyle(height: 1.6),
                ),
              ),
            ),
          ],
          if (template.content.isNotEmpty) ...[
            const SizedBox(height: 18),
            const _SectionTitle(title: '原始模板内容'),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: SelectableText(
                  template.content,
                  style: const TextStyle(height: 1.6),
                ),
              ),
            ),
          ],
          if (template.imagePaths.isNotEmpty) ...[
            const SizedBox(height: 18),
            const _SectionTitle(title: '模板图片'),
            const SizedBox(height: 8),
            for (final path in template.imagePaths)
              if (File(path).existsSync())
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.file(
                      File(path),
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) =>
                          const _MissingImage(),
                    ),
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: _MissingImage(),
                ),
          ],
        ],
      ),
    );
  }

  String _date(DateTime value) {
    final local = value.toLocal();
    return '${local.year}年${local.month}月${local.day}日';
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(title, style: Theme.of(context).textTheme.titleLarge);
  }
}

class _MissingImage extends StatelessWidget {
  const _MissingImage();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(18),
        child: Row(
          children: [
            Icon(Icons.broken_image_outlined, color: AppColors.collarRed),
            SizedBox(width: 10),
            Text('图片文件已不存在'),
          ],
        ),
      ),
    );
  }
}

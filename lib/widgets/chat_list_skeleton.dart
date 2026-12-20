import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// هيكل تحميل لقايمة المحادثات: نفس مقاسات الصف الحقيقي (76dp، أفاتار 52).
///
/// الفايدة إن الشاشة بتبان «بتترتب» بدل ما تبان فاضية بحلقة تحميل،
/// ولما البيانات توصل مفيش قفزة في المقاسات.
class ChatListSkeleton extends StatelessWidget {
  const ChatListSkeleton({super.key, this.rows = 7});

  final int rows;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: t.skeletonBase,
            borderRadius: BorderRadius.circular(t.radii.xs),
          ),
        );

    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      itemCount: rows,
      itemBuilder: (context, index) => Padding(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: t.spacing.lg,
          vertical: t.spacing.md,
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: t.skeletonBase,
                shape: BoxShape.circle,
              ),
            ),
            SizedBox(width: t.spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: bar(double.infinity, 14)),
                      SizedBox(width: t.spacing.md),
                      bar(38, 10),
                    ],
                  ),
                  SizedBox(height: t.spacing.sm),
                  FractionallySizedBox(
                    widthFactor: index.isEven ? 0.55 : 0.4,
                    child: bar(double.infinity, 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

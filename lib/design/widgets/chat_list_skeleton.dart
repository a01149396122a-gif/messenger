import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// هيكل تحميل لقايمة المحادثات: نفس مقاسات الصف الحقيقي (76dp، أفاتار 52).
///
/// الفايدة إن الشاشة بتبان «بتترتب» بدل ما تبان فاضية بحلقة تحميل،
/// ولما البيانات توصل مفيش قفزة في المقاسات.
class ChatListSkeleton extends StatelessWidget {
  ChatListSkeleton({super.key, this.rows = 7});

  final int rows;

  @override
  Widget build(BuildContext context) {
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: context.colors.skeletonBase,
            borderRadius: BorderRadius.circular(context.radii.xs),
          ),
        );

    return ListView.builder(
      physics: NeverScrollableScrollPhysics(),
      itemCount: rows,
      itemBuilder: (context, index) => Padding(
        padding: EdgeInsetsDirectional.symmetric(
          horizontal: context.spacing.lg,
          vertical: context.spacing.md,
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: context.colors.skeletonBase,
                shape: BoxShape.circle,
              ),
            ),
            SizedBox(width: context.spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: bar(double.infinity, 14)),
                      SizedBox(width: context.spacing.md),
                      bar(38, 10),
                    ],
                  ),
                  SizedBox(height: context.spacing.sm),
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

import 'package:flutter/material.dart';

import '../../data/models/status.dart';
import '../../data/status_repository.dart';
import 'status_tokens.dart';
import '../../theme/app_theme.dart';

/// قائمة اللي شافوا حالة معيّنة — لصاحب الحالة بس.
///
/// بتفتح كـ ModalBottomSheet فوق العارض (اللي بيتوقف مؤقتًا)، بارتفاع
/// قابل للسحب: نصف الشاشة في الأول وتقدر ترفعها لـ 85%.
Future<void> showStatusViewersSheet(
  BuildContext context, {
  required StatusRepository repository,
  required String statusId,
  DateTime Function()? now,
  Map<String, ImageProvider>? avatarImages,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.colors.scrim,
    builder: (_) => StatusViewersSheet(
      repository: repository,
      statusId: statusId,
      now: now,
      avatarImages: avatarImages,
    ),
  );
}

class StatusViewersSheet extends StatelessWidget {
  const StatusViewersSheet({
    super.key,
    required this.repository,
    required this.statusId,
    this.now,
    this.avatarImages,
  });

  final StatusRepository repository;
  final String statusId;
  final DateTime Function()? now;
  final Map<String, ImageProvider>? avatarImages;

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    return DraggableScrollableSheet(
      initialChildSize: 0.5,
      minChildSize: 0.35,
      maxChildSize: 0.85,
      snap: true,
      snapSizes: const <double>[0.5, 0.85],
      builder: (context, controller) {
        return DecoratedBox(
          decoration: BoxDecoration(
            color: t.surfaceSheet,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: FutureBuilder<List<StatusViewer>>(
            future: repository.viewers(statusId),
            builder: (context, snapshot) {
              final viewers = snapshot.data ?? const <StatusViewer>[];
              final loading =
                  snapshot.connectionState != ConnectionState.done;
              return CustomScrollView(
                controller: controller,
                slivers: <Widget>[
                  SliverToBoxAdapter(
                    child: Column(
                      children: <Widget>[
                        Container(
                          width: 36,
                          height: 4,
                          margin: const EdgeInsets.only(top: 10, bottom: 8),
                          decoration: BoxDecoration(
                            color: t.dragHandle,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        SizedBox(
                          height: 52,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Row(
                              children: <Widget>[
                                Text(
                                  'المشاهدون',
                                  style: TextStyle(
                                    fontSize: context.typography.listTitle.fontSize,
                                    fontWeight: FontWeight.w700,
                                    color: t.textPrimary,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (!loading)
                                  Container(
                                    height: 22,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: t.brandPrimary,
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      '${viewers.length}',
                                      style: TextStyle(
                                        fontSize: context.typography.caption.fontSize,
                                        fontWeight: FontWeight.w700,
                                        color: t.onBrandPrimary,
                                        fontFeatures: const <FontFeature>[
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                const Spacer(),
                                IconButton(
                                  tooltip: 'إغلاق',
                                  onPressed: () => Navigator.of(context).pop(),
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 20,
                                    color: t.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Divider(height: 1, color: t.divider),
                      ],
                    ),
                  ),
                  if (loading)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (viewers.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _EmptyState(tokens: t),
                    )
                  else
                    SliverList.builder(
                      itemCount: viewers.length,
                      itemBuilder: (context, index) => _ViewerRow(
                        viewer: viewers[index],
                        tokens: t,
                        avatarImage: avatarImages?[viewers[index].userId],
                        showDivider: index != viewers.length - 1,
                      ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _ViewerRow extends StatelessWidget {
  const _ViewerRow({
    required this.viewer,
    required this.tokens,
    required this.showDivider,
    this.avatarImage,
  });

  final ImageProvider? avatarImage;
  final StatusViewer viewer;
  final StatusTokens tokens;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    final name = viewer.displayName.isEmpty ? 'مستخدم' : viewer.displayName;
    return Column(
      children: <Widget>[
        SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: t.surfaceSubtle,
                    shape: BoxShape.circle,
                    border: Border.all(color: t.avatarBorder),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: avatarImage == null
                      ? Center(
                          child: Text(
                            name.substring(0, 1),
                            style: TextStyle(
                              fontSize: context.typography.listTitle.fontSize,
                              fontWeight: FontWeight.w600,
                              color: t.textPrimary,
                            ),
                          ),
                        )
                      : Image(image: avatarImage!, fit: BoxFit.cover),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: context.typography.body.fontSize,
                          fontWeight: FontWeight.w600,
                          color: t.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        statusClockLabel(viewer.viewedAt),
                        style: TextStyle(
                          fontSize: context.typography.caption.fontSize,
                          color: t.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showDivider)
          Divider(
            height: 1,
            thickness: 1,
            indent: 72,
            endIndent: 16,
            color: t.divider,
          ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.tokens});

  final StatusTokens tokens;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: t.surfaceSubtle,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.visibility_off_outlined,
              size: 28,
              color: t.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'لا توجد مشاهدات حتى الآن',
            style: TextStyle(
              fontSize: context.typography.listTitle.fontSize,
              fontWeight: FontWeight.w600,
              color: t.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'سيظهر هنا كل من يشاهد حالتك خلال الـ 24 ساعة القادمة.',
            textAlign: TextAlign.center,
            style: context.typography.subtitle.copyWith(color: t.textSecondary),
          ),
        ],
      ),
    );
  }
}

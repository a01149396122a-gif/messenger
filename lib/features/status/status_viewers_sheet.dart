import 'package:flutter/material.dart';

import '../../data/models/status.dart';
import '../../data/status_repository.dart';
import '../../theme/app_theme.dart';

/// قائمة اللي شافوا حالة معيّنة — لصاحب الحالة بس.
///
/// السياسة في الداتابيز هي اللي بتمنع غير الصاحب من قراءة الصفوف، فالشاشة
/// دي بتعرض اللي رجع وبس، ومفيش فلترة إضافية هنا.
class StatusViewersSheet extends StatefulWidget {
  const StatusViewersSheet({
    super.key,
    required this.repository,
    required this.statusId,
    this.now,
  });

  final StatusRepository repository;
  final String statusId;
  final DateTime Function()? now;

  @override
  State<StatusViewersSheet> createState() => _StatusViewersSheetState();
}

class _StatusViewersSheetState extends State<StatusViewersSheet> {
  late Future<List<StatusViewer>> _future;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _future = widget.repository.viewers(widget.statusId);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final texts = context.texts;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: t.spacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('المشاهدون', style: texts.titleMedium),
            SizedBox(height: t.spacing.sm),
            Flexible(
              child: FutureBuilder<List<StatusViewer>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError) {
                    return Padding(
                      padding: EdgeInsets.all(t.spacing.xl),
                      child: Text(
                        'تعذّر تحميل المشاهدين',
                        style: texts.bodySmall,
                      ),
                    );
                  }
                  final viewers = snapshot.data ?? const <StatusViewer>[];
                  if (viewers.isEmpty) {
                    return Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: t.spacing.xl,
                        vertical: t.spacing.xxl,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.visibility_off_outlined,
                            color: t.textMuted,
                          ),
                          SizedBox(height: t.spacing.sm),
                          Text('مفيش حد شاف الحالة لسه', style: texts.bodySmall),
                        ],
                      ),
                    );
                  }
                  return ListView.builder(
                    shrinkWrap: true,
                    itemCount: viewers.length,
                    itemBuilder: (context, index) {
                      final viewer = viewers[index];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Color(statusAvatarColorValue(
                            viewer.displayName.isEmpty
                                ? viewer.userId
                                : viewer.displayName,
                          )),
                          child: Text(
                            viewer.displayName.isEmpty
                                ? '?'
                                : viewer.displayName.substring(0, 1),
                            style: texts.bodyMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        title: Text(
                          viewer.displayName.isEmpty
                              ? 'مستخدم'
                              : viewer.displayName,
                          style: texts.bodyMedium,
                        ),
                        subtitle: Text(
                          statusAgeLabel(viewer.viewedAt, _now),
                          style: texts.labelSmall,
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

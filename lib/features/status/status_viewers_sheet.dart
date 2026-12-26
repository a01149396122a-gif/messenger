import 'package:flutter/material.dart';
import '../../design/app_motion.dart';

import '../../domain/models/status.dart';
import '../../data/status_repository.dart';
import '../../theme/status_tokens.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/numerals.dart';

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
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: statusInk73000000,
    scrollBody: false,
    builder: (_) => StatusViewersSheet(
      repository: repository,
      statusId: statusId,
      now: now,
      avatarImages: avatarImages,
    ),
  );
}

class StatusViewersSheet extends StatefulWidget {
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
  State<StatusViewersSheet> createState() => _StatusViewersSheetState();
}

/// ترتيب المشاهدين: الأحدث الأول.
///
/// الاستعلام بيرجّع `viewed_at` نازل بالفعل، بس الشاشة ماينفعش تعتمد على
/// ترتيب جاي من برة: أي مصدر تاني (أو تغيير في الاستعلام) بيخلي القايمة
/// بترتيب عشوائي، والمشاهد اللي `viewed_at` بتاعه مش مقروء بيرجع
/// `DateTime.now()` فيطلع فوق كأنه الأحدث. الترتيب هنا بيثبّت الحالتين.
///
/// متساوي الوقت بيفضل بترتيب وصوله (الترتيب مش مستقر في `List.sort`،
/// فبنكسره بالفهرس).
List<StatusViewer> sortViewersNewestFirst(List<StatusViewer> viewers) {
  final List<int> order = List<int>.generate(viewers.length, (int i) => i)
    ..sort((int a, int b) {
      final int byTime = viewers[b].viewedAt.compareTo(viewers[a].viewedAt);
      return byTime != 0 ? byTime : a.compareTo(b);
    });
  return <StatusViewer>[for (final int i in order) viewers[i]];
}

class _StatusViewersSheetState extends State<StatusViewersSheet> {
  /// طلب واحد عند فتح الشيت.
  ///
  /// قبل كده الـFuture كان بيتعمل جوه build، فأي إعادة رسم (سحب الشيت،
  /// تغيير الحجم، وصول تفاعل جديد) كانت بتضرب طلب شبكة جديد وترجّع حالة
  /// التحميل — القايمة ترمش والطلب يتكرر مع كل حركة.
  late final Future<List<StatusViewer>> _viewersFuture =
      widget.repository.viewers(widget.statusId).then(sortViewersNewestFirst);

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
            borderRadius: const BorderRadius.vertical(top: Radius.circular(Radii.r24)),
          ),
          child: FutureBuilder<List<StatusViewer>>(
            future: _viewersFuture,
            builder: (context, snapshot) {
              final viewers = snapshot.data ?? const <StatusViewer>[];
              final loading = snapshot.connectionState != ConnectionState.done;
              return CustomScrollView(
                controller: controller,
                slivers: <Widget>[
                  SliverToBoxAdapter(
                    child: Column(
                      children: <Widget>[
                        Container(
                          width: 36,
                          height: 4,
                          margin: const EdgeInsets.only(top: Space.u10, bottom: Space.u8),
                          decoration: BoxDecoration(
                            color: t.dragHandle,
                            borderRadius: BorderRadius.circular(Radii.r2),
                          ),
                        ),
                        SizedBox(
                          height: 52,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: Space.u16),
                            child: Row(
                              children: <Widget>[
                                Text(
                                  // النص بيوصف العدد بنفسه: «مشاهد واحد»،
                                  // «مشاهدان»، «٥ مشاهدين». قبل كده كان
                                  // «المشاهدون» + شارة رقم، فكان بيتقري
                                  // «١ مشاهد واحد».
                                  loading
                                      ? 'المشاهدون'
                                      : statusViewersLabel(viewers.length),
                                  style: TextStyle(
                                    fontSize: statusFont16,
                                    fontWeight: FontWeight.w700,
                                    color: t.textPrimary,
                                  ),
                                ),
                                const SizedBox(width: Space.u8),
                                // الشارة للعدد الكبير بس — الأرقام الصغيرة
                                // النص بيقولها أصلاً.
                                if (!loading && viewers.length > 2)
                                  Container(
                                    height: 22,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: Space.u8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: t.brandPrimary,
                                      borderRadius: BorderRadius.circular(context.radii.sm),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      '${Ar.number(viewers.length)}',
                                      style: TextStyle(
                                        fontSize: statusFont12,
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
                  SliverToBoxAdapter(
                    child: _ReactionsStrip(
                      repository: widget.repository,
                      statusId: widget.statusId,
                      tokens: t,
                    ),
                  ),
                  if (loading)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (snapshot.hasError)
                    // قبل كده فشل الشبكة كان بيوصل هنا كـ«صفر مشاهدين»،
                    // فصاحب الحالة كان بيقرأ «لسه محدش شاف» وهو عنده
                    // مشاهدين — الرسالة الغلط دي بتخليه يفتكر إن الحالة
                    // محدش شافها.
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _ErrorState(tokens: t),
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
                        avatarImage: widget.avatarImages?[viewers[index].userId],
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

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.tokens});

  final StatusTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.u24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.cloud_off_outlined, size: Sizes.iconXl, color: tokens.textSecondary),
            const SizedBox(height: Space.u12),
            Text(
              'مش قادر أجيب المشاهدين',
              style: TextStyle(
                fontSize: statusFont16,
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: Space.u6),
            Text(
              'الشبكة قطعت. اقفل الشيت وافتحه تاني.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: statusFont13, color: tokens.textSecondary),
            ),
          ],
        ),
      ),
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
            padding: const EdgeInsets.symmetric(horizontal: Space.u16),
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
                          child: Icon(
                            Icons.person,
                            size: statusFont16 * 1.4,
                            color: context.colors.textSecondary,
                          ),
                        )
                      : Image(image: avatarImage!, fit: BoxFit.cover),
                ),
                const SizedBox(width: Space.u12),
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
                          fontSize: statusFont15,
                          fontWeight: FontWeight.w600,
                          color: t.textPrimary,
                        ),
                      ),
                      const SizedBox(height: Space.u4),
                      Text(
                        statusClockLabel(viewer.viewedAt),
                        style: TextStyle(
                          fontSize: statusFont12,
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
      padding: const EdgeInsets.all(Space.u32),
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
          const SizedBox(height: Space.u16),
          Text(
            'لسه محدش شاف',
            style: TextStyle(
              fontSize: statusFont16,
              fontWeight: FontWeight.w600,
              color: t.textPrimary,
            ),
          ),
          const SizedBox(height: Space.u6),
          Text(
            'هيظهر هنا كل اللي يشاهد حالتك خلال الـ٢٤ ساعة الجاية.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: statusFont13, color: t.textSecondary),
          ),
        ],
      ),
    );
  }
}


/// شريط تفاعلات الحالة لصاحبها: كل إمبوجي وعدده.
///
/// بيتحمّل مع الشيت، ولو لسه مفيش تفاعلات بيفضل مخفي — صاحب الحالة مش
/// محتاج سطر فاضي يقول «مفيش».
class _ReactionsStrip extends StatefulWidget {
  const _ReactionsStrip({
    required this.repository,
    required this.statusId,
    required this.tokens,
  });

  final StatusRepository repository;
  final String statusId;
  final StatusTokens tokens;

  @override
  State<_ReactionsStrip> createState() => _ReactionsStripState();
}

class _ReactionsStripState extends State<_ReactionsStrip> {
  /// طلب واحد للحالة: قبل كده الـFuture كان بيتعمل جوه build، فأي إعادة
  /// رسم (سحب الشيت، وصول تفاعل جديد) كانت بتضرب طلب شبكة جديد والشريط
  /// يختفي ويرجع تاني.
  late Future<StatusReactions> _future = widget.repository.reactions(widget.statusId);

  @override
  void didUpdateWidget(_ReactionsStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.statusId != widget.statusId) {
      _future = widget.repository.reactions(widget.statusId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    return FutureBuilder<StatusReactions>(
      future: _future,
      builder: (context, snapshot) {
        final reactions = snapshot.data ?? StatusReactions.empty;
        if (reactions.isEmpty) return const SizedBox.shrink();
        final entries = reactions.counts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        return Padding(
          padding: const EdgeInsets.fromLTRB(Space.u16, Space.u12, Space.u16, Space.u4),
          child: Wrap(
            spacing: Space.u8,
            runSpacing: Space.u8,
            children: <Widget>[
              for (final entry in entries)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.u10,
                    vertical: Space.u6,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.surfaceSubtle,
                    borderRadius: BorderRadius.circular(Radii.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        entry.key,
                        style: const TextStyle(fontSize: statusFont14),
                      ),
                      const SizedBox(width: Space.u6),
                      Text(
                        '${entry.value}',
                        style: TextStyle(
                          fontSize: statusFont13,
                          fontWeight: FontWeight.w700,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../design/app_motion.dart';

import '../../data/app_settings.dart';
import '../../theme/design_tokens.dart';
import '../../design/numerals.dart';

/// نوع الوسيط اللي بنسأل عنه.
enum MediaSendKind { image, video }

/// حالة الضغط اللي بتتعرض في الشيت لحظة بلحظة.
@immutable
class MediaSendProgress {
  const MediaSendProgress({
    required this.originalBytes,
    this.compressedBytes,
    this.progress,
    this.busy = false,
    this.failed = false,
    this.note,
  });

  /// حجم الملف الأصلي — الرقم اللي المستخدم شايفه قبل أي حاجة.
  final int originalBytes;

  /// حجم الناتج المضغوط (null يعني لسه/مش متاح).
  final int? compressedBytes;

  /// تقدّم الضغط 0..1.
  final double? progress;

  final bool busy;

  /// الضغط فشل أو مش متاح على الجهاز ده — هيتبعت الأصل.
  final bool failed;

  /// سطر إضافي (مثلاً «الفيديو أطول من الحد»).
  final String? note;

  bool get hasSmaller =>
      compressedBytes != null && compressedBytes! > 0 && compressedBytes! < originalBytes;

  double get savedFraction {
    if (!hasSmaller || originalBytes <= 0) return 0;
    final saved = (originalBytes - compressedBytes!) / originalBytes;
    return saved <= 0 ? 0 : (saved > 1 ? 1 : saved);
  }
}

/// اختيار المستخدم.
enum MediaSendChoice { compressed, original }

/// شيت «قبل الإرسال»: الحجم الحقيقي قبل وبعد، ومفتاح الجودة الأصلية.
///
/// ليه شيت مش إرسال على طول؟ لأن الضغط بيغيّر الملف اللي هيتبعت، والمستخدم
/// لازم يشوف الفرق ويقدر يلغيه. الافتراضي هو المضغوط (أقل نت ومساحة)،
/// والجودة الأصلية اختيار **لكل إرسال** — مش إعداد مخفي.
///
/// الشيت بيفضل شغال والضغط بيحصل في الخلفية: المستخدم يقدر يبعت الأصل
/// فورًا من غير ما يستنى، أو يقفل الشيت فيتكنسل الإرسال خالص.
Future<MediaSendChoice?> showMediaSendSheet({
  required BuildContext context,
  required MediaSendKind kind,
  required ValueListenable<MediaSendProgress> progress,
  bool preferOriginal = false,
}) {
  return showAppSheet<MediaSendChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.colors.surface,
    builder: (_) => _MediaSendSheet(
      kind: kind,
      progress: progress,
      preferOriginal: preferOriginal,
    ),
  );
}

class _MediaSendSheet extends StatefulWidget {
  const _MediaSendSheet({
    required this.kind,
    required this.progress,
    required this.preferOriginal,
  });

  final MediaSendKind kind;
  final ValueListenable<MediaSendProgress> progress;
  final bool preferOriginal;

  @override
  State<_MediaSendSheet> createState() => _MediaSendSheetState();
}

class _MediaSendSheetState extends State<_MediaSendSheet> {
  late bool _original = widget.preferOriginal;

  String get _title =>
      widget.kind == MediaSendKind.image ? 'ابعت الصورة' : 'ابعت الفيديو';

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return SafeArea(
      top: false,
      child: ValueListenableBuilder<MediaSendProgress>(
        valueListenable: widget.progress,
        builder: (context, state, _) {
          final canSendCompressed = state.hasSmaller && !state.busy;
          final sendEnabled = _original || canSendCompressed;
          final label = _original
              ? 'ابعت بالجودة الأصلية'
              : (state.busy
                  ? 'بنضغط…'
                  : (state.hasSmaller ? 'ابعت' : 'ابعت زي ما هو'));
          return Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              spacing.xl,
              spacing.sm,
              spacing.xl,
              spacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(_title, style: context.texts.titleMedium),
                SizedBox(height: spacing.md),
                _SizeRow(
                  kind: widget.kind,
                  state: state,
                  showOriginal: _original,
                ),
                SizedBox(height: spacing.md),
                if (state.busy) ...<Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(context.radii.sm),
                    child: LinearProgressIndicator(
                      value: (state.progress ?? 0).clamp(0.0, 1.0),
                      minHeight: 6,
                    ),
                  ),
                  SizedBox(height: spacing.sm),
                ],
                if (state.note != null) ...<Widget>[
                  Text(
                    state.note!,
                    style: context.texts.bodySmall
                        ?.copyWith(color: context.colors.textSecondary),
                  ),
                  SizedBox(height: spacing.sm),
                ],
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _original,
                  onChanged: (value) => setState(() => _original = value),
                  title: Text('الجودة الأصلية', style: context.texts.bodyMedium),
                  subtitle: Text(
                    state.hasSmaller || state.busy
                        ? 'من غير ضغط: الملف بيتبعت بحجمه الأصلي'
                        : 'الصورة أصغر من إنها تتحسن بالضغط',
                    style: context.texts.bodySmall,
                  ),
                ),
                SizedBox(height: spacing.sm),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton(
                        onPressed: sendEnabled
                            ? () => Navigator.of(context).pop(
                                  _original
                                      ? MediaSendChoice.original
                                      : MediaSendChoice.compressed,
                                )
                            : null,
                        child: Text(label),
                      ),
                    ),
                    SizedBox(width: spacing.sm),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('إلغاء'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// سطر الحجم: الأصلي، وبعده المضغوط ونسبة التوفير.
class _SizeRow extends StatelessWidget {
  const _SizeRow({
    required this.kind,
    required this.state,
    required this.showOriginal,
  });

  final MediaSendKind kind;
  final MediaSendProgress state;
  final bool showOriginal;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    final colors = context.colors;
    final icon = kind == MediaSendKind.image
        ? Icons.photo_outlined
        : Icons.videocam_outlined;
    return Row(
      children: <Widget>[
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(context.radii.md),
          ),
          child: Icon(icon, color: colors.textSecondary),
        ),
        SizedBox(width: spacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                showOriginal
                    ? 'الحجم: ${AppSettings.formatBytes(state.originalBytes)}'
                    : 'الأصلي ${AppSettings.formatBytes(state.originalBytes)}',
                style: context.texts.bodyMedium,
              ),
              if (!showOriginal) ...<Widget>[
                SizedBox(height: spacing.xs),
                if (state.hasSmaller)
                  Text(
                    'هيتبعت ${AppSettings.formatBytes(state.compressedBytes!)}'
                    '، وفّرت ${Ar.number((state.savedFraction * 100).round())}٪',
                    style: context.texts.bodySmall?.copyWith(
                      color: colors.success,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else
                  Text(
                    state.busy
                        ? 'بنحسب الحجم بعد الضغط…'
                        : 'مش هيصغر أكتر، هيتبعت زي ما هو',
                    style: context.texts.bodySmall
                        ?.copyWith(color: colors.textSecondary),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

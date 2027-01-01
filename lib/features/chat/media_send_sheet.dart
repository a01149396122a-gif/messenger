import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../design/app_motion.dart';

import '../../data/app_settings.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../theme/tokens.dart';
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
    backgroundColor: context.colors.card,
    // الشيت بلغة باقي الشيتات: كارت بحد ذهبي من فوق وزوايا ٢٤ ومقبض.
    scrollBody: false,
    builder: (_) => DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Radii.r24),
        ),
        border: Border(
          top: BorderSide(
            color: context.colors.accentGoldBorder,
            width: context.sizes.borderWidth,
          ),
        ),
      ),
      // Material شفاف جوه الإطار: من غيره ListTile بيحذّر إن خلفيته وموجة
      // اللمس مش باينة (الحد الذهبي فوقه بيحجبهم).
      child: Material(
        type: MaterialType.transparency,
        child: _MediaSendSheet(
          kind: kind,
          progress: progress,
          preferOriginal: preferOriginal,
        ),
      ),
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
            padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u16,
              Space.u16,
              Space.u16,
              Space.u16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: Sizes.sheetHandleWidth,
                    height: Sizes.sheetHandleHeight,
                    decoration: BoxDecoration(
                      color: context.colors.border,
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                  ),
                ),
                SizedBox(height: spacing.md),
                Text(
                  _title,
                  style: context.typography.dialogTitle
                      .copyWith(color: context.colors.textPrimary),
                ),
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
                      minHeight: Sizes.progressBarHeight,
                      color: context.colors.accentGold,
                      backgroundColor: context.colors.onMediaSoft,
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
                        // «بجودتها الأصلية من غير ضغط» كانت بتلف حول عنوان
                        // المفتاح نفسه. السطر ده بيقول النتيجة اللي بتفرق
                        // للمستخدم: ملف أكبر ورفع أطول.
                        ? 'بتتبعت من غير ضغط، فالملف يبقى أكبر والرفع ياخد وقت أطول'
                        // الفيديو كان بياخد نص الصورة: «الصورة أصغر من إنها
                        // تتحسن بالضغط» وهو مش صورة.
                        : (widget.kind == MediaSendKind.image
                            ? 'الصورة أصغر من إنها تتحسن بالضغط'
                            : 'الفيديو أصغر من إنه يتضغط'),
                    style: context.texts.bodySmall,
                  ),
                ),
                SizedBox(height: spacing.sm),
                Row(
                  children: <Widget>[
                    // الإرسال ٧٠٪ والإلغاء ٣٠٪: الاتنين بنفس الارتفاع
                    // (touchTargetMin)، والإلغاء في كبسولة ثانوية محددة — قبل
                    // كده كان نص أخضر عريان جنب زر عريض، فمكانش يبان زرار.
                    Expanded(
                      flex: 7,
                      child: AppFilledButton(
                        onPressed: sendEnabled
                            ? () => Navigator.of(context).pop(
                                  _original
                                      ? MediaSendChoice.original
                                      : MediaSendChoice.compressed,
                                )
                            : null,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(
                            Sizes.touchTargetMin,
                          ),
                          backgroundColor: context.colors.accentGold,
                          foregroundColor: context.colors.onAccentGold,
                          // الزرار معطّل وانت بتضغط/بتستنى الحجم: من غير
                          // الألوان دي Material بيرجّع الزر لألوانه المعطّلة
                          // الافتراضية (شفافة)، فيبقى نص رمادي عايم جنب
                          // «إلغاء» من غير أي شكل زرار.
                          // ٣٨٪ هو ألفا التعطيل القياسي في Material؛ الذهبي
                          // بيفضل باين على الكارت الغامق.
                          disabledBackgroundColor: context.colors.accentGold
                              .withValues(alpha: 0.38), // design-lint: ok (ألفا التعطيل القياسي)
                          disabledForegroundColor: context.colors.onAccentGold
                              .withValues(alpha: 0.7), // design-lint: ok (ألفا التعطيل القياسي)
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(context.radii.md),
                          ),
                        ),
                        child: Text(label),
                      ),
                    ),
                    SizedBox(width: spacing.sm),
                    Expanded(
                      flex: 3,
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(
                            Sizes.touchTargetMin,
                          ),
                          foregroundColor: context.colors.textPrimary,
                          side: BorderSide(color: context.colors.border),
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(context.radii.md),
                          ),
                        ),
                        child: const Text('إلغاء'),
                      ),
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
          width: Sizes.touchTargetMin,
          height: Sizes.touchTargetMin,
          decoration: BoxDecoration(
            color: colors.selectedRowBg,
            borderRadius: BorderRadius.circular(context.radii.md),
          ),
          child: Icon(icon, color: colors.primary),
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
                  // Wrap بدل Row+Flexible: الشريحة كانت بتلزق في آخر الكلمة
                  // (٤dp بتتقرا صفر على ٤١٢dp)، والـFlexible كان بيعصر النص
                  // فيتقصّ عند صندوق الصورة. الـWrap بيدي مسافة حقيقية بين
                  // الاتنين، ولو المساحة ضاقت بينزّل الشريحة سطر لوحدها.
                  Wrap(
                    spacing: spacing.sm,
                    runSpacing: spacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        'هيتبعت ${AppSettings.formatBytes(state.compressedBytes!)}',
                        style: context.texts.bodySmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      // الشارة مستقلة عن جملة الحجم: قبل كده كانت محشورة
                      // في سطر واحد طويل («هيتبعت ٢٨١ ك.ب، وفّرت ٩٤٪»).
                      Container(
                        padding: EdgeInsetsDirectional.symmetric(
                          horizontal: spacing.sm,
                          vertical: Space.u2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.selectedRowBg,
                          borderRadius:
                              BorderRadius.circular(context.radii.pill),
                        ),
                        child: Text(
                          'وفّرت ${Ar.number((state.savedFraction * 100).round())}٪',
                          style: context.texts.bodySmall?.copyWith(
                            color: colors.success,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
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


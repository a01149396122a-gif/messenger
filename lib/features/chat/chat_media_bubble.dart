import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/media_cache.dart';
import '../../data/media_failure.dart';
import '../../design/numerals.dart';
import '../../domain/models/message.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'cached_media_image.dart';

/// فقاعة الصورة.
///
/// ودجت عرض بس: المقاس بييجي من [chatImageBox] والملف من [path]، والفتح
/// بيطلع للشات كـ[onTap]. حالات الملف نفسه (مش متنزّل / بيتنزّل /
/// اتنزّل / فشل) بتاعة [CachedMediaImage] — الفقاعة بتوصّلها الـplaceholder
/// والـerrorWidget وبس.
///
/// الصندوق محجوز من الميتاداتا، فالصورة ما بتزقّش اللي تحتها لما تتحمّل
/// (كانت 35px فاضية وبعدين قفزة ~1100px على شات طويل).
class ChatImageBubble extends StatelessWidget {
  const ChatImageBubble({
    super.key,
    this.onError,
    this.onLoaded,
    required this.path,
    required this.width,
    required this.height,
    required this.fit,
    required this.alwaysLoad,
    required this.onTap,
    this.overlay,
    this.onRetry,
    this.retryToken = 0,
  });

  /// إعادة محاولة تحميل الصورة (دوس على الفقاعة المكسورة).
  ///
  /// `retryToken` هو اللي بيعمل الشغل: بيتحط في `key` بتاع
  /// `CachedMediaImage`، فقيمة جديدة = widget جديد = تحميل جديد. من غيره
  /// إعادة البناء بترجع نفس الـState ونفس الخطأ المخزّن.
  final VoidCallback? onRetry;
  final int retryToken;

  /// الفقاعة المكسورة: **قابلة للدوس = إعادة محاولة حقيقية** لو الفشل
  /// عابر (شبكة/مجهول). للفشل الدايم (مش موجود/ممنوع/الجلسة خلصت) الدوس
  /// مش هيفيد، فبنسيبه مش قابل للدوس — والنص نفسه هو اللي بيقول السبب.
  Widget _retryableBroken({
    required String? reason,
    required double width,
    required double height,
  }) {
    final ChatMediaBroken broken = ChatMediaBroken(
      width: width,
      height: height,
      label: _brokenLabel(reason),
    );
    final VoidCallback? retry = onRetry;
    if (retry == null) return broken;
    if (!mediaFailureRetryable(classifyMediaFailure(reason))) return broken;
    return Semantics(
      button: true,
      label: 'إعادة محاولة تحميل الصورة',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: retry,
        child: broken,
      ),
    );
  }

  /// بيتنادى لما الصورة تفشل في التحميل أو الفك.
  /// الشات بيستخدمه عشان يعلّم الرسالة كفشل بدل ما يعرض ✓ كاذبة.
  final void Function(String? reason)? onError;

  /// بيتنادى لما أول فريم يترسم — بعد فشل اتصلّح أو صورة اتحمّلت.
  /// الشات بيشيل بيه علامة الفشل من على التك.
  final VoidCallback? onLoaded;

  /// مسار الملف في التخزين.
  final String path;

  /// عرض الصندوق (من [chatImageBox]).
  final double width;

  /// ارتفاع الصندوق، أو null لما الميتاداتا ناقصة (الصورة تاخد نسبتها).
  final double? height;

  final BoxFit fit;

  /// صورتك انت: الملف موجود على جهازك أصلًا، فمفيش داعي تسأل «نزّل».
  final bool alwaysLoad;

  /// الوقت والتكات اللي بتترسم فوق الصورة (صور لوحدها من غير نص).
  final Widget? overlay;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final double skeletonWidth = width;
    final double skeletonHeight = height ?? width;
    if (height == null) {
      // ميتاداتا ناقصة: بنسيب الصورة تاخد مقاسها الحقيقي (بسقف 262) بدل ما
      // نحشرها في صندوق 4:3 وتسيب فراغ حواليها — مربعة 64×64 كانت بتترسم
      // 196 جوه صندوق 262.
      return ClipRRect(
        borderRadius: BorderRadius.circular(Corners.medium),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: ChatMediaMetrics.maxWidth,
          ),
          child: Stack(
            children: <Widget>[
              // مفيش خلفية دايمة ورا الصورة: الـplaceholder بيفضل ظاهر
              // لحد أول فريم (frameBuilder في CachedMediaImage) وبعدها
              // بيختفي — فمفيش مستطيل لون ورا PNG شفافة ولا overdraw.
              CachedMediaImage(
                // مفتاح بيعتمد على عدّاد المحاولة: قيمة جديدة = State جديد
                // = تحميل جديد (من غيره الدوس على «حاول تاني» مش بيعمل حاجة).
                key: ValueKey<String>('media-$retryToken-$path'),
                path: path,
                alwaysLoad: alwaysLoad,
                // مفيش ارتفاع محجوز هنا، والصورة بتاخد عرضها الأصلي بسقف
                // الـConstrainedBox اللي تحت. من غير السقف ده للفك صورة
                // ١٢ ميجابكسل بتتفك كاملة (~٤٨ ميجا) عشان تتعرض في ٢٦٢dp.
                decodeWidth: ChatMediaMetrics.maxWidth,
                fit: BoxFit.contain,
                onTap: onTap,
                onFirstFrame: onLoaded,
                placeholder: const _MediaSkeleton(width: 200, height: 150),
                errorWidget: const ChatMediaBroken(width: 120, height: 90),
                errorBuilder: (BuildContext ctx, String? reason) {
                  onError?.call(reason);
                  return _retryableBroken(
                    reason: reason,
                    width: 120,
                    height: 90,
                  );
                },
              ),
              if (overlay != null) ...<Widget>[
                PositionedDirectional(
                  start: 0,
                  end: 0,
                  bottom: 0,
                  child: IgnorePointer(child: _photoScrim(context)),
                ),
                PositionedDirectional(
                  end: Space.u8,
                  bottom: Space.u6,
                  child: IgnorePointer(child: overlay),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(Corners.medium),
      child: Stack(
        children: <Widget>[
          // نفس السبب: الـplaceholder بيفضل لحد أول فريم، من غير طبقة
          // لون دايمة تحت الصورة.
          CachedMediaImage(
            key: ValueKey<String>('media-$retryToken-$path'),
            path: path,
            alwaysLoad: alwaysLoad,
            width: width,
            height: height,
            fit: fit,
            onTap: onTap,
            onFirstFrame: onLoaded,
            placeholder: _MediaSkeleton(
              width: skeletonWidth,
              height: skeletonHeight,
            ),
            errorWidget: ChatMediaBroken(
              width: skeletonWidth,
              height: skeletonHeight,
            ),
            errorBuilder: (BuildContext ctx, String? reason) {
              onError?.call(reason);
              return _retryableBroken(
                reason: reason,
                width: skeletonWidth,
                height: skeletonHeight,
              );
            },
          ),
          if (overlay != null) ...<Widget>[
            PositionedDirectional(
              start: 0,
              end: 0,
              bottom: 0,
              child: IgnorePointer(child: _photoScrim(context)),
            ),
            PositionedDirectional(
              end: Space.u8,
              bottom: Space.u6,
              child: IgnorePointer(child: overlay),
            ),
          ],
        ],
      ),
    );
  }
}

/// ارتفاع جراديينت آخر الصورة (وقت الرسالة بيقعد فوقه).
const double _photoScrimHeight = 56;

/// جراديينت آخر الصورة اللي وقت الرسالة بيقعد فوقه.
///
/// واتساب بتحط الوقت جوه الصورة على تلاشي غامق، مش في كبسولة. الطبقة دي
/// بتخلّي الوقت مقروء على أي صورة (صورة فاتحة كانت بتخفّي الوقت).
Widget _photoScrim(BuildContext context) => DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            context.p.scrim.withValues(alpha: 0),
            context.p.scrim.withValues(alpha: Opacities.a35),
            context.p.scrim.withValues(alpha: Opacities.a78),
          ],
        ),
      ),
      child: const SizedBox(height: _photoScrimHeight),
    );

/// فقاعة الملف: أيقونة، اسم الملف، وحجمه. الفتح نفسه مسؤولية الشات.
class ChatFileBubble extends StatelessWidget {
  const ChatFileBubble({
    super.key,
    required this.name,
    required this.sizeLabel,
    required this.mine,
    required this.onTap,
    this.meta,
    this.path,
  });

  final String name;
  final String sizeLabel;

  /// مسار الملف في التخزين. لو الحجم مش متسجّل في ميتاداتا الرسالة،
  /// بنقراه من الملف نفسه بدل ما السطر يفضل فاضي.
  final String? path;
  final bool mine;

  /// الوقت والتكات. لو جت، بتقعد في آخر الصف على نفس سطر الاسم والحجم —
  /// زي واتساب — بدل سطر لوحدها تحت الفقاعة.
  final Widget? meta;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppChatColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.insert_drive_file_outlined,
            size: 26, // design-lint: ok (نقل حرفي لمقاس أيقونة الملف من الشات)
            color: mine ? c.quoteOutBar : c.quoteInBar,
          ),
          const SizedBox(width: Space.u8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14, // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
                    fontWeight: FontWeight.w600,
                    color: mine ? c.outgoingText : c.incomingText,
                  ),
                ),
                // الحجم والوقت على سطر واحد تحت الاسم — زي واتساب —
                // بدل ما الوقت ياخد سطر لوحده تحت الفقاعة.
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _FileSizeLabel(
                      sizeLabel: sizeLabel,
                      path: path,
                      color: mine ? c.outgoingTime : c.incomingTime,
                    ),
                    if (meta != null) ...<Widget>[
                      const SizedBox(width: Space.u8),
                      meta!,
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// هيكل تحميل الميديا: بلوك بلون الهيكل + مؤشر واضح.
///
/// السبينر الافتراضي بياخد لون العلامة (أخضر غامق) على فقاعة خضرا، فكان
/// الصندوق بيبان **فاضي تمامًا** وهو فعليًا بيحمّل.
/// لون الهيكل: لون الهيكل العام قريب جدًا من لون الفقاعة، فالمربع كان
/// بيبان «لون واحد فاضي» ثانية ونص قبل ما الصورة تظهر. بنخلط لون النص
/// الشفاف على سطح الفقاعة عشان الفرق يبان في أي باليت وأي وضع.
Color _skeletonColor(BuildContext context) => Color.alphaBlend(
      context.colors.textSecondary.withValues(alpha: Opacities.a16),
      context.colors.skeletonBase,
    );

class _MediaSkeleton extends StatelessWidget {
  const _MediaSkeleton({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final Color base = _skeletonColor(context);
    return Container(
      width: width,
      height: height,
      color: base,
      alignment: Alignment.center,
      child: SizedBox(
        width: Space.u24,
        height: Space.u24,
        child: CircularProgressIndicator(
          strokeWidth: 2, // design-lint: ok (نقل حرفي لسُمك مؤشر الهيكل من الشات)
          color: context.colors.textSecondary,
        ),
      ),
    );
  }
}

/// ميديا مش موجودة: أيقونة بلون واضح على أي خلفية، مش الأيقونة الغامقة
/// الافتراضية اللي كانت بتختفي على الفقاعة.
class ChatMediaBroken extends StatelessWidget {
  const ChatMediaBroken({
    super.key,
    required this.width,
    required this.height,
    this.label,
  });

  final double width;
  final double height;

  /// نص السبب تحت الأيقونة. null = أيقونة بس (فشل عابر بيتعاد لوحده).
  ///
  /// بيتحط للفشل اللي مش هيتغير بالدوس تاني — أهمه «الملف مش موجود»،
  /// بدل ما المستخدم يشوف مربع مكسور ويحاول للأبد.
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      color: context.colors.skeletonBase,
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.broken_image_outlined,
            size: Sizes.iconXl,
            color: context.colors.textSecondary,
          ),
          if (label != null) ...<Widget>[
            const SizedBox(height: Space.u4),
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: Space.u8,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label!,
                  textAlign: TextAlign.center,
                  style: context.typography.caption
                      .copyWith(color: context.colors.textSecondary),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// نص سبب الفشل اللي بيتعرض في الفقاعة: للفشل الدايم بس.
///
/// الفشل العابر (شبكة/مجهول) بيسيب الأيقونة من غير نص: النص الثابت هناك
/// («حاول تاني») بيوعد بمحاولة المستخدم مش محتاج يعملها — الصورة بتعيد
/// لوحدها لما الشبكة ترجع.
String? _brokenLabel(String? reason) {
  final MediaFailureKind kind = classifyMediaFailure(reason);
  if (mediaFailureRetryable(kind)) return null;
  return mediaFailureLabel(kind);
}

/// مقاس فقاعة الصورة + طريقة الرسم.
///
/// - العرض = عرض الصورة الفعلي بسقف 262 (فقاعة 262 لجواها صورة 220 كانت
///   بتسيب شريط فاضي 42px على الجنب).
/// - الارتفاع من نسبة الصورة: العرض ÷ النسبة. صورة 1400×500 على 262
///   تطلع 94px، مش 165 مقصوصة.
/// - القص مسموح في حالة واحدة: صورة طويلة تعدّي سقف 320 — دي بتتقص
///   عند 320 بـcover.
/// - ميتاداتا ناقصة (رسالة قديمة): من غير ارتفاع محجوز وcontain — بنعرض
///   الصورة كاملة بنسبتها بدل ما نقصّها وإحنا مش عارفينها.
/// رقم من الميتاداتا مهما كان نوعه (رقم أو نص رقمي)، أو null لو مش رقم.
double? _metadataNumber(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

({double width, double? height, BoxFit fit}) chatImageBox(ChatMessage message) {
  const maxWidth = ChatMediaMetrics.maxWidth;
  const maxHeight = ChatMediaMetrics.maxHeight;
  // قراءة آمنة: رسالة قديمة ممكن يكون العرض/الارتفاع فيها String مش رقم،
  // و`as num?` عليها بيرمي TypeError ويقفل الشات.
  final w = _metadataNumber(message.metadata?['width']);
  final h = _metadataNumber(message.metadata?['height']);
  final known = w != null &&
      h != null &&
      w.isFinite &&
      h.isFinite &&
      w > 0 &&
      h > 0;

  if (!known) {
    // ميتاداتا ناقصة (رسالة قديمة): من غير ارتفاع محجوز. الصندوق بيسيب
    // الصورة تاخد نسبتها الحقيقية بدل ما نحشرها في 4:3 وتسيب فراغ
    // حواليها (مربعة 64×64 كانت بتترسم 196 جوه صندوق 262).
    return (width: maxWidth, height: null, fit: BoxFit.contain);
  }
  // بدون حد أدنى كبير: صورة 64×64 بتترسم 64 والفقاعة بتحضنها.
  final boxWidth = w.clamp(ChatMediaMetrics.minSide, maxWidth);
  // القرار على النسبة قبل أي clamp: صورة نسبتها بتوصل للسقف بالظبط
  // (320) بتفضل contain (الكود بيقارن بـ`>`)، واللي تعدّيه بس هو اللي
  // بيتقص بـcover.
  final ratioHeight = boxWidth * (h / w);
  if (ratioHeight > maxHeight) {
    return (width: boxWidth, height: maxHeight, fit: BoxFit.cover);
  }
  // حد أدنى للارتفاع: صورة عريضة جدًا (10000×50) كانت بتطلع ~1.3px —
  // مستحيل تتلمس. مع contain بتبان كاملة جوه الصندوق ده.
  return (
    width: boxWidth,
    height: ratioHeight.clamp(ChatMediaMetrics.minSide, maxHeight),
    fit: BoxFit.contain,
  );
}


/// حجم الملف. الميتاداتا هي المصدر الأول؛ لو مش موجودة (رسالة قديمة أو
/// راوتر مابعتش الحجم) بنقرا حجم الملف من الكاش بدل ما السطر يفضل فاضي.
class _FileSizeLabel extends StatefulWidget {
  const _FileSizeLabel({
    required this.sizeLabel,
    required this.path,
    required this.color,
  });

  final String sizeLabel;
  final String? path;
  final Color color;

  @override
  State<_FileSizeLabel> createState() => _FileSizeLabelState();
}

class _FileSizeLabelState extends State<_FileSizeLabel> {
  /// المقاس اللي اتقري. بيتقرا مرة واحدة لكل مسار بدل ما الـbuild يبني
  /// `FutureBuilder` جديد كل إعادة بناء (وكان جواه `FutureBuilder` تاني).
  int? _bytes;
  String? _readPath;

  static String format(int bytes) {
    if (bytes < 1024) return '${Ar.number(bytes)} بايت';
    if (bytes < 1024 * 1024) {
      return '${Ar.digits((bytes / 1024).toStringAsFixed(0))} ك.ب';
    }
    return '${Ar.digits((bytes / (1024 * 1024)).toStringAsFixed(1))} م.ب';
  }

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  @override
  void didUpdateWidget(_FileSizeLabel old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) {
      _bytes = null;
      _readPath = null;
      unawaited(_read());
    }
  }

  /// قراءة المقاس مرة واحدة: من الكاش (أو القرص لو مش موجود)، بعدها الرقم
  /// محفوظ في الحالة. أي إعادة بناء بتعيد رسم النص بس.
  Future<void> _read() async {
    final String? p = widget.path;
    if (widget.sizeLabel.isNotEmpty || p == null || p.isEmpty) return;
    if (_readPath == p) return;
    _readPath = p;
    try {
      final File? f = await MediaCache.instance.lookup(p);
      if (f == null) return;
      final int n = await f.length();
      if (!mounted || widget.path != p) return;
      setState(() => _bytes = n);
    } catch (_) {
      // ملف اتشال في النص: السطر بيفضل مخفي زي قبل كده.
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = digitText(TextStyle(
      fontSize: 11, // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
      color: widget.color,
    ));
    if (widget.sizeLabel.isNotEmpty) {
      return Text(widget.sizeLabel, style: style);
    }
    final int? bytes = _bytes;
    if (bytes == null || bytes <= 0) return const SizedBox.shrink();
    return Text(_FileSizeLabelState.format(bytes), style: style);
  }
}

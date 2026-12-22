import 'package:flutter/material.dart';

import '../../data/models/message.dart';
import '../../theme/chat_colors.dart';
import '../../theme/design_tokens.dart';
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
    required this.path,
    required this.width,
    required this.height,
    required this.fit,
    required this.alwaysLoad,
    required this.onTap,
  });

  /// مسار الملف في التخزين.
  final String path;

  /// عرض الصندوق (من [chatImageBox]).
  final double width;

  /// ارتفاع الصندوق، أو null لما الميتاداتا ناقصة (الصورة تاخد نسبتها).
  final double? height;

  final BoxFit fit;

  /// صورتك انت: الملف موجود على جهازك أصلًا، فمفيش داعي تسأل «نزّل».
  final bool alwaysLoad;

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
        borderRadius: BorderRadius.circular(Radii.r10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: ChatMediaMetrics.maxWidth,
          ),
          child: Stack(
            children: <Widget>[
              // الهيكل ورا الصورة: الـplaceholder بيختفي أول ما اللينك
              // يوصل، وImage.network بيرسم فاضي لحد أول فريم — فالمربع
              // كان بيفضل لون واحد ٢ ثانية.
              const Positioned.fill(child: _MediaBackdrop()),
              CachedMediaImage(
                path: path,
                alwaysLoad: alwaysLoad,
                fit: BoxFit.contain,
                onTap: onTap,
                placeholder: const _MediaSkeleton(width: 200, height: 150),
                errorWidget: const ChatMediaBroken(width: 120, height: 90),
              ),
            ],
          ),
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.r10),
      child: Stack(
        children: <Widget>[
          // نفس السبب: الهيكل بيفضل تحت الصورة لحد ما أول فريم يترسم،
          // فمفيش لحظة «مربع فاضي» بين اللينك والرسم.
          const Positioned.fill(child: _MediaBackdrop()),
          CachedMediaImage(
            path: path,
            alwaysLoad: alwaysLoad,
            width: width,
            height: height,
            fit: fit,
            onTap: onTap,
            placeholder: _MediaSkeleton(
              width: skeletonWidth,
              height: skeletonHeight,
            ),
            errorWidget: ChatMediaBroken(
              width: skeletonWidth,
              height: skeletonHeight,
            ),
          ),
        ],
      ),
    );
  }
}

/// فقاعة الملف: أيقونة، اسم الملف، وحجمه. الفتح نفسه مسؤولية الشات.
class ChatFileBubble extends StatelessWidget {
  const ChatFileBubble({
    super.key,
    required this.name,
    required this.sizeLabel,
    required this.mine,
    required this.onTap,
  });

  final String name;
  final String sizeLabel;
  final bool mine;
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
                Text(
                  sizeLabel,
                  style: TextStyle(
                    fontSize: 11, // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
                    color: mine ? c.outgoingTime : c.incomingTime,
                  ),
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

/// خلفية ساكنة ورا الصورة: بتملا المربع بلون الهيكل من غير أي أنيميشن.
///
/// قبل كده كان الهيكل المتحرك (اللي فيه CircularProgressIndicator) هو اللي
/// قاعد تحت الصورة طول الوقت، فالسبينر بيفضل في الشجرة وبيعيد الرسم بلا
/// نهاية لكل فقاعة صورة ظاهرة — وكمان بيبان من ورا أي PNG/WebP شفافة.
class _MediaBackdrop extends StatelessWidget {
  const _MediaBackdrop();

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: _skeletonColor(context));
}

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
  });

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      color: context.colors.skeletonBase,
      alignment: Alignment.center,
      child: Icon(
        Icons.broken_image_outlined,
        size: Sizes.iconXl,
        color: context.colors.textSecondary,
      ),
    );
  }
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

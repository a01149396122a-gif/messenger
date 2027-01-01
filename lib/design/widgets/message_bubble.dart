import 'package:flutter/material.dart';

import '../../features/chat/mention_text.dart';
import '../../theme/chat_colors.dart';
import '../../theme/design_tokens.dart';

/// حالة وصول الرسالة: بترسم علامة الصح جوه الفقاعة.
enum MessageStatus { sending, sent, delivered, read, failed }

/// نوع المرفق اللي جوه الفقاعة.
enum MessageAttachmentKind { image, voice, file }

/// مرفق جوه فقاعة الرسالة: صورة أو فويس أو ملف.
@immutable
class MessageAttachment {
  const MessageAttachment({
    required this.kind,
    this.image,
    this.fileName,
    this.fileSizeLabel,
    this.durationLabel,
    this.progress,
  });

  final MessageAttachmentKind kind;

  /// الصورة المصغّرة (لو النوع صورة).
  final ImageProvider? image;

  /// اسم الملف (لو النوع ملف).
  final String? fileName;

  /// حجم الملف مقروء، زي «2.4 MB».
  final String? fileSizeLabel;

  /// مدة الفويس مقروءة، زي «0:12».
  final String? durationLabel;

  /// نسبة التحميل من 0 لـ1؛ null يعني مكتمل أو مش بيتحمّل.
  final double? progress;
}

/// رد مقتبس جوه الفقاعة.
@immutable
class MessageQuote {
  const MessageQuote({required this.sender, required this.text});

  final String sender;
  final String text;
}

/// فقاعة الرسالة: الشكل الواحد لكل رسالة في التطبيق.
///
/// بتشتغل في الوضعين، في RTL، وبتكبر مع تكبير الخط: الارتفاع مش مثبّت،
/// والعرض بس هو اللي محدود بنسبة [Sizes.messageMaxWidthFraction].
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    this.text,
    this.isOutgoing = false,
    this.time,
    this.status,
    this.attachment,
    this.quote,
    this.senderName,
    this.showTail = true,
    this.maxWidthFraction = Sizes.messageMaxWidthFraction,
    this.onTap,
    this.onLongPress,
  });

  final String? text;

  /// رسالة أنا باعثها (يمين في LTR، شمال في RTL).
  final bool isOutgoing;

  /// الوقت اللي بيتكتب تحت الرسالة.
  final String? time;

  /// حالة التوصيل؛ null يعني من غير علامة صح.
  final MessageStatus? status;

  final MessageAttachment? attachment;
  final MessageQuote? quote;

  /// اسم المرسل في الجروب (للمستلمة بس).
  final String? senderName;

  /// ذيل الفقاعة (الطرف اللي ناحية المرسل).
  final bool showTail;

  final double maxWidthFraction;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// ارتفاع عمود الصوت: كل عمود ارتفاعه من سلّم المسافات.
  static const List<double> _waveHeights = <double>[
    Space.u8,
    Space.u14,
    Space.u10,
    Space.u18,
    Space.u12,
    Space.u20,
    Space.u8,
    Space.u16,
    Space.u10,
    Space.u14,
    Space.u8,
  ];

  @override
  Widget build(BuildContext context) {
    final chat = AppChatColors.of(context);
    final tokens = context.colors;
    final typography = context.typography;
    final radii = context.radii;

    final background = isOutgoing ? chat.outgoingBubble : chat.incomingBubble;
    final foreground = isOutgoing ? chat.outgoingText : chat.incomingText;
    final metaColor = isOutgoing ? chat.outgoingTime : chat.incomingTime;

    // الذيل في الزاوية اللي ناحية المرسل (نفس زوايا شاشة المحادثة):
    // الصادرة ذيلها topEnd، والواردة ذيلها topStart.
    final bubbleRadius = BorderRadiusDirectional.only(
      topStart: Radius.circular(
        isOutgoing || !showTail ? radii.bubble : radii.bubbleTail,
      ),
      topEnd: Radius.circular(
        isOutgoing && showTail ? radii.bubbleTail : radii.bubble,
      ),
      bottomStart: Radius.circular(radii.bubble),
      bottomEnd: Radius.circular(radii.bubble),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;

        final content = Container(
          decoration: BoxDecoration(
            color: background,
            borderRadius: bubbleRadius,
            // فقاعات الشات بدون ظل: واتساب بيفصل باللون بس.
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: Space.u12,
            vertical: Space.u10,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (senderName != null && !isOutgoing)
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: Space.u2),
                  child: Text(
                    senderName!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: typography.meta.copyWith(
                      color: chat.groupSenderColors.isEmpty
                          ? chat.secondaryText
                          : chat.groupSenderColors.first,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (quote != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: Space.u6),
                  child: _Quote(
                    quote: quote!,
                    isOutgoing: isOutgoing,
                  ),
                ),
              if (attachment != null)
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    bottom: text == null ? Space.u0 : Space.u6,
                  ),
                  child: _Attachment(
                    attachment: attachment!,
                    isOutgoing: isOutgoing,
                    metaColor: metaColor,
                  ),
                ),
              if (text != null && text!.isNotEmpty)
                // المنشن (@username) بيتعرض بوزن أعلى، والنص نفسه ما بيتغيرش.
                // الرسايل اللي مفيهاش @ بتترسم زي ما هي بالظبط.
                if (text!.contains('@'))
                  Text.rich(
                    TextSpan(
                      children: mentionSpans(
                        text!,
                        base: context.chatMessageText.copyWith(color: foreground),
                        mention: context.chatMessageText.copyWith(
                          color: foreground,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  )
                else
                  Text(
                    text!,
                    style: context.chatMessageText.copyWith(color: foreground),
                  ),
              if (time != null || status != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: Space.u2),
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: _MetaLine(
                      time: time,
                      status: status,
                      color: metaColor,
                      failureColor: tokens.danger,
                    ),
                  ),
                ),
            ],
          ),
        );

        final sized = ConstrainedBox(
          constraints: BoxConstraints(maxWidth: available * maxWidthFraction),
          child: content,
        );

        final aligned = Align(
          alignment: isOutgoing
              ? AlignmentDirectional.centerEnd
              : AlignmentDirectional.centerStart,
          child: sized,
        );

        if (onTap == null && onLongPress == null) return aligned;

        return InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          customBorder: RoundedRectangleBorder(borderRadius: bubbleRadius),
          child: aligned,
        );
      },
    );
  }
}

/// سطر الوقت وعلامة الحالة.
class _MetaLine extends StatelessWidget {
  const _MetaLine({
    required this.time,
    required this.status,
    required this.color,
    required this.failureColor,
  });

  final String? time;
  final MessageStatus? status;
  final Color color;
  final Color failureColor;

  @override
  Widget build(BuildContext context) {
    final chat = AppChatColors.of(context);

    final statusColor = switch (status) {
      MessageStatus.sent => chat.statusSent,
      MessageStatus.delivered => chat.statusDelivered,
      MessageStatus.read => chat.statusRead,
      MessageStatus.failed => failureColor,
      MessageStatus.sending || null => color,
    };

    final icon = switch (status) {
      MessageStatus.sent => Icons.check_rounded,
      MessageStatus.delivered || MessageStatus.read => Icons.done_all_rounded,
      MessageStatus.failed => Icons.error_outline_rounded,
      MessageStatus.sending => Icons.schedule_rounded,
      null => null,
    };

    // علامة الصح جوه الفقاعة أصغر من سطر الوقت؛ الساعة والخطأ أكبر شوية.
    final iconSize = status == MessageStatus.sending || status == MessageStatus.failed
        ? Sizes.tickIconState
        : Sizes.tickIconInline;

    final label = switch (status) {
      MessageStatus.sent => 'اتبعتت',
      MessageStatus.delivered => 'وصلت',
      MessageStatus.read => 'اتقرأت',
      MessageStatus.failed => 'فشلت',
      MessageStatus.sending => 'بتتبعت',
      null => null,
    };

    return Semantics(
      label: <String?>[time, label].whereType<String>().join('، '),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (time != null)
            Text(
              time!,
              style: context.chatMetaText.copyWith(
                color: color,
                fontFeatures: const <FontFeature>[ChatTypography.tabular],
              ),
            ),
          if (icon != null) ...<Widget>[
            const SizedBox(width: Space.u4),
            Icon(icon, size: iconSize, color: statusColor),
          ],
        ],
      ),
    );
  }
}

/// الرد المقتبس.
class _Quote extends StatelessWidget {
  const _Quote({required this.quote, required this.isOutgoing});

  final MessageQuote quote;
  final bool isOutgoing;

  @override
  Widget build(BuildContext context) {
    final chat = AppChatColors.of(context);
    final typography = context.typography;

    final background = isOutgoing ? chat.quoteOutBg : chat.quoteInBg;
    final bar = isOutgoing ? chat.quoteOutBar : chat.quoteInBar;
    final sender = isOutgoing ? chat.quoteOutSender : chat.quoteInSender;
    final body = isOutgoing ? chat.quoteOutBody : chat.quoteInBody;

    return Container(
      padding: const EdgeInsetsDirectional.only(
        top: Space.u6,
        bottom: Space.u6,
        start: Space.u8,
        end: Space.u8,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadiusDirectional.circular(Radii.r8),
        border: BorderDirectional(
          start: BorderSide(color: bar, width: Sizes.borderWidth),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            quote.sender,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: typography.badge.copyWith(
              color: sender,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            quote.text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: typography.caption.copyWith(color: body),
          ),
        ],
      ),
    );
  }
}

/// مرفق الفقاعة: صورة أو فويس أو ملف.
class _Attachment extends StatelessWidget {
  const _Attachment({
    required this.attachment,
    required this.isOutgoing,
    required this.metaColor,
  });

  final MessageAttachment attachment;
  final bool isOutgoing;
  final Color metaColor;

  @override
  Widget build(BuildContext context) {
    final chat = AppChatColors.of(context);
    final tokens = context.colors;

    final foreground = isOutgoing ? chat.outgoingText : chat.incomingText;

    switch (attachment.kind) {
      case MessageAttachmentKind.image:
        return ClipRRect(
          borderRadius: BorderRadiusDirectional.circular(Radii.r12),
          child: attachment.image == null
              ? Container(
                  width: Space.u140 + Space.u40,
                  height: Space.u140,
                  color: tokens.skeletonBase,
                  alignment: AlignmentDirectional.center,
                  child: Icon(
                    Icons.image_outlined,
                    semanticLabel: 'صورة',
                    size: Sizes.iconXl,
                    color: tokens.textSecondary,
                  ),
                )
              : Image(
                  image: attachment.image!,
                  semanticLabel: 'صورة',
                  width: Space.u140 + Space.u40,
                  height: Space.u140,
                  fit: BoxFit.cover,
                ),
        );
      case MessageAttachmentKind.voice:
        return _Voice(attachment: attachment, color: foreground);
      case MessageAttachmentKind.file:
        return _File(
          attachment: attachment,
          foreground: foreground,
          metaColor: metaColor,
        );
    }
  }
}

/// مشغّل الفويس: دايرة تشغيل + موجة + المدة.
class _Voice extends StatelessWidget {
  const _Voice({required this.attachment, required this.color});

  final MessageAttachment attachment;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final chat = AppChatColors.of(context);
    final progress = attachment.progress;

    return Semantics(
      label: 'رسالة صوتية${attachment.durationLabel == null ? '' : '، ${attachment.durationLabel}'}',
      button: true,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: Sizes.avatarSm,
            height: Sizes.avatarSm,
            decoration: BoxDecoration(
              color: chat.reactionBg,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.play_arrow, size: Sizes.iconMd, color: color),
          ),
          const SizedBox(width: Space.u8),
          SizedBox(
            width: Space.u88,
            height: Space.u24,
            child: Stack(
              alignment: AlignmentDirectional.centerStart,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (final height in MessageBubble._waveHeights)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: Space.u2),
                        child: Container(
                          width: Space.u2,
                          height: height,
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius:
                                BorderRadiusDirectional.circular(Radii.r1_5),
                          ),
                        ),
                      ),
                  ],
                ),
                if (progress != null)
                  FractionallySizedBox(
                    widthFactor: progress.clamp(0, 1),
                    child: Container(
                      height: Space.u2,
                      color: color,
                    ),
                  ),
              ],
            ),
          ),
          if (attachment.durationLabel != null) ...<Widget>[
            const SizedBox(width: Space.u8),
            Text(
              attachment.durationLabel!,
              style: context.chatMetaText.copyWith(
                color: color,
                fontFeatures: const <FontFeature>[ChatTypography.tabular],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// مرفق ملف: أيقونة + الاسم + الحجم.
class _File extends StatelessWidget {
  const _File({
    required this.attachment,
    required this.foreground,
    required this.metaColor,
  });

  final MessageAttachment attachment;
  final Color foreground;
  final Color metaColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;
    final typography = context.typography;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: Sizes.avatarSm,
          height: Sizes.avatarSm,
          decoration: BoxDecoration(
            color: tokens.card,
            borderRadius: BorderRadiusDirectional.circular(Radii.r8),
          ),
          child: Icon(
            Icons.insert_drive_file_outlined,
            size: Sizes.iconMd,
            color: tokens.primary,
          ),
        ),
        const SizedBox(width: Space.u8),
        SizedBox(
          width: Space.u140,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                attachment.fileName ?? 'ملف',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: typography.meta.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (attachment.fileSizeLabel != null)
                Text(
                  attachment.fileSizeLabel!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: typography.badge.copyWith(color: metaColor),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

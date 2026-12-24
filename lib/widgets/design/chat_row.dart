import 'package:flutter/material.dart';

import '../../theme/chat_colors.dart';
import '../../theme/design_tokens.dart';
import 'message_bubble.dart' show MessageStatus;
import '../../design/numerals.dart';

/// صف المحادثة في قايمة الشاتات.
///
/// الارتفاع 72 والافاتار 52، والاسم 16 semi-bold، وآخر رسالة سطر واحد 14،
/// والوقت 11.5. الارتفاع بيزيد لو المستخدم كبّر الخط، فمفيش قص.
class ChatRow extends StatelessWidget {
  const ChatRow({
    super.key,
    required this.name,
    required this.preview,
    this.time,
    this.unreadCount = 0,
    this.status,
    this.avatar,
    this.initials,
    this.isMuted = false,
    this.isPinned = false,
    this.selected = false,
    this.onTap,
    this.onLongPress,
  });

  /// اسم المحادثة.
  final String name;

  /// آخر رسالة (سطر واحد).
  final String preview;

  /// وقت آخر رسالة.
  final String? time;

  /// عدد الرسايل اللي لسه مقروءتش؛ صفر يعني من غير شارة.
  final int unreadCount;

  /// علامة القراءة لآخر رسالة بعتها أنا.
  final MessageStatus? status;

  /// صورة المحادثة؛ لو null بنرسم الحروف الأولى.
  final ImageProvider? avatar;

  /// الحروف الأولى لما مفيش صورة.
  final String? initials;

  /// محادثة مكتومة: الشارة بلون هادي.
  final bool isMuted;

  /// مثبّتة: أيقونة دبوس صغيرة جانب الوقت.
  final bool isPinned;

  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;
    final typography = context.typography;

    final background = selected ? tokens.card : tokens.surface;

    return Material(
      color: background,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          // المواصفة: صف بارتفاع listTileMinHeight (76) وحشوة lg/u10.
          constraints: const BoxConstraints(minHeight: Sizes.listTileMinHeight),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: Space.u16,
            vertical: Space.u10,
          ),
          child: Row(
            children: <Widget>[
              _Avatar(avatar: avatar, initials: initials, name: name),
              // شارة غير المقروء جنب الأفاتار (بداية الصف في RTL) — مش تحت
              // الوقت على الطرف التاني.
              if (unreadCount > 0) ...<Widget>[
                const SizedBox(width: Space.u8),
                _UnreadBadge(count: unreadCount, muted: isMuted),
              ],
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
                      style: context.chatMessageText.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: Space.u2),
                    Row(
                      children: <Widget>[
                        if (status != null) ...<Widget>[
                          _ReadMark(status: status!),
                          const SizedBox(width: Space.u4),
                        ],
                        Expanded(
                          child: Text(
                            preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: typography.subtitle.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.u8),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (isPinned) ...<Widget>[
                        Icon(
                          Icons.push_pin_outlined,
                          size: Sizes.iconXs,
                          color: tokens.textDisabled,
                        ),
                        const SizedBox(width: Space.u2),
                      ],
                      if (time != null)
                        Text(
                          time!,
                          style: context.chatMetaText.copyWith(
                            color: unreadCount > 0
                                ? tokens.primary
                                : tokens.textSecondary,
                            fontFeatures: const <FontFeature>[
                              ChatTypography.tabular,
                            ],
                          ),
                        ),
                    ],
                  ),
                  // المسافة دي بتفضل عشان الصف ما يتحركش لما الشارة تختفي.
                  const SizedBox(height: Sizes.unreadBadgeMin),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// افاتار المحادثة: صورة أو حروف أولى على دايرة.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.avatar, required this.initials, required this.name});

  final ImageProvider? avatar;
  final String? initials;
  final String name;

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;
    final typography = context.typography;

    final letters = (initials ?? name).trim();
    final label = letters.isEmpty ? '?' : letters.substring(0, 1);

    return Semantics(
      label: 'صورة $name',
      image: true,
      excludeSemantics: true,
      child: ClipOval(
        child: SizedBox(
          width: Sizes.avatarMd,
          height: Sizes.avatarMd,
          child: avatar == null
              ? Container(
                  color: tokens.card,
                  alignment: AlignmentDirectional.center,
                  child: Text(
                    label,
                    style: typography.chatTitle.copyWith(
                      color: tokens.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              : Image(image: avatar!, fit: BoxFit.cover),
        ),
      ),
    );
  }
}

/// علامة القراءة جانب آخر رسالة.
class _ReadMark extends StatelessWidget {
  const _ReadMark({required this.status});

  final MessageStatus status;

  @override
  Widget build(BuildContext context) {
    final chat = AppChatColors.of(context);
    final tokens = context.colors;

    final icon = switch (status) {
      MessageStatus.sent => Icons.check_rounded,
      MessageStatus.delivered || MessageStatus.read => Icons.done_all_rounded,
      MessageStatus.failed => Icons.error_outline_rounded,
      MessageStatus.sending => Icons.schedule_rounded,
    };

    final color = switch (status) {
      MessageStatus.sent => chat.statusSent,
      MessageStatus.delivered => chat.statusDelivered,
      MessageStatus.read => chat.statusRead,
      MessageStatus.failed => tokens.danger,
      MessageStatus.sending => tokens.textSecondary,
    };

    return Icon(icon, size: Sizes.tickIconInline, color: color);
  }
}

/// شارة عدد الرسايل غير المقروءة.
class _UnreadBadge extends StatelessWidget {
  const _UnreadBadge({required this.count, required this.muted});

  final int count;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;
    final typography = context.typography;

    final label = count > 99 ? '${Ar.number(99)}+' : Ar.number(count);

    return Semantics(
      label: '${Ar.number(count)} رسالة غير مقروءة',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: Sizes.unreadBadgeMin),
        height: Sizes.unreadBadgeMin,
        padding: const EdgeInsets.symmetric(horizontal: Space.u6),
        alignment: AlignmentDirectional.center,
        decoration: BoxDecoration(
          color: muted ? tokens.unreadBadgeMutedBg : tokens.unreadBadgeBg,
          borderRadius: BorderRadiusDirectional.circular(Radii.pill),
        ),
        child: Text(
          label,
          style: digitText(
            typography.badge.copyWith(
              color:
                  muted ? tokens.unreadBadgeMutedText : tokens.unreadBadgeText,
              fontFeatures: const <FontFeature>[ChatTypography.tabular],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../data/message_delivery.dart';
import '../../data/models/message.dart';
import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';

/// تفاصيل رسالة واحدة: وقتها، حالتها، تعديلها، وميعاد اختفائها.
///
/// ليه؟ الفقاعة بتعرض ساعة وحالة بس، وأي حاجة تانية (اتعدلت امتى،
/// هتختفي امتى، حجم المرفق، نوعه) مكنتش متاحة للمستخدم خالص. الشيت ده
/// بيقرا من الرسالة نفسها ومن الحالة اللي الشاشة بتحسبها — مفيش أي
/// نداء شبكة جديد ولا جدول جديد.
Future<void> showMessageInfo(
  BuildContext context, {
  required ChatMessage message,
  required DeliveryState state,
  bool isGroup = false,
  int membersCount = 0,
  String? senderName,
}) {
  return showAppSheet<void>(
    context: context,
    builder: (_) => MessageInfoSheet(
      message: message,
      state: state,
      isGroup: isGroup,
      membersCount: membersCount,
      senderName: senderName,
    ),
  );
}

/// نص الحالة اللي بيتعرض للمستخدم — نفس كلام العلامات في الفقاعة.
String deliveryStateLabel(DeliveryState state) => switch (state) {
      DeliveryState.pending => 'لسه على الجهاز (مستنية النت)',
      DeliveryState.sent => 'اتبعتت',
      DeliveryState.delivered => 'وصلت',
      DeliveryState.read => 'اتقرت',
      DeliveryState.failed => 'فشلت — محتاجة إعادة محاولة',
    };

/// نوع الرسالة بالعربي. الرسالة النصية العادية «نص».
String messageTypeLabel(ChatMessage message) {
  if (message.isSticker) return 'ملصق';
  if (message.isVoice) return 'رسالة صوتية';
  if (message.isVideo) return 'فيديو';
  if (message.isImage) return 'صورة';
  if (message.isFile) return 'ملف';
  return 'نص';
}

/// حجم مقروء بالعربي — نفس صيغة الفقاعة (ك.ب / م.ب).
String readableSize(int bytes) {
  if (bytes <= 0) return '';
  if (bytes < 1024) return '${Ar.number(bytes)} بايت';
  if (bytes < 1024 * 1024) {
    return '${Ar.digits((bytes / 1024).toStringAsFixed(0))} ك.ب';
  }
  return '${Ar.digits((bytes / (1024 * 1024)).toStringAsFixed(1))} م.ب';
}

class MessageInfoSheet extends StatelessWidget {
  const MessageInfoSheet({
    super.key,
    required this.message,
    required this.state,
    this.isGroup = false,
    this.membersCount = 0,
    this.senderName,
  });

  final ChatMessage message;
  final DeliveryState state;
  final bool isGroup;
  final int membersCount;
  final String? senderName;

  @override
  Widget build(BuildContext context) {
    final sent = message.createdAt.toLocal();
    final rows = <Widget>[
      _row(context, Icons.schedule_rounded, 'اتبعتت',
          '${Ar.date(sent)} · ${Ar.clock(sent)}'),
      _row(context, _stateIcon, 'الحالة', deliveryStateLabel(state)),
      _row(context, Icons.label_outline_rounded, 'النوع',
          messageTypeLabel(message)),
      if (message.editedAt != null)
        _row(
          context,
          Icons.edit_outlined,
          'اتعدلت',
          '${Ar.date(message.editedAt!)} · ${Ar.clock(message.editedAt!)}',
        ),
      if (message.expiresAt != null)
        _row(
          context,
          Icons.timer_outlined,
          'بتختفي',
          '${Ar.date(message.expiresAt!)} · ${Ar.clock(message.expiresAt!)}',
        ),
      if (message.attachmentName != null && message.attachmentName!.isNotEmpty)
        _row(context, Icons.attach_file_rounded, 'المرفق',
            message.attachmentName!),
      if (message.attachmentSize > 0)
        _row(context, Icons.data_usage_rounded, 'الحجم',
            readableSize(message.attachmentSize)),
      if (isGroup)
        _row(context, Icons.groups_outlined, 'المجموعة',
            '${Ar.number(membersCount)} عضو'),
      if (!isGroup && senderName != null && senderName!.isNotEmpty)
        _row(context, Icons.person_outline_rounded, 'من', senderName!),
    ];

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsetsDirectional.only(bottom: context.spacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: context.spacing.md,
                vertical: context.spacing.sm,
              ),
              child: Text('معلومات الرسالة', style: context.texts.titleMedium),
            ),
            Divider(height: Sizes.dividerThickness, color: context.colors.border),
            ...rows,
          ],
        ),
      ),
    );
  }

  IconData get _stateIcon => switch (state) {
        DeliveryState.pending => Icons.schedule_rounded,
        DeliveryState.sent => Icons.check_rounded,
        DeliveryState.delivered => Icons.done_all_rounded,
        DeliveryState.read => Icons.done_all_rounded,
        DeliveryState.failed => Icons.error_outline_rounded,
      };

  Widget _row(BuildContext context, IconData icon, String label, String value) {
    return ListTile(
      dense: true,
      leading: Icon(icon, size: Sizes.iconMd, color: context.colors.textSecondary),
      title: Text(label, style: context.texts.bodyMedium),
      subtitle: Text(value, style: context.texts.bodySmall),
    );
  }
}

import 'package:flutter/material.dart';

import '../../data/permission_service.dart';
import '../../theme/design_tokens.dart';

/// نص كل إذن: عنوان قصير، سبب مفهوم، وجملة بتشرح إيه اللي يحصل لو مقفول.
class PermissionCopy {
  const PermissionCopy({
    required this.title,
    required this.reason,
    required this.blockedHint,
  });

  final String title;
  final String reason;
  final String blockedHint;
}

const Map<AppPermission, PermissionCopy> permissionCopy =
    <AppPermission, PermissionCopy>{
  AppPermission.notifications: PermissionCopy(
    title: 'الإشعارات',
    reason: 'عشان تعرف إن فيه رسالة جديدة والتطبيق في الخلفية أو مش مفتوح. '
        'من غيرها الرسايل بتوصل بس لما تفتح التطبيق.',
    blockedHint: 'الإشعارات مقفولة من إعدادات النظام، '
        'فمش هنقدر نسألك تاني من جوه التطبيق.',
  ),
  AppPermission.microphone: PermissionCopy(
    title: 'الميكروفون',
    reason: 'عشان تسجل رسالة صوتية وتعمل مكالمة صوتية. '
        'الصوت مش بيشتغل غير لما تدوس تسجيل أو تبدأ مكالمة.',
    blockedHint: 'إذن الميكروفون مقفول من إعدادات النظام، '
        'فالتسجيل مش هيشتغل غير لما تفتحه من هناك.',
  ),
  AppPermission.photos: PermissionCopy(
    title: 'الصور',
    reason: 'عشان تختار صورة من معرض تليفونك وتبعتها في المحادثة.',
    blockedHint: 'إذن الصور مقفول من إعدادات النظام، '
        'فمش هنقدر نفتح المعرض غير لما تفتحه من هناك.',
  ),
};

/// بتشرح سبب الإذن الأول (مرة واحدة)، وبتطلبه في اللحظة اللي بقى محتاج
/// فيها فعلًا، وبتوجّه للإعدادات لو بقى مقفول نهائيًا.
Future<PermissionOutcome> askForPermission(
  BuildContext context,
  AppPermission permission,
) async {
  final service = PermissionService.instance;
  final copy = permissionCopy[permission]!;

  final current = await service.status(permission);
  if (current == null) return PermissionOutcome.unsupported;
  if (current == PermissionState.granted) return PermissionOutcome.granted;
  if (!context.mounted) return PermissionOutcome.denied;

  if (await service.isBlocked(permission)) {
    if (!context.mounted) return PermissionOutcome.blocked;
    await _showBlockedDialog(context, permission, copy);
    return PermissionOutcome.blocked;
  }

  if (!await service.hasAsked(permission)) {
    if (!context.mounted) return PermissionOutcome.denied;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(copy.title),
        content: Text(copy.reason, style: context.typography.body),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('مش دلوقتي'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('سماح'),
          ),
        ],
      ),
    );
    if (proceed != true) return PermissionOutcome.denied;
  }

  final outcome = await service.ensure(permission);
  if (outcome == PermissionOutcome.blocked && context.mounted) {
    await _showBlockedDialog(context, permission, copy);
  }
  return outcome;
}

Future<void> _showBlockedDialog(
  BuildContext context,
  AppPermission permission,
  PermissionCopy copy,
) async {
  final open = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(copy.title),
      content: Text(copy.blockedHint, style: context.typography.body),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('مش دلوقتي'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('افتح الإعدادات'),
        ),
      ],
    ),
  );
  if (open == true) {
    await PermissionService.instance.openSettings(
      notifications: permission == AppPermission.notifications,
    );
  }
}

/// سطر حالة الإذن بالعربي — بيتستخدم في شاشة الأذونات وفي البروفايل.
String permissionStateLabel(PermissionState? state) {
  switch (state) {
    case PermissionState.granted:
      return 'مفتوح';
    case PermissionState.denied:
      return 'مقفول — ينفع تطلبه تاني';
    case PermissionState.permanentlyDenied:
      return 'مقفول نهائيًا — من إعدادات النظام';
    case null:
      return 'مش متاح على الجهاز ده';
  }
}

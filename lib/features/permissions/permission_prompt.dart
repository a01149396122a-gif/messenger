import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../design/app_motion.dart';

import '../../data/permission_service.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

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
  AppPermission.camera: PermissionCopy(
    title: 'الكاميرا',
    reason: 'عشان تصوّر صورة أو فيديو من جوه المحادثة أو تحط صورة '
        'بروفايل بالكاميرا. الكاميرا مش بتفتح غير لما تدوس تصوير.',
    blockedHint: 'إذن الكاميرا مقفول من إعدادات النظام، '
        'فالتصوير مش هيشتغل غير لما تفتحه من هناك.',
  ),
};

/// حوار الإذن: أيقونة الإذن في دايرة ذهبية، العنوان، الشرح، وزرارين.
///
/// الشكل من جدول ٨: دايرة ٥٦ بلون accentGoldSubtle بحد accentGoldBorder
/// وأيقونة ٣٢ ذهبية، نص `dialogTitle`، شرح `subtitle`، وزر أساسي ذهبي
/// بارتفاع لمس كامل جانب زر ثانوي هادي.
class PermissionDialog extends StatelessWidget {
  const PermissionDialog({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.secondaryLabel,
    required this.onSecondary,
    this.primaryLabel,
    this.onPrimary,
  });

  final IconData icon;
  final String title;
  final String body;
  final String secondaryLabel;
  final VoidCallback onSecondary;
  /// لو مش موجود، الحوار بيبقى بزر واحد (شرح بس، مفيش إجراء).
  final String? primaryLabel;
  final VoidCallback? onPrimary;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AlertDialog(
      contentPadding: EdgeInsets.zero,
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Layout.maxWidthForm),
        child: Padding(
          padding: const EdgeInsets.all(Space.u20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Container(
                  width: Space.u48 + Space.u8,
                  height: Space.u48 + Space.u8,
                  decoration: BoxDecoration(
                    color: colors.accentGoldSubtle,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colors.accentGoldBorder,
                      width: Sizes.borderWidth,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: Sizes.iconXxl,
                    color: colors.accentGold,
                  ),
                ),
              ),
              const SizedBox(height: Space.u16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: context.typography.dialogTitle
                    .copyWith(color: colors.textPrimary),
              ),
              const SizedBox(height: Space.u8),
              Text(
                body,
                style: context.typography.subtitle
                    .copyWith(color: colors.textSecondary),
              ),
              const SizedBox(height: Space.u20),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextButton(
                      onPressed: onSecondary,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(Sizes.touchTargetMin, Sizes.touchTargetMin),
                        foregroundColor: colors.textSecondary,
                      ),
                      child: Text(secondaryLabel),
                    ),
                  ),
                  if (primaryLabel != null && onPrimary != null) ...<Widget>[
                    const SizedBox(width: Space.u8),
                    Expanded(
                      child: AppFilledButton(
                        onPressed: onPrimary,
                        style: FilledButton.styleFrom(
                          minimumSize:
                              const Size(Sizes.touchTargetMin, Sizes.touchTargetMin),
                          backgroundColor: colors.accentGold,
                          foregroundColor: colors.onAccentGold,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(Radii.r12),
                          ),
                        ),
                        child: Text(primaryLabel!),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

IconData permissionIcon(AppPermission permission) {
  switch (permission) {
    case AppPermission.notifications:
      return Icons.notifications_active_outlined;
    case AppPermission.microphone:
      return Icons.mic_none_outlined;
    case AppPermission.photos:
      return Icons.photo_library_outlined;
    case AppPermission.camera:
      return Icons.photo_camera_outlined;
  }
}

/// قراءة الحالة فشلت: كلام مختلف عن «المنصة مش بتقول الحالة».
///
/// بترجّع true لو المستخدم دوس «حاول تاني» — الشاشة اللي فوق بتعيد
/// الاستعلام فورًا بدل ما تقفله وتضطره يضغط الصف من الأول.
Future<bool> _showReadFailedDialog(
  BuildContext context,
  AppPermission permission,
  PermissionCopy copy,
) async {
  final retry = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => PermissionDialog(
      icon: permissionIcon(permission),
      title: 'مش قادرين نقرأ حالة «${copy.title}»',
      body: 'النظام مردّش على السؤال دلوقتي — ده مش معناه إن الإذن مقفول. '
          'جرّب تاني بعد لحظة.',
      secondaryLabel: 'تمام',
      onSecondary: () => Navigator.of(dialogContext).pop(false),
      primaryLabel: 'حاول تاني',
      onPrimary: () => Navigator.of(dialogContext).pop(true),
    ),
  );
  return retry ?? false;
}

/// طلب واحد بس في الهوا لكل إذن.
///
/// نداءين متزامنين (شاشة المكالمة بتسأل في `initState` وفي أول تحديث حالة)
/// كانوا بيعرضوا حوارين فوق بعض: المستخدم يدوس «تمام» في التاني، والأول
/// يفضل ظاهر — فالزرار يبان مش شغال.
final Map<AppPermission, Future<PermissionOutcome>> _asking =
    <AppPermission, Future<PermissionOutcome>>{};

/// بتشرح سبب الإذن الأول (مرة واحدة)، وبتطلبه في اللحظة اللي بقى محتاج
/// فيها فعلًا، وبتوجّه للإعدادات لو بقى مقفول نهائيًا.
Future<PermissionOutcome> askForPermission(
  BuildContext context,
  AppPermission permission, {
  PermissionService? service,
}) {
  final running = _asking[permission];
  if (running != null) return running;
  final future = _askForPermission(context, permission, service: service);
  _asking[permission] = future;
  future.whenComplete(() {
    if (identical(_asking[permission], future)) _asking.remove(permission);
  });
  return future;
}

Future<PermissionOutcome> _askForPermission(
  BuildContext context,
  AppPermission permission, {
  PermissionService? service,
}) async {
  service ??= PermissionService.instance;
  final copy = permissionCopy[permission]!;

  final current = await service.status(permission);
  if (current == null && service.readFailed(permission)) {
    // قراءة فشلت بخطأ عابر: ده مش «منصة مش مدعومة»، فمش بنزوّد العداد —
    // عداد زيادة هنا بيقفل الإذن نهائيًا بعد أول رفض حقيقي.
    if (!context.mounted) return PermissionOutcome.unsupported;
    final retry = await _showReadFailedDialog(context, permission, copy);
    // «حاول تاني»: إعادة المحاولة هنا بدل ما نرجّع unsupported ونسيب
    // المستخدم يقفل الحوار ويبدأ من الأول.
    if (retry && context.mounted) {
      return _askForPermission(context, permission, service: service);
    }
    return PermissionOutcome.unsupported;
  }
  if (current == null) {
    // المنصة مش بتقولنا الحالة (مثلًا على الويب): بنشرح للمستخدم إزاي
    // الإذن بيتطلب وإزاي يفتحه، بدل ما السطر يبقى ميّت.
    //
    // الشرح مرة واحدة بس: كان بيطلع مع كل ضغطة مايك، وده كان بيخلي
    // المستخدم يقفل ديالوج قبل كل تسجيل.
    final asked = await service.hasAsked(permission);
    if (!asked && context.mounted) {
      await _showUnknownDialog(context, permission, copy);
      await service.markAsked(permission);
    }
    return PermissionOutcome.unsupported;
  }
  if (current == PermissionState.granted) {
    // رجوع للحالة الطبيعية: القفل والعداد يتمسحوا زي refresh() وensure().
    await service.markGranted(permission);
    return PermissionOutcome.granted;
  }
  if (!context.mounted) return PermissionOutcome.denied;

  if (await service.isBlocked(permission)) {
    if (!context.mounted) return PermissionOutcome.blocked;
    await _showBlockedDialog(context, permission, copy);
    return PermissionOutcome.blocked;
  }

  if (!await service.hasAsked(permission)) {
    if (!context.mounted) return PermissionOutcome.denied;
    final proceed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => PermissionDialog(
        icon: permissionIcon(permission),
        title: copy.title,
        body: copy.reason,
        secondaryLabel: 'مش دلوقتي',
        onSecondary: () => Navigator.of(dialogContext).pop(false),
        primaryLabel: 'سماح',
        onPrimary: () => Navigator.of(dialogContext).pop(true),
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

Future<void> _showUnknownDialog(
  BuildContext context,
  AppPermission permission,
  PermissionCopy copy,
) async {
  await showAppDialog<void>(
    context: context,
    builder: (dialogContext) => PermissionDialog(
      icon: permissionIcon(permission),
      title: copy.title,
      body: '${copy.reason}\n\n${permissionUnknownHint(permission)}',
      secondaryLabel: 'تمام',
      onSecondary: () => Navigator.of(dialogContext).pop(),
    ),
  );
}

/// شرح إزاي المستخدم يفعّل الإذن بنفسه لما المنصة مش بتدينا الحالة.
String permissionUnknownHint(AppPermission permission) {
  if (kIsWeb) {
    switch (permission) {
      case AppPermission.notifications:
        return 'الإشعارات بتتظبط من إعدادات الموقع في المتصفح '
            '(أيقونة القفل جنب العنوان ← الإشعارات ← سماح).';
      case AppPermission.microphone:
        return 'الميكروفون بيتطلب أول ما تدوس تسجيل، ولو رفضته افتح '
            'أيقونة القفل جنب العنوان ← الميكروفون ← سماح.';
      case AppPermission.photos:
        return 'الصور بتتفتح من جهازك وقت الإرسال، ولو المتصفح سألك عن '
            'الوصول للملفات اختار سماح.';
      case AppPermission.camera:
        return 'الكاميرا بيتطلب إذنها أول ما تدوس تصوير، ولو رفضته افتح '
            'أيقونة القفل جنب العنوان ← الكاميرا ← سماح.';
    }
  }
  return 'الإذن بيتطلب أول ما تحتاجه، ولو قافله افتح إعدادات التطبيق من '
      'إعدادات النظام وفعّله.';
}

/// حوار لما الإذن مفتوح أصلًا: بيشرح إزاي المستخدم يقفله لو حب.
Future<void> explainGrantedPermission(
  BuildContext context,
  AppPermission permission,
) async {
  final copy = permissionCopy[permission]!;
  final open = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => PermissionDialog(
      icon: permissionIcon(permission),
      title: copy.title,
      body: 'الإذن ده مفتوح دلوقتي وشغال.\n\n'
          'لو عايز تقفله، ده بيتعمل من إعدادات النظام مش من جوه التطبيق.',
      secondaryLabel: 'تمام',
      onSecondary: () => Navigator.of(dialogContext).pop(false),
      primaryLabel: 'افتح الإعدادات',
      onPrimary: () => Navigator.of(dialogContext).pop(true),
    ),
  );
  if (open == true) {
    await PermissionService.instance.openSettings(
      notifications: permission == AppPermission.notifications,
    );
  }
}

Future<void> _showBlockedDialog(
  BuildContext context,
  AppPermission permission,
  PermissionCopy copy,
) async {
  final open = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => PermissionDialog(
      icon: permissionIcon(permission),
      title: copy.title,
      body: copy.blockedHint,
      secondaryLabel: 'مش دلوقتي',
      onSecondary: () => Navigator.of(dialogContext).pop(false),
      primaryLabel: 'افتح الإعدادات',
      onPrimary: () => Navigator.of(dialogContext).pop(true),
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
      // الحالة مش معروفة (منصة مش بتفهم الأذونات، أو المتصفح بيتصرف لوحده):
      // مانقولش «مش متاح» — الإذن بيتطلب وقت الاستخدام فعلًا.
      return 'بيتطلب وقت الاستخدام';
  }
}

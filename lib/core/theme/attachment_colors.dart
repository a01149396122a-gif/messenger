import 'package:flutter/material.dart';

/// ألوان حالات المرفقات (ديالوج الخطأ + التحذيرات + شريط التقدم).
///
/// نسخة المواصفة النهائية، ومتسجّلة كـ ThemeExtension مع الثيم.
@immutable
class AttachmentColors extends ThemeExtension<AttachmentColors> {
  const AttachmentColors({
    required this.surfaceDialog,
    required this.borderDialog,
    required this.barrierScrim,
    required this.errorContainer,
    required this.errorMain,
    required this.textPrimary,
    required this.textSecondary,
    required this.fileChipBg,
    required this.primaryMain,
    required this.onPrimary,
    required this.primaryActionText,
    required this.borderSecondary,
    required this.warningContainer,
    required this.warningMain,
    required this.warningBorder,
    required this.progressFill,
    required this.progressTrack,
    required this.progressLabel,
  });

  final Color surfaceDialog;
  final Color borderDialog;
  final Color barrierScrim;
  final Color errorContainer;
  final Color errorMain;
  final Color textPrimary;
  final Color textSecondary;
  final Color fileChipBg;
  final Color primaryMain;
  final Color onPrimary;
  final Color primaryActionText;
  final Color borderSecondary;
  final Color warningContainer;
  final Color warningMain;
  final Color warningBorder;
  final Color progressFill;
  final Color progressTrack;
  final Color progressLabel;

  static const AttachmentColors light = AttachmentColors(
    surfaceDialog: Color(0xFFFFFFFF),
    borderDialog: Color(0xFFE2E8F0),
    barrierScrim: Color(0x8C0B141A),
    errorContainer: Color(0xFFFEE4E2),
    errorMain: Color(0xFFB42318),
    textPrimary: Color(0xFF111B21),
    textSecondary: Color(0xFF4A5962),
    fileChipBg: Color(0xFFF0F2F5),
    primaryMain: Color(0xFF006B54),
    onPrimary: Color(0xFFFFFFFF),
    primaryActionText: Color(0xFF006B54),
    borderSecondary: Color(0xFF6B7C85),
    warningContainer: Color(0xFFFEF0C7),
    warningMain: Color(0xFF8A4B00),
    warningBorder: Color(0xFFF5D08A),
    progressFill: Color(0xFF006B54),
    progressTrack: Color(0xFFC6DFBA),
    progressLabel: Color(0xFF006B54),
  );

  static const AttachmentColors dark = AttachmentColors(
    surfaceDialog: Color(0xFF1F2C34),
    borderDialog: Color(0xFF2F3F49),
    barrierScrim: Color(0xB30B141A),
    errorContainer: Color(0xFF4E1919),
    errorMain: Color(0xFFFFB4AB),
    textPrimary: Color(0xFFE9EDEF),
    textSecondary: Color(0xFFC8D6DD),
    fileChipBg: Color(0xFF111B21),
    primaryMain: Color(0xFF25D366),
    onPrimary: Color(0xFF0A2618),
    primaryActionText: Color(0xFF25D366),
    borderSecondary: Color(0xFF7B8E98),
    warningContainer: Color(0xFF3D2B05),
    warningMain: Color(0xFFFFD066),
    warningBorder: Color(0xFF6E4E10),
    progressFill: Color(0xFF25D366),
    progressTrack: Color(0xFF0B3D34),
    // على الفقاعة الخضراء الغامقة النسبة بتتكتب #E9EDEF مش #25D366.
    progressLabel: Color(0xFFE9EDEF),
  );

  static AttachmentColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AttachmentColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  AttachmentColors copyWith({
    Color? surfaceDialog,
    Color? borderDialog,
    Color? barrierScrim,
    Color? errorContainer,
    Color? errorMain,
    Color? textPrimary,
    Color? textSecondary,
    Color? fileChipBg,
    Color? primaryMain,
    Color? onPrimary,
    Color? primaryActionText,
    Color? borderSecondary,
    Color? warningContainer,
    Color? warningMain,
    Color? warningBorder,
    Color? progressFill,
    Color? progressTrack,
    Color? progressLabel,
  }) =>
      AttachmentColors(
        surfaceDialog: surfaceDialog ?? this.surfaceDialog,
        borderDialog: borderDialog ?? this.borderDialog,
        barrierScrim: barrierScrim ?? this.barrierScrim,
        errorContainer: errorContainer ?? this.errorContainer,
        errorMain: errorMain ?? this.errorMain,
        textPrimary: textPrimary ?? this.textPrimary,
        textSecondary: textSecondary ?? this.textSecondary,
        fileChipBg: fileChipBg ?? this.fileChipBg,
        primaryMain: primaryMain ?? this.primaryMain,
        onPrimary: onPrimary ?? this.onPrimary,
        primaryActionText: primaryActionText ?? this.primaryActionText,
        borderSecondary: borderSecondary ?? this.borderSecondary,
        warningContainer: warningContainer ?? this.warningContainer,
        warningMain: warningMain ?? this.warningMain,
        warningBorder: warningBorder ?? this.warningBorder,
        progressFill: progressFill ?? this.progressFill,
        progressTrack: progressTrack ?? this.progressTrack,
        progressLabel: progressLabel ?? this.progressLabel,
      );

  @override
  AttachmentColors lerp(covariant AttachmentColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return AttachmentColors(
      surfaceDialog: mix(surfaceDialog, other.surfaceDialog),
      borderDialog: mix(borderDialog, other.borderDialog),
      barrierScrim: mix(barrierScrim, other.barrierScrim),
      errorContainer: mix(errorContainer, other.errorContainer),
      errorMain: mix(errorMain, other.errorMain),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
      fileChipBg: mix(fileChipBg, other.fileChipBg),
      primaryMain: mix(primaryMain, other.primaryMain),
      onPrimary: mix(onPrimary, other.onPrimary),
      primaryActionText: mix(primaryActionText, other.primaryActionText),
      borderSecondary: mix(borderSecondary, other.borderSecondary),
      warningContainer: mix(warningContainer, other.warningContainer),
      warningMain: mix(warningMain, other.warningMain),
      warningBorder: mix(warningBorder, other.warningBorder),
      progressFill: mix(progressFill, other.progressFill),
      progressTrack: mix(progressTrack, other.progressTrack),
      progressLabel: mix(progressLabel, other.progressLabel),
    );
  }
}

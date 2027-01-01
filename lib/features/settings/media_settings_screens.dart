import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/app_settings.dart';
import '../../data/auto_download_settings.dart';
import '../../data/chat_repository.dart';
import '../../domain/models/privacy_settings.dart';
import '../../design/app_motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'settings_widgets.dart';

/// «جودة تحميل الوسائط» — جودة الملف اللي بيتبعت، لكل نوع لوحده.
///
/// الإعداد ده هو نفسه `AppSettings.imageOriginalQuality` و
/// `videoOriginalQuality` اللي شيت الإرسال بيقراهم، فالصف هنا بيكتب في نفس
/// المكان اللي الإرسال بيقرا منه — مفيش مفتاح تاني بيتحفظ ومش بيتطبّق.
///
/// ليه لكل نوع لوحده؟ لأن الإرسال بيعالج النوعين بمسارين مختلفين:
/// الصورة بتتحول WebP بحجم أقل، والفيديو بيتضغط لـ720p. واختيار واحد
/// للاتنين كان هيلغي التفريق اللي المستخدم ممكن يحتاجه (صورة أصلية للشغل
/// وفيديو مضغوط للسرعة).
class MediaUploadQualityScreen extends StatelessWidget {
  const MediaUploadQualityScreen({super.key});

  /// «تلقائي» = مضغوط قبل الرفع، «أفضل جودة» = الأصل زي ما هو.
  static String qualityLabel(bool original) =>
      original ? 'أفضل جودة' : 'تلقائي';

  @override
  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
        appBar: const SettingsAppBar('جودة تحميل الوسائط', divider: true),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
            child: ListView(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: Space.u16,
                vertical: Space.u12,
              ),
              children: <Widget>[
                SettingsCard(
                  children: <Widget>[
                    ValueListenableBuilder<bool>(
                      valueListenable:
                          AppSettings.instance.imageOriginalQuality,
                      builder: (context, original, _) => SettingsTile(
                        icon: Icons.photo_outlined,
                        title: 'الصور',
                        value: qualityLabel(original),
                        onTap: () => _pick(context, image: true),
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable:
                          AppSettings.instance.videoOriginalQuality,
                      builder: (context, original, _) => SettingsTile(
                        icon: Icons.videocam_outlined,
                        title: 'الفيديو',
                        value: qualityLabel(original),
                        onTap: () => _pick(context, image: false),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    context.spacing.xl,
                    context.spacing.md,
                    context.spacing.xl,
                    0,
                  ),
                  child: Text(
                    '«تلقائي» بيصغّر الملف ويضغطه قبل الرفع — أقل نت ومساحة. '
                    '«أفضل جودة» بيرفع الأصل زي ما هو.',
                    style: context.texts.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pick(BuildContext context, {required bool image}) async {
    final AppSettings settings = AppSettings.instance;
    final ValueNotifier<bool> notifier =
        image ? settings.imageOriginalQuality : settings.videoOriginalQuality;
    await showAppSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: context.colors.surface,
      scrollBody: false,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                sheetContext.spacing.xl,
                0,
                sheetContext.spacing.xl,
                sheetContext.spacing.sm,
              ),
              child: Text(
                image ? 'جودة الصور المرسلة' : 'جودة الفيديو المرسل',
                style: sheetContext.texts.titleMedium,
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: notifier,
              builder: (context, original, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SettingsRadioTile<bool>(
                    value: false,
                    groupValue: original,
                    title: 'تلقائي',
                    subtitle: 'الملف بيتصغّر ويضغط قبل الرفع',
                    onSelected: (value) {
                      unawaited(image
                          ? settings.setImageOriginalQuality(value)
                          : settings.setVideoOriginalQuality(value));
                      Navigator.of(sheetContext).pop();
                    },
                  ),
                  SettingsRadioTile<bool>(
                    value: true,
                    groupValue: original,
                    title: 'أفضل جودة',
                    subtitle: 'الملف بيتبعت زي ما هو — أبطأ وأكبر',
                    onSelected: (value) {
                      unawaited(image
                          ? settings.setImageOriginalQuality(value)
                          : settings.setVideoOriginalQuality(value));
                      Navigator.of(sheetContext).pop();
                    },
                  ),
                ],
              ),
            ),
            SizedBox(height: sheetContext.spacing.md),
          ],
        ),
      ),
    );
  }
}

/// «التنزيل التلقائي للوسائط» — لكل نوع ميديا: على أنهي شبكات ينزل لوحده.
///
/// التحميل التلقائي محلي على الجهاز (زي نغمة الإشعار): بيخص الشبكة اللي
/// الجهاز عليها، ومحتاج يشتغل من غير نت. كل نوع ميديا ليه شبكاته،
/// والافتراضي مقفول — مفيش ميديا بتنزل لوحدها غير لما المستخدم يفعّلها.
///
/// الصور بتتنسخ كمان على السيرفر (`media_auto_download`) لأن أي جهاز على
/// نسخة قديمة لسه بيقرا العمود ده.
class MediaAutoDownloadScreen extends StatefulWidget {
  const MediaAutoDownloadScreen({super.key, required this.repository});

  final ChatRepository repository;

  @override
  State<MediaAutoDownloadScreen> createState() =>
      _MediaAutoDownloadScreenState();
}

class _MediaAutoDownloadScreenState extends State<MediaAutoDownloadScreen> {
  PrivacySettings? _privacy;

  @override
  void initState() {
    super.initState();
    unawaited(AutoDownloadSettings.instance.load());
    unawaited(_loadPrivacy());
  }

  Future<void> _loadPrivacy() async {
    try {
      final value = await widget.repository.loadPrivacySettings();
      if (mounted) setState(() => _privacy = value);
    } catch (_) {
      if (mounted) setState(() => _privacy = null);
    }
  }

  /// حفظ شبكات نوع واحد. الصور بتتنسخ كمان على السيرفر، لأن العمود
  /// `media_auto_download` القديم لسه بيقراه أي جهاز على نسخة قديمة —
  /// من غير النسخة دي الجهاز القديم هيفضل ينزّل صور على كل الشبكات.
  Future<void> _setNetworks(MediaKind kind, Set<MediaNetwork> networks) async {
    await AutoDownloadSettings.instance.setNetworks(kind, networks);
    if (kind != MediaKind.images) return;
    final privacy = _privacy;
    if (privacy == null) return;
    if (privacy.mediaAutoDownload.length == networks.length &&
        privacy.mediaAutoDownload.containsAll(networks)) {
      return;
    }
    try {
      final updated = privacy.copyWith(mediaAutoDownload: networks);
      await widget.repository
          .savePrivacySettings(updated, only: {'media_auto_download'});
      if (mounted) setState(() => _privacy = updated);
    } catch (_) {
      // الشبكة وقعت: الاختيار محفوظ على الجهاز والشاشة شغالة بيه.
    }
  }

  Future<void> _pickNetworks(MediaKind kind) async {
    await AutoDownloadSettings.instance.load();
    if (!mounted) return;
    var current = AutoDownloadSettings.instance.networksFor(kind);
    await showAppSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: context.colors.surface,
      // الشيت فيه عنوان وشرح و٣ شبكات: بيتسكرول جوّاه عشان آخر شبكة ما
      // تتقطعش مع تكبير الخط.
      scrollBody: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  sheetContext.spacing.xl,
                  0,
                  sheetContext.spacing.xl,
                  sheetContext.spacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('تنزيل ${mediaKindLabel(kind)} لوحده',
                        style: sheetContext.texts.titleMedium),
                    SizedBox(height: sheetContext.spacing.xs),
                    Text(
                      'اختار الشبكات اللي مسموح فيها بالتنزيل التلقائي. '
                      'لو قفلت الكل، الحاجة بتنزل لما تدوس عليها بس.',
                      style: sheetContext.texts.bodySmall,
                    ),
                  ],
                ),
              ),
              for (final network in MediaNetwork.values)
                SettingsSwitchTile(
                  icon: switch (network) {
                    MediaNetwork.wifi => Icons.wifi,
                    MediaNetwork.mobile => Icons.network_cell,
                    MediaNetwork.roaming => Icons.public,
                  },
                  title: mediaNetworkLabel(network),
                  subtitle: network == MediaNetwork.mobile
                      ? 'بيستهلك من باقة النت'
                      : null,
                  value: current.contains(network),
                  onChanged: (value) {
                    final next = <MediaNetwork>{...current};
                    if (value) {
                      next.add(network);
                    } else {
                      next.remove(network);
                    }
                    setSheetState(() => current = next);
                    unawaited(_setNetworks(kind, next));
                  },
                ),
              SizedBox(height: sheetContext.spacing.md),
            ],
          ),
        ),
      ),
    );
  }

  /// "مقفول" / "واي فاي" / "واي فاي وبيانات الموبايل".
  String _networksLabel(Set<MediaNetwork> networks) {
    if (networks.isEmpty) return 'مقفول';
    return <MediaNetwork>[
      for (final network in MediaNetwork.values)
        if (networks.contains(network)) network,
    ].map(mediaNetworkLabel).join(' و');
  }

  @override
  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
        appBar: const SettingsAppBar('التنزيل التلقائي للوسائط', divider: true),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
            child: ValueListenableBuilder<int>(
              valueListenable: AutoDownloadSettings.instance.revision,
              builder: (context, _, __) => ListView(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: Space.u16,
                  vertical: Space.u12,
                ),
                children: <Widget>[
                  SettingsCard(
                    children: <Widget>[
                      for (final kind in MediaKind.values)
                        SettingsTile(
                          icon: switch (kind) {
                            MediaKind.images => Icons.image_outlined,
                            MediaKind.video => Icons.videocam_outlined,
                            MediaKind.statuses => Icons.trip_origin,
                          },
                          title: mediaKindLabel(kind),
                          subtitle: mediaKindHint(kind),
                          privacyValue: true,
                          value: _networksLabel(
                              AutoDownloadSettings.instance.networksFor(kind)),
                          onTap: () => _pickNetworks(kind),
                        ),
                    ],
                  ),
                  Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      context.spacing.xl,
                      context.spacing.sm,
                      context.spacing.xl,
                      0,
                    ),
                    child: Text(
                      'في الأول: صور الشات بتتنزّل لوحدها على الواي فاي بس. '
                      'بيانات الموبايل والتجوال والفيديو والحالات مقفولين لحد '
                      'ما تختارهم من هنا. المستندات والرسايل الصوتية مش بتتنزّل '
                      'غير لما تدوس عليها.',
                      style: context.texts.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

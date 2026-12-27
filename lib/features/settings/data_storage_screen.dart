import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../design/app_motion.dart';

import '../../data/app_settings.dart';
import '../../data/auto_download_settings.dart';
import '../../data/chat_repository.dart';
import '../../data/media_cache.dart';
import '../../domain/models/privacy_settings.dart';
import '../../theme/app_theme.dart';
import 'settings_widgets.dart';

/// البيانات والتخزين: التحميل التلقائي للميديا، استهلاك الشبكة، الكاش.
///
/// التحميل التلقائي محلي على الجهاز (زي نغمة الإشعار): بيخص الشبكة اللي
/// الجهاز عليها، ومحتاج يشتغل من غير نت. كل نوع ميديا ليه شبكاته،
/// والافتراضي مقفول — مفيش ميديا بتنزل لوحدها غير لما المستخدم يفعّلها.
class DataStorageScreen extends StatefulWidget {
  const DataStorageScreen({
    super.key,
    required this.repository,
  });

  final ChatRepository repository;

  @override
  State<DataStorageScreen> createState() => _DataStorageScreenState();
}

class _DataStorageScreenState extends State<DataStorageScreen> {
  PrivacySettings? _privacy;
  int _cacheBytes = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadCache();
    _loadPrivacy();
    unawaited(AppSettings.instance.load());
    unawaited(AutoDownloadSettings.instance.load());
  }

  Future<void> _loadCache() async {
    try {
      final bytes = await MediaCache.instance.sizeBytes();
      if (mounted) setState(() => _cacheBytes = bytes);
    } catch (_) {
      // مفيش تخزين متاح (اختبار أو جهاز من غير مساحة): بنسيب الصفر
    }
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
      // الشيت فيه عنوان وشرح و٥ شبكات: بيتسكرول جوّاه عشان آخر شبكة ما تتقطعش
      // مع تكبير الخط.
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

  Future<void> _clearCache() async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تمسح الكاش؟'),
        content: const Text(
          'الصور والرسايل الصوتية هتتنزّل تاني أول ما تفتحها. '
          'مفيش رسايل هتتشال.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'امسح',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    // الديالوج ممكن يقفل والشاشة تكون خرجت من الشجرة (رجوع/تبديل تبويب)
    // وهو لسه بيسأل — من غير الفحص ده الـsetState بيرمي على State اتقفلت.
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await MediaCache.instance.clear();
      await _loadCache();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('الكاش اتمسح')));
    } catch (_) {
      // قبل كده الفشل كان بيعدي صامت: الزرار بيترجع لحالته ومفيش أي
      // رسالة، والمستخدم فاكر إن الكاش اتمسح.
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الكاش متمسحش — جرّب تاني.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
        appBar: const SettingsAppBar('البيانات والتخزين', divider: true),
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
                const SettingsSectionLabel('التحميل التلقائي للوسائط'),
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
                    'بيانات الموبايل والتجوال والفيديو والحالات مقفولين لحد ما '
                    'تختارهم من هنا. المستندات والرسايل الصوتية مش بتتنزّل غير '
                    'لما تدوس عليها.',
                    style: context.texts.bodySmall,
                  ),
                ),
                const SettingsSectionLabel('جودة الوسائط المرسلة'),
                SettingsCard(
                  children: <Widget>[
                    ValueListenableBuilder<bool>(
                      valueListenable:
                          AppSettings.instance.imageOriginalQuality,
                      builder: (context, value, _) => SettingsSwitchTile(
                        icon: Icons.photo_outlined,
                        title: 'ابعت الصور بالجودة الأصلية',
                        subtitle:
                            'مقفول: الصورة بتتصغّر وتتحول WebP قبل الرفع — '
                            'أقل نت ومساحة. المفتاح ده بيبدأ شيت الإرسال على الأصل.',
                        value: value,
                        onChanged: (next) =>
                            AppSettings.instance.setImageOriginalQuality(next),
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable:
                          AppSettings.instance.videoOriginalQuality,
                      builder: (context, value, _) => SettingsSwitchTile(
                        icon: Icons.videocam_outlined,
                        title: 'ابعت الفيديو بالجودة الأصلية',
                        subtitle:
                            'مقفول: الفيديو بيتضغط لـ720p قبل الرفع. ' // numerals-lint: ok (اسم دقة الفيديو)
                            'المفتاح ده بيبدأ شيت الإرسال على الأصل.',
                        value: value,
                        onChanged: (next) =>
                            AppSettings.instance.setVideoOriginalQuality(next),
                      ),
                    ),
                  ],
                ),
                const SettingsSectionLabel('الاستهلاك'),
                SettingsCard(
                  children: <Widget>[
                    ValueListenableBuilder<int>(
                      valueListenable: AppSettings.instance.networkBytes,
                      builder: (context, bytes, _) => SettingsTile(
                        icon: Icons.swap_vert,
                        title: 'استهلاك الشبكة',
                        subtitle: kIsWeb
                            ? 'على الويب، المتصفح هو اللي بينزّل الوسائط'
                            : 'وسائط نزلت على الجهاز ده',
                        // على الويب مفيش عدّاد: المتصفح هو اللي بينزّل، فبنقول
                        // الحقيقة بدل ما نعرض صفر كأنه استهلاك حقيقي.
                        value: kIsWeb
                            ? 'الاستهلاك بيتحسب على جهازك'
                            : AppSettings.formatBytes(bytes),
                        showChevron: false,
                        trailing: kIsWeb
                            ? null
                            : Row(mainAxisSize: MainAxisSize.min, children: [
                                Text(AppSettings.formatBytes(bytes)),
                                TextButton(
                                  onPressed: bytes == 0
                                      ? null
                                      : () => AppSettings.instance
                                          .resetNetworkBytes(),
                                  child: const Text('تصفير'),
                                )
                              ]),
                      ),
                    ),
                    // على الويب الرقم بقى حقيقي: [MediaCache] بيجمع كاش
                    // الـservice worker كمان، والمسح بيشيله — فبنعرض الرقم
                    // والزرار بدل ما نقول «يديره المتصفح» وهي مش الحقيقة.
                    SettingsTile(
                      icon: Icons.sd_storage_outlined,
                      title: 'حجم الكاش',
                      subtitle: kIsWeb
                          ? 'صور ورسايل صوتية وملفات التطبيق في المتصفح'
                          : 'صور ورسايل صوتية محفوظة على الجهاز',
                      value: AppSettings.formatBytes(_cacheBytes),
                      showChevron: false,
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(AppSettings.formatBytes(_cacheBytes)),
                        TextButton(
                          onPressed: _busy ? null : _clearCache,
                          child: const Text('امسح'),
                        )
                      ]),
                    ),
                  ],
                ),
              ],
            ),
          )),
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
}

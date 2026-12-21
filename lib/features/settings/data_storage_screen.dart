import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../data/app_settings.dart';
import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/media_cache.dart';
import '../../data/models/privacy_settings.dart';
import '../../theme/app_theme.dart';
import 'settings_widgets.dart';

/// البيانات والتخزين: التحميل التلقائي للميديا، استهلاك الشبكة، الكاش.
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
  bool _saving = false;
  int _cacheBytes = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadCache();
    _loadPrivacy();
    AppSettings.instance.load();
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

  Future<void> _toggleNetwork(MediaNetwork network, bool enabled) async {
    final previous = _privacy;
    if (previous == null || _saving) return;
    final next = {...previous.mediaAutoDownload};
    if (enabled) {
      next.add(network);
    } else {
      next.remove(network);
    }
    final updated = previous.copyWith(mediaAutoDownload: next);
    setState(() => _saving = true);
    try {
      await widget.repository
          .savePrivacySettings(updated, only: {'media_auto_download'});
      if (mounted) setState(() => _privacy = updated);
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AuthService.arabicError(error))),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _clearCache() async {
    final confirmed = await showDialog<bool>(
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
            child: const Text('لا'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('امسح'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await MediaCache.instance.clear();
      await _loadCache();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('الكاش اتمسح')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SettingsAppBar('البيانات والتخزين'),
      body: DesktopSettingsBody(
        child: SettingsScrollFade(child: ListView(
        padding: EdgeInsets.only(bottom: context.spacing.xxl),
        children: <Widget>[
          const SettingsSectionLabel('التحميل التلقائي للميديا'),
          SettingsCard(
            children: <Widget>[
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
                  value: _privacy?.mediaAutoDownload.contains(network) ?? false,
                  onChanged: _privacy == null || _saving
                      ? null
                      : (value) => _toggleNetwork(network, value),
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
            child: InkWell(
                onTap: _privacy == null ? _loadPrivacy : null,
                child: Text(
                  _privacy == null
                      ? 'اضغط هنا لإعادة قراءة الإعداد.'
                      : 'تنزيل معاينات الصور في الشات على: ${_privacy!.autoDownloadLabel}. الفيديو والفويس بيتنزّلوا لما تشغّلهم.',
                  style: context.texts.bodySmall,
                )),
          ),
          const SettingsSectionLabel('جودة الوسائط المرسلة'),
          SettingsCard(
            children: <Widget>[
              ValueListenableBuilder<bool>(
                valueListenable: AppSettings.instance.imageOriginalQuality,
                builder: (context, value, _) => SettingsSwitchTile(
                  icon: Icons.photo_outlined,
                  title: 'ابعت الصور بالجودة الأصلية',
                  subtitle: 'مقفول: الصورة بتتصغّر وتتحول WebP قبل الرفع — '
                      'أقل نت ومساحة. المفتاح ده بيبدأ شيت الإرسال على الأصل.',
                  value: value,
                  onChanged: (next) =>
                      AppSettings.instance.setImageOriginalQuality(next),
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: AppSettings.instance.videoOriginalQuality,
                builder: (context, value, _) => SettingsSwitchTile(
                  icon: Icons.videocam_outlined,
                  title: 'ابعت الفيديو بالجودة الأصلية',
                  subtitle: 'مقفول: الفيديو بيتضغط لـ720p قبل الرفع. '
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
                      ? 'المتصفح هو اللي بينزّل الميديا على الويب'
                      : 'ميديا نزلت على الجهاز ده',
                  // على الويب مفيش عدّاد: المتصفح هو اللي بينزّل، فبنقول
                  // الحقيقة بدل ما نعرض صفر كأنه استهلاك حقيقي.
                  value: kIsWeb
                      ? 'بيتحسب على الموبايل'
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
              SettingsTile(
                icon: Icons.sd_storage_outlined,
                title: 'حجم الكاش',
                subtitle: kIsWeb
                    ? 'المتصفح بيدير كاش الصور والفيديو بنفسه'
                    : 'صور وفويس محفوظة على الجهاز',
                value: kIsWeb ? 'يديره المتصفح' : AppSettings.formatBytes(_cacheBytes),
                showChevron: false,
                trailing: kIsWeb
                    ? null
                    : Row(mainAxisSize: MainAxisSize.min, children: [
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
      )),
      ),
    );
  }
}

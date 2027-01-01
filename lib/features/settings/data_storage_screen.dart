import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../design/app_motion.dart';

import '../../data/app_settings.dart';
import '../../data/chat_repository.dart';
import '../../data/media_cache.dart';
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
  int _cacheBytes = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadCache();
    unawaited(AppSettings.instance.load());
  }

  Future<void> _loadCache() async {
    try {
      final bytes = await MediaCache.instance.sizeBytes();
      if (mounted) setState(() => _cacheBytes = bytes);
    } catch (_) {
      // مفيش تخزين متاح (اختبار أو جهاز من غير مساحة): بنسيب الصفر
    }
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
            child: ListView(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: Space.u16,
                vertical: Space.u12,
              ),
              children: <Widget>[
                // التحميل التلقائي وجودة الوسائط المرسلة انتقلوا لصفحة
                // «المحادثات» (زي واتساب): الصفوف هناك بتفتح صفحاتها،
                // والشاشة دي بقت للاستهلاك والكاش — مفيش إعداد في مكانين.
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
          ),
        ),
      ),
    );
  }

  /// "مقفول" / "واي فاي" / "واي فاي وبيانات الموبايل".
}

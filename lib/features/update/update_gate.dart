import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/app_config_service.dart';
import '../../theme/app_theme.dart';

/// بوابة التحديث.
///
/// التطبيق مش على متجر، فمفيش تحديث تلقائي. من غير الحتة دي، أي تغيير
/// في الداتابيز بيسيب اللي عنده نسخة قديمة عالق من غير ما يعرف.
///
/// القاعدة: مش بنقفل التطبيق غير لو الإعدادات على السيرفر قالت إن
/// النسخة دي مش مسموحة خلاص. غير كده بنعرض تنبيه يتقفل عادي، لأن
/// قفل تطبيق شغال أسوأ من نسخة قديمة.
class UpdateGate extends StatefulWidget {
  const UpdateGate({
    super.key,
    required this.child,
    this.configLoader,
    this.buildLoader,
  });

  final Widget child;

  /// للتجربة: بنحقن قارئ الإعدادات ورقم النسخة بدل ما نروح للسيرفر.
  final Future<AppConfig?> Function()? configLoader;
  final Future<int> Function()? buildLoader;

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> {
  /// آخر بيلد اتعرض عليه التنبيه العادي.
  static const String _promptedBuildKey = 'update_prompted_build';

  bool _checked = false;
  bool _promptShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  Future<void> _check() async {
    if (_checked) return;
    _checked = true;

    try {
      // بنعمل الخدمة بس لما نحتاجها فعلًا — إنشاؤها بيلمس Supabase،
      // ولو الحقن موجود مش محتاجينها خالص.
      final config = widget.configLoader != null
          ? await widget.configLoader!()
          : await AppConfigService().load();
      if (config == null || !mounted) return;

      final installed = widget.buildLoader != null
          ? await widget.buildLoader!()
          : await AppConfigService().installedBuild();
      if (!mounted) return;

    if (config.blocks(installed)) {
      await _showUpdateDialog(config, blocking: true);
      return;
    }
      if (config.outdated(installed) && !_promptShown) {
        // اتسأل عن نفس النسخة قبل كده؟ مفيش إزعاج تاني.
        if (await _promptedBuild() == installed) return;
        if (!mounted) return;
        _promptShown = true;
        await _markPrompted(installed);
        if (!mounted) return;
        await _showUpdateDialog(config, blocking: false);
      }
    } catch (_) {
      // مفيش معلومات النسخة (بلجن مش متاح أو نت واقف) — منمنعش التطبيق
    }
  }

  /// رقم البيلد اللي اتعرض عليه التنبيه آخر مرة (0 = ولا مرة).
  Future<int> _promptedBuild() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(_promptedBuildKey) ?? 0;
    } catch (_) {
      // التخزين مش متاح: نعرض التنبيه زي الأول بدل ما نخبّيه
      return 0;
    }
  }

  Future<void> _markPrompted(int build) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_promptedBuildKey, build);
    } catch (_) {
      // مش حرج: أسوأ حاجة إن التنبيه يظهر تاني
    }
  }

  Future<void> _showUpdateDialog(AppConfig config, {required bool blocking}) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: !blocking,
      builder: (dialogContext) => PopScope(
        canPop: !blocking,
        child: AlertDialog(
          title: Text(blocking ? 'لازم تحدّث التطبيق' : 'فيه نسخة أحدث'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                blocking
                    ? 'النسخة اللي عندك مش هتشتغل صح مع السيرفر. نزّل النسخة الجديدة وكمّل.'
                    : 'نزلت نسخة جديدة. التحديث بياخد دقيقة، ومش إجباري.',
                style: context.texts.bodyLarge,
              ),
              if (config.releaseNotes.trim().isNotEmpty) ...[
                SizedBox(height: context.spacing.md),
                Text(config.releaseNotes.trim(), style: context.texts.bodySmall),
              ],
            ],
          ),
          actions: [
            if (!blocking)
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('بعدين'),
              ),
            TextButton(
              onPressed: () async {
                final uri = Uri.tryParse(config.downloadUrl);
                if (uri != null) {
                  try {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  } catch (_) {
                    // لو المتصفح مش متاح، السطر اللي تحت بيقول اللينك
                  }
                }
                if (!blocking && dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              child: const Text('نزّل النسخة الجديدة'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

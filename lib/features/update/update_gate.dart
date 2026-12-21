import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/app_config_service.dart';
import '../../data/app_update.dart';
import '../../data/update_downloader.dart';
import '../../data/update_installer.dart';
import '../../data/update_notice.dart';
import '../../data/update_prefs.dart';
import '../../data/update_service.dart';
import '../../theme/app_theme.dart';
import 'update_sheet.dart';

/// بوابة التحديث.
///
/// التطبيق مش على متجر، فمفيش تحديث تلقائي. من غير الحتة دي، أي تغيير
/// في الداتابيز بيسيب اللي عنده نسخة قديمة عالق من غير ما يعرف.
///
/// القاعدة:
///   - النسخة اللي السيرفر شايفها غير مسموحة: نافذة إجبارية من غير «بعدين».
///   - غير كده: شريط هادي في قايمة المحادثات، مرة واحدة لكل نسخة، ومش
///     بيفتح نفسه كل مرة التطبيق يفتح.
///   - التنزيل بيبدأ بس لما المستخدم يدوس، وبيكمّل لو النت قطع.
class UpdateGate extends StatefulWidget {
  const UpdateGate({
    super.key,
    required this.child,
    this.configLoader,
    this.buildLoader,
    this.checkLoader,
    this.prefs,
    this.downloader,
    this.installer,
  });

  final Widget child;

  /// للتجربة: بنحقن قارئ الإعدادات ورقم النسخة بدل ما نروح للسيرفر.
  final Future<AppConfig?> Function()? configLoader;
  final Future<int> Function()? buildLoader;

  /// للتجربة: نتيجة الفحص كاملة.
  final Future<UpdateCheck> Function()? checkLoader;

  final UpdatePrefs? prefs;
  final UpdateDownloader? downloader;
  final UpdateInstaller? installer;

  @override
  State<UpdateGate> createState() => UpdateGateState();
}

class UpdateGateState extends State<UpdateGate> {
  bool _checked = false;

  late final UpdatePrefs _prefs = widget.prefs ?? UpdatePrefs();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => check());
  }

  Future<UpdateCheck?> _load() async {
    if (widget.checkLoader != null) return widget.checkLoader!();
    if (widget.configLoader != null || widget.buildLoader != null) {
      final config =
          widget.configLoader != null ? await widget.configLoader!() : null;
      final installed =
          widget.buildLoader != null ? await widget.buildLoader!() : 0;
      if (config == null) return UpdateCheck(installedBuild: installed);
      final uri = Uri.tryParse(config.downloadUrl);
      if (!config.outdated(installed) || uri == null) {
        return UpdateCheck(installedBuild: installed, config: config);
      }
      return UpdateCheck(
        installedBuild: installed,
        config: config,
        update: AppUpdate(
          build: config.latestBuild,
          version: config.version,
          downloadUrl: uri,
          notes: config.releaseNotes,
          minSupportedBuild: config.minSupportedBuild,
          verification: UpdateVerification(
            source: UpdateVerificationSource.config,
            sizeBytes: config.sizeBytes,
            sha256: config.sha256,
          ),
        ),
      );
    }
    return UpdateService().check();
  }

  /// بيفحص ويحدّث الشريط. بترجّع نتيجة الفحص عشان الإعدادات تعرضها.
  Future<UpdateCheck?> check({bool force = false}) async {
    if (_checked && !force) return null;
    _checked = true;
    try {
      if (!force && widget.checkLoader == null && !await _prefs.shouldCheck()) {
        // لسه فحصنا قريب — مش بنسأل السيرفر كل مرة التطبيق يفتح.
        return null;
      }
      final result = await _load();
      if (result == null) return null;
      await _prefs.markChecked();
      if (!mounted) return result;

      final update = result.update;
      if (update == null) {
        UpdateNotice.clear();
        return result;
      }

      if (result.blocking) {
        UpdateNotice.set(update);
        await _showBlockingDialog(update);
        return result;
      }

      final show = await _prefs.shouldShow(update.build);
      UpdateNotice.set(show ? update : null);
      return result;
    } catch (_) {
      // مفيش معلومات النسخة (بلجن مش متاح أو نت واقف) — منمنعش التطبيق
      return null;
    }
  }

  Future<void> _showBlockingDialog(AppUpdate update) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('لازم تحدّث التطبيق'),
          content: Text(
            'النسخة اللي عندك مش هتشتغل صح مع السيرفر. نزّل النسخة الجديدة وكمّل.',
            style: context.texts.bodyLarge,
          ),
          actions: <Widget>[
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                unawaited(UpdateSheet.show(
                  context,
                  update: update,
                  blocking: true,
                  downloader: widget.downloader,
                  installer: widget.installer,
                  prefs: _prefs,
                ));
              },
              child: const Text('حدّث الآن'),
            ),
          ],
        ),
      ),
    );
  }

  /// بتفتح شاشة التحديث لنسخة متاحة (من الشريط أو من الإعدادات).
  Future<void> openSheet(AppUpdate update, {bool blocking = false}) async {
    await UpdateSheet.show(
      context,
      update: update,
      blocking: blocking,
      downloader: widget.downloader,
      installer: widget.installer,
      prefs: _prefs,
    );
  }

  @override
  Widget build(BuildContext context) =>
      UpdateGateScope(state: this, child: widget.child);
}

/// الوصول لبوابة التحديث من أي مكان (شاشة الإعدادات مثلًا).
class UpdateGateScope extends InheritedWidget {
  const UpdateGateScope({
    super.key,
    required this.state,
    required super.child,
  });

  final UpdateGateState state;

  static UpdateGateState? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UpdateGateScope>()?.state;

  @override
  bool updateShouldNotify(UpdateGateScope oldWidget) => false;
}

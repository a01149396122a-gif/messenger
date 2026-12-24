import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import '../../design/app_motion.dart';

import '../../data/app_update.dart';
import '../../data/update_downloader.dart';
import '../../data/update_installer.dart';
import '../../data/update_prefs.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/numerals.dart';

/// شاشة التحديث: تنزيل بجوه التطبيق، بمؤشر تقدّم، مع استكمال لو النت قطع،
/// وتحقق من الملف قبل التثبيت.
///
/// القاعدة: مفيش تنزيل في الخلفية. التنزيل بيبدأ بس لما المستخدم يدوس
/// «نزّل التحديث» من الشاشة دي، وبيتوقف لما يقول «إلغاء».
class UpdateSheet extends StatefulWidget {
  const UpdateSheet({
    super.key,
    required this.update,
    this.blocking = false,
    this.downloader,
    this.installer,
    this.prefs,
    this.onLater,
    this.embedded = false,
  });

  final AppUpdate update;
  final bool blocking;

  /// لو الشاشة متحطة جوه الصفحة (مش bottom sheet): مفيش Navigator نقفل بيه،
  /// فبنعرض حالة "خلص" بدل ما نقفل.
  final bool embedded;
  final UpdateDownloader? downloader;
  final UpdateInstaller? installer;
  final UpdatePrefs? prefs;
  final VoidCallback? onLater;

  static Future<void> show(
    BuildContext context, {
    required AppUpdate update,
    bool blocking = false,
    UpdateDownloader? downloader,
    UpdateInstaller? installer,
    UpdatePrefs? prefs,
    VoidCallback? onLater,
  }) {
    return showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      // الشيت فيه ملاحظات التحديث + شريط تقدم + زرارين، وملاحظات الإصدار
      // ممكن تكون طويلة: بيتسكرول جوّاه بدل ما الزرار يطلع بره الشاشة.
      scrollBody: true,
      builder: (_) => UpdateSheet(
        update: update,
        blocking: blocking,
        downloader: downloader,
        installer: installer,
        prefs: prefs,
        onLater: onLater,
      ),
    );
  }

  @override
  State<UpdateSheet> createState() => _UpdateSheetState();
}

enum _Phase { idle, downloading, verifying, ready, installing, blocked, failed }

class _UpdateSheetState extends State<UpdateSheet> with WidgetsBindingObserver {
  late final UpdateDownloader _downloader =
      widget.downloader ?? UpdateDownloader();
  late final UpdateInstaller _installer =
      widget.installer ?? UpdateInstaller();
  late final UpdatePrefs _prefs = widget.prefs ?? UpdatePrefs();

  _Phase _phase = _Phase.idle;
  int _received = 0;
  int? _total;
  String? _error;
  File? _file;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _total = widget.update.verification.sizeBytes;
    unawaited(_resumeIfStarted());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// المستخدم راح للإعدادات وسمح بالتثبيت ورجع: بنكمّل لوحده بدل ما يبدأ
  /// من الأول. الملف متحقق منه أصلاً.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _phase == _Phase.blocked) {
      unawaited(_install());
    }
  }

  /// لو كان فيه تنزيل بدأ قبل كده، بنكمّل من اللي نزل بدل ما نبدأ من الأول.
  Future<void> _resumeIfStarted() async {
    try {
      final pending = await _prefs.pending();
      if (pending != widget.update.build) return;
      final part = await _downloader.partFile(widget.update);
      if (!await part.exists()) return;
      final length = await part.length();
      if (length <= 0) return;
      if (!mounted) return;
      setState(() {
        _received = length;
        _phase = _Phase.idle;
      });
    } catch (_) {
      // مفيش ملف جزئي — مفيش حاجة نكملها.
    }
  }

  int get _percent {
    final total = _total;
    if (total == null || total <= 0) return 0;
    return ((_received / total) * 100).clamp(0, 100).round();
  }

  Future<void> _start() async {
    // التحقق شرط للتنزيل مش خطوة بعده: من غير بصمة منشورة مفيش حاجة تثبت
    // إن اللي هينزل هو اللي اتنشر، فمش بنبدأ تنزيل أصلًا.
    if (!widget.update.verifiable) {
      setState(() {
        _phase = _Phase.failed;
        _error = 'النسخة المنشورة مالهاش بصمة SHA-256، فمش هننزّل ملف '
            'مش متحقق منه.';
      });
      return;
    }
    setState(() {
      _phase = _Phase.downloading;
      _error = null;
    });
    await _prefs.setPending(widget.update.build);
    try {
      final file = await _downloader.download(
        widget.update,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _received = received;
            _total = total ?? _total;
          });
        },
      );
      if (!mounted) return;
      // أثر في اللوج: الاختبار الآلي بيستنى العلامة دي بدل ما يخمّن.
      debugPrint('UPDATE_VERIFIED build=${widget.update.build}');
      setState(() {
        _file = file;
        _phase = _Phase.verifying;
      });
      await _install();
    } on UpdateCancelled {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.idle;
      });
    } on UpdateVerificationException catch (error) {
      await _prefs.clearPending();
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _error = error.message;
      });
    } on UpdateDownloadException catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _error = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _error = 'التنزيل مكملش: $error';
      });
    }
  }

  Future<void> _install() async {
    final file = _file;
    if (file == null) return;
    // البوابة الأخيرة قبل المثبّت: نفس الشرط اللي `_start` بيفحصه، لأن
    // `_install` بتتنادى كمان من رجوع التطبيق من الإعدادات ومن زر
    // «سمحت؟ كمّل التثبيت».
    if (!widget.update.verifiable) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _error = 'الملف مش متحقق منه (مفيش بصمة منشورة) — التثبيت اتوقف.';
      });
      return;
    }
    if (!await _installer.canInstall()) {
      debugPrint('UPDATE_BLOCKED_INSTALL');
      if (!mounted) return;
      setState(() {
        _phase = _Phase.blocked;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _phase = _Phase.installing;
    });
    final result = await _installer.install(file);
    if (!mounted) return;
    switch (result.outcome) {
      case InstallOutcome.started:
        debugPrint('UPDATE_INSTALL_STARTED');
        await _prefs.clearPending();
        if (!mounted) break;
        if (widget.embedded) {
          setState(() {
            _phase = _Phase.ready;
          });
        } else {
          Navigator.of(context).maybePop();
        }
        break;
      case InstallOutcome.permissionMissing:
        setState(() {
          _phase = _Phase.blocked;
        });
        break;
      case InstallOutcome.failed:
        setState(() {
          _phase = _Phase.failed;
          _error = result.detail ?? 'مثبّت أندرويد مرفض يفتح الملف.';
        });
        break;
    }
  }

  Future<void> _openPermission() async {
    await _installer.openInstallPermission();
    // مش بنستنى رجوع التطبيق بس: بنعيد الفحص بعد شوية، لأن بعض الأجهزة
    // بترجع من الإعدادات من غير حدث resume موثوق.
    await Future<void>.delayed(const Duration(seconds: 2)); // design-lint: ok — مؤقت، مش حركة
    if (!mounted) return;
    if (await _installer.canInstall()) {
      await _install();
    }
  }

  @override
  Widget build(BuildContext context) {
    final update = widget.update;
    final theme = context;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Layout.maxWidthForm),
          child: Container(
            margin: const EdgeInsets.all(Space.u16),
            padding: const EdgeInsets.all(Space.u20),
            decoration: BoxDecoration(
              color: theme.colors.card,
              borderRadius: BorderRadius.circular(Radii.r16),
              border: Border.all(
                color: theme.colors.accentGoldBorder,
                width: Sizes.borderWidth,
              ),
              boxShadow: theme.shadows.card,
            ),
            child: Column(
          // الشاشة الكاملة (التحديث الإجباري) بتاخد الطول كله عشان زرار
          // التنزيل يبقى ثابت تحت، مش معلّق في النص.
          mainAxisSize: widget.embedded ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              widget.blocking ? 'لازم تحدّث التطبيق' : 'تحديث التطبيق',
              style: theme.typography.pageTitle.copyWith(
                color: theme.colors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: theme.spacing.sm),
            Text(
              _subtitle(),
              style: theme.typography.subtitle
                  .copyWith(color: theme.colors.textSecondary),
            ),
            if (update.notes.trim().isNotEmpty) ...<Widget>[
              SizedBox(height: theme.spacing.md),
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(theme.spacing.md),
                decoration: BoxDecoration(
                  color: theme.colors.card,
                  borderRadius: BorderRadius.circular(context.radii.md),
                ),
                child: Text(
                  update.notes.trim(),
                  style: theme.typography.body
                      .copyWith(color: theme.colors.textPrimary),
                ),
              ),
            ],
            SizedBox(height: theme.spacing.lg),
            if (_phase == _Phase.downloading || _phase == _Phase.verifying) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(Radii.pill),
                child: LinearProgressIndicator(
                  value: _phase == _Phase.verifying
                      ? null
                      : (_total == null ? null : _received / _total!),
                  minHeight: Sizes.progressBarHeight,
                  color: theme.colors.accentGold,
                  backgroundColor: theme.colors.onMediaSoft,
                ),
              ),
              SizedBox(height: theme.spacing.sm),
              Text(
                _phase == _Phase.verifying
                    ? 'بنتأكد من الملف…'
                    : '${_bytes(_received)} من ${_total == null ? '؟' : _bytes(_total!)} (${Ar.number(_percent)}٪)',
                style: theme.texts.bodySmall,
              ),
            ],
            if (_phase == _Phase.blocked)
              Container(
                width: double.infinity,
                padding: EdgeInsets.all(theme.spacing.md),
                decoration: BoxDecoration(
                  color: theme.colors.card,
                  borderRadius: BorderRadius.circular(context.radii.md),
                ),
                child: Text(
                  'أندرويد مانع التطبيق إنه يثبّت. اضغط «افتح الإعدادات» وسيب '
                  '«السماح من هذا المصدر» مفتوح، وارجع هنا وكمّل التثبيت. '
                  'الملف نزل واتأكدنا منه، مش هينزل تاني.',
                  style: theme.texts.bodySmall,
                ),
              ),
            if (_error != null) ...<Widget>[
              Text(
                _error!,
                style: theme.texts.bodySmall?.copyWith(color: theme.colors.danger),
              ),
            ],
            if (_phase == _Phase.blocked)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: _install,
                  child: const Text('سمحت؟ كمّل التثبيت'),
                ),
              ),
            if (widget.embedded) const Spacer(),
            SizedBox(height: theme.spacing.lg),
            Row(
              children: <Widget>[
                if (!widget.blocking)
                  TextButton(
                    onPressed: _phase == _Phase.downloading
                        ? null
                        : () {
                            widget.onLater?.call();
                            Navigator.of(context).maybePop();
                          },
                    child: const Text('بعدين'),
                  ),
                const Spacer(),
                _primaryButton(theme),
              ],
            ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _primaryButton(BuildContext context) {
    switch (_phase) {
      case _Phase.downloading:
        return TextButton(
          onPressed: () {
            _downloader.cancel();
          },
          child: const Text('إلغاء'),
        );
      case _Phase.verifying:
      case _Phase.installing:
        return FilledButton(
          onPressed: null,
          style: _goldStyle(context),
          child: SizedBox(
            width: context.sizes.iconMd,
            height: context.sizes.iconMd,
            child: CircularProgressIndicator(
              strokeWidth: context.sizes.borderWidth,
              color: context.colors.onAccentGold,
            ),
          ),
        );
      case _Phase.blocked:
        return FilledButton(
          onPressed: _openPermission,
          style: _goldStyle(context),
          child: const Text('افتح الإعدادات'),
        );
      case _Phase.ready:
      case _Phase.failed:
      case _Phase.idle:
        final resume = _received > 0 && _phase == _Phase.idle;
        return FilledButton(
          onPressed: _start,
          style: _goldStyle(context),
          child: Text(resume ? 'كمّل التنزيل' : 'نزّل التحديث'),
        );
    }
  }

  /// زر التحديث الأساسي: ذهبي بارتفاع لمس كامل وزوايا ١٢.
  ButtonStyle _goldStyle(BuildContext context) => FilledButton.styleFrom(
        minimumSize: const Size(Sizes.touchTargetMin, Sizes.touchTargetMin),
        backgroundColor: context.colors.accentGold,
        foregroundColor: context.colors.onAccentGold,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.r12),
        ),
      );

  String _subtitle() {
    final size = widget.update.verification.sizeBytes;
    final sizeText = size == null ? '' : ' (${_bytes(size)})';
    return 'نسخة ${widget.update.build}$sizeText هتنزل جوه التطبيق، وبعد ما نتأكد '
        'منها هيفتح مثبّت أندرويد يأكّد التحديث.';
  }

  static String _bytes(int value) {
    if (value < 1024) return '$value بايت';
    if (value < 1024 * 1024) {
      return '${Ar.digits((value / 1024).toStringAsFixed(0))} ك.ب';
    }
    return '${Ar.digits((value / (1024 * 1024)).toStringAsFixed(1))} م.ب';
  }
}


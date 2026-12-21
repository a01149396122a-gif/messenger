import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../data/app_settings.dart';
import '../../data/backup/backup.dart';
import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import 'settings_widgets.dart';

/// النسخ الاحتياطي والاستعادة.
///
/// الشاشة دي بتتكلم مع [BackupService] بس: مفيش منطق تشفير هنا. اللي بيبان
/// للمستخدم: نسخة واحدة بباسورد، تقدم حقيقي، وإلغاء بيوقف فعلاً.
class BackupScreen extends StatefulWidget {
  const BackupScreen({
    super.key,
    this.service,
    this.auto,
    this.pickFile,
    this.saveFile,
  });

  final BackupService? service;
  final BackupAutoService? auto;

  /// للاختبارات: بدل ما نفتح منتقي الملفات الحقيقي. المسارات بس — الشاشة
  /// ما تعرفش حاجة عن dart:io عشان تشتغل على الويب كمان.
  final Future<String?> Function()? pickFile;
  final Future<String?> Function(String suggestedName)? saveFile;

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  late final BackupService _service = widget.service ?? BackupService();
  late final BackupAutoService _auto = widget.auto ?? BackupAutoService();

  bool _autoEnabled = false;
  bool _autoMedia = false;
  DateTime? _lastAt;
  int _lastBytes = 0;
  String? _lastError;
  bool _busy = false;
  BackupProgress? _progress;
  bool _cancelRequested = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final enabled = await _auto.isEnabled();
    final at = await _auto.lastBackupAt();
    final bytes = await _auto.lastBackupBytes();
    final error = await _auto.lastError();
    final media = await _auto.includesMedia();
    if (!mounted) return;
    setState(() {
      _autoEnabled = enabled;
      _autoMedia = media;
      _lastAt = at;
      _lastBytes = bytes;
      _lastError = error;
    });
  }

  Future<String?> _askPassword({required bool confirm}) {
    return showAppDialog<String>(
      context: context,
      builder: (dialogContext) => _PasswordDialog(confirm: confirm),
    );
  }

  /// التقدم بيتعرض جوه الشاشة نفسها (مش في نافذة): أبسط، وأقرب للتحكم،
  /// وزرار الإلغاء جنبه على طول.
  Future<void> _runWithProgress({
    required Future<void> Function(
      void Function(BackupProgress progress) onProgress,
      bool Function() isCanceled,
    ) run,
  }) async {
    setState(() {
      _progress = const BackupProgress(0, 0);
      _cancelRequested = false;
    });
    try {
      await run(
        (value) {
          if (mounted) setState(() => _progress = value);
        },
        () => _cancelRequested,
      );
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _createBackup() async {
    if (_busy) return;
    final includeMedia = await _askMediaChoice();
    if (includeMedia == null) return;
    final password = await _askPassword(confirm: true);
    if (password == null) return;

    setState(() => _busy = true);
    try {
      final target = await _pickTarget();
      if (target == null) return;
      late BackupResult result;
      await _runWithProgress(
        run: (onProgress, isCanceled) async {
          result = await _service.create(
            targetPath: target,
            password: password,
            includeMedia: includeMedia,
            onProgress: onProgress,
            isCanceled: isCanceled,
          );
        },
      );
      await _auto.recordManualBackup(result.bytes);
      await _load();
      if (!mounted) return;
      _snack(
        'النسخة خلصت: ${AppSettings.formatBytes(result.bytes)} في '
        '${Ar.digits((result.elapsed.inMilliseconds / 1000).toStringAsFixed(1))} ثانية',
      );
    } on BackupCanceledException {
      if (mounted) _snack('اتلغت — مفيش ملف اتحفظ');
    } on BackupException catch (error) {
      if (mounted) _snack(error.message);
    } catch (_) {
      if (mounted) _snack('النسخة فشلت — جرّب تاني');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool?> _askMediaChoice() {
    return showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('النسخة تشمل الوسائط؟'),
        content: const Text(
          'من غير الوسائط: الرسايل والمسودات والإعدادات بس، والملف صغير. '
          'مع الوسائط: الصور والرسايل الصوتية والملفات كمان، والملف بيكبر '
          'بحسب حجم الكاش.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('من غير وسائط'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('مع الوسائط'),
          ),
        ],
      ),
    );
  }

  Future<String?> _pickTarget() async {
    final stamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final name = 'rasael-backup-$stamp.rsbak';
    final custom = widget.saveFile;
    if (custom != null) return custom(name);
    if (!kIsWeb) {
      try {
        final path = await FilePicker.platform.saveFile(
          fileName: name,
          type: FileType.any,
        );
        if (path != null && path.isNotEmpty) {
          return await _service.resolveTarget(path, name);
        }
      } catch (_) {
        // منصة مش بتدعم حوار الحفظ: بنكمل بالمجلد الخاص بالتطبيق
      }
    }
    return _service.resolveTarget(
      await _auto.defaultBackupPath(name),
      name,
    );
  }

  Future<void> _restore() async {
    if (_busy) return;
    String? source;
    final picker = widget.pickFile;
    if (picker != null) {
      source = await picker();
    } else {
      final picked = await FilePicker.platform.pickFiles(type: FileType.any);
      source = picked?.files.single.path;
    }
    if (source == null) return;
    final password = await _askPassword(confirm: false);
    if (password == null) return;
    final mode = await _askMode();
    if (mode == null) return;

    setState(() => _busy = true);
    try {
      late RestoreResult result;
      await _runWithProgress(
        run: (onProgress, isCanceled) async {
          result = await _service.restore(
            sourcePath: source!,
            password: password,
            mode: mode,
            onProgress: onProgress,
            isCanceled: isCanceled,
          );
        },
      );
      if (!mounted) return;
      _snack(
        'الاستعادة خلصت: ${Ar.number(result.addedMessages)} رسالة جديدة، '
        '${Ar.number(result.mediaFiles)} ملف. اقفل الشات وافتحه لو كان مفتوح '
        'عشان تشوف اللي اتضاف.',
      );
      await _load();
    } on WrongPasswordException {
      if (mounted) _snack('الباسورد غلط — الملف ما اتفتحش');
    } on BackupCanceledException {
      if (mounted) _snack('اتلغت — البيانات زي ما هي');
    } on CorruptBackupException {
      if (mounted) _snack('الملف تالف أو ناقص — البيانات زي ما هي');
    } catch (_) {
      if (mounted) _snack('الاستعادة فشلت — البيانات زي ما هي');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<RestoreMode?> _askMode() {
    return showAppDialog<RestoreMode>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('إزاي نستعيد؟'),
        content: const Text(
          'الدمج (الأنسب): بيضيف الرسايل الناقصة ويسيب اللي على الجهاز '
          'زي ما هو — مفيش رسالة أحدث بتتمسح. '
          'الاستبدال: بيمسح بيانات الجهاز ويحط اللي في الملف مكانها.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(RestoreMode.replace),
            child: const Text('استبدال'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(RestoreMode.merge),
            child: const Text('دمج'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleAuto(bool value) async {
    if (!value) {
      await _auto.disable();
      if (mounted) setState(() => _autoEnabled = false);
      return;
    }
    final password = await _askPassword(confirm: true);
    if (password == null) return;
    await _auto.enable(password);
    if (!mounted) return;
    // التفعيل بيبان فورًا؛ النسخة الأولى بتشتغل في الخلفية لأنها ممكن
    // تاخد دقايق مع الميديا، وما ينفعش الشاشة تتجمّد على زرار.
    setState(() {
      _autoEnabled = true;
      _busy = true;
    });
    _snack('التلقائي اتفعّل — بنعمل أول نسخة دلوقتي');
    try {
      await _auto.maybeRun();
    } catch (_) {
      // الفشل بيتسجل جوه الخدمة وبيظهر في سطر «آخر نسخة تلقائية فشلت»
    } finally {
      await _load();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _lastLabel() {
    final at = _lastAt;
    if (at == null) return 'مفيش نسخة لسه';
    return '${Ar.date(at)} — ${Ar.clock(at)} · '
        '${AppSettings.formatBytes(_lastBytes)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SettingsAppBar('النسخ الاحتياطي'),
      body: DesktopSettingsBody(
        child: SettingsScrollFade(
          child: ListView(
            padding: EdgeInsets.only(bottom: context.spacing.xxl),
            children: <Widget>[
              if (_busy)
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    context.spacing.lg,
                    context.spacing.lg,
                    context.spacing.lg,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      // دايمًا محدد: المؤشر غير المحدد بيلف للأبد، وده
                      // بيمنع الاختبارات (والعين) من إنها تعرف إن خلص.
                      LinearProgressIndicator(
                        value: _progress?.fraction ?? 0,
                      ),
                      SizedBox(height: context.spacing.xs),
                      Row(
                        children: <Widget>[
                          Text('${_progress?.percent ?? 0}٪',
                              style: context.texts.bodySmall),
                          const Spacer(),
                          TextButton(
                            onPressed: () =>
                                setState(() => _cancelRequested = true),
                            child: const Text('إلغاء'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              const SettingsSectionLabel('نسخة على الجهاز'),
              SettingsCard(
                children: <Widget>[
                  SettingsTile(
                    icon: Icons.save_alt,
                    title: 'اعمل نسخة دلوقتي',
                    subtitle: 'ملف واحد مشفّر بباسورد تختاره',
                    onTap: _busy ? null : _createBackup,
                  ),
                  SettingsTile(
                    icon: Icons.history,
                    title: 'آخر نسخة',
                    subtitle: _lastLabel(),
                    showChevron: false,
                  ),
                  if (_lastError != null)
                    SettingsTile(
                      icon: Icons.error_outline,
                      title: 'آخر نسخة تلقائية فشلت',
                      subtitle: _lastError,
                      showChevron: false,
                    ),
                ],
              ),
              const SettingsSectionLabel('نسخة تلقائية'),
              SettingsCard(
                children: <Widget>[
                  SettingsSwitchTile(
                    icon: Icons.schedule,
                    title: 'نسخة كل يوم',
                    subtitle: 'آخر ٣ نسخ بتتحفظ. المفتاح بيفضل على الجهاز عشان '
                        'تشتغل من غير ما تسألك الباسورد كل يوم.',
                    value: _autoEnabled,
                    onChanged: _busy ? (_) {} : _toggleAuto,
                  ),
                  if (_autoEnabled)
                    SettingsSwitchTile(
                      icon: Icons.perm_media_outlined,
                      title: 'النسخة اليومية تشمل الوسائط',
                      subtitle: 'مقفول: النسخة اليومية للرسايل والإعدادات بس. '
                          'مع الوسائط الملف بيكبر لحد ٢٥٠ م.ب، و٣ نسخ بيه '
                          'بياكلوا مساحة كبيرة من الجهاز.',
                      value: _autoMedia,
                      onChanged: (value) async {
                        await _auto.setIncludesMedia(value);
                        if (mounted) setState(() => _autoMedia = value);
                      },
                    ),
                ],
              ),
              const SettingsSectionLabel('استعادة'),
              SettingsCard(
                children: <Widget>[
                  SettingsTile(
                    icon: Icons.restore,
                    title: 'استعيد من ملف',
                    subtitle: 'على نفس الجهاز أو جهاز تاني — بالباسورد',
                    onTap: _busy ? null : _restore,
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
                  'الباسورد مش بيتحفظ في أي مكان. لو نسيته، الملف مش هيتفتح — '
                  'دي الحماية نفسها.',
                  style: context.texts.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// نافذة الباسورد. الحقول بتتملك هنا عشان تتقفل مع النافذة نفسها — لو
/// اتملكت في الشاشة الأم، بتتقفل وهي لسه بتترسم وقت الخروج.
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.confirm});

  final bool confirm;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final TextEditingController _password = TextEditingController();
  final TextEditingController _again = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _again.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _password.text;
    if (value.length < 6) {
      setState(() => _error = '٦ حروف على الأقل');
      return;
    }
    if (widget.confirm && value != _again.text) {
      setState(() => _error = 'الباسوردين مش زي بعض');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.confirm ? 'باسورد النسخة' : 'باسورد النسخة'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            widget.confirm
                ? 'الباسورد ده هو اللي هيفتح الملف. لو ضاع، النسخة مش '
                    'هتتفتح تاني — مفيش استرجاع.'
                : 'اكتب الباسورد اللي حطيته وقت النسخ.',
            style: context.texts.bodySmall,
          ),
          SizedBox(height: context.spacing.md),
          TextField(
            controller: _password,
            obscureText: true,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'الباسورد',
              errorText: _error,
            ),
          ),
          if (widget.confirm) ...<Widget>[
            SizedBox(height: context.spacing.sm),
            TextField(
              controller: _again,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'الباسورد تاني'),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(widget.confirm ? 'كمّل' : 'افتح'),
        ),
      ],
    );
  }
}

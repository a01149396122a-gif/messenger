import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/sticker_import.dart';
import '../../data/sticker_import_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';

/// إذن الوصول للملفات.
///
/// الإذن بيطلب في لحظته: قبل أول اختيار فعلي، وبشرح قصير قبله. على
/// أندرويد 9 وأقدم بس التخزين بيحتاج إذن وقت تشغيل (منتقي النظام في
/// الإصدارات الأحدث مش محتاج). لو المستخدم رفض، مفيش محاولة تانية
/// صامتة: بنقول له إن الإذن مرفوض وبنحط زرار يفتح إعدادات النظام.
class StickerFileAccess {
  static const MethodChannel _channel = MethodChannel('messenger/app_settings');

  static Future<bool> ensure(BuildContext context) async {
    // الويب مالوش أذونات تخزين وقت تشغيل، والنداء الأصلي ملوش تنفيذ ويب:
    // كان بيستنى المهلة (٣ ثواني) قبل ما شيت الملصقات يفتح.
    if (kIsWeb) return true;
    final needs = await _call<bool>('needsStoragePermission') ?? false;
    if (!needs) return true;

    final granted = await _call<bool>('hasStoragePermission') ?? false;
    if (granted) return true;

    if (!context.mounted) return false;
    final proceed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('إذن الملفات'),
        content: const Text(
          'عشان نختار ملصقات من موبايلك، التطبيق محتاج إذن يقرا الملفات. '
          'مش بنقرا غير اللي تختاره بنفسك.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('مش دلوقتي'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('متابعة'),
          ),
        ],
      ),
    );
    if (proceed != true) return false;

    final afterRequest =
        await _call<bool>('requestStoragePermission') ?? false;
    if (afterRequest) return true;

    if (!context.mounted) return false;
    await showAppDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('الإذن مرفوض'),
        content: const Text(
          'من غير إذن الملفات مش هنقدر نفتح الملصقات. تقدر تسمح بيه من '
          'إعدادات النظام.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('تمام'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              unawaited(openSettings());
            },
            child: const Text('افتح الإعدادات'),
          ),
        ],
      ),
    );
    return false;
  }

  /// بيحاول يفتح صفحة التطبيق في إعدادات النظام.
  static Future<void> openSettings() async {
    await _call<void>('openAppSettings');
  }

  static Future<T?> _call<T>(String method) async {
    try {
      // مهلة قصيرة: لو المنصة مش بترد (منصة مش ساندة النداء مثلاً)،
      // بنكمّل كأن مفيش إذن مطلوب بدل ما الزرار يفضل مقفول للأبد.
      return await _channel
          .invokeMethod<T>(method)
          .timeout(const Duration(seconds: 3)); // design-lint: ok (مؤقت أو مهلة، مش حركة)
    } catch (_) {
      return null;
    }
  }
}

/// كل شاشات الاستيراد: الإذن، الاختيار، الاسم، التقدم، والنتيجة.
///
/// بيرجع true لو اتضاف باكت جديد (عشان الشيت يعيد القراءة).
Future<bool> startStickerImport(
  BuildContext context, {
  StickerImportService? service,
}) async {
  final importService = service ?? StickerImportService();

  if (!await StickerFileAccess.ensure(context)) return false;
  if (!context.mounted) return false;

  final picked = await importService.pickCandidates();
  if (!context.mounted) return false;
  if (picked == null || picked.isEmpty) {
    _toast(context, 'مفيش ملفات اتختارت');
    return false;
  }

  final tooMany = packSizeError(picked.length);
  if (tooMany != null) {
    if (!context.mounted) return false;
    await showAppDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('الحزمة كبيرة'),
        content: Text(tooMany),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
    return false;
  }

  final uid = _currentUid();
  if (uid == null) {
    _toast(context, 'لازم تكون مسجل دخول');
    return false;
  }

  final name = await showAppDialog<String>(
    context: context,
    builder: (_) => _PackNameDialog(initial: _suggestedName(picked)),
  );
  if (name == null || name.isEmpty || !context.mounted) return false;

  final result = await showAppDialog<StickerImportResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ImportProgressDialog(
      service: importService,
      uid: uid,
      packName: name,
      candidates: picked,
    ),
  );
  if (!context.mounted) return false;
  if (result == null) return false;

  await showAppDialog<void>(
    context: context,
    builder: (_) => _ImportResultDialog(result: result),
  );
  return result.addedSomething;
}

String? _currentUid() {
  try {
    return Supabase.instance.client.auth.currentUser?.id;
  } catch (_) {
    return null;
  }
}

/// الاسم المقترح: اسم المجلد اللي الملفات جاية منه.
String _suggestedName(List<StickerCandidate> picked) {
  try {
    final parent = picked.first.file.parent.path;
    final parts =
        parent.split('/').where((segment) => segment.trim().isNotEmpty);
    if (parts.isEmpty) return 'ملصقاتي';
    final name = normalizePackName(parts.last);
    return name.isEmpty ? 'ملصقاتي' : name;
  } catch (_) {
    return 'ملصقاتي';
  }
}

void _toast(BuildContext context, String text) {
  try {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text)));
  } catch (_) {
    // مفيش Scaffold حوالينا
  }
}

class _PackNameDialog extends StatefulWidget {
  const _PackNameDialog({required this.initial});

  final String initial;

  @override
  State<_PackNameDialog> createState() => _PackNameDialogState();
}

class _PackNameDialogState extends State<_PackNameDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = normalizePackName(_controller.text);
    if (name.isEmpty) return;
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('اسم الحزمة'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: stickerPackNameMaxLength,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: const InputDecoration(hintText: 'مثلاً: ملصقاتي'),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(onPressed: _submit, child: const Text('ابدأ')),
      ],
    );
  }
}

class _ImportProgressDialog extends StatefulWidget {
  const _ImportProgressDialog({
    required this.service,
    required this.uid,
    required this.packName,
    required this.candidates,
  });

  final StickerImportService service;
  final String uid;
  final String packName;
  final List<StickerCandidate> candidates;

  @override
  State<_ImportProgressDialog> createState() => _ImportProgressDialogState();
}

class _ImportProgressDialogState extends State<_ImportProgressDialog> {
  final ValueNotifier<StickerImportProgress> _progress =
      ValueNotifier<StickerImportProgress>(const StickerImportProgress());
  final StickerImportCancel _cancel = StickerImportCancel();
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final result = await widget.service.run(
      uid: widget.uid,
      packName: widget.packName,
      candidates: widget.candidates,
      progress: _progress,
      cancel: _cancel,
    );
    if (!mounted) return;
    _closing = true;
    Navigator.of(context).pop(result);
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('بستورد الملصقات'),
      content: ValueListenableBuilder<StickerImportProgress>(
        valueListenable: _progress,
        builder: (context, progress, _) {
          final total = progress.total;
          final done = progress.done;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              LinearProgressIndicator(
                value: total == 0 ? null : progress.fraction,
                minHeight: Sizes.progressBarHeight,
                color: context.colors.accentGold,
                backgroundColor: context.colors.onMediaSoft,
              ),
              SizedBox(height: context.spacing.md),
              Text(
                total == 0
                    ? 'بنتحقق من الملفات…'
                    : '${Ar.number(done)} من ${Ar.number(total)}',
                style: context.texts.labelSmall!,
              ),
              if (progress.current.isNotEmpty) ...<Widget>[
                SizedBox(height: context.spacing.xs),
                Text(
                  progress.current,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.labelSmall!,
                ),
              ],
              if (progress.rejected > 0) ...<Widget>[
                SizedBox(height: context.spacing.xs),
                Text(
                  'اترفض ${Ar.number(progress.rejected)} لحد دلوقتي',
                  style: context.texts.labelSmall!,
                ),
              ],
            ],
          );
        },
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _closing ? null : () => _cancel.request(),
          child: const Text('إلغاء'),
        ),
      ],
    );
  }
}

class _ImportResultDialog extends StatelessWidget {
  const _ImportResultDialog({required this.result});

  final StickerImportResult result;

  @override
  Widget build(BuildContext context) {
    final title = result.cancelled
        ? 'اتلغى الاستيراد'
        : (result.addedSomething ? 'خلص الاستيراد' : 'مفيش حاجة اتضافت');
    final body = result.error ?? result.summary;
    return AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('تمام'),
        ),
      ],
    );
  }
}


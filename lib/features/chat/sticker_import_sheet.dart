import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/sticker_import.dart';
import '../../data/sticker_import_service.dart';
import '../../data/wastickers.dart';
import '../../data/wastickers_import_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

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
    return PopScope(
      canPop: _closing,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) _cancel.request();
      },
      child: AlertDialog(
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
      ),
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


// ---------------------------------------------------------------------------
// استيراد حزمة واتساب (.wastickers)
// ---------------------------------------------------------------------------

/// ملف `.wastickers` اتختار من الجهاز (أو وصل من مشاركة تطبيق تاني).
class PickedWastickers {
  const PickedWastickers({required this.bytes, required this.name});

  final Uint8List bytes;
  final String name;
}

/// بيختار ملف حزمة واحد من الجهاز. null معناها المستخدم قفل من غير اختيار
/// (أو الملف أكبر من الحد — الرسالة بتظهر في الشاشة اللي نادت).
/// خطّاف اختبار: بديل **اختيار** ملف `.wastickers` من الجهاز.
///
/// المنتقي native، فالأتمتة ما بتوصلهوش. الخطّاف بيرجّع نتيجة المنتقي
/// الخام ([FilePickerResult]) — مش [PickedWastickers] جاهزة — والمسار
/// الحقيقي بيكمّل عليها: قراءة البايتات، فحص الحجم، وفك الحزمة.
@visibleForTesting
Future<FilePickerResult?> Function()? debugWastickersPicker;

Future<PickedWastickers?> pickWastickersFile(BuildContext context) async {
  FilePickerResult? result;
  try {
    // withData: true مقصود: على أندرويد ١١+ الملف بييجي من منتقي النظام
    // بمسار مش مقروء كملف عادي، فالبايتات بتيجي مع النتيجة على طول.
    result = await (debugWastickersPicker?.call() ??
        FilePicker.platform.pickFiles(
          allowMultiple: false,
          withData: true,
          type: FileType.any,
        ));
  } catch (_) {
    if (context.mounted) _toast(context, 'مش قادرين نفتح ملفات الجهاز');
    return null;
  }
  final picked = result?.files.single;
  if (picked == null) return null;
  final bytes = await _readPickedBytes(picked);
  if (!context.mounted) return null;
  if (bytes == null) {
    _toast(context, 'مش قادرين نقرا الملف ده');
    return null;
  }
  if (bytes.length > wastickersMaxArchiveBytes) {
    _toast(context, 'الملف أكبر من المسموح');
    return null;
  }
  return PickedWastickers(bytes: bytes, name: picked.name);
}

Future<Uint8List?> _readPickedBytes(PlatformFile picked) async {
  final inMemory = picked.bytes;
  if (inMemory != null && inMemory.isNotEmpty) return inMemory;
  final path = picked.path;
  if (path == null || path.isEmpty) return null;
  try {
    return await File(path).readAsBytes();
  } catch (_) {
    return null;
  }
}

/// بيستورد حزمة من ملف على الجهاز (مشاركة من تطبيق تاني).
///
/// بيرجّع true لو اتضافت حزمة.
Future<bool> importWastickersFile(
  BuildContext context,
  File file, {
  WastickersImportService? service,
}) async {
  final int size;
  try {
    size = await file.length();
  } catch (_) {
    if (context.mounted) _toast(context, 'مش قادرين نقرا الملف ده');
    return false;
  }
  if (size > wastickersMaxArchiveBytes) {
    if (context.mounted) _toast(context, 'الملف أكبر من المسموح');
    return false;
  }
  Uint8List bytes;
  try {
    bytes = await file.readAsBytes();
  } catch (_) {
    if (context.mounted) _toast(context, 'مش قادرين نقرا الملف ده');
    return false;
  }
  if (!context.mounted) return false;
  return startWastickersImport(
    context,
    bytes: bytes,
    fileName: file.uri.pathSegments.isEmpty
        ? file.path.split('/').last
        : file.uri.pathSegments.last,
    service: service,
  );
}

/// زرار «حزمة واتساب» في شيت الملصقات.
Future<bool> startWastickersImportFromDevice(
  BuildContext context, {
  WastickersImportService? service,
}) async {
  if (!await StickerFileAccess.ensure(context)) return false;
  if (!context.mounted) return false;
  final picked = await pickWastickersFile(context);
  if (picked == null || !context.mounted) return false;
  return startWastickersImport(
    context,
    bytes: picked.bytes,
    fileName: picked.name,
    service: service,
  );
}

/// كل شاشات استيراد حزمة واتساب: القراءة، التأكيد، التقدم، والنتيجة.
///
/// القراءة بتتم الأول (من غير أي كتابة)، فلو الملف مش حزمة سليمة المستخدم
/// بيشوف السبب بالظبط قبل ما يوافق على أي حاجة.
Future<bool> startWastickersImport(
  BuildContext context, {
  required Uint8List bytes,
  String? fileName,
  WastickersImportService? service,
}) async {
  final importService = service ?? WastickersImportService();

  final WastickersPack pack;
  try {
    pack = importService.preview(bytes);
  } on WastickersException catch (error) {
    await showAppDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('الحزمة مش مقروءة'),
        content: Text(error.message),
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

  if (!context.mounted) return false;
  final uid = _currentUid();
  if (uid == null) {
    _toast(context, 'لازم تكون مسجل دخول');
    return false;
  }

  if (!context.mounted) return false;
  final name = await showAppDialog<String>(
    context: context,
    builder: (_) => _WastickersConfirmDialog(pack: pack, fileName: fileName),
  );
  if (name == null || name.isEmpty || !context.mounted) return false;

  final outcome = await showAppDialog<WastickersImportOutcome>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _WastickersProgressDialog(
      service: importService,
      uid: uid,
      packName: name,
      bytes: bytes,
    ),
  );
  if (!context.mounted || outcome == null) return false;

  await showAppDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(outcome.addedSomething ? 'اتضافت الحزمة' : 'مفيش حاجة اتضافت'),
      content: Text(
        outcome.error ??
            'اتضاف ${Ar.number(outcome.added)} ملصق من حزمة «$name».',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('تمام'),
        ),
      ],
    ),
  );
  return outcome.addedSomething;
}

/// تأكيد قبل الاستيراد: الاسم من المانيفست وقابل للتعديل، والمؤلف وعدد
/// الملصقات للعلم.
class _WastickersConfirmDialog extends StatefulWidget {
  const _WastickersConfirmDialog({required this.pack, this.fileName});

  final WastickersPack pack;
  final String? fileName;

  @override
  State<_WastickersConfirmDialog> createState() =>
      _WastickersConfirmDialogState();
}

class _WastickersConfirmDialogState extends State<_WastickersConfirmDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: normalizePackName(widget.pack.name),
  );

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
    final pack = widget.pack;
    return AlertDialog(
      title: const Text('حزمة واتساب'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: stickerPackNameMaxLength,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(hintText: 'اسم الحزمة'),
          ),
          Text('المؤلف: ${pack.publisher}'),
          SizedBox(height: context.spacing.xs),
          Text('عدد الملصقات: ${Ar.number(pack.stickers.length)}'),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(onPressed: _submit, child: const Text('إضافة')),
      ],
    );
  }
}

class _WastickersProgressDialog extends StatefulWidget {
  const _WastickersProgressDialog({
    required this.service,
    required this.uid,
    required this.packName,
    required this.bytes,
  });

  final WastickersImportService service;
  final String uid;
  final String packName;
  final Uint8List bytes;

  @override
  State<_WastickersProgressDialog> createState() =>
      _WastickersProgressDialogState();
}

class _WastickersProgressDialogState extends State<_WastickersProgressDialog> {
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
    final outcome = await widget.service.run(
      uid: widget.uid,
      bytes: widget.bytes,
      nameOverride: widget.packName,
      progress: _progress,
      cancel: _cancel,
    );
    if (!mounted) return;
    _closing = true;
    Navigator.of(context).pop(outcome);
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _closing,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) _cancel.request();
      },
      child: AlertDialog(
        title: const Text('بستورد الحزمة'),
      content: ValueListenableBuilder<StickerImportProgress>(
        valueListenable: _progress,
        builder: (context, progress, _) {
          final total = progress.total;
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
                    ? 'بنتحقق من الحزمة…'
                    : '${Ar.number(progress.done)} من ${Ar.number(total)}',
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
      ),
    );
  }
}

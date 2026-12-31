import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/sticker_import.dart';
import '../../data/sticker_import_service.dart';
import '../../data/stickers/saf_import.dart';
import '../../data/stickers/saf_import_channel.dart';
import '../../data/stickers/saf_import_service.dart';
import '../../data/wastickers_import_service.dart';
import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import 'chat_formatting.dart';
import '../../theme/tokens.dart';

/// «استيراد ملصقات» من مجلد واتساب.
///
/// الشاشة بتشرح للمستخدم إنه بيختار مجلد واتساب **مرة واحدة**، وإن
/// الصلاحية بتفضل محفوظة بعد كده. الاختيار نفسه SAF
/// (`ACTION_OPEN_DOCUMENT_TREE`)، وبيبدأ من مجلد واتساب على طول، وبيقرا
/// مجلدين بس:
///   * `WhatsApp Stickers` — ملصقات اتداولت في الشاتات.
///   * `WhatsApp Backup Excluded Stickers` — حزم المتجر الكاملة.
///
/// تحذير مقصود في النص: إذن مجلد `Media` بيدي وصول لصور وصوتيات واتساب
/// كمان، فبنقول للمستخدم بالحرف إننا مش بنقرا غير المجلدين دول.
class StickerFolderImportScreen extends StatefulWidget {
  const StickerFolderImportScreen({
    super.key,
    this.service,
    this.uid,
    this.initialListing,
  });

  final StickerSafImportService? service;

  /// معرّف المستخدم. null = بيتقرا من الجلسة الحالية.
  final String? uid;

  /// اختيار جاهز (بيستخدمه الاختبار واللقطة عشان مفيش منتقي على المنصة).
  final SafFolderListing? initialListing;

  @override
  State<StickerFolderImportScreen> createState() =>
      _StickerFolderImportScreenState();
}

class _StickerFolderImportScreenState extends State<StickerFolderImportScreen> {
  StickerSafImportService get _service =>
      widget.service ?? StickerSafImportService();

  SafFolderListing? _listing;
  List<SafPackGroup> _groups = const <SafPackGroup>[];
  bool _loading = false;
  bool _busy = false;
  String? _message;
  bool _importedSomething = false;

  @override
  void initState() {
    super.initState();
    final listing = widget.initialListing;
    if (listing != null) {
      _listing = listing;
      unawaited(_loadGroups(listing));
    }
  }

  Future<void> _loadGroups(SafFolderListing listing) async {
    setState(() {
      _loading = true;
      _message = listing.message;
    });
    final groups = await _service.groups(listing);
    if (!mounted) return;
    setState(() {
      _groups = groups;
      _loading = false;
      _message = groups.isEmpty
          ? (listing.message ?? 'مفيش ملصقات في المجلد ده.')
          : listing.message;
    });
  }

  Future<void> _pickFolder() async {
    if (_busy || _loading) return;
    setState(() => _busy = true);
    try {
      final listing = await _service.pickFolder();
      if (!mounted) return;
      if (listing == null) return;
      _listing = listing;
      await _loadGroups(listing);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importGroup(SafPackGroup group) async {
    if (_busy || group.isEmpty) return;
    final uid = widget.uid ?? _currentUid();
    if (uid == null) {
      _toast('لازم تكون مسجل دخول');
      return;
    }
    final name = await showAppDialog<String>(
      context: context,
      builder: (_) => _FolderPackNameDialog(initial: group.name),
    );
    if (name == null || name.isEmpty || !mounted) return;

    setState(() => _busy = true);
    final outcome = await showAppDialog<WastickersImportOutcome>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _FolderImportProgressDialog(
        service: _service,
        uid: uid,
        group: group,
        packName: name,
      ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (outcome == null) return;

    await showAppDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(outcome.addedSomething ? 'اتضافت الحزمة' : 'مفيش حاجة اتضافت'),
        content: Text(
          outcome.error ??
              'اتضاف ${Ar.number(outcome.added)} ملصق من «$name».',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
    if (!mounted || !outcome.addedSomething) return;
    setState(() => _importedSomething = true);
    final listing = _listing;
    if (listing != null) await _loadGroups(listing);
  }

  String? _currentUid() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  void _toast(String text) {
    try {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    } catch (_) {
      // مفيش Scaffold حوالينا.
    }
  }

  /// عدد الملفات اللي اتخطّت في كل الحزم المعروضة.
  ///
  /// المستخدم بيشوف «الملف مش مقروء» في سطر الحزمة ومش عارف يعمل إيه —
  /// طريق مسدود. السطر اللي تحت القايمة بيديه الحلول، وبيظهر بس لما يكون
  /// فيه ملفات متخطّية فعلًا (مفيش زرار فاضي).
  int get _skippedTotal =>
      _groups.fold<int>(0, (int sum, SafPackGroup group) => sum + group.skipped);

  /// حلول الملف اللي مش مقروء. شيت بسيطة، مش شاشة كاملة.
  Future<void> _showUnreadableHelp() {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.card,
      builder: (BuildContext sheet) => SafeArea(
        child: Padding(
          padding: EdgeInsets.all(context.spacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('الملف مش مقروء', style: context.texts.titleMedium),
              SizedBox(height: context.spacing.sm),
              Text(
                'لو الحزمة جاية من تطبيق تاني، جرّب تشاركها من التطبيق نفسه، '
                'أو تصدّرها كملف .wastickers وتبعتها لرسايل.',
                style: context.texts.bodyMedium?.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
              SizedBox(height: context.spacing.lg),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(sheet).pop(),
                  child: const Text('تمام'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (didPop) return;
        Navigator.of(context).pop(_importedSomething);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('استيراد ملصقات'),
          leading: IconButton(
            tooltip: 'رجوع',
            // `arrow_back_rounded` بتتعكس تلقائيًا في RTL (matchTextDirection)،
            // فبتشير لليمين. `arrow_forward` كانت بتتعكس للشمال وده اللي
            // ظهر في اللقطة.
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.of(context).pop(_importedSomething),
          ),
        ),
        body: ListView(
          padding: EdgeInsets.symmetric(
            horizontal: context.spacing.md,
            vertical: context.spacing.md,
          ),
          children: <Widget>[
            _HintCard(
              hasFolder: _listing != null,
              onPick: _busy ? null : _pickFolder,
            ),
            SizedBox(height: context.spacing.md),
            if (_listing == null)
              FilledButton.icon(
                key: const ValueKey<String>('sticker_folder_pick_primary'),
                onPressed: _busy ? null : _pickFolder,
                icon: const Icon(Icons.folder_open, size: Sizes.iconMd),
                label: const Text('اختار مجلد واتساب'),
              ),
            if (_loading) ...<Widget>[
              SizedBox(height: context.spacing.md),
              const LinearProgressIndicator(minHeight: Sizes.progressBarHeight),
            ],
            if (_message != null) ...<Widget>[
              SizedBox(height: context.spacing.md),
              Text(
                _message!,
                style: context.texts.bodyMedium?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
            if (_groups.isNotEmpty) ...<Widget>[
              SizedBox(height: context.spacing.lg),
              Text(
                'الحزم اللي لقيناها',
                style: context.texts.titleSmall,
              ),
              SizedBox(height: context.spacing.sm),
              for (final group in _groups)
                Padding(
                  padding: EdgeInsets.only(bottom: context.spacing.sm),
                  child: _GroupTile(
                    group: group,
                    enabled: !_busy,
                    onImport: () => _importGroup(group),
                  ),
                ),
              if (_skippedTotal > 0)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        countLabel(
                          _skippedTotal,
                          one: 'ملف مش مقروء',
                          two: 'ملفين مش مقروءين',
                          few: 'ملفات مش مقروءة',
                          many: 'ملف مش مقروء',
                        ),
                        style: context.texts.bodyMedium?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _showUnreadableHelp,
                      child: const Text('إيه أعمل؟'),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({required this.hasFolder, required this.onPick});

  final bool hasFolder;
  final VoidCallback? onPick;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: EdgeInsets.all(context.spacing.md),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(context.radii.md),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.folder_special, size: Sizes.iconMd, color: colors.accentGold),
              SizedBox(width: context.spacing.sm),
              Expanded(
                child: Text(
                  hasFolder ? 'المجلد متاح' : 'اختار مجلد واتساب مرة واحدة',
                  style: context.texts.titleSmall,
                ),
              ),
              // إجراء ثانوي مضغوط جوه الكارت: الإجراء الأساسي في الشاشة
              // هو «استيراد»، والزرار الأخضر الكبير هنا كان بيسحب العين
              // بعيد عنه. الأيقونة بعد النص زي أيقونة عنوان الكارت
              // (اتساق اتجاه البداية في RTL).
              if (hasFolder)
                TextButton(
                  key: const ValueKey<String>('sticker_folder_pick'),
                  onPressed: onPick,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.symmetric(
                      horizontal: context.spacing.sm,
                    ),
                  ),
                  // الأيقونة قبل النص زي عنوان الكارت بالظبط، فاتجاه
                  // البداية واحد في الكارت كله.
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(Icons.folder_open,
                          size: Sizes.iconSm, color: colors.accentGold),
                      SizedBox(width: context.spacing.xs),
                      const Text('تغيير'),
                    ],
                  ),
                ),
            ],
          ),
          SizedBox(height: context.spacing.sm),
          Text(
            'بنقرا مجلدين بس من واتساب: '
            '${bidiIsolate('WhatsApp Stickers')} و'
            '${bidiIsolate('WhatsApp Backup Excluded Stickers')}. '
            'إذن المجلد بيدي وصول لكل ملفات الميديا في واتساب، بس إحنا '
            'مش بنفتح أي حاجة تانية — الصور والصوتيات مش بتتقرا.',
            style: context.texts.bodySmall?.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _GroupTile extends StatelessWidget {
  const _GroupTile({
    required this.group,
    required this.enabled,
    required this.onImport,
  });

  final SafPackGroup group;
  final bool enabled;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.md,
        vertical: context.spacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(context.radii.md),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            group.hasAnimated
                ? Icons.animation
                : Icons.emoji_emotions_outlined,
            size: Sizes.iconMd,
            color: colors.textSecondary,
          ),
          SizedBox(width: context.spacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  bidiIsolate(group.name),
                  style: context.texts.titleSmall,
                ),
                SizedBox(height: context.spacing.xs),
                Text(
                  group.subtitle,
                  style: context.texts.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: context.spacing.sm),
          FilledButton(
            key: ValueKey<String>('sticker_folder_import_${group.id}'),
            onPressed: enabled && !group.isEmpty ? onImport : null,
            child: const Text('استيراد'),
          ),
        ],
      ),
    );
  }
}

class _FolderPackNameDialog extends StatefulWidget {
  const _FolderPackNameDialog({required this.initial});

  final String initial;

  @override
  State<_FolderPackNameDialog> createState() => _FolderPackNameDialogState();
}

class _FolderPackNameDialogState extends State<_FolderPackNameDialog> {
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
        decoration: const InputDecoration(hintText: 'اسم الحزمة'),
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

class _FolderImportProgressDialog extends StatefulWidget {
  const _FolderImportProgressDialog({
    required this.service,
    required this.uid,
    required this.group,
    required this.packName,
  });

  final StickerSafImportService service;
  final String uid;
  final SafPackGroup group;
  final String packName;

  @override
  State<_FolderImportProgressDialog> createState() =>
      _FolderImportProgressDialogState();
}

class _FolderImportProgressDialogState
    extends State<_FolderImportProgressDialog> {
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
    final outcome = await widget.service.importGroup(
      uid: widget.uid,
      group: widget.group,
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
                ),
                SizedBox(height: context.spacing.md),
                Text(
                  total == 0
                      ? 'بنقرا الملصقات…'
                      : '${Ar.number(progress.done)} من ${Ar.number(total)}',
                  style: context.texts.labelSmall,
                ),
                if (progress.current.isNotEmpty) ...<Widget>[
                  SizedBox(height: context.spacing.xs),
                  Text(
                    progress.current,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.labelSmall,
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

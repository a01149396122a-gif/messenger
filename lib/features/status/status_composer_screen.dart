import 'package:flutter/material.dart';

import '../../data/media_service.dart';
import '../../data/status_repository.dart';
import '../../theme/app_theme.dart';

/// نشر حالة: نص على خلفية لونية، أو صورة مع تعليق.
///
/// الشاشة بترجع `true` لما النشر ينجح، عشان الشريط يعيد القراءة فورًا.
class StatusComposerScreen extends StatefulWidget {
  const StatusComposerScreen({
    super.key,
    required this.repository,
    this.pickImage,
    this.maxTextLength = 700,
  });

  final StatusRepository repository;

  /// للاختبارات: بديل عن معرض الصور الحقيقي.
  final Future<PickedMedia?> Function()? pickImage;

  final int maxTextLength;

  @override
  State<StatusComposerScreen> createState() => _StatusComposerScreenState();
}

class _StatusComposerScreenState extends State<StatusComposerScreen> {
  /// خلفيات الحالة النصية كقيم ARGB (نفس اللي بيتخزن في الداتابيز).
  /// أول لون هو الافتراضي.
  static const List<int> _paletteArgb = <int>[
    0xFF164634,
    0xFF0B1012,
    0xFF1D272C,
    0xFF1B85D6,
    0xFF6D28D9,
    0xFFB91C1C,
    0xFFB45309,
    0xFF4B5563,
  ];

  static Color _colorAt(int index) => Color(_paletteArgb[index]);

  final TextEditingController _text = TextEditingController();
  final TextEditingController _caption = TextEditingController();

  int _colorIndex = 0;
  PickedMedia? _picked;
  bool _publishing = false;
  String? _error;

  bool get _isImage => _picked != null;

  @override
  void dispose() {
    _text.dispose();
    _caption.dispose();
    super.dispose();
  }

  bool get _canPublish {
    if (_publishing) return false;
    if (_isImage) return true;
    return _text.text.trim().isNotEmpty;
  }

  Future<void> _pick() async {
    final picker = widget.pickImage ?? MediaService.instance.pickImage;
    try {
      final media = await picker();
      if (media == null || !mounted) return;
      setState(() {
        _picked = media;
        _error = null;
      });
    } on UnsupportedMediaType catch (e) {
      if (!mounted) return;
      setState(() => _error = 'نوع الملف مش مدعوم: ${e.name}');
    } on MediaTooLarge {
      if (!mounted) return;
      setState(() => _error = 'الصورة أكبر من الحد المسموح');
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'مش قادر أفتح الصورة، جرّب تاني');
    }
  }

  void _removeImage() {
    setState(() => _picked = null);
  }

  Future<void> _publish() async {
    if (!_canPublish) return;
    setState(() {
      _publishing = true;
      _error = null;
    });
    try {
      if (_isImage) {
        await widget.repository.publishImage(
          media: _picked!,
          caption: _caption.text,
        );
      } else {
        await widget.repository.publishText(
          text: _text.text,
          backgroundColor: _paletteArgb[_colorIndex],
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _publishing = false;
        _error = 'النشر فشل، جرّب تاني';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final texts = context.texts;
    final scheme = context.colors;

    return Scaffold(
      appBar: AppBar(
        title: const Text('حالة جديدة'),
        actions: <Widget>[
          Padding(
            padding: EdgeInsets.symmetric(horizontal: t.spacing.sm),
            child: _publishing
                ? const Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : FilledButton(
                    onPressed: _canPublish ? _publish : null,
                    child: const Text('نشر'),
                  ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: _isImage ? _buildImagePreview(texts) : _buildTextPreview(texts),
            ),
            if (_error != null)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: t.spacing.lg),
                child: Text(
                  _error!,
                  style: texts.bodySmall?.copyWith(color: scheme.error),
                ),
              ),
            _buildControls(t, texts),
          ],
        ),
      ),
    );
  }

  Widget _buildTextPreview(TextTheme texts) {
    final background = _colorAt(_colorIndex);
    final onColor = background.computeLuminance() > 0.5
        ? const Color(0xFF111618)
        : Colors.white;

    return ColoredBox(
      color: background,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: TextField(
            controller: _text,
            autofocus: true,
            maxLines: null,
            maxLength: widget.maxTextLength,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.sentences,
            cursorColor: onColor,
            style: TextStyle(
              fontFamily: AppTheme.fontFamily,
              fontSize: 24,
              height: 1.5,
              fontWeight: FontWeight.w600,
              color: onColor,
              letterSpacing: 0,
            ),
            decoration: InputDecoration(
              // الخلفية اللونية هي الخلفية: مفيش إطار ولا تعبئة من الثيم.
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
              filled: false,
              fillColor: Colors.transparent,
              contentPadding: EdgeInsets.zero,
              counterStyle: TextStyle(
                fontFamily: AppTheme.fontFamily,
                color: onColor.withValues(alpha: 0.6),
                fontSize: 12,
              ),
              hintText: 'اكتب حالتك…',
              hintStyle: TextStyle(
                fontFamily: AppTheme.fontFamily,
                fontSize: 24,
                color: onColor.withValues(alpha: 0.55),
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
      ),
    );
  }

  Widget _buildImagePreview(TextTheme texts) {
    final t = context.tokens;
    return Container(
      color: t.bg,
      padding: EdgeInsets.all(t.spacing.lg),
      child: Column(
        children: <Widget>[
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 3 / 4,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(t.radii.lg),
                  child: Image(
                    image: _pickedImageProvider(),
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stack) => ColoredBox(
                      color: t.surfaceSubtle,
                      child: const Center(child: Icon(Icons.image_outlined)),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(height: t.spacing.md),
          TextField(
            controller: _caption,
            maxLength: 300,
            maxLines: 3,
            minLines: 1,
            style: texts.bodyMedium,
            decoration: InputDecoration(
              hintText: 'تعليق (اختياري)',
              filled: true,
              fillColor: t.surfaceSubtle,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(t.radii.md),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  ImageProvider _pickedImageProvider() => FileImage(_picked!.file);

  Widget _buildControls(AppTokens t, TextTheme texts) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: t.spacing.lg,
        vertical: t.spacing.md,
      ),
      child: Row(
        children: <Widget>[
          IconButton(
            tooltip: _isImage ? 'شيل الصورة' : 'صورة',
            onPressed: _isImage ? _removeImage : _pick,
            icon: Icon(_isImage ? Icons.close : Icons.image_outlined),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _isImage
                ? Text(
                    'صورة جاهزة للنشر',
                    style: texts.bodySmall,
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        for (var i = 0; i < _paletteArgb.length; i++)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: GestureDetector(
                              key: ValueKey<String>('status-color-$i'),
                              onTap: () => setState(() => _colorIndex = i),
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: _colorAt(i),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: i == _colorIndex
                                        ? context.colors.primary
                                        : t.border,
                                    width: i == _colorIndex ? 3 : 1,
                                  ),
                                ),
                                child: i == _colorIndex
                                    ? Icon(
                                        Icons.check,
                                        size: 16,
                                        color: _colorAt(i).computeLuminance() >
                                                0.5
                                            ? const Color(0xFF111618)
                                            : Colors.white,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

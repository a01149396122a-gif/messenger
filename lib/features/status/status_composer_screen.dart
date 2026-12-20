import 'package:flutter/material.dart';

import '../../design/app_design.dart';

import '../../data/media_service.dart';
import '../../data/status_repository.dart';
import 'status_tokens.dart';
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
  final TextEditingController _text = TextEditingController();
  final TextEditingController _caption = TextEditingController();

  int _colorIndex = 0;
  PickedMedia? _picked;
  bool _publishing = false;
  bool _previewing = false;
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

  void _removeImage() => setState(() => _picked = null);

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
          backgroundColor: statusBackgroundColors[_colorIndex],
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
    final t = statusTokensOf(context);
    final background = Color(statusBackgroundColors[_colorIndex]);

    return Scaffold(
      backgroundColor: context.colors.mediaCanvas,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            _Header(
              onClose: () => Navigator.of(context).maybePop(),
              onPreview: () => setState(() => _previewing = !_previewing),
              onPublish: _canPublish ? _publish : null,
              publishing: _publishing,
              previewing: _previewing,
              tokens: t,
            ),
            Expanded(
              child: _isImage
                  ? _buildImageMode(t)
                  : _buildTextMode(t, background),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(
                  _error!,
                  style: context.typography.caption.copyWith(color: t.dangerAccent),
                ),
              ),
            if (!_previewing && !_isImage)
              _BottomBar(
                selected: _colorIndex,
                onSelect: (index) => setState(() => _colorIndex = index),
                onPickImage: _pick,
                tokens: t,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextMode(StatusTokens t, Color background) {
    final length = _text.text.characters.length;
    final style = statusTextStyleFor(length);
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(gradient: statusBackgroundGradient(background)),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                child: TextField(
                  controller: _text,
                  autofocus: true,
                  maxLines: null,
                  maxLength: widget.maxTextLength,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  textCapitalization: TextCapitalization.sentences,
                  cursorColor: context.colors.onMedia,
                  style: style.copyWith(color: context.colors.onMedia),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    filled: false,
                    fillColor: Colors.transparent,
                    contentPadding: EdgeInsets.zero,
                    counterText: '',
                    hintText: 'اكتب حالتك هنا...',
                    hintStyle: style.copyWith(color: context.colors.onMediaDim),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ),
          ),
        ),
        PositionedDirectional(
          bottom: 12,
          start: 16,
          child: _CounterCapsule(
            length: length,
            max: widget.maxTextLength,
          ),
        ),
      ],
    );
  }

  Widget _buildImageMode(StatusTokens t) {
    final media = _picked;
    return Column(
      children: <Widget>[
        Expanded(
          child: ColoredBox(
            color: t.viewerCanvas,
            child: Center(
              child: InteractiveViewer(
                child: Image(image: FileImage(media!.file), fit: BoxFit.contain),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Row(
            children: <Widget>[
              IconButton(
                tooltip: 'استبدال الصورة',
                onPressed: _pick,
                icon: Icon(Icons.sync_rounded, color: context.colors.onMedia),
              ),
              IconButton(
                tooltip: 'شيل الصورة',
                onPressed: _removeImage,
                icon: Icon(Icons.close_rounded, color: context.colors.onMedia),
              ),
              Expanded(
                child: TextField(
                  controller: _caption,
                  maxLength: 140,
                  minLines: 1,
                  maxLines: 3,
                  style: context.typography.button.copyWith(color: context.colors.onMedia),
                  decoration: InputDecoration(
                    counterText: '',
                    isDense: true,
                    hintText: 'تعليق (اختياري)',
                    hintStyle: TextStyle(color: context.colors.onMediaDim),
                    filled: true,
                    fillColor: context.colors.onMediaSoft,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _canPublish ? _publish : null,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: t.brandPrimary,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.send_rounded,
                    size: 20,
                    color: t.onBrandPrimary,
                    textDirection: TextDirection.rtl,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.onClose,
    required this.onPreview,
    required this.onPublish,
    required this.publishing,
    required this.previewing,
    required this.tokens,
  });

  final VoidCallback onClose;
  final VoidCallback onPreview;
  final VoidCallback? onPublish;
  final bool publishing;
  final bool previewing;
  final StatusTokens tokens;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    final enabled = onPublish != null;
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: <Widget>[
            IconButton(
              tooltip: 'إغلاق',
              onPressed: onClose,
              icon: Icon(Icons.close_rounded, color: context.colors.onMedia),
            ),
            const SizedBox(width: 4),
            Text(
              'حالة جديدة',
              style: TextStyle(
                color: context.colors.onMedia,
                fontSize: context.typography.listTitle.fontSize,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'معاينة',
              onPressed: onPreview,
              icon: Icon(
                previewing ? Icons.edit_outlined : Icons.visibility_outlined,
                size: 22,
                color: context.colors.onMediaDim,
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: SizedBox(
                height: 48,
                child: Center(
                  child: Container(
                    height: 40,
                    constraints: const BoxConstraints(minWidth: 76),
                    decoration: BoxDecoration(
                      color: enabled ? t.brandPrimary : t.surfaceSubtle,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: TextButton(
                      onPressed: onPublish,
                      style: TextButton.styleFrom(
                        foregroundColor:
                            enabled ? t.onBrandPrimary : t.textSecondary,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                      child: publishing
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: t.onBrandPrimary,
                              ),
                            )
                          : Text(
                              'نشر',
                              style: TextStyle(
                                fontSize: context.typography.button.fontSize,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CounterCapsule extends StatelessWidget {
  const _CounterCapsule({required this.length, required this.max});

  final int length;
  final int max;

  @override
  Widget build(BuildContext context) {
    final warnFrom = (max * 0.9).round();
    final Color background;
    final Color textColor;
    if (length >= max) {
      background = appStatusBackgrounds[0];
      textColor = context.colors.shadowColor;
    } else if (length >= warnFrom) {
      background = appStatusBackgrounds[1];
      textColor = context.colors.shadowColor;
    } else {
      background = context.colors.mediaScrimStrong;
      textColor = context.colors.onMedia;
    }
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(13),
      ),
      alignment: Alignment.center,
      child: Text(
        '$length/$max',
        style: TextStyle(
          fontSize: context.typography.caption.fontSize,
          fontWeight: FontWeight.w600,
          color: textColor,
          fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.selected,
    required this.onSelect,
    required this.onPickImage,
    required this.tokens,
  });

  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onPickImage;
  final StatusTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 60,
      color: context.colors.mediaCanvas,
      padding: const EdgeInsetsDirectional.only(start: 4, end: 12),
      child: Row(
        children: <Widget>[
          IconButton(
            tooltip: 'إضافة صورة',
            onPressed: onPickImage,
            icon: Icon(
              Icons.add_photo_alternate_outlined,
              color: context.colors.onMedia,
            ),
          ),
          Container(
            width: 1,
            height: 24,
            margin: const EdgeInsetsDirectional.only(start: 4, end: 8),
            color: context.colors.mediaScrim,
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  for (var i = 0; i < statusBackgroundColors.length; i++)
                    _ColorSwatch(
                      index: i,
                      value: statusBackgroundColors[i],
                      selected: i == selected,
                      onTap: () => onSelect(i),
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

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    required this.index,
    required this.value,
    required this.selected,
    required this.onTap,
  });

  final int index;
  final int value;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(value);
    final needsBorder = statusDarkBackgrounds.contains(value);
    return GestureDetector(
      key: ValueKey<String>('status-color-$index'),
      onTap: onTap,
      child: SizedBox(
        width: 34,
        height: 48,
        child: Center(
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: selected
                  ? null
                  : needsBorder
                      ? Border.all(color: context.colors.onMediaBorder)
                      : null,
              boxShadow: selected
                  ? <BoxShadow>[
                      BoxShadow(color: context.colors.onMedia, spreadRadius: 2),
                    ]
                  : null,
            ),
            child: selected
                ? Icon(Icons.check_rounded, size: 16, color: context.colors.onMedia)
                : null,
          ),
        ),
      ),
    );
  }
}

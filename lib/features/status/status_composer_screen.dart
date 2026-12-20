import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/status_media.dart';
import '../../data/status_repository.dart';
import 'status_tokens.dart';

/// نشر حالة: نص على خلفية لونية، أو صورة مع تعليق.
///
/// الشاشة بترجع `true` لما النشر ينجح، عشان الشريط يعيد القراءة فورًا.
class StatusComposerScreen extends StatefulWidget {
  const StatusComposerScreen({
    super.key,
    required this.repository,
    this.pickMedia,
    this.maxTextLength = 700,
  });

  final StatusRepository repository;

  /// للاختبارات: بديل عن معرض الصور/الفيديو الحقيقي.
  final Future<StatusMediaBytes?> Function({bool video})? pickMedia;

  final int maxTextLength;

  @override
  State<StatusComposerScreen> createState() => _StatusComposerScreenState();
}

class _StatusComposerScreenState extends State<StatusComposerScreen> {
  final TextEditingController _text = TextEditingController();
  final TextEditingController _caption = TextEditingController();

  int _colorIndex = 0;
  StatusMediaBytes? _picked;
  bool _publishing = false;
  bool _previewing = false;
  String? _error;

  bool get _isImage => _picked != null;
  bool get _isVideo => _picked?.isVideo ?? false;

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

  /// اختيار صورة أو فيديو.
  ///
  /// البايتات بتتقرأ من `XFile` — شغالة على الويب والموبايل بنفس الكود،
  /// من غير `dart:io` (اللي بيرمي على الويب).
  Future<StatusMediaBytes?> _defaultPicker({bool video = false}) async {
    final picker = ImagePicker();
    final file = video
        ? await picker.pickVideo(source: ImageSource.gallery)
        : await picker.pickImage(
            source: ImageSource.gallery,
            maxWidth: 1280,
            maxHeight: 1280,
            imageQuality: 80,
          );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    final mime = file.mimeType ??
        (video ? 'video/mp4' : 'image/jpeg');
    return StatusMediaBytes(
      bytes: bytes,
      name: file.name,
      mime: mime,
      isVideo: video,
    );
  }

  /// حد الفيديو 16 ميجا (نفس حد الداتابيز)، وحد الصورة 10 ميجا.
  static const int maxVideoBytes = 16 * 1024 * 1024;
  static const int maxImageBytes = 10 * 1024 * 1024;

  Future<void> _pick({bool video = false}) async {
    final picker = widget.pickMedia ?? _defaultPicker;
    try {
      final media = await picker(video: video);
      if (media == null || !mounted) return;
      final limit = video ? maxVideoBytes : maxImageBytes;
      if (media.size > limit) {
        setState(() {
          _error = video
              ? 'الفيديو أكبر من 16 ميجا'
              : 'الصورة أكبر من 10 ميجا';
        });
        return;
      }
      setState(() {
        _picked = media;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'مش قادر أفتح الملف، جرّب تاني');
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
        await widget.repository.publishMedia(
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
      backgroundColor: const Color(0xFF111815),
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
                  style: TextStyle(fontSize: 12, color: t.dangerAccent),
                ),
              ),
            if (!_previewing && !_isImage)
              _BottomBar(
                selected: _colorIndex,
                onSelect: (index) => setState(() => _colorIndex = index),
                onPickImage: () => _pick(),
                onPickVideo: () => _pick(video: true),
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
                  cursorColor: Colors.white,
                  style: style.copyWith(color: Colors.white),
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
                    hintStyle: style.copyWith(color: const Color(0xB3FFFFFF)),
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
              child: media!.isVideo
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        const Icon(
                          Icons.videocam_outlined,
                          size: 56,
                          color: Colors.white70,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'فيديو جاهز للنشر (${(media.size / 1024).round()} ك.ب)',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    )
                  : InteractiveViewer(
                      child: Image.memory(
                        media.bytes,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stack) => const Center(
                          child: Icon(
                            Icons.broken_image_outlined,
                            color: Colors.white54,
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Row(
            children: <Widget>[
              IconButton(
                tooltip: 'استبدال الملف',
                onPressed: () => _pick(video: _isVideo),
                icon: const Icon(Icons.sync_rounded, color: Colors.white),
              ),
              IconButton(
                tooltip: 'شيل الصورة',
                onPressed: _removeImage,
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
              Expanded(
                child: TextField(
                  controller: _caption,
                  maxLength: 140,
                  minLines: 1,
                  maxLines: 3,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    counterText: '',
                    isDense: true,
                    hintText: 'تعليق (اختياري)',
                    hintStyle: const TextStyle(color: Color(0xB3FFFFFF)),
                    filled: true,
                    fillColor: const Color(0x33FFFFFF),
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
              icon: const Icon(Icons.close_rounded, color: Colors.white),
            ),
            const SizedBox(width: 4),
            const Text(
              'حالة جديدة',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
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
                color: const Color(0xFFE5ECE8),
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
                          : const Text(
                              'نشر',
                              style: TextStyle(
                                fontSize: 14,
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
      background = const Color(0xFFFF7B7B);
      textColor = const Color(0xFF1A0707);
    } else if (length >= warnFrom) {
      background = const Color(0xFFFFD166);
      textColor = const Color(0xFF1A1200);
    } else {
      background = const Color(0x80000000);
      textColor = Colors.white;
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
          fontSize: 12,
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
    required this.onPickVideo,
    required this.tokens,
  });

  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onPickImage;
  final VoidCallback onPickVideo;
  final StatusTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 60,
      color: const Color(0xFF111815),
      padding: const EdgeInsetsDirectional.only(start: 4, end: 12),
      child: Row(
        children: <Widget>[
          IconButton(
            tooltip: 'إضافة صورة',
            onPressed: onPickImage,
            icon: const Icon(
              Icons.add_photo_alternate_outlined,
              color: Colors.white,
            ),
          ),
          IconButton(
            tooltip: 'إضافة فيديو',
            onPressed: onPickVideo,
            icon: const Icon(
              Icons.videocam_outlined,
              color: Colors.white,
            ),
          ),
          Container(
            width: 1,
            height: 24,
            margin: const EdgeInsetsDirectional.only(start: 4, end: 8),
            color: const Color(0xFF3D4F47),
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
                      ? Border.all(color: const Color(0xFF6E7D76))
                      : null,
              boxShadow: selected
                  ? const <BoxShadow>[
                      BoxShadow(color: Colors.white, spreadRadius: 2),
                    ]
                  : null,
            ),
            child: selected
                ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                : null,
          ),
        ),
      ),
    );
  }
}

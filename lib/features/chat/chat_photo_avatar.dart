import 'package:flutter/material.dart';

import 'dart:io';

import '../../data/auto_download_settings.dart';
import '../../data/media_cache.dart';
import '../../data/media_download_preferences.dart';
import '../../theme/app_theme.dart';

/// صورة مجموعة/محادثة: بتقرا المسار من المحادثة، بتجيب لينك موقّع،
/// ولو مفيش صورة بترجع الأيقونة الافتراضية.
class ChatPhotoAvatar extends StatefulWidget {
  const ChatPhotoAvatar({
    super.key,
    required this.path,
    required this.radius,
    required this.fallback,
  });

  /// مسار الصورة جوه الباكت، أو null.
  final String? path;
  final double radius;
  final Widget fallback;

  @override
  State<ChatPhotoAvatar> createState() => _ChatPhotoAvatarState();
}

class _ChatPhotoAvatarState extends State<ChatPhotoAvatar> {
  File? _file;
  String? _forPath;

  @override
  void initState() {
    super.initState();
    AutoDownloadSettings.instance.revision.addListener(_onSettingsChanged);
    _load();
  }

  void _onSettingsChanged() {
    if (mounted) _load();
  }

  @override
  void dispose() {
    AutoDownloadSettings.instance.revision.removeListener(_onSettingsChanged);
    super.dispose();
  }

  @override
  void didUpdateWidget(ChatPhotoAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _load();
  }

  Future<void> _load() async {
    final path = widget.path;
    if (path == null || path.isEmpty) {
      if (mounted) setState(() {
        _file = null;
        _forPath = null;
      });
      return;
    }
    if (_forPath == path && _file != null) return;
    // صورة المحادثة بتتحمّل لوحدها: بتخضع لإعداد تنزيل الصور.
    if (!MediaDownloadPreferences.instance.allowsKind(MediaKind.images)) {
      if (mounted) {
        setState(() {
          _file = null;
          _forPath = null;
        });
      }
      return;
    }
    // من الكاش على القرص: الصورة بتتنزّل مرة واحدة في عمر الجهاز.
    final file = await MediaCache.instance.get(path);
    if (!mounted) return;
    // فشل التنزيل مش سبب كافٍ إن الصورة اللي معروضة تختفي.
    if (file == null && _file != null && _forPath == path) return;
    setState(() {
      _file = file;
      _forPath = path;
    });
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    if (file == null) {
      // من غير صورة: دايرة رمادية زي واتساب، مش لون العلامة.
      return CircleAvatar(
        radius: widget.radius,
        backgroundColor: context.colors.border,
        child: widget.fallback,
      );
    }
    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: context.colors.card,
      backgroundImage: FileImage(file),
    );
  }
}

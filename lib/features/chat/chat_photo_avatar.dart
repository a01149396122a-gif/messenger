import 'package:flutter/material.dart';

import 'dart:io';

import '../../data/media_cache.dart';
import '../../theme/app_theme.dart';

/// صورة مجموعة/محادثة: بتقرا المسار من المحادثة، بتجيب لينك موقّع،
/// ولو مفيش صورة بترجع الأيقونة الافتراضية.
class ChatPhotoAvatar extends StatefulWidget {
  const ChatPhotoAvatar({
    super.key,
    required this.path,
    required this.radius,
    required this.fallback,
    this.name = '',
    this.imageFile,
  });

  /// اسم صاحب الصورة — لما مفيش صورة بنعرض أول حرفين منه على لون ثابت
  /// مشتق من الاسم (نفس الاسم = نفس اللون على كل الأجهزة).
  final String name;

  /// صورة محلية جاهزة (بتستخدمها الاختبارات واللقطات بدل الشبكة).
  final File? imageFile;

  /// بديل عام للاختبارات واللقطات فقط: صورة محلية تتستخدم لكل الأفاتار
  /// بدل الشبكة. مش بيتحدد في التطبيق أبدًا.
  @visibleForTesting
  static Map<String, ImageProvider>? debugImages;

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
    _load();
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
    // من الكاش على القرص: الصورة بتتنزّل مرة واحدة في عمر الجهاز.
    final file = await MediaCache.instance.get(path);
    if (!mounted) return;
    setState(() {
      _file = file;
      _forPath = path;
    });
  }

  @override
  Widget build(BuildContext context) {
    final override = ChatPhotoAvatar.debugImages?[widget.path ?? ''];
    if (override != null) {
      return CircleAvatar(
        radius: widget.radius,
        backgroundColor: context.tokens.surfaceSubtle,
        backgroundImage: override,
      );
    }
    final file = widget.imageFile ?? _file;
    if (file == null) {
      // زي واتساب: دايرة من سطح الثيم وأيقونة شخص بسيطة — مش حرف ولا صورة.
      final tokens = context.tokens;
      return CircleAvatar(
        radius: widget.radius,
        backgroundColor: tokens.surfaceSubtle,
        child: IconTheme(
          data: IconThemeData(
            color: tokens.textSecondary,
            size: widget.radius * 1.1,
          ),
          child: widget.fallback,
        ),
      );
    }
    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: context.tokens.surfaceSubtle,
      backgroundImage: FileImage(file),
    );
  }
}

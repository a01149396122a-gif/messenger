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

  /// لون ثابت من الاسم: نفس الاسم بيطلع نفس اللون دايمًا.
  static Color colorFor(String name) {
    const palette = <Color>[
      Color(0xFF0F6B50),
      Color(0xFF1D4E9E),
      Color(0xFF8A2861),
      Color(0xFF9A4A0B),
      Color(0xFF5B3FA8),
      Color(0xFF0E6E7A),
    ];
    final seed = name.trim().isEmpty ? '?' : name.trim();
    // FNV-1a على الاسم كله: أسماء بتبدأ بنفس الحرف بتطلع ألوان مختلفة.
    var hash = 0x811c9dc5;
    for (final unit in seed.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return palette[hash % palette.length];
  }

  /// أول حرفين من الاسم (أول حرف من كل كلمة) — «سارة» ← «سا».
  static String initialsFor(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    String head(String value) =>
        value.isEmpty ? '?' : String.fromCharCodes(value.runes.take(1));
    if (parts.length == 1) {
      return parts.first.runes.length > 1
          ? String.fromCharCodes(parts.first.runes.take(2))
          : head(parts.first);
    }
    return '${head(parts.first)}${head(parts.elementAt(1))}';
  }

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
      // مفيش صورة: أول حرفين على لون ثابت من الاسم.
      if (widget.name.trim().isNotEmpty) {
        return CircleAvatar(
          radius: widget.radius,
          backgroundColor: ChatPhotoAvatar.colorFor(widget.name),
          child: Text(
            ChatPhotoAvatar.initialsFor(widget.name),
            textDirection: TextDirection.rtl,
            style: TextStyle(
              color: Colors.white,
              fontSize: widget.radius * 0.72,
              fontWeight: FontWeight.w600,
              height: 1.1,
            ),
          ),
        );
      }
      // حتى من غير اسم: دايرة بلون ثابت وأيقونة بيضا، مش الدايرة البيضا
      // الافتراضية اللي كانت بتطلع في الوضع الغامق.
      return CircleAvatar(
        radius: widget.radius,
        backgroundColor: ChatPhotoAvatar.colorFor(''),
        child: IconTheme(
          data: IconThemeData(color: Colors.white, size: widget.radius * 0.9),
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

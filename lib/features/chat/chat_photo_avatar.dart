import 'package:flutter/material.dart';

import '../../data/media_service.dart';
import '../../theme/design_tokens.dart';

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
  String? _url;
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
        _url = null;
        _forPath = null;
      });
      return;
    }
    if (_forPath == path && _url != null) return;
    final url = await MediaService.instance.signedUrl(path);
    if (!mounted) return;
    setState(() {
      _url = url;
      _forPath = path;
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = _url;
    if (url == null) {
      return CircleAvatar(radius: widget.radius, child: widget.fallback);
    }
    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: Tokens.surface3,
      backgroundImage: NetworkImage(url),
    );
  }
}

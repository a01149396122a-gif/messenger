import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/message.dart';
import '../../theme/design_tokens.dart';

/// الرسايل المحفوظة: كل اللي حافظه في أي محادثة، الأحدث الأول.
class StarredScreen extends StatefulWidget {
  const StarredScreen({super.key, required this.repository});

  final ChatRepository repository;

  @override
  State<StarredScreen> createState() => _StarredScreenState();
}

class _StarredScreenState extends State<StarredScreen> {
  List<ChatMessage>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.repository.myStarredMessages();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _items = const <ChatMessage>[];
        _error = AuthService.arabicError(e);
      });
    }
  }

  Future<void> _unstar(ChatMessage message) async {
    try {
      await widget.repository.unstarMessage(message.id);
      if (!mounted) return;
      setState(() => _items?.removeWhere((m) => m.id == message.id));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AuthService.arabicError(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: const Text('المحفوظات')),
      body: items == null
          ? const Center(child: CircularProgressIndicator())
          : items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Tokens.s24),
                    child: Text(
                      _error ??
                          'مفيش رسايل محفوظة. دوس مطوّل على أي رسالة واختار "احفظ الرسالة".',
                      textAlign: TextAlign.center,
                      style: Tokens.caption,
                    ),
                  ),
                )
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: Tokens.borderSubtle),
                  itemBuilder: (_, index) {
                    final m = items[index];
                    final local = m.createdAt.toLocal();
                    final when =
                        '${local.day}/${local.month} · ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
                    final label = m.isImage
                        ? 'صورة'
                        : m.isFile
                            ? (m.attachmentName ?? 'ملف')
                            : m.isVoice
                                ? 'رسالة صوتية'
                                : m.content;
                    return ListTile(
                      title: Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Tokens.body,
                      ),
                      subtitle: Text(when, style: Tokens.caption),
                      trailing: IconButton(
                        tooltip: 'شيلها',
                        icon: const Icon(Icons.star, color: Tokens.warning),
                        onPressed: () => _unstar(m),
                      ),
                    );
                  },
                ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/message.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_empty_state.dart';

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
              ? AppEmptyState(
                  icon: Icons.bookmark_border_rounded,
                  title: 'محفوظاتك فاضية',
                  description: _error ??
                      'مفيش رسايل محفوظة. دوس مطوّل على أي رسالة واختار "احفظ الرسالة".',
                  isError: _error != null,
                  actionLabel: _error == null ? 'ارجع للمحادثات' : 'جرّب تاني',
                  onAction: _error == null
                      ? () => Navigator.of(context).maybePop()
                      : _load,
                )
              : ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) =>
                      Divider(height: 1, color: context.colors.border),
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
                        style: context.texts.bodyLarge,
                      ),
                      subtitle: Text(when, style: context.texts.bodySmall),
                      trailing: IconButton(
                        tooltip: 'شيلها',
                        icon: Icon(Icons.star, color: context.colors.warning),
                        onPressed: () => _unstar(m),
                      ),
                    );
                  },
                ),
    );
  }
}

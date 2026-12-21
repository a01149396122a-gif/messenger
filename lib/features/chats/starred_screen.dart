import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../data/models/message.dart';
import '../../design/app_motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_empty_state.dart';
import '../chat/chat_screen.dart';
import '../settings/settings_widgets.dart';
import '../../design/numerals.dart';

/// الرسايل المحفوظة: كل اللي حافظه في أي محادثة، الأحدث الأول.
class StarredScreen extends StatefulWidget {
  const StarredScreen({super.key, required this.repository, this.me});

  final ChatRepository repository;

  /// صاحب الحساب — بيلزم عشان نفتح المحادثة اللي فيها الرسالة المحفوظة.
  /// من غيره الصف بيفضل عرض بس (اختبارات الشاشة لوحدها).
  final AppUser? me;

  @override
  State<StarredScreen> createState() => _StarredScreenState();
}

class _StarredScreenState extends State<StarredScreen> {
  List<ChatMessage>? _items;
  String? _error;
  bool _opening = false;
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// فتح الرسالة المحفوظة في محادثتها والوقوف عليها. قبل كده الصف
  /// كله كان ميت: المستخدم شايف رسالة محفوظة ومش عارف هي منين.
  Future<void> _open(ChatMessage message) async {
    final me = widget.me;
    if (me == null || _opening) return;
    setState(() => _opening = true);
    try {
      final chat = await widget.repository.loadChat(message.chatId);
      if (!mounted) return;
      if (chat == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('المحادثة دي مش موجودة — ممكن تكون اتمسحت.')),
        );
        return;
      }
      await Navigator.of(context).push(
        appChatPageRoute<void>(
          (_) => ChatScreen(
            repository: widget.repository,
            me: me,
            chat: chat,
            initialMessageId: message.id,
          ),
        ),
      );
      if (mounted) await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AuthService.arabicError(e))),
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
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

  /// الفلترة محلية على المحفوظات المحمّلة: بالنص، باسم الملف، أو بالتاريخ.
  ///
  /// المحفوظات بتكبر مع الوقت، واللي بيحفظ رسالة عشان يرجع لها بعد شهر
  /// مكنش عنده غير إنه ينزل بالقايمة سطر سطر.
  List<ChatMessage> _filtered(List<ChatMessage> items) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return items;
    return items.where((m) {
      final local = m.createdAt.toLocal();
      final haystack = <String>[
        m.content,
        m.attachmentName ?? '',
        '${Ar.dayMonth(local)} ${Ar.clock(local)}',
      ].join(' ').toLowerCase();
      return haystack.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: const SettingsAppBar('المحفوظات'),
      body: DesktopSettingsBody(
        child: items == null
            ? const Center(child: CircularProgressIndicator())
            : items.isEmpty
                ? AppEmptyState(
                    icon: Icons.bookmark_border_rounded,
                    title: 'محفوظاتك فاضية',
                    description: _error ??
                        'مفيش رسايل محفوظة. دوس مطوّل على أي رسالة واختار "احفظ الرسالة".',
                    isError: _error != null,
                    actionLabel:
                        _error == null ? 'ارجع للمحادثات' : 'جرّب تاني',
                    onAction: _error == null
                        ? () => Navigator.of(context).maybePop()
                        : _load,
                  )
                : Column(
                    children: <Widget>[
                      Padding(
                        padding: EdgeInsetsDirectional.fromSTEB(
                          context.spacing.md,
                          context.spacing.sm,
                          context.spacing.md,
                          0,
                        ),
                        child: TextField(
                          controller: _search,
                          onChanged: (v) => setState(() => _query = v),
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'دوّر في المحفوظات',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _query.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'امسح البحث',
                                    icon: const Icon(Icons.close_rounded),
                                    onPressed: () {
                                      _search.clear();
                                      setState(() => _query = '');
                                    },
                                  ),
                          ),
                        ),
                      ),
                      Expanded(child: _list(items)),
                    ],
                  ),
      ),
    );
  }

  Widget _list(List<ChatMessage> all) {
    final items = _filtered(all);
    if (items.isEmpty) {
      return AppEmptyState(
        icon: Icons.search_off_rounded,
        title: 'مفيش نتيجة',
        description: 'مفيش رسالة محفوظة فيها «${_query.trim()}».',
      );
    }
    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (_, __) =>
          Divider(height: 1, color: context.colors.border),
      itemBuilder: (_, index) {
        final m = items[index];
        final local = m.createdAt.toLocal();
        final when = '${Ar.dayMonth(local)} · ${Ar.clock(local)}';
        final label = m.isImage
            ? 'صورة'
            : m.isFile
                ? (m.attachmentName ?? 'ملف')
                : m.isVoice
                    ? 'رسالة صوتية'
                    : m.content;
        return ListTile(
          onTap: widget.me == null ? null : () => _open(m),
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
    );
  }
}

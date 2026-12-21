import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../data/models/chat_summary.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../common/user_avatar.dart';

/// معلومات المحادثة/المجموعة: الأعضاء بأدوارهم، إضافة، إزالة، وخروج.
///
/// قبل كده إدارة الأعضاء كانت مدفونة في شيت خلف أيقونة في الهيدر، والضغط
/// على الهيدر نفسه مكانش بيعمل حاجة — فمستخدم عادي ما كانش يلاقي «أضف عضو»
/// ولا «شيل عضو» أصلًا. دلوقتي دي شاشة كاملة، والهيدر بيفتحها.
class GroupInfoScreen extends StatefulWidget {
  const GroupInfoScreen({
    super.key,
    required this.repository,
    required this.chat,
    required this.me,
  });

  final ChatRepository repository;
  final ChatSummary chat;
  final AppUser me;

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  late List<ChatMemberInfo> _members = List<ChatMemberInfo>.from(
    widget.chat.members,
  );
  bool _busy = false;

  bool get _isAdmin => widget.chat.isAdmin;

  /// نص الخطأ من السيرفر لو موجود (زي «admins only» أو «cannot remove an
  /// owner»)، وإلا النص العربي العام. الرسالة العامة بتخلي المستخدم يفتكر
  /// إن الزرار بايظ بدل ما يعرف السبب الحقيقي.
  String _errorText(Object error) {
    if (error is PostgrestException) {
      final raw = error.message.trim();
      if (raw.isNotEmpty) {
        if (raw.contains('groups only')) return 'ده مش جروب.';
        if (raw.contains('admins only')) return 'الأدمن بس اللي يقدر يعمل ده.';
        if (raw.contains('cannot remove an owner')) {
          return 'مينفعش تشيل مالك المجموعة.';
        }
        return raw;
      }
    }
    return AuthService.arabicError(error);
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _nameOf(ChatMemberInfo m) =>
      m.displayName.isEmpty ? m.username : m.displayName;

  Future<void> _addMember() async {
    final controller = TextEditingController();
    final username = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('أضف عضو'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textDirection: TextDirection.ltr,
          decoration:
              const InputDecoration(labelText: 'اسم المستخدم', prefixText: '@'),
          onSubmitted: (value) =>
              Navigator.of(dialogContext).pop(value.trim().toLowerCase()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext)
                .pop(controller.text.trim().toLowerCase()),
            child: const Text('ضيف'),
          ),
        ],
      ),
    );
    if (username == null || username.isEmpty) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final user = await widget.repository.findByUsername(username);
      if (user == null) {
        _toast('مفيش حد بالاسم ده');
        return;
      }
      if (_members.any((m) => m.userId == user.id)) {
        _toast('العضو ده موجود بالفعل');
        return;
      }
      await widget.repository.addMember(chatId: widget.chat.id, uid: user.id);
      if (!mounted) return;
      setState(() {
        _members = <ChatMemberInfo>[
          ..._members,
          ChatMemberInfo(
            userId: user.id,
            role: ChatRole.member,
            username: user.username,
            displayName: user.displayName,
          ),
        ];
      });
      _toast('اتضاف');
    } catch (e) {
      _toast(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _memberAction(String action, ChatMemberInfo member) async {
    if (action == 'remove') {
      final sure = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('تشيل ${_nameOf(member)}؟'),
          content: const Text('هيخرج من المجموعة ومش هيشوف الرسايل الجديدة.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('لا'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('شيله'),
            ),
          ],
        ),
      );
      if (sure != true) return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      if (action == 'remove') {
        await widget.repository
            .removeMember(chatId: widget.chat.id, uid: member.userId);
        if (!mounted) return;
        setState(() {
          _members = _members
              .where((m) => m.userId != member.userId)
              .toList(growable: false);
        });
      } else {
        final role = roleFromString(action);
        await widget.repository.setMemberRole(
          chatId: widget.chat.id,
          uid: member.userId,
          role: role,
        );
        if (!mounted) return;
        setState(() {
          final index =
              _members.indexWhere((m) => m.userId == member.userId);
          if (index >= 0) {
            _members[index] = ChatMemberInfo(
              userId: member.userId,
              role: role,
              username: member.username,
              displayName: member.displayName,
              lastReadSeq: member.lastReadSeq,
              avatarUrl: member.avatarUrl,
            );
          }
        });
      }
      _toast('تم');
    } catch (e) {
      _toast(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leaveGroup() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تخرج من المجموعة؟'),
        content: const Text(
            'هتخرج ومش هيوصلك رسايل منها تاني. تقدر ترجع لو حد ضافك.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('لا'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('اخرج'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.leaveChat(widget.chat.id);
      if (!mounted) return;
      // true = خرج، فشاشة المحادثة بتقفل نفسها.
      Navigator.of(context).pop(true);
    } catch (e) {
      _toast(_errorText(e));
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.chat.titleFor(widget.me.id);
    // المالك الوحيد مش يقدر يخرج — القاعدة في الداتابيز بترفض.
    final owners = _members.where((m) => m.role == ChatRole.owner).length;
    final canLeave = !(owners == 1 &&
        _members.any(
          (m) => m.userId == widget.me.id && m.role == ChatRole.owner,
        ));
    return Scaffold(
      appBar: AppBar(title: const Text('معلومات المحادثة')),
      body: ListView(
        children: <Widget>[
          const SizedBox(height: Tokens.s16),
          Center(
            child: UserAvatar(
              uid: null,
              chatId: widget.chat.id,
              isGroup: widget.chat.isGroup,
              name: title,
              path: widget.chat.photoUrl,
              radius: 44,
            ),
          ),
          const SizedBox(height: Tokens.s12),
          Center(
            child: Text(
              title,
              style: context.texts.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: context.colors.onSurface,
              ),
            ),
          ),
          const SizedBox(height: Tokens.s4),
          Center(
            child: Text(
              widget.chat.isGroup
                  ? groupMembersLabel(_members.length)
                  : '@${_members.firstWhere(
                      (m) => m.userId != widget.me.id,
                      orElse: () => _members.first,
                    ).username}',
              style: context.texts.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: Tokens.s16),
          if (widget.chat.isGroup)
            _actions(canLeave: canLeave)
          else
            const SizedBox.shrink(),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Tokens.s20,
              Tokens.s16,
              Tokens.s20,
              Tokens.s8,
            ),
            child: Text(
              'الأعضاء (${_members.length})',
              style: context.texts.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: context.colors.onSurface,
              ),
            ),
          ),
          for (final m in _members) _memberTile(m),
          const SizedBox(height: Tokens.s24),
        ],
      ),
    );
  }

  Widget _actions({required bool canLeave}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Tokens.s16),
      child: Row(
        children: <Widget>[
          if (_isAdmin)
            Expanded(
              child: TextButton.icon(
                onPressed: _busy ? null : _addMember,
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: const Text('أضف عضو'),
              ),
            ),
          if (canLeave)
            Expanded(
              child: TextButton.icon(
                onPressed: _busy ? null : _leaveGroup,
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('خروج من المجموعة'),
                style: TextButton.styleFrom(foregroundColor: const Color(0xFFD93025)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _memberTile(ChatMemberInfo m) {
    final isMe = m.userId == widget.me.id;
    // المالك مش بيتشال ولا بيتنزّل — القاعدة في الداتابيز بترفض.
    final canManage = _isAdmin && !isMe && m.role != ChatRole.owner;
    return ListTile(
      leading: UserAvatar(
        uid: m.userId,
        name: _nameOf(m),
        path: m.avatarUrl,
        radius: 20,
      ),
      title: Text(
        _nameOf(m),
        style: context.texts.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: context.colors.onSurface,
        ),
      ),
      subtitle: Text(
        '@${m.username} · ${roleToArabic(m.role)}${isMe ? ' · انت' : ''}',
        style: Tokens.caption,
      ),
      trailing: canManage
          ? PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: context.colors.onSurfaceVariant),
              onSelected: (value) => _memberAction(value, m),
              itemBuilder: (_) => <PopupMenuEntry<String>>[
                if (m.role != ChatRole.admin)
                  const PopupMenuItem<String>(
                    value: 'admin',
                    child: Text('خليه أدمن'),
                  ),
                if (m.role != ChatRole.member)
                  const PopupMenuItem<String>(
                    value: 'member',
                    child: Text('خليه عضو'),
                  ),
                if (m.role != ChatRole.reader)
                  const PopupMenuItem<String>(
                    value: 'reader',
                    child: Text('خليه قارئ (يقرأ بس)'),
                  ),
                const PopupMenuItem<String>(
                  value: 'remove',
                  child: Text('شيله من المجموعة'),
                ),
              ],
            )
          : null,
    );
  }
}

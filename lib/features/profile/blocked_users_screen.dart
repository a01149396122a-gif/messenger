import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../theme/app_theme.dart';

/// قايمة المحظورين: تشوفهم وتفك الحظر من هنا.
///
/// من غيرها الحظر كان باب بيتقفل من وراك: تعمل حظر بالغلط ومفيش طريقة
/// ترجع فيها.
class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key, required this.repository});

  final ChatRepository repository;

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  List<AppUser>? _users;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final ids = await widget.repository.myBlockedIds();
      final users = <AppUser>[];
      for (final id in ids) {
        final user = await widget.repository.getProfile(id);
        if (user != null) users.add(user);
      }
      if (!mounted) return;
      setState(() => _users = users);
    } catch (e) {
      if (!mounted) return;
      setState(() => _users = <AppUser>[]);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AuthService.arabicError(e))),
      );
    }
  }

  Future<void> _unblock(AppUser user) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.repository.unblockUser(user.id);
      if (!mounted) return;
      setState(() => _users = <AppUser>[
        ...?_users?.where((u) => u.id != user.id),
      ]);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('اتفك الحظر عن ${user.displayName}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AuthService.arabicError(e))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = _users;
    return Scaffold(
      appBar: AppBar(title: const Text('المحظورون')),
      body: users == null
          ? const Center(child: CircularProgressIndicator())
          : users.isEmpty
              ? Center(
                  child: Padding(
                    padding: EdgeInsets.all(context.tokens.spacing.xxl),
                    child: Text(
                      'مفيش حد محظور.\nلو حظرت حد، هتلاقيه هنا وتقدر ترجع في أي وقت.',
                      textAlign: TextAlign.center,
                      style: context.texts.bodySmall,
                    ),
                  ),
                )
              : ListView.separated(
                  itemCount: users.length,
                  separatorBuilder: (_, __) =>
                      Divider(height: 1, color: context.tokens.border),
                  itemBuilder: (context, index) {
                    final user = users[index];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: context.tokens.surfaceSubtle,
                        child: Text(
                          user.displayName.isEmpty
                              ? '?'
                              : user.displayName.substring(0, 1),
                          style: TextStyle(color: context.colors.primary),
                        ),
                      ),
                      title: Text(user.displayName, style: context.texts.titleMedium),
                      subtitle: Text('@${user.username}', style: context.texts.bodySmall),
                      trailing: TextButton(
                        onPressed: _busy ? null : () => _unblock(user),
                        child: const Text('إلغاء الحظر'),
                      ),
                    );
                  },
                ),
    );
  }
}

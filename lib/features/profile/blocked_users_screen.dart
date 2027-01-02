import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../domain/models/app_user.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../common/user_avatar.dart';
import '../settings/settings_widgets.dart';
import '../../design/widgets/app_empty_state.dart';
import '../../design/widgets/chat_list_skeleton.dart';
import '../../design/ltr_text.dart';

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
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _failed = false);
    try {
      // دالة واحدة بترجّع المحظورين ببياناتهم بدل طلب لكل واحد.
      final users = await widget.repository.blockedUsers();
      if (!mounted) return;
      setState(() => _users = users);
    } catch (e) {
      if (!mounted) return;
      // فشل الجلب مش معناه إن القائمة فاضية — بنقول الحقيقة ونسيب
      // إعادة محاولة بدل شاشة «مفيش حد محظور».
      setState(() => _failed = true);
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
      appBar: const SettingsAppBar('المحظورون'),
      body: DesktopSettingsBody(
        child: SettingsScrollFade(child: _failed
            ? AppEmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'القائمة محمّلتش',
                description: 'اتأكد من الاتصال وجرّب تاني.',
                actionLabel: 'جرّب تاني',
                onAction: _load,
              )
            : users == null
          // هيكل تحميل بدل سبينر: نفس فكرة قايمة المحادثات.
          ? ChatListSkeleton(rows: 5)
          : users.isEmpty
              ? AppEmptyState(
                  icon: Icons.block_rounded,
                  title: 'مفيش حد محظور',
                  description:
                      'لو حظرت حد، هتلاقيه هنا وتقدر ترجع في أي وقت.',
                  // الشاشة بتتفتح من الخصوصية كمان مش من البروفايل بس،
                  // فالنص بقى «رجوع» بدل ما يسمّي شاشة غلط.
                  actionLabel: 'رجوع',
                  onAction: () async {
                    Navigator.of(context).maybePop();
                  },
                )
              : ListView.separated(
                  itemCount: users.length,
                  separatorBuilder: (_, __) => Divider(
                    height: Sizes.dividerThickness,
                    color: context.colors.border,
                  ),
                  itemBuilder: (context, index) {
                    final user = users[index];
                    return ListTile(
                      // صورة الشخص زي باقي القوايم بدل أيقونة رمادية ثابتة.
                      leading: ExcludeSemantics(
                        child: UserAvatar(
                          uid: user.id,
                          name: user.displayName,
                          path: user.avatarUrl,
                          radius: Sizes.avatarSm / 2,
                        ),
                      ),
                      title: Text(user.displayName, style: context.texts.titleMedium),
                      // عزل LTR: من غيره الـ@ بتقف في آخر الاسم على RTL
                      // («qa_212b@») لأن النص بيبدأ بحرف لاتيني والمحرك
                      // بيحسب اتجاه السطر من أول حرف قوي.
                      subtitle: LtrText(
                        '@${user.username}',
                        style: context.texts.bodySmall,
                      ),
                      trailing: TextButton(
                        onPressed: _busy ? null : () => _unblock(user),
                        child: const Text('إلغاء الحظر'),
                      ),
                    );
                  },
                ))),
    );
  }
}

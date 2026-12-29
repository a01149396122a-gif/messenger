import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/chat_repository.dart';
import '../../design/app_errors.dart';
import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/chat_summary.dart';
import '../../theme/tokens.dart';
import '../common/user_avatar.dart';
import '../settings/settings_widgets.dart';
import 'group_info_screen.dart';

/// قطر أفاتار صف العضو في الشاشة دي.
///
/// 48 عشان يطابق قطر نفس صف العضو في تاب الأعضاء جوه معلومات المجموعة،
/// فالليستة الواحدة بتترسم بمقاس واحد في المكانين.
///
/// ثابت محلي مقصود: GroupInfoMetrics.avatar المشترك لسه 40 لأن شاشة
/// تغييرات الأعضاء بتستخدمه وبتفضل زي ما هي.
const double _memberAvatarDiameter = 48;

/// «إدارة الأعضاء» — درج جوه درج زي واتساب (ح-٤ و ح-٥ في مرجع التصميم).
///
/// الشاشة دي مش عرض تاني لقايمة الأعضاء: تاب الأعضاء في معلومات المجموعة
/// بيعرض ويشرح الدور، وهنا المكان اللي بيتشال منه العضو. الفرق مقصود:
/// الإزالة من غير ما تفتح قايمة العضو الأول، وبحث فوق القايمة على طول.
///
/// كل صف بيعمل نداء سيرفر حقيقي (`remove_chat_member`، patch_107) وبعد
/// النجاح بيتشال من القايمة المحلية — مش بيتشال قبل النداء.
class ManageMembersScreen extends StatefulWidget {
  const ManageMembersScreen({
    super.key,
    required this.repository,
    required this.chat,
    required this.me,
  });

  final ChatRepository repository;
  final ChatSummary chat;
  final AppUser me;

  @override
  State<ManageMembersScreen> createState() => _ManageMembersScreenState();
}

class _ManageMembersScreenState extends State<ManageMembersScreen> {
  late List<ChatMemberInfo> _members = List<ChatMemberInfo>.from(
    widget.chat.members,
  );

  final TextEditingController _search = TextEditingController();
  String _query = '';

  /// عضو واحد بيتشال في المرة: النداء اللي شغال بيتقفل صفه لوحده بدل ما
  /// يقفل الشاشة كلها.
  String? _removingId;

  bool get _isAdmin => widget.chat.isAdmin;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _nameOf(ChatMemberInfo m) =>
      m.displayName.isEmpty ? m.username : m.displayName;

  /// مين ينفع يتشال من هنا: الأدمن/المالك بس، ومش أنا، ومش المالك،
  /// والأدمن مايشيلش أدمن تاني (نفس قواعد `remove_chat_member`).
  bool _canRemove(ChatMemberInfo m) {
    if (!_isAdmin) return false;
    if (m.userId == widget.me.id) return false;
    if (m.role == ChatRole.owner) return false;
    if (widget.chat.myRole == ChatRole.admin && m.role == ChatRole.admin) {
      return false;
    }
    return true;
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _remove(ChatMemberInfo member) async {
    if (_removingId != null) return;
    final bool? sure = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('تشيل ${_nameOf(member)}؟'),
        content: const Text('هيخرج من المجموعة ومش هيشوف الرسايل الجديدة.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'شيله',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _removingId = member.userId);
    try {
      await widget.repository
          .removeMember(chatId: widget.chat.id, uid: member.userId);
      if (!mounted) return;
      setState(() {
        _members = _members
            .where((ChatMemberInfo m) => m.userId != member.userId)
            .toList(growable: false);
      });
      _toast('${_nameOf(member)} خرج من المجموعة');
    } catch (error) {
      _toast(AppErrors.humanize(error));
    } finally {
      if (mounted) setState(() => _removingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final String query = _query.trim().toLowerCase();
    final List<ChatMemberInfo> visible = query.isEmpty
        ? _members
        : _members
            .where((ChatMemberInfo m) =>
                m.displayName.toLowerCase().contains(query) ||
                m.username.toLowerCase().contains(query))
            .toList(growable: false);
    return Scaffold(
      appBar: AppBar(title: const Text('إدارة الأعضاء')),
      body: ListView(
        padding: EdgeInsets.only(bottom: context.spacing.xxl),
        children: <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: Space.u16,
              end: Space.u16,
              top: Space.u12,
              bottom: Space.u8,
            ),
            child: TextField(
              controller: _search,
              onChanged: (String value) => setState(() => _query = value),
              decoration: const InputDecoration(
                hintText: 'بحث في الأعضاء',
                isDense: true,
                prefixIcon: Icon(Icons.search, size: Sizes.iconSm),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: Space.u16,
              end: Space.u16,
              bottom: Space.u8,
            ),
            child: Text(
              '${Ar.number(visible.length)} عضو',
              style: context.typography.subtitle.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
          ),
          if (!_isAdmin)
            Padding(
              padding: const EdgeInsets.all(Space.u16),
              child: Text(
                'إدارة الأعضاء للمشرفين بس — انت تقدر تشوف الأعضاء من '
                'معلومات المجموعة.',
                style: context.typography.subtitle.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
            ),
          GroupCard(
            children: <Widget>[
              for (final ChatMemberInfo m in visible)
                _ManageMemberRow(
                  member: m,
                  name: _nameOf(m),
                  isMe: m.userId == widget.me.id,
                  canRemove: _canRemove(m),
                  removing: _removingId == m.userId,
                  onRemove: () => _remove(m),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ManageMemberRow extends StatelessWidget {
  const _ManageMemberRow({
    required this.member,
    required this.name,
    required this.isMe,
    required this.canRemove,
    required this.removing,
    required this.onRemove,
  });

  final ChatMemberInfo member;
  final String name;
  final bool isMe;
  final bool canRemove;
  final bool removing;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final bool isAdminRole = member.role == ChatRole.admin ||
        member.role == ChatRole.owner;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: GroupInfoMetrics.rowHeight),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: GroupInfoMetrics.rowStartPadding,
          end: GroupInfoMetrics.rowEndPadding,
        ),
        child: Row(
          children: <Widget>[
            UserAvatar(
              uid: member.userId,
              name: name,
              path: member.avatarUrl,
              radius: _memberAvatarDiameter / 2,
            ),
            const SizedBox(width: Space.u16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.typography.listTitle.copyWith(
                      fontSize: GroupInfoMetrics.nameSize,
                      color: context.colors.textPrimary,
                    ),
                  ),
                  if (isAdminRole || isMe)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.u2),
                      child: Text(
                        <String>[
                          if (isAdminRole)
                            member.role == ChatRole.owner ? 'مالك' : 'مشرف',
                          if (isMe) 'أنت',
                        ].join(' · '),
                        style: context.typography.subtitle.copyWith(
                          fontSize: GroupInfoMetrics.secondarySize,
                          color: context.colors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (canRemove)
              IconButton(
                tooltip: 'شيله من المجموعة',
                onPressed: removing ? null : onRemove,
                icon: removing
                    ? const SizedBox(
                        width: Sizes.iconSm,
                        height: Sizes.iconSm,
                        child: CircularProgressIndicator(strokeWidth: Sizes.spinnerStroke),
                      )
                    : const Icon(Icons.person_remove_outlined),
                color: context.colors.danger,
              ),
          ],
        ),
      ),
    );
  }
}

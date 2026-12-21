import 'dart:async';

import 'package:flutter/material.dart';
import '../../design/app_motion.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../data/models/chat_summary.dart';
import '../../theme/app_theme.dart';
import '../settings/settings_widgets.dart';
import '../../theme/design_tokens.dart';
import '../common/user_avatar.dart';
import 'media_gallery_screen.dart';
import 'search_messages_sheet.dart';
import '../../design/numerals.dart';

/// نص الخطأ اللي بيتعرض للمستخدم في شاشة معلومات المجموعة.
///
/// السيرفر بيرجّع رسايل إنجليزي قصيرة (admins only، chat is full، …). قبل
/// كده اللي مش متغطي هنا كان بيتعرض بالإنجليزي زي ما هو في تطبيق عربي بحت،
/// والمستخدم ما كانش يفهم إيه اللي منعه. كل رسالة معروفة ليها ترجمة، وأي
/// رسالة جديدة بتفضل زي ما هي بدل ما تختفي.
String groupActionErrorText(Object error) {
  if (error is PostgrestException) {
    final raw = error.message.trim();
    if (raw.isNotEmpty) {
      final lower = raw.toLowerCase();
      if (lower.contains('groups only')) return 'ده مش جروب.';
      if (lower.contains('admins only')) return 'الأدمن بس اللي يقدر يعمل ده.';
      if (lower.contains('cannot remove an owner')) {
        return 'مينفعش تشيل مالك المجموعة.';
      }
      if (lower.contains('cannot change an owner')) {
        return 'دور مالك المجموعة ما بيتغيّرش.';
      }
      if (lower.contains('only an owner can remove an admin')) {
        return 'المالك بس اللي يشيل أدمن.';
      }
      if (lower.contains('only the owner can do that')) {
        return 'المالك بس اللي يقدر يعمل ده.';
      }
      if (lower.contains('cannot change your own role')) {
        return 'ما ينفعش تغيّر دورك انت.';
      }
      if (lower.contains('transfer ownership first')) {
        return 'سلّم ملكية المجموعة لحد تاني الأول.';
      }
      if (lower.contains('chat is full'))
        return 'المجموعة وصلت الحد الأقصى للأعضاء.';
      if (lower.contains('not a member')) return 'العضو مش موجود في المجموعة.';
      if (lower.contains('user not found')) return 'مفيش حد بالاسم ده.';
      if (lower.contains('invite_required')) {
        return 'لازم تكون داخل بدعوة عشان تضيف أعضاء.';
      }
      if (lower.contains('not signed in')) return 'لازم تسجّل دخول تاني.';
      if (lower.contains('bad role')) return 'الدور ده مش معروف.';
      return raw;
    }
  }
  return AuthService.arabicError(error);
}

/// معلومات المحادثة/المجموعة: الأعضاء بأدوارهم، إضافة، إزالة، وخروج.
///
/// قبل كده إدارة الأعضاء كانت مدفونة في شيت خلف أيقونة في الهيدر، والضغط
/// على الهيدر نفسه مكانش بيعمل حاجة — فمستخدم عادي ما كانش يلاقي «أضف عضو»
/// ولا «شيل عضو» أصلًا. دلوقتي دي شاشة كاملة، والهيدر بيفتحها.
///
/// التصميم: كارت رأس بلون accentGoldSubtle، وشريط إجراءات سريعة، وكارت
/// الإعدادات، وقسم أعضاء بشارة دور لكل واحد، وزر الخروج في كارت لوحده.
/// كل إجراء في الشاشة متوصّل بنداء حقيقي — مفيش زرار شكله شغال ومش شغال.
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

  /// كتم المحادثة (شخصي، بيتزامن مع السيرفر).
  bool _muted = false;

  /// وصف المجموعة زي ما جاي من السيرفر (null = مفيش).
  String? _description;

  bool get _isAdmin => widget.chat.isAdmin;

  @override
  void initState() {
    super.initState();
    if (widget.chat.isGroup) {
      unawaited(_loadDescription());
      unawaited(_loadFlags());
    }
  }

  Future<void> _loadDescription() async {
    try {
      final text = await widget.repository.chatDescription(widget.chat.id);
      if (mounted) setState(() => _description = text);
    } catch (_) {
      // فشل القراءة مش سبب نمنع الشاشة: الصف بيفضل «مفيش وصف» والأدمن
      // يقدر يكتب واحد جديد.
    }
  }

  Future<void> _loadFlags() async {
    try {
      final flags = await widget.repository.loadChatFlags();
      final mine = flags[widget.chat.id];
      if (mounted) setState(() => _muted = mine?.muted ?? false);
    } catch (_) {
      // الكتم رفاهية: لو فشل بنسيب الزر على «كتم» والضغط بيحاول تاني.
    }
  }

  /// كتم المحادثة ٨ ساعات أو فك الكتم. مدة زي واتساب، والاختيار بيتزامن.
  Future<void> _toggleMute() async {
    if (_busy) return;
    setState(() => _busy = true);
    final mute = !_muted;
    try {
      await widget.repository.setChatMute(
        widget.chat.id,
        mute
            ? DateTime.now().add(
                const Duration(hours: 8), // design-lint: ok (مدة كتم المحادثة، مش حركة)
              )
            : null,
      );
      if (!mounted) return;
      setState(() => _muted = mute);
      _toast(mute ? 'اتكتمت ٨ ساعات' : 'رجعت الرسايل تيجي');
    } catch (e) {
      _toast(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// تعديل الوصف — الأدمن/المالك بس، والسيرفر بيرفض غيرهم.
  Future<void> _editDescription() async {
    final hint = settingsHintText(
      context,
      'المجموعة دي عن إيه؟ الأعضاء الجداد بيقروا ده الأول.',
    );
    final result = await showAppDialog<String>(
      context: context,
      builder: (_) => _PromptDialog(
        title: 'وصف المجموعة',
        initial: _description ?? '',
        hint: hint,
        maxLines: 4,
        maxLength: 512,
        confirmLabel: 'حفظ',
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository
          .setChatDescription(chatId: widget.chat.id, description: result);
      if (!mounted) return;
      setState(() => _description = result.isEmpty ? null : result);
      _toast('الوصف اتغير');
    } catch (e) {
      _toast(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// نص الخطأ من السيرفر لو موجود (زي «admins only» أو «cannot remove an
  /// owner»)، وإلا النص العربي العام. الرسالة العامة بتخلي المستخدم يفتكر
  /// إن الزرار بايظ بدل ما يعرف السبب الحقيقي.
  String _errorText(Object error) => groupActionErrorText(error);

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _nameOf(ChatMemberInfo m) =>
      m.displayName.isEmpty ? m.username : m.displayName;

  Future<void> _addMember() async {
    final result = await showAppDialog<String>(
      context: context,
      builder: (_) => const _PromptDialog(
        title: 'أضف عضو',
        label: 'اسم المستخدم',
        prefix: '@',
        ltr: true,
        confirmLabel: 'ضيف',
      ),
    );
    final username = result?.trim().toLowerCase();
    if (username == null || username.isEmpty) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final user = await widget.repository.findByUsername(username);
      if (user == null) {
        // صفر نتايج مش معناها إن الاسم غلط: لو الحساب لسه ما فعّلش كود
        // الدعوة، `profiles_public` بيتفلتر وبيرجع فاضي لأي يوزر. بنقول
        // السبب الحقيقي بدل «مفيش حد بالاسم ده».
        final allowed = await AuthService().inviteActivated();
        if (!mounted) return;
        _toast(allowed == false
            ? 'فعّل كود الدعوة الأول عشان تقدر تلاقي حد.'
            : 'مفيش حد بالاسم ده');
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

  /// شيت إجراءات العضو: ترقية، خفض، إزالة. الشيت بيرجّع الإجراء كنص
  /// (نفس القيم اللي [_memberAction] بتفهمها)، وبعدها التنفيذ زي ما هو.
  Future<void> _openMemberActions(ChatMemberInfo member) async {
    final action = await showAppSheet<String>(
      context: context,
      builder: (_) => _MemberActionsSheet(member: member),
    );
    if (action == null || !mounted) return;
    await _memberAction(action, member);
  }

  Future<void> _memberAction(String action, ChatMemberInfo member) async {
    if (action == 'remove') {
      final sure = await showAppDialog<bool>(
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
      if (sure != true) {
        debugPrint('memberAction($action): اتلغى من الديالوج');
        return;
      }
    }
    // النداء نفسه في دالة مستقلة عشان أي فشل يوصل للمستخدم بنص السيرفر
    // ومعاه «جرّب تاني»، ومفيش حالة صامتة.
    await _runMemberCall(action, member);
  }

  Future<void> _runMemberCall(String action, ChatMemberInfo member) async {
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      if (action == 'remove') {
        // سطر تشخيصي: لو مفيش طلب شبكة، اللوج ده هيقول آخر خطوة وصلها.
        debugPrint(
            'memberAction: removeMember ${member.userId} في ${widget.chat.id}');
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
          final index = _members.indexWhere((m) => m.userId == member.userId);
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
      debugPrint('memberAction($action) فشل: $e');
      if (!mounted) return;
      final text = _errorText(e);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(text),
            duration: const Duration(
                seconds: 8), // design-lint: ok (مؤقت أو مهلة، مش حركة)
            action: SnackBarAction(
              label: 'جرّب تاني',
              onPressed: () => _runMemberCall(action, member),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leaveGroup() async {
    final sure = await showAppDialog<bool>(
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

  /// «بحث» في المحادثة: نفس الشيت اللي بيفتح من هيدر الشات.
  void _openSearch() {
    showAppSheet<Object?>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SearchMessagesSheet(
        repository: widget.repository,
        chatId: widget.chat.id,
      ),
    );
  }

  /// «الوسائط»: معرض صور وفيديو وملفات المحادثة.
  void _openMedia() {
    Navigator.of(context).push(
      ChatMediaGalleryScreen.route(
        repository: widget.repository,
        chatId: widget.chat.id,
        chatTitle: widget.chat.titleFor(widget.me.id),
      ),
    );
  }

  /// عدد الأعضاء بأرقام عربية — «عضو واحد» و«عضوان» لسه زي ما هما.
  String get _membersLabel {
    final n = _members.length;
    if (n == 1) return 'عضو واحد';
    if (n == 2) return 'عضوان';
    return '${Ar.number(n)} أعضاء';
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
    // نفس لغة الإعدادات: كروت بحدود خفيفة وعناوين أقسام، بدل صفوف
    // مفرودة على الشاشة.
    return Scaffold(
      appBar: const SettingsAppBar('معلومات المحادثة'),
      body: DesktopSettingsBody(
        child: SettingsScrollFade(
          child: ListView(
            padding: EdgeInsets.only(bottom: context.spacing.xxl),
            children: <Widget>[
              SizedBox(height: context.spacing.lg),
              Center(
                child: UserAvatar(
                  uid: null,
                  chatId: widget.chat.id,
                  isGroup: widget.chat.isGroup,
                  name: title,
                  path: widget.chat.photoUrl,
                  radius: context.sizes.avatarLg / 2,
                ),
              ),
              SizedBox(height: context.spacing.md),
              Center(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: context.texts.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: context.colors.textPrimary,
                  ),
                ),
              ),
              SizedBox(height: context.spacing.xs),
              Center(
                child: Text(
                  widget.chat.isGroup
                      ? groupMembersLabel(_members.length)
                      : '@${_members.firstWhere(
                            (m) => m.userId != widget.me.id,
                            orElse: () => _members.first,
                          ).username}',
                  style: context.texts.bodySmall?.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
              ),
              SizedBox(height: context.spacing.lg),
              if (widget.chat.isGroup) ...<Widget>[
                SettingsCard(children: <Widget>[
                  SettingsTile(
                    icon: Icons.notes_rounded,
                    title: 'وصف المجموعة',
                    subtitle: _description ??
                        (_isAdmin
                            ? 'مفيش وصف — ضيف سطر يعرّف المجموعة'
                            : 'مفيش وصف للمجموعة دي'),
                    onTap: _isAdmin && !_busy ? _editDescription : null,
                  ),
                ]),
                SizedBox(height: context.spacing.lg),
              ],
              if (widget.chat.isGroup) _actions(canLeave: canLeave),
              SizedBox(height: context.spacing.lg),
              _mediaCard(),
              SizedBox(height: context.spacing.lg),
              SettingsSectionLabel('الأعضاء (${Ar.number(_members.length)})'),
              SettingsCard(
                  children: <Widget>[for (final m in _members) _memberTile(m)]),
              SizedBox(height: context.spacing.xl),
            ],
          ),
        ],
      ),
    );
  }

  /// شريط الإجراءات السريعة: بحث وكتم.
  ///
  /// «أضف عضو» ليه صف واحد بس في قسم الأعضاء — نسختين من نفس الإجراء في
  /// شاشة واحدة بتبلبل، وبتخلي أي حد يعدّ الأزرار يلاقي اتنين.
  Widget _quickActions() {
    final colors = context.colors;
    return Container(
      margin: EdgeInsetsDirectional.only(
        start: context.spacing.lg,
        end: context.spacing.lg,
        top: context.spacing.md,
      ),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(context.radii.lg),
        border: Border.all(
          color: colors.border,
          width: context.sizes.borderWidth,
        ),
        boxShadow: context.shadows.card,
      ),
      child: Row(
        children: <Widget>[
          _quickAction(
            icon: Icons.search_rounded,
            label: 'بحث',
            onTap: _openSearch,
          ),
          _actionDivider(),
          _quickAction(
            icon: _muted ? Icons.volume_up_rounded : Icons.volume_off_rounded,
            label: _muted ? 'إلغاء الكتم' : 'كتم',
            onTap: _busy ? null : _toggleMute,
          ),
        ],
      ),
    );
  }

  Widget _actionDivider() => Container(
        width: context.sizes.dividerThickness,
        height: Space.u32,
        color: context.colors.border,
      );

  Widget _quickAction({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    bool gold = false,
  }) {
    final colors = context.colors;
    final tint = gold ? colors.accentGold : colors.primary;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(context.radii.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.u48 + Space.u8),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: context.spacing.sm),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(icon, size: Sizes.iconXxl - Space.u10, color: tint),
                SizedBox(height: context.spacing.xs),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.typography.meta.copyWith(
                    color: onTap == null ? colors.textDisabled : colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// كارت الإعدادات: الوصف والوسائط (نفس مداخل الشاشة القديمة).
  Widget _settingsCard() {
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: context.spacing.lg,
        end: context.spacing.lg,
        top: context.spacing.md,
      ),
      child: SettingsCard(
        children: <Widget>[
          if (widget.chat.isGroup)
            SettingsTile(
              icon: Icons.notes_rounded,
              title: 'وصف المجموعة',
              // الوصف نفسه معروض في كارت الرأس فوق؛ هنا بنقول إن الصف
              // بيتفتح للتعديل بدل ما نكرر نفس النص مرتين في شاشة واحدة.
              subtitle: _isAdmin
                  ? 'اضغط عشان تعدّل الوصف'
                  : 'الوصف بيتعدّل من الأدمن',
              onTap: _isAdmin && !_busy ? _editDescription : null,
            ),
          SettingsTile(
            icon: Icons.photo_library_outlined,
            title: 'الوسائط والملفات',
            subtitle: 'صور وفيديو وملفات وروابط ورسايل صوتية',
            onTap: _openMedia,
          ),
        ],
      ),
    );
  }

  /// قسم الأعضاء: صف إضافة (للأدمن) وصف لكل عضو بشارة دوره.
  Widget _membersSection() {
    final colors = context.colors;
    final rows = <Widget>[];
    if (_isAdmin) {
      rows.add(_addMemberRow());
    }
    for (var i = 0; i < _members.length; i++) {
      if (i > 0 || _isAdmin) rows.add(_rowDivider(indent: Space.u48 + Space.u8));
      rows.add(_memberRow(_members[i]));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SettingsSectionLabel('الأعضاء (${Ar.number(_members.length)})'),
        Padding(
          padding: EdgeInsetsDirectional.only(
            start: context.spacing.lg,
            end: context.spacing.lg,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: colors.card,
              borderRadius: BorderRadius.circular(context.radii.lg),
              border: Border.all(
                color: colors.border,
                width: context.sizes.borderWidth,
              ),
              boxShadow: context.shadows.card,
            ),
            child: Column(children: rows),
          ),
        ),
      ],
    );
  }

  Widget _rowDivider({required double indent}) => Padding(
        padding: EdgeInsetsDirectional.only(start: indent),
        child: Divider(
          height: context.sizes.dividerThickness,
          thickness: context.sizes.dividerThickness,
          color: context.colors.border,
        ),
      );

  Widget _addMemberRow() {
    final colors = context.colors;
    return InkWell(
      onTap: _busy ? null : _addMember,
      borderRadius: BorderRadius.circular(context.radii.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Space.u48 + Space.u12),
        child: Padding(
          padding: EdgeInsetsDirectional.only(start: context.spacing.lg, end: context.spacing.lg, top: context.spacing.sm, bottom: context.spacing.sm),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.person_add_outlined,
                size: Sizes.iconXxl - Space.u10,
                color: colors.accentGold,
              ),
              SizedBox(width: context.spacing.md),
              // العنوان والشرح تحت بعض: على شاشة ١٦٦px السطر الواحد
              // كان بيفيض ١٧٢px.
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      'أضف عضو',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.listTitle
                          .copyWith(color: colors.textPrimary),
                    ),
                    const SizedBox(height: Space.u2),
                    Text(
                      'باسم المستخدم بتاعه',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.caption
                          .copyWith(color: colors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _memberRow(ChatMemberInfo m) {
    final colors = context.colors;
    final isMe = m.userId == widget.me.id;
    // المالك مش بيتشال ولا بيتنزّل — القاعدة في الداتابيز بترفض.
    final canManage = _isAdmin && !isMe && m.role != ChatRole.owner;
    return InkWell(
      onTap: canManage && !_busy ? () => _openMemberActions(m) : null,
      borderRadius: BorderRadius.circular(context.radii.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Sizes.listTileMinHeight),
        child: Padding(
          padding: EdgeInsetsDirectional.only(start: context.spacing.lg, end: context.spacing.lg, top: context.spacing.sm, bottom: context.spacing.sm),
          child: Row(
            children: <Widget>[
              UserAvatar(
                uid: m.userId,
                name: _nameOf(m),
                path: m.avatarUrl,
                radius: context.sizes.avatarSm / 2,
              ),
              SizedBox(width: context.spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      _nameOf(m),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.listTitle
                          .copyWith(color: colors.textPrimary),
                    ),
                    const SizedBox(height: Space.u2),
                    Text(
                      '@${m.username}${isMe ? ' · انت' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.caption
                          .copyWith(color: colors.textSecondary),
                    ),
                  ],
                ),
              ),
              SizedBox(width: context.spacing.sm),
              // الشارة مرنة: على شاشة ضيقة بتاخد اللي فاضل بدل ما تفيض.
              Flexible(child: _roleBadge(m.role)),
              if (canManage) ...<Widget>[
                SizedBox(width: context.spacing.xs),
                Icon(
                  Icons.more_vert,
                  size: context.sizes.iconMd,
                  color: colors.textDisabled,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// شارة الدور: الأدمن/المالك بلون العلامة، والباقي بالذهبي الهادي.
  Widget _roleBadge(ChatRole role) {
    final colors = context.colors;
    final elevated = role == ChatRole.admin || role == ChatRole.owner;
    return Container(
      height: Sizes.unreadBadgeMin,
      padding: EdgeInsetsDirectional.only(
        start: context.spacing.sm,
        end: context.spacing.sm,
      ),
      decoration: BoxDecoration(
        color: elevated ? colors.selectedRowBg : colors.accentGoldSubtle,
        borderRadius: BorderRadius.circular(context.radii.pill),
        border: Border.all(
          color: elevated ? colors.primary : colors.accentGoldBorder,
          width: context.sizes.borderWidth,
        ),
      ),
      child: Center(
        child: Text(
          roleToArabic(role),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.typography.badge.copyWith(
            color: elevated ? colors.primary : colors.accentGold,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  /// زر الخروج من المجموعة في كارت لوحده، بلون الخطر.
  Widget _leaveCard() {
    final colors = context.colors;
    return Container(
      margin: EdgeInsetsDirectional.only(
        start: context.spacing.lg,
        end: context.spacing.lg,
        top: context.spacing.md,
      ),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(context.radii.lg),
        border: Border.all(
          color: colors.border,
          width: context.sizes.borderWidth,
        ),
        boxShadow: context.shadows.card,
      ),
      child: InkWell(
        onTap: _busy ? null : _leaveGroup,
        borderRadius: BorderRadius.circular(context.radii.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.u48 + Space.u8),
          child: Padding(
            padding: EdgeInsetsDirectional.only(start: context.spacing.lg, end: context.spacing.lg, top: context.spacing.sm, bottom: context.spacing.sm),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.logout_rounded,
                  size: context.sizes.iconMd,
                  color: colors.danger,
                ),
                SizedBox(width: context.spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        'خروج من المجموعة',
                        style: context.typography.button.copyWith(
                          color: colors.danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: Space.u2),
                      Text(
                        'هتفضل تقدر ترجع لو حد ضافك',
                        style: context.typography.caption
                            .copyWith(color: colors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// شيت إجراءات العضو: نفس الاختيارات اللي كانت في القايمة المنسدلة، بس
/// صفوف واضحة بارتفاع لمس مريح (٥٢) بدل قايمة صغيرة على حرف الشاشة.
class _MemberActionsSheet extends StatelessWidget {
  const _MemberActionsSheet({required this.member});

  final ChatMemberInfo member;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final options = <({String label, String value, bool danger})>[
      if (member.role != ChatRole.admin)
        (label: 'خليه أدمن', value: 'admin', danger: false),
      if (member.role != ChatRole.member)
        (label: 'خليه عضو', value: 'member', danger: false),
      if (member.role != ChatRole.reader)
        (label: 'خليه قارئ (يقرأ بس)', value: 'reader', danger: false),
      (label: 'شيله من المجموعة', value: 'remove', danger: true),
    ];
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.all(context.spacing.sm),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final option in options)
              InkWell(
                onTap: () => Navigator.of(context).pop(option.value),
                borderRadius: BorderRadius.circular(context.radii.md),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: Space.u48 + Space.u4),
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(start: context.spacing.md, end: context.spacing.md, top: context.spacing.sm, bottom: context.spacing.sm),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          option.danger
                              ? Icons.person_remove_outlined
                              : Icons.verified_user_outlined,
                          size: context.sizes.iconMd,
                          color: option.danger ? colors.danger : colors.primary,
                        ),
                        SizedBox(width: context.spacing.md),
                        Expanded(
                          child: Text(
                            option.label,
                            style: context.typography.body.copyWith(
                              color: option.danger
                                  ? colors.danger
                                  : colors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// حوار إدخال نص واحد، وهو اللي بيملك [TextEditingController] بتاعه.
///
/// الكنترولر ما بيتعملش في الشاشة الأم: الشاشة بتستنى الحوار يقفل، وفي
/// اللحظة دي الحوار لسه بيتحرك برّه وبيقرا الكنترولر — فلو اتعمله dispose
/// فورًا بيطلع «A TextEditingController was used after being disposed».
/// هنا العمر مربوط بعمر الحوار نفسه.
class _PromptDialog extends StatefulWidget {
  const _PromptDialog({
    required this.title,
    this.initial = '',
    this.hint,
    this.label,
    this.prefix,
    this.ltr = false,
    this.maxLines = 1,
    this.maxLength,
    this.confirmLabel = 'حفظ',
  });

  final String title;
  final String initial;
  final String? hint;
  final String? label;
  final String? prefix;

  /// الحقول اللي بتقبل إنجليزي (اسم المستخدم) بتتكتب LTR.
  final bool ltr;
  final int maxLines;
  final int? maxLength;
  final String confirmLabel;

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLines: widget.maxLines,
        maxLength: widget.maxLength,
        textDirection: widget.ltr ? TextDirection.ltr : null,
        textInputAction:
            widget.maxLines == 1 ? TextInputAction.done : TextInputAction.newline,
        onSubmitted: widget.maxLines == 1 ? (_) => _submit() : null,
        decoration: InputDecoration(
          hintText: widget.hint,
          labelText: widget.label,
          prefixText: widget.prefix,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

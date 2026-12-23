import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter/material.dart';
import '../../design/app_motion.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/auth_service.dart';
import '../../data/chat_exit_cleanup.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../data/models/chat_summary.dart';
import '../../theme/app_theme.dart';
import '../settings/settings_widgets.dart';
import '../../theme/design_tokens.dart';
import '../common/user_avatar.dart';
import 'media_gallery_screen.dart';
import '../../design/numerals.dart';

/// نص الخطأ اللي بيتعرض للمستخدم في شاشة معلومات المجموعة.
///
/// السيرفر بيرجّع رسايل إنجليزي قصيرة (admins only، chat is full، …). قبل
/// كده اللي مش متغطي هنا كان بيتعرض بالإنجليزي زي ما هو في تطبيق عربي بحت،
/// والمستخدم ما كانش يفهم إيه اللي منعه. كل رسالة معروفة ليها ترجمة، وأي
/// رسالة جديدة بتفضل زي ما هي بدل ما تختفي.
const String _unknownGroupError =
    'مش قادر أكمّل العملية دي دلوقتي. جرّب تاني بعد شوية.';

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
      // رسالة مش معروفة: المستخدم بيشوف عربي عام، والنص الخام بيروح
      // للوج في وضع التطوير بس — ده اللي بيخلينا نلاقي الرسايل الجديدة
      // ونضيفها فوق، من غير ما حد يقرأ إنجليزي في واجهة عربية.
      if (kDebugMode) {
        debugPrint('[group] رسالة سيرفر غير معروفة: $raw');
      }
      return _unknownGroupError;
    }
  }
  return AuthService.arabicError(error);
}

/// `@user` لازم يترسم زي ما هو من الشمال لليمين. جوه جملة عربية الـ«@»
/// محايد فبيتقفّل آخر الاسم («webtestqa2261@»)؛ العزل (LRI/PDI) حوالين
/// التوكن كله بيخليه «@webtestqa2261» من غير ما نلمس أي عربي حواليه.
String atHandle(String username) => '\u2066@$username\u2069';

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
  /// نسخة المحادثة اللي الشاشة بتعرض منها. بتبدأ باللي اتبعت وقت الفتح
  /// وبعدين بتتحدّث من الريبو، عشان لو الاسم اتغيّر الشاشة ما تفضلش
  /// عارضة الاسم القديم اللي كان متحفوظ في القايمة.
  late ChatSummary _chat = widget.chat;

  late List<ChatMemberInfo> _members = List<ChatMemberInfo>.from(
    _chat.members,
  );
  bool _busy = false;

  /// وصف المجموعة زي ما جاي من السيرفر (null = مفيش).
  String? _description;

  bool get _isAdmin => _chat.isAdmin;

  /// المالك هو الوحيد اللي يقدر يمسّ أدمن تاني (الداتابيز بترفض غير كده:
  /// `only an owner can remove an admin` / `only the owner can do that`).
  bool get _isOwner => _chat.myRole == ChatRole.owner;

  /// سقف أعضاء المجموعة: الدالة بترفض لما العدد يوصل ٥٠ (أنا + ٤٩).
  static const int maxGroupMembers = 50;

  bool get _isFull => _members.length >= maxGroupMembers;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshChat());
    if (_chat.isGroup) unawaited(_loadDescription());
  }

  /// بيقرا المحادثة من نفس المصدر اللي الهيدر بيقرا منه، فالشاشة بتعرض
  /// الاسم الحالي مش نسخة وقت الفتح.
  Future<void> _refreshChat() async {
    try {
      final fresh = await widget.repository.loadChat(_chat.id);
      if (!mounted || fresh == null) return;
      setState(() {
        _chat = fresh;
        _members = List<ChatMemberInfo>.from(fresh.members);
      });
    } catch (_) {
      // الشبكة وقعت: بنكمل بالنسخة اللي معانا بدل شاشة فاضية.
    }
  }

  Future<void> _loadDescription() async {
    try {
      final text = await widget.repository.chatDescription(_chat.id);
      if (mounted) setState(() => _description = text);
    } catch (_) {
      // فشل القراءة مش سبب نمنع الشاشة: الصف بيفضل «مفيش وصف» والأدمن
      // يقدر يكتب واحد جديد.
    }
  }

  /// تعديل الوصف — الأدمن/المالك بس، والسيرفر بيرفض غيرهم.
  Future<void> _editDescription() async {
    final controller = TextEditingController(text: _description ?? '');
    final result = await showAppDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('وصف المجموعة'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 4,
          maxLength: 512,
          decoration: InputDecoration(
            hintText: settingsHintText(
              context,
              'المجموعة دي عن إيه؟ الأعضاء الجداد بيقروا ده الأول.',
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository
          .setChatDescription(chatId: _chat.id, description: result);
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
    final controller = TextEditingController();
    final username = await showAppDialog<String>(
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
    // السقف بيتحقق هنا كمان مش على السيرفر بس: الطلب الفاشل بيدور على
    // المستخدم ويرجع «chat is full» بعد رحلة شبكة كاملة.
    if (_isFull) {
      _toast('المجموعة وصلت الحد الأقصى للأعضاء.');
      return;
    }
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
      final before = _members.length;
      await widget.repository.addMember(chatId: _chat.id, uid: user.id);
      if (!mounted) return;
      // القايمة بتتقرا من السيرفر بدل ما نضيف الصف بإيدينا: الإضافة عند
      // السيرفر `on conflict do nothing`، فلو العضو كان موجود فعلًا (قايمة
      // قديمة عندنا) النداء بينجح من غير ما يضيف حد، وإحنا كنا بنضيف صف
      // وهمي مكرر في الشاشة.
      await _refreshChat();
      if (!mounted) return;
      final added = _members.length > before;
      _toast(added ? 'اتضاف' : 'العضو ده موجود بالفعل');
    } catch (e) {
      _toast(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
            destructiveTextButton(
              dialogContext,
              label: 'شيله',
              onPressed: () => Navigator.of(dialogContext).pop(true),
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
    // ضغطتين ورا بعض (أو «جرّب تاني» في السنيك بار وانت لسه مستني) كانوا
    // بيبعتوا النداء مرتين: الأول بيكمّل وبيصفّر _busy، والتاني بيلاقي
    // الحالة رجعت فبيعدي. الحارس هنا بيسد الباب على الطريقتين.
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (action == 'remove') {
        // سطر تشخيصي: لو مفيش طلب شبكة، اللوج ده هيقول آخر خطوة وصلها.
        debugPrint(
            'memberAction: removeMember ${member.userId} في ${_chat.id}');
        await widget.repository
            .removeMember(chatId: _chat.id, uid: member.userId);
        if (!mounted) return;
        setState(() {
          _members = _members
              .where((m) => m.userId != member.userId)
              .toList(growable: false);
        });
      } else {
        final role = roleFromString(action);
        await widget.repository.setMemberRole(
          chatId: _chat.id,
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
          destructiveTextButton(
            dialogContext,
            label: 'اخرج',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.leaveChat(_chat.id);
      // بعد الخروج مفيش صلاحية قراءة للمحادثة، فالكاش المحلي بتاعها بيتشال
      // والمحادثة بتتشال من كاش القايمة — مش سجل السيرفر.
      await purgeLeftChat(chatId: _chat.id, uid: widget.me.id);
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
    final title = _chat.titleFor(widget.me.id);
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
                  chatId: _chat.id,
                  isGroup: _chat.isGroup,
                  name: title,
                  path: _chat.photoUrl,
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
                  _chat.isGroup
                      ? groupMembersLabel(_members.length)
                      : atHandle(_members
                          .firstWhere(
                            (m) => m.userId != widget.me.id,
                            orElse: () => _members.first,
                          )
                          .username),
                  style: context.texts.bodySmall?.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
              ),
              SizedBox(height: context.spacing.lg),
              if (_chat.isGroup) ...<Widget>[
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
              if (_chat.isGroup) _actions(canLeave: canLeave),
              SizedBox(height: context.spacing.lg),
              _mediaCard(),
              SizedBox(height: context.spacing.lg),
              SettingsSectionLabel('الأعضاء (${Ar.number(_members.length)})'),
              SettingsCard(
                  children: <Widget>[for (final m in _members) _memberTile(m)]),
              SizedBox(height: context.spacing.xl),
            ],
          ),
        ),
      ),
    );
  }

  /// مدخل معرض الوسائط — صور، فيديو، ملفات، روابط، صوت.
  Widget _mediaCard() {
    return SettingsCard(
      children: <Widget>[
        SettingsTile(
          icon: Icons.photo_library_outlined,
          title: 'الوسائط والملفات',
          subtitle: 'صور وفيديو وملفات وروابط ورسايل صوتية',
          onTap: () => Navigator.of(context).push(
            ChatMediaGalleryScreen.route(
              repository: widget.repository,
              chatId: _chat.id,
              chatTitle: _chat.titleFor(widget.me.id),
            ),
          ),
        ),
      ],
    );
  }

  Widget _actions({required bool canLeave}) {
    return SettingsCard(
      children: <Widget>[
        if (_isAdmin)
          SettingsTile(
            icon: Icons.person_add_alt_1,
            title: 'أضف عضو',
            subtitle: _isFull
                ? 'المجموعة وصلت الحد الأقصى ($maxGroupMembers عضو)'
                : 'باسم المستخدم بتاعه',
            onTap: _busy || _isFull ? null : _addMember,
          ),
        if (canLeave)
          SettingsTile(
            icon: Icons.logout_rounded,
            title: 'خروج من المجموعة',
            subtitle: 'هتفضل تقدر ترجع لو حد ضافك',
            iconColor: context.colors.danger,
            titleColor: context.colors.danger,
            showChevron: false,
            onTap: _busy ? null : _leaveGroup,
          ),
      ],
    );
  }

  Widget _memberTile(ChatMemberInfo m) {
    final isMe = m.userId == widget.me.id;
    // المالك مش بيتشال ولا بيتنزّل — القاعدة في الداتابيز بترفض.
    // والأدمن ما يقدرش يمس أدمن تاني ولا يرقّي حد لأدمن: ده للمالك بس.
    // قبل كده القايمة كانت بتتعرض له وكل اختيار بيرجع خطأ من السيرفر.
    // والمنيو نفسه بيتقفل وانت في نص عملية: نفس سبب الحارس في
    // _runMemberCall، بس من ناحية الشكل — الزرار ما يبانش قابل للضغط
    // وانت مستني رد السيرفر.
    final canManage = _isAdmin &&
        !_busy &&
        !isMe &&
        m.role != ChatRole.owner &&
        (_isOwner || m.role != ChatRole.admin);
    return ListTile(
      contentPadding: EdgeInsetsDirectional.only(
        start: context.spacing.lg,
        end: context.spacing.md,
      ),
      leading: UserAvatar(
        uid: m.userId,
        name: _nameOf(m),
        path: m.avatarUrl,
        radius: context.sizes.avatarSm / 2,
      ),
      title: Text(
        _nameOf(m),
        style: context.texts.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: context.colors.textPrimary,
        ),
      ),
      subtitle: Text(
        '${atHandle(m.username)} · ${roleToArabic(m.role)}'
        '${isMe ? ' · انت' : ''}',
        style: context.typography.meta,
      ),
      trailing: canManage
          ? PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: context.colors.textSecondary),
              onSelected: (value) => _memberAction(value, m),
              itemBuilder: (_) => <PopupMenuEntry<String>>[
                if (_isOwner && m.role != ChatRole.admin)
                  PopupMenuItem<String>(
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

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
import '../../theme/tokens.dart';
import '../common/user_avatar.dart';
import 'group_photo.dart';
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

/// أرقام شاشة معلومات المجموعة — كلها من layouts الـAPK.
///
/// - صف العضو: `res/layout/APKTOOL_RENAMED_0x7f0e0a6a.xml` → ارتفاع
///   `68dp` (`0x7f070fc7`)، حشو بداية `16dp` (`0x7f070fc5`) ونهاية `14dp`
///   (`0x7f070950`)، أفاتار `40dp` (`0x7f070fc6`)، الاسم ستايل `0x7f1502e4`
///   (١٧sp عن `0x7f15011c`)، والحالة `0x7f1502e3` (١٤sp).
/// - صف «أضف عضو» و«الخروج»: `add_participant_button` في
///   `0x7f0e0aab.xml` → `68dp`، والأيقونة دايرة `40dp`
///   (`pending_participants_icon` + ستايل `0x7f1502df`).
/// - صف قائمة بأيقونة (`ListItemWithLeftIcon`): `0x7f0e0dc8.xml` → حشو
///   `16dp`، أيقونة `24dp` (`0x7f070948`) بهامش بداية `8dp`
///   (`0x7f070fe2`) ونهاية `24dp` (`0x7f070fe9`)، العنوان ١٧sp، والوصف
///   `15sp` (`0x7f07094c`).
/// - عنوان القسم: ستايل `0x7f15025c` → ١٤sp، والحشو في `0x7f0e0aab`
///   (`participants_title`) → أعلى `16dp` وأسفل `12dp`.
/// - الكارت: `InfoCard` ستايل `0x7f1502b0` → حشو رأسي `4dp`
///   (`0x7f070874`).
abstract final class GroupInfoMetrics {
  static const double rowHeight = 68;
  static const double rowStartPadding = Space.u16;
  static const double rowEndPadding = Space.u14;
  static const double avatar = Space.u40;
  static const double iconCircle = Space.u40;
  static const double icon = Sizes.iconLg;
  static const double iconStartGap = Space.u8;
  static const double iconEndGap = Space.u24;
  static const double nameSize = 17;
  static const double secondarySize = 14;
  static const double descriptionSize = 15;
  static const double sectionTitleSize = 14;
  static const double sectionTop = Space.u16;
  static const double sectionBottom = Space.u12;
  static const double cardVerticalPadding = Space.u4;
}

/// صف معلومات المجموعة: أيقونة في دايرة 40، عنوان 17sp، شرح 14sp.
class GroupRow extends StatelessWidget {
  const GroupRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.color,
    this.showChevron = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? color;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final subtitleText = subtitle;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: GroupInfoMetrics.rowHeight),
        child: Padding(
          padding: const EdgeInsetsDirectional.only(
            start: GroupInfoMetrics.rowStartPadding,
            end: GroupInfoMetrics.rowEndPadding,
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: GroupInfoMetrics.iconCircle,
                height: GroupInfoMetrics.iconCircle,
                decoration: BoxDecoration(
                  color: color?.withValues(alpha: Opacities.a12) ??
                      context.colors.selectedRowBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: GroupInfoMetrics.icon,
                  color: color ?? context.colors.textSecondary,
                ),
              ),
              const SizedBox(width: Space.u16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.listTitle.copyWith(
                        fontSize: GroupInfoMetrics.nameSize,
                        color: color ?? context.colors.textPrimary,
                      ),
                    ),
                    if (subtitleText != null)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.u2),
                        child: Text(
                          subtitleText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.typography.subtitle.copyWith(
                            fontSize: GroupInfoMetrics.secondarySize,
                            color: context.colors.textSecondary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (showChevron)
                Icon(
                  Icons.chevron_right,
                  size: GroupInfoMetrics.icon,
                  color: context.colors.textSecondary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// كارت قسم في شاشة المعلومات: فواصل شعرية بعرض الكارت، وحشو رأسي 4dp.
class GroupCard extends StatelessWidget {
  const GroupCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(Divider(
          height: Sizes.hairlineDivider,
          thickness: Sizes.hairlineDivider,
          color: context.colors.border,
        ));
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: Space.u16,
        vertical: GroupInfoMetrics.cardVerticalPadding,
      ),
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: context.colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.r16),
          side: BorderSide(color: context.colors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: rows),
      ),
    );
  }
}

/// عنوان قسم: 14sp، وحشو 16/12 زي `participants_title` في الـAPK.
class GroupSectionLabel extends StatelessWidget {
  const GroupSectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: GroupInfoMetrics.rowStartPadding,
        end: GroupInfoMetrics.rowEndPadding,
        top: GroupInfoMetrics.sectionTop,
        bottom: GroupInfoMetrics.sectionBottom,
      ),
      child: Text(
        text,
        style: context.typography.sectionHeader.copyWith(
          fontSize: GroupInfoMetrics.sectionTitleSize,
          color: context.colors.textSecondary,
        ),
      ),
    );
  }
}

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
                child: _photoHeader(title),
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
              if (_chat.isGroup)
                GroupCard(children: <Widget>[
                  GroupRow(
                    icon: Icons.notes_rounded,
                    title: 'وصف المجموعة',
                    subtitle: _description ??
                        (_isAdmin
                            ? 'مفيش وصف — ضيف سطر يعرّف المجموعة'
                            : 'مفيش وصف للمجموعة دي'),
                    // العضو العادي بيقرا الوصف (زي واتساب)، والأدمن بيعدّله.
                    // ولو مفيش وصف خالص، الصف بيتعرض للعضو من غير سهم ومن
                    // غير ضغطة: السهم اللي مش بيعمل حاجة كان أسوأ من مفيش سهم.
                    onTap: _isAdmin
                        ? (_busy ? null : _editDescription)
                        : (_hasDescription && !_busy ? _readDescription : null),
                    showChevron: _isAdmin || _hasDescription,
                  ),
                ]),
              if (_chat.isGroup) _actions(canLeave: canLeave),
              _mediaCard(),
              if (_chat.isGroup)
                GroupSectionLabel('الأعضاء (${Ar.number(_members.length)})'),
              GroupCard(
                  children: <Widget>[
                    for (final m in _members)
                      GroupMemberRow(
                        member: m,
                        isMe: m.userId == widget.me.id,
                        canManage: _canManage(m),
                        canPromote: _isOwner,
                        onAction: (action) => _memberAction(action, m),
                      ),
                  ]),
              SizedBox(height: context.spacing.xl),
            ],
          ),
        ),
      ),
    );
  }

  /// مدخل معرض الوسائط — صور، فيديو، ملفات، روابط، صوت.
  Widget _mediaCard() {
    return GroupCard(
      children: <Widget>[
        GroupRow(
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
    return GroupCard(
      children: <Widget>[
        if (_isAdmin)
          GroupRow(
            icon: Icons.person_add_alt_1,
            title: 'أضف عضو',
            subtitle: _isFull
                ? 'المجموعة وصلت الحد الأقصى ($maxGroupMembers عضو)'
                : 'باسم المستخدم بتاعه',
            onTap: _busy || _isFull ? null : _addMember,
          ),
        // المالك الوحيد: الصف بيتعرض معطّل وبيشرح السبب. كان بيختفي
        // خالص، والمستخدم ما كانش يعرف ليه مفيش خروج ولا إيه اللي ناقص.
        GroupRow(
          icon: Icons.logout_rounded,
          title: 'خروج من المجموعة',
          subtitle: canLeave
              ? 'هتفضل تقدر ترجع لو حد ضافك'
              : 'انت الأدمن الوحيد — عيّن أدمن تاني الأول',
          color: canLeave ? context.colors.danger : context.colors.textDisabled,
          showChevron: false,
          onTap: canLeave && !_busy ? _leaveGroup : null,
        ),
      ],
    );
  }

  /// فيه وصف فعلي؟ (null و'' الاتنين = مفيش).
  bool get _hasDescription => (_description ?? '').trim().isNotEmpty;

  /// قراءة الوصف للعضو العادي: شيت قراءة بس، مفيش أي وسيلة تعديل.
  Future<void> _readDescription() async {
    final text = _description;
    if (text == null || text.trim().isEmpty) return;
    await showAppDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('وصف المجموعة'),
        content: SingleChildScrollView(child: Text(text)),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
  }

  /// صورة المجموعة + كاميرا. الصورة كانت بتتعرض من غير أي وسيلة
  /// لتغييرها، مع إن الرفع والحفظ موجودين أصلًا في `chats.photo_url`.
  Widget _photoHeader(String title) {
    final canEdit = _chat.isGroup && _isAdmin && !_busy;
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        UserAvatar(
          uid: null,
          chatId: _chat.id,
          isGroup: _chat.isGroup,
          name: title,
          path: _chat.photoUrl,
          radius: context.sizes.avatarLg / 2,
          onTap: canEdit ? _changePhoto : null,
        ),
        if (canEdit)
          PositionedDirectional(
            bottom: -Space.u2,
            end: -Space.u2,
            child: Material(
              color: context.colors.primary,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _changePhoto,
                child: Padding(
                  padding: const EdgeInsets.all(Space.u6),
                  child: Icon(
                    Icons.photo_camera,
                    size: Sizes.iconXs,
                    color: context.colors.onPrimary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _changePhoto() async {
    if (_busy) return;
    final bytes = await GroupPhoto.pick(context);
    if (bytes == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final path = await GroupPhoto.upload(
        repository: widget.repository,
        chatId: _chat.id,
        uid: widget.me.id,
        jpeg: bytes,
      );
      if (!mounted) return;
      setState(() => _chat = _chat.copyWith(photoUrl: path));
      _toast('اتغيرت');
    } catch (e) {
      _toast(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// مين يقدر يتصرف في مين: المالك مش بيتشال ولا بيتنزّل، والأدمن ما
  /// يقدرش يمس أدمن تاني ولا يرقّي حد — دي قواعد الداتابيز نفسها، والشاشة
  /// ما تعرضش اختيار السيرفر هيرفضه. والمنيو بيتقفل وانت في نص عملية.
  bool _canManage(ChatMemberInfo m) =>
      _isAdmin &&
      !_busy &&
      m.userId != widget.me.id &&
      m.role != ChatRole.owner &&
      (_isOwner || m.role != ChatRole.admin);

}

/// صف عضو في شاشة معلومات المجموعة — الأرقام من `0x7f0e0a6a.xml`.
class GroupMemberRow extends StatelessWidget {
  const GroupMemberRow({
    super.key,
    required this.member,
    required this.isMe,
    required this.canManage,
    required this.canPromote,
    required this.onAction,
  });

  final ChatMemberInfo member;
  final bool isMe;
  final bool canManage;

  /// الترقية لأدمن للمالك بس — الأدمن ما يقدرش يعمل أدمن تاني.
  final bool canPromote;
  final ValueChanged<String> onAction;

  String get _name =>
      member.displayName.isEmpty ? member.username : member.displayName;

  @override
  Widget build(BuildContext context) {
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
              name: _name,
              path: member.avatarUrl,
              radius: GroupInfoMetrics.avatar / 2,
            ),
            const SizedBox(width: Space.u16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    _name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.typography.listTitle.copyWith(
                      fontSize: GroupInfoMetrics.nameSize,
                      color: context.colors.textPrimary,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: Space.u2),
                    child: Text(
                      '${atHandle(member.username)} · '
                      '${roleToArabic(member.role)}${isMe ? ' · انت' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.subtitle.copyWith(
                        fontSize: GroupInfoMetrics.secondarySize,
                        color: context.colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (canManage) ...<Widget>[
              const SizedBox(width: Space.u4),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert, color: context.colors.textSecondary),
                onSelected: onAction,
                itemBuilder: (_) => <PopupMenuEntry<String>>[
                  if (canPromote && member.role != ChatRole.admin)
                    const PopupMenuItem<String>(
                      value: 'admin',
                      child: Text('خليه أدمن'),
                    ),
                  if (member.role != ChatRole.member)
                    const PopupMenuItem<String>(
                      value: 'member',
                      child: Text('خليه عضو'),
                    ),
                  if (member.role != ChatRole.reader)
                    const PopupMenuItem<String>(
                      value: 'reader',
                      child: Text('خليه قارئ (يقرأ بس)'),
                    ),
                  const PopupMenuItem<String>(
                    value: 'remove',
                    child: Text('شيله من المجموعة'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

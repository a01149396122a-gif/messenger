import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter/material.dart';
import '../../design/app_motion.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/chat_list_cache.dart';
import '../../data/auth_service.dart';
import 'cached_media_image.dart';
import '../../data/chat_exit_cleanup.dart';
import '../../data/chat_repository.dart';
import '../../data/app_lock_service.dart';
import '../../data/chat_lock_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/crash_reporting.dart';
import '../../data/offline_error.dart';
import '../../data/saved_chat.dart';
import '../../data/user_realtime.dart';
import 'member_action_verification.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/chat_summary.dart';
import '../../domain/models/message.dart';
import '../../theme/app_theme.dart';
import '../settings/settings_widgets.dart';
import '../../theme/tokens.dart';
import '../common/user_avatar.dart';
import '../../design/widgets/app_menu.dart';
import '../../design/widgets/handle_meta_row.dart';
import '../../design/widgets/avatar_edit_badge.dart';
import 'group_name_screen.dart';
import 'group_invite_sheet.dart';
import 'manage_members_screen.dart';
import 'member_changes_screen.dart';
import 'group_photo.dart';
import 'new_group_screen.dart';
import '../report/report_screen.dart';
import 'search_messages_sheet.dart';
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

/// رسالة المشرف الوحيد. ثابتة عشان التست يتحقق على نفس النص بالحرف.
const String soleAdminMessage = 'انت المشرف الوحيد. عيّن مشرف تاني الأول.';

/// السيرفر رجّع من غير خطأ، بس الحالة ما اتغيّرتش.
///
/// ده اللي بيحصل لما `remove_chat_member` / `set_member_role` يتنادوا على
/// عضو اتشال من جهاز تاني، أو على دور مبقاش ليك صلاحية تغييره: الـRPC
/// مابيرميش استثناء. من غير الفحص ده الشاشة كانت بتقول «تم» لعملية
/// السيرفر رفضها — أخطر شكل: المستخدم بيفتكر إنه عمل حاجة وهي ما حصلتش.
class MemberActionNotApplied implements Exception {
  const MemberActionNotApplied();
  @override
  String toString() => 'MemberActionNotApplied';
}

/// النص اللي المستخدم بيشوفه لما العملية ما تتغيّرش على السيرفر.
const String memberActionNotAppliedMessage =
    'السيرفر ما نفّذش العملية — القايمة اتحدّثت. جرّب تاني.';

String groupActionErrorText(Object error) {
  if (error is MemberActionNotApplied) return memberActionNotAppliedMessage;
  if (error is PostgrestException) {
    final raw = error.message.trim();
    if (raw.isNotEmpty) {
      final lower = raw.toLowerCase();
      if (lower.contains('groups only')) return 'ده مش جروب.';
      if (lower.contains('admins only')) return 'المشرفين بس اللي يقدروا يعملوا ده.';
      if (lower.contains('cannot remove an owner')) {
        return 'مينفعش تشيل مالك المجموعة.';
      }
      if (lower.contains('cannot change an owner')) {
        return 'دور مالك المجموعة ما بيتغيّرش.';
      }
      if (lower.contains('only an owner can remove an admin')) {
        return 'المالك بس اللي يشيل مشرف.';
      }
      if (lower.contains('only the owner can do that')) {
        return 'المالك بس اللي يقدر يعمل ده.';
      }
      // `leave_chat`: السيرفر بيرمي نصوص عربية بالحرف (المطابقة على النص
      // نفسه، مش على ترجمة ليها). بنعرض نصه زي ما هو — أي صياغة من عندنا
      // بتفتح باب للاختلاف مع السيرفر، والنص ده مفهوم أصلًا.
      if (raw.contains('انت مش عضو في المجموعة') ||
          raw.contains('لازم تحدد مين يبقى مالك المجموعة') ||
          raw.contains('العضو اللي اخترته مش في المجموعة') ||
          raw.contains('ما ينفعش تحوّل الملكية لنفسك') ||
          raw.contains('انت آخر عضو في المجموعة') ||
          raw.contains('الأعضاء العاديين ما يقدروش يحددوا مالك')) {
        return raw;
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
///   (`0x7f070950`)، أفاتار `48dp` (مرجع أندرويد:
///   `docs/wa-reference/group-info/README.md` §٢ «تاب الأعضاء»، فريم
///   `f118` — «صف العضو: أفاتار 48»؛ الـ`40dp` القديم كان من APK
///   2.26.49.1)، الاسم ستايل `0x7f1502e4` (١٧sp عن `0x7f15011c`)،
///   والحالة `0x7f1502e3` (١٤sp).
/// - صف «ضيف عضو» و«الخروج»: `add_participant_button` في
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
/// شارة «مشرف مجموعة» — مقاسة من فريم `g_118` على 360dp:
/// ٦٥×١٥dp، نص ١١sp، خلفية خضرا غامقة (≈#143B29) ونص أخضر فاتح.
class GroupAdminBadge extends StatelessWidget {
  const GroupAdminBadge({super.key, required this.role});

  final ChatRole role;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey<String>('group_admin_badge'),
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: GroupInfoMetrics.badgeHorizontalPadding,
        vertical: GroupInfoMetrics.badgeVerticalPadding,
      ),
      decoration: BoxDecoration(
        color: context.colors.primary.withValues(alpha: Opacities.a16),
        borderRadius: BorderRadius.circular(Radii.r4),
      ),
      child: Text(
        role == ChatRole.owner ? 'مالك المجموعة' : 'مشرف مجموعة',
        style: context.typography.caption.copyWith(
          fontSize: GroupInfoMetrics.badgeTextSize,
          fontWeight: FontWeight.w600,
          color: context.colors.primary,
        ),
      ),
    );
  }
}

abstract final class GroupInfoMetrics {
  static const double rowHeight = 68;
  static const double rowStartPadding = Space.u16;
  static const double rowEndPadding = Space.u14;
  /// أفاتار صف «إدارة الأعضاء» و«تغييرات الأعضاء» — 40dp.
  static const double avatar = Space.u40;

  /// أفاتار صف العضو في تاب «الأعضاء» — 48dp.
  ///
  /// المصدر: `docs/wa-reference/group-info/README.md` سطر ٢١، قسم ٢ «تاب
  /// الأعضاء»، فريم `f118` — «صف العضو: أفاتار 48». الـ40 القديم كان من
  /// APK 2.26.49.1. الهيدر (86) ليه ثابته في `GroupTabsMetrics` ومش هنا.
  static const double memberAvatar = Space.u48;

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

  /// شارة «مشرف مجموعة» (فريم `g_118`).
  static const double badgeTextSize = 11;
  static const double badgeHorizontalPadding = Space.u6;
  static const double badgeVerticalPadding = Space.u2;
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
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? color;
  final bool showChevron;

  /// بديل الشيفرون: مفتاح تشغيل/إيقاف في الصف اللي بيغيّر قيمة.
  final Widget? trailing;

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
              if (trailing != null)
                trailing!
              else if (showChevron)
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
/// على الهيدر نفسه مكانش بيعمل حاجة — فمستخدم عادي ما كانش يلاقي «ضيف عضو»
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

  /// «الرسائل المحفوظة» جروب بعضو واحد تقنيًا (شوف saved_chat.dart)، بس مش
  /// مجموعة بالنسبة للمستخدم: «مغادرة المجموعة» و«إبلاغ عن المجموعة»
  /// و«إدارة الأعضاء» وتغييرات الأعضاء مالهاش معنى في محادثة مع نفسك.
  /// الحذف لسه متاح — هو اللي بيمسح المحفوظات.
  bool get _saved => SavedChat.isSaved(_chat, widget.me.id);

  late List<ChatMemberInfo> _members = List<ChatMemberInfo>.from(
    _chat.members,
  );
  bool _busy = false;

  /// إشارة تغيير المحادثة من الـrealtime (نفس المصدر اللي الشات والقايمة
  /// بيسمعوا منه). الشاشة كانت بتقرا مرة واحدة عند الفتح، فكل حاجة
  /// بتتغيّر من برّاها كانت بتفضل بايتة لحد ما تخرج وتدخل تاني.
  StreamSubscription<Map<String, dynamic>>? _chatChangeSub;

  /// خطأ إجراء إداري — بانر مؤقت **جوه الشاشة**.
  ///
  /// قبل كده كان SnackBar على `ScaffoldMessenger.of(context)`، وده مسنجر
  /// التطبيق كله: الرسالة كانت بتفضل معروضة بعد الخروج، فوق الشات وفوق
  /// قايمة المحادثات، ٨ ثواني ومعاها زر «جرّب تاني».
  String? _actionError;
  VoidCallback? _actionErrorRetry;
  Timer? _actionErrorTimer;
  static const Duration _actionErrorLifetime = Duration(seconds: 6);

  /// قفل الدردشة وإمكانية رؤية الوسائط — كانوا في شاشة «معلومات المحادثة»
  /// التانية بس، فلما المجموعة بقى ليها شاشة واحدة كانوا بيضيعوا.
  bool _locked = false;
  bool _mediaVisible = true;
  static const String _mediaVisibleKey = 'chat_media_visible_v1';

  /// بحث محلي في الأعضاء (تاب الأعضاء).
  bool _searching = false;
  String _memberQuery = '';
  final TextEditingController _memberSearch = TextEditingController();
  /// كنترولر حوار تعديل الوصف. الشاشة بتملكه مش الحوار: لو الحوار
  /// شاله بعد `pop`، لسه بيتبني فريمات أنيميشن الخروج وبيرمي
  /// «TextEditingController was used after being disposed».
  final TextEditingController _descriptionEdit = TextEditingController();
  /// نفس السبب لحوار «ضيف عضو».
  final TextEditingController _memberAdd = TextEditingController();

  /// أعلام المحادثة الشخصية (الكتم/التثبيت) — الكتم مش على `ChatSummary`
  /// نفسه، جاي من `loadChatFlags`.
  ChatFlags _flags = const ChatFlags();

  /// مدة اختفاء الرسايل زي ما هي على المحادثة دلوقتي.
  late int _disappearing = _chat.disappearingSeconds;

  /// مصغرات تاب الوسائط: أول صفحة من معرض الصور + العدد الكلي.
  List<ChatMessage> _mediaItems = const <ChatMessage>[];
  int _mediaTotal = 0;
  bool _mediaLoading = true;

  /// تسليم الملكية متاح على السيرفر؟ (patch_144) — المالك بس بيسأل.
  bool _canTransferOwnership = false;

  /// حذف المجموعة متاح على السيرفر؟ (patch_145) — المالك بس بيسأل.
  bool _canDeleteChat = false;

  /// رابط الدعوة (patch_142): حالته من السيرفر. `null` = لسه ما اتسألناش،
  /// و`available = false` = الترحيل ما اتطبّقش فالبند مابيتعرضش.
  ChatInviteState? _invite;

  /// وصف المجموعة زي ما جاي من السيرفر (null = مفيش).
  String? _description;

  /// هل ميزة الوصف موجودة على السيرفر؟ (`patch_106`)
  ///
  /// `null` = لسه ما اتسألناش أو مش عارفين: بنعرض اللينك زي الأول.
  /// `false` = العمود مش موجود، فالصف مابيتعرضش خالص — بدل زرار بيفشل
  /// ويسكت. بيرجع يتعرض لوحده أول ما الباتش يتطبق.
  bool? _descriptionAvailable;

  bool get _isAdmin => _chat.isAdmin;

  /// المالك هو الوحيد اللي يقدر يمسّ أدمن تاني (الداتابيز بترفض غير كده:
  /// `only an owner can remove an admin` / `only the owner can do that`).
  bool get _isOwner => _chat.myRole == ChatRole.owner;

  /// المشرف الوحيد: أنا مشرف ومفيش مشرف تاني معايا.
  ///
  /// لو نزّلت نفسي أو خرجت، المجموعة تفضل بلا مشرف خالص — ومحدش يقدر
  /// يرقّي حد تاني بعد كده. واتساب بتمنع الحركة دي وبتقول السبب، فبنمنعها
  /// هنا **قبل** أي نداء للسيرفر بدل ما المستخدم يستنى ثم ياخد خطأ.
  ///
  /// «مشرف» و«مالك» الاتنين بيقدروا يديروا المجموعة، فوجود مالك كافي:
  /// لو فيه مالك، خروج المشرف ما بيسيبش المجموعة بلا إدارة.
  ///
  /// `_members.isEmpty` معناها القائمة لسه ما اتحمّلتش: مش بنمنع غلط.
  bool get _isSoleAdmin {
    if (_chat.myRole != ChatRole.admin) return false;
    if (_members.isEmpty) return false;
    return !_members.any((m) =>
        (m.role == ChatRole.admin || m.role == ChatRole.owner) &&
        m.userId != widget.me.id);
  }

  /// سقف أعضاء المجموعة: الدالة بترفض لما العدد يوصل ٥٠ (أنا + ٤٩).
  static const int maxGroupMembers = 50;

  bool get _isFull => _members.length >= maxGroupMembers;

  @override
  void dispose() {
    unawaited(_chatChangeSub?.cancel());
    _chatChangeSub = null;
    _actionErrorTimer?.cancel();
    _actionErrorTimer = null;
    _memberSearch.dispose();
    _descriptionEdit.dispose();
    _memberAdd.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_refreshChat());
    // الشاشة كانت بتقرا المحادثة مرة واحدة عند الفتح: الوصف والأعضاء
    // والأدوار والعدد كلهم بيفضلوا على القديم لحد ما تخرج وتدخل تاني —
    // الصورة بس كانت بتتحدّث لأن ليها مسار لوحدها.
    _chatChangeSub = UserRealtime.instance.chatChanges.listen((event) {
      final Object? id = event['chat_id'];
      if (id is! String || id != _chat.id) return;
      unawaited(_refreshChat());
      if (_chat.isGroup && !_saved) unawaited(_loadDescription());
    });
    unawaited(_loadFlags());
    // المحفوظات مش مجموعة: الوصف ورابط الدعوة وتسليم الملكية والحذف
    // الجماعي مالهمش وجود فيها، فمفيش أي نداء سيرفر ليهم على الشاشة دي.
    if (_chat.isGroup && !_saved) unawaited(_loadDescription());
    if (_chat.isGroup && !_saved) unawaited(_loadDescriptionSupport());
    if (_chat.isGroup && !_saved && _isAdmin) unawaited(_loadInviteState());
    if (_chat.isGroup && !_saved && _isOwner) {
      unawaited(_loadTransferAvailability());
    }
    if (_chat.isGroup && !_saved && _isOwner) unawaited(_loadDeleteAvailability());
    unawaited(_loadMediaPreview());
    unawaited(_loadLocalSettings());
  }

  /// قفل الدردشة ورؤية الوسائط من مخازنهم المحلية.
  Future<void> _loadLocalSettings() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await ChatLockStore.instance.load();
      if (!mounted) return;
      setState(() {
        _locked = ChatLockStore.instance.contains(_chat.id);
        _mediaVisible = prefs.getBool(_mediaVisibleKey) ?? true;
      });
    } catch (_) {
      // مفيش تخزين (اختبار/منصة غريبة): القيم الافتراضية هي اللي بتتعرض.
    }
  }

  Future<void> _setLocalBool(String key, bool value) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {
      // الحفظ فشل: الشاشة اتغيّرت بالفعل، والسطر ده بيمنع انهيارها.
    }
  }

  void _explain(String title, String body) {
    showAppDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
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
        // مدة الاختفاء بتتغير من غيرنا: التريجر بيحطّ الافتراضي وقت
        // الإنشاء (`patch_132`)، وأي عضو تاني ممكن يغيّرها. الشاشة كانت
        // بتاخد قيمة وقت الفتح بس، فمجموعة لسه اتعملت كانت بتفضل
        // «مقفولة» على الشاشة وهي شغالة بـ٧ أيام على السيرفر.
        // ما بنلمسش القيمة واحنا بنحفظ اختيار المستخدم (`_busy`).
        if (!_busy) _disappearing = fresh.disappearingSeconds;
      });
    } catch (error, stack) {
      // الشبكة وقعت: بنكمل بالنسخة اللي معانا بدل شاشة فاضية. أي فشل
      // تاني بيتسجل بتصنيف بدل ما يبان كأن الشاشة «مافيش فيها حاجة».
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'groupInfo.refreshChat');
      }
    }
  }

  Future<void> _loadFlags() async {
    try {
      final flags = await widget.repository.loadChatFlags();
      if (!mounted) return;
      setState(() => _flags = flags[_chat.id] ?? const ChatFlags());
    } catch (error, stack) {
      // فشل القراءة مش سبب نمنع الشاشة: الصف بيفضل «مفعّلة».
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'groupInfo.loadFlags');
      }
    }
  }

  /// بيسأل السيرفر إذا كانت دالة حذف المجموعة موجودة (patch_145).
  Future<void> _loadDeleteAvailability() async {
    bool ok;
    try {
      ok = await widget.repository.chatCanDelete(_chat.id);
    } catch (error, stack) {
      ok = false;
      // «مش متاح» نتيجة متوقعة (الدالة لسه ما اترفعتش)، بس خطأ تاني
      // (صلاحيات/برمجة) لازم يبان.
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'groupInfo.canDelete');
      }
    }
    if (!mounted) return;
    setState(() => _canDeleteChat = ok);
  }

  /// بيسأل السيرفر إذا كانت دالة تسليم الملكية موجودة (patch_144). أي
  /// فشل أو «مش مالك» = البند مايظهرش.
  Future<void> _loadTransferAvailability() async {
    bool ok;
    try {
      ok = await widget.repository.chatCanTransferOwnership(_chat.id);
    } catch (error, stack) {
      ok = false;
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'groupInfo.canTransfer');
      }
    }
    if (!mounted) return;
    setState(() => _canTransferOwnership = ok);
  }

  /// بيقرا وجود ميزة رابط الدعوة + الكود الحيّ. أي فشل = «مش متاح»
  /// (البند بيختفي) بدل بند بيفتح على خطأ.
  Future<void> _loadInviteState() async {
    ChatInviteState state;
    try {
      state = await widget.repository.chatInviteState(_chat.id);
    } catch (error, stack) {
      state = ChatInviteState.unavailable;
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'groupInfo.inviteState');
      }
    }
    if (!mounted) return;
    setState(() => _invite = state);
  }

  Future<void> _loadDescription() async {
    try {
      final text = await widget.repository.chatDescription(_chat.id);
      if (mounted) setState(() => _description = text);
    } catch (error, stack) {
      // فشل القراءة مش سبب نمنع الشاشة: الصف بيفضل «مفيش وصف» والأدمن
      // يقدر يكتب واحد جديد.
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'groupInfo.description');
      }
    }
  }

  /// هل ميزة الوصف موجودة على السيرفر؟ (`patch_106`)
  ///
  /// بنسأل مرة واحدة عند فتح الشاشة، وبنفس نمط `_loadInviteState`: سؤال
  /// وجود مش سؤال صلاحية، والفشل ما بيمنعش الشاشة — بيفضل «مش عارفين».
  Future<void> _loadDescriptionSupport() async {
    try {
      final supported = await widget.repository.chatDescriptionSupported();
      if (!mounted || supported == null) return;
      setState(() => _descriptionAvailable = supported);
    } catch (error, stack) {
      if (!isOfflineError(error)) {
        CrashReporting.record(
          error,
          stack,
          reason: 'groupInfo.descriptionSupport',
        );
      }
    }
  }

  /// تعديل الوصف — الأدمن/المالك بس، والسيرفر بيرفض غيرهم.
  Future<void> _editDescription() async {
    _descriptionEdit.text = _description ?? '';
    final result = await showAppDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('وصف المجموعة'),
        content: TextField(
          controller: _descriptionEdit,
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
            onPressed: () => Navigator.of(dialogContext)
                .pop(_descriptionEdit.text.trim()),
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

  void _showActionError(String text, {VoidCallback? onRetry}) {
    if (!mounted) return;
    _actionErrorTimer?.cancel();
    setState(() {
      _actionError = text;
      _actionErrorRetry = onRetry;
    });
    _actionErrorTimer = Timer(_actionErrorLifetime, () {
      if (!mounted) return;
      setState(() {
        _actionError = null;
        _actionErrorRetry = null;
      });
    });
  }

  void _clearActionError() {
    _actionErrorTimer?.cancel();
    _actionErrorTimer = null;
    if (_actionError == null) return;
    setState(() {
      _actionError = null;
      _actionErrorRetry = null;
    });
  }

  String _nameOf(ChatMemberInfo m) =>
      m.displayName.isEmpty ? m.username : m.displayName;

  Future<void> _addMember() async {
    _memberAdd.clear();
    final username = await showAppDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ضيف عضو'),
        content: TextField(
          controller: _memberAdd,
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
                .pop(_memberAdd.text.trim().toLowerCase()),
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

  /// حذف المجموعة للجميع: تأكيد صريح، وبعد النجاح الشاشة بتقفل ومعاها
  /// المحادثة (نفس مسار «مغادرة» — pop بـtrue).
  Future<void> _deleteGroup() async {
    if (_busy) return;
    // المحفوظات مش «مجموعة»: هي رسايل حفظها المستخدم لنفسه، والحذف هنا
    // معناه إنها تتشال خالص. الحوار لازم يقول ده بدل «تحذف المجموعة؟»
    // اللي بتوحي إن حد تاني في الصورة. الحذف نفسه متاح زي ما هو.
    final bool saved = SavedChat.isSaved(_chat, widget.me.id);
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(saved ? 'تحذف الرسايل المحفوظة؟' : 'تحذف المجموعة؟'),
        content: Text(saved
            ? 'كل الرسايل اللي حفظتها لنفسك هتتشال ومش هترجع تاني. '
                'مفيش رجوع في الخطوة دي.'
            : 'المجموعة هتتشال من عند كل الأعضاء والرسايل '
                'مش هتفتح تاني. مفيش رجوع في الخطوة دي.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'احذفها',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.repository.deleteChat(_chat.id);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(_errorText(error));
    }
  }

  Future<void> _memberAction(String action, ChatMemberInfo member) async {
    // المشرف الوحيد بينزّل نفسه: المجموعة تبقى بلا مشرف. واتساب بتمنعها
    // وبتقول السبب، فبنمنعها قبل أي نداء للسيرفر.
    if (member.userId == widget.me.id && _isSoleAdmin) {
      _toast(soleAdminMessage);
      return;
    }
    if (action == 'transfer') {
      final sure = await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('تسلّم الملكية لـ ${_nameOf(member)}؟'),
          content: const Text('هيبقى هو مالك المجموعة وانت تبقى مشرف. '
              'ما ينفعش ترجع مالك تاني غير لو هو سلّمها لك.'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('إلغاء'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('سلّمها'),
            ),
          ],
        ),
      );
      if (sure != true || !mounted) return;
      await _transferOwnership(member);
      return;
    }
    if (action == 'remove') {
      final sure = await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('تشيل ${_nameOf(member)}؟'),
          content: const Text('هيخرج من المجموعة ومش هيشوف الرسايل الجديدة.'),
          actions: [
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
      if (sure != true) {
        debugPrint('memberAction($action): اتلغى من الديالوج');
        return;
      }
    }
    // النداء نفسه في دالة مستقلة عشان أي فشل يوصل للمستخدم بنص السيرفر
    // ومعاه «جرّب تاني»، ومفيش حالة صامتة.
    await _runMemberCall(action, member);
  }

  /// بيثبّت الأعضاء الحاليين في كاش القايمة بعد أي تغيير دور/مالك/إزالة.
  ///
  /// من غيره الكاش بيفضل بأدوار قديمة، والشاشة بتفتح بيه قبل ما السيرفر
  /// يرد — فتظهر نسختين متضادتين (مالك قديم + مالك جديد).
  Future<void> _cacheMembers() async {
    await ChatListCache.instance
        .upsert(widget.me.id, _chat.copyWith(members: _members));
  }

  /// تسليم الملكية: النداء للسيرفر ثم إعادة قراءة المحادثة عشان الأدوار
  /// تتحدّث من المصدر (أنا بقيت أدمن، وهو بقى المالك).
  Future<void> _transferOwnership(ChatMemberInfo member) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.repository.transferChatOwnership(
        chatId: _chat.id,
        uid: member.userId,
      );
      if (!mounted) return;
      await _refreshChat();
      if (!mounted) return;
      unawaited(_cacheMembers());
      _toast('اتسلّمت الملكية لـ ${_nameOf(member)}');
    } catch (error) {
      _toast(_errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runMemberCall(String action, ChatMemberInfo member) async {
    if (!mounted) return;
    // ضغطتين ورا بعض (أو «جرّب تاني» في السنيك بار وانت لسه مستني) كانوا
    // بيبعتوا النداء مرتين: الأول بيكمّل وبيصفّر _busy، والتاني بيلاقي
    // الحالة رجعت فبيعدي. الحارس هنا بيسد الباب على الطريقتين.
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final ChatRole? newRole =
          action == 'remove' ? null : roleFromString(action);
      if (action == 'remove') {
        // سطر تشخيصي: لو مفيش طلب شبكة، اللوج ده هيقول آخر خطوة وصلها.
        debugPrint(
            'memberAction: removeMember ${member.userId} في ${_chat.id}');
        await widget.repository
            .removeMember(chatId: _chat.id, uid: member.userId);
      } else {
        await widget.repository.setMemberRole(
          chatId: _chat.id,
          uid: member.userId,
          role: newRole!,
        );
      }
      if (!mounted) return;
      // **قراءة بعد التنفيذ**: الـRPC بيرجع من غير خطأ حتى لو مفيش صف
      // اتغيّر (العضو اتشال من جهاز تاني، أو الدور بقى مش من صلاحيتك).
      // القايمة اللي على الشاشة بايتة، فالشاشة كانت بتقول «تم» والنتيجة
      // على السيرفر حاجة تانية خالص.
      final ChatSummary? after = await widget.repository.loadChat(_chat.id);
      if (!mounted) return;
      if (after != null) {
        setState(() {
          _chat = after;
          _members = List<ChatMemberInfo>.from(after.members);
        });
      }
      final bool applied = after != null &&
          memberActionApplied(
            action: action,
            userId: member.userId,
            members: after.members,
            newRole: newRole,
          );
      if (!applied) throw const MemberActionNotApplied();
      // مش بنستنى الكتابة على الديسك: تحديث الكاش مش جزء من العملية،
      // والمستخدم مش لازم يستنى الـisolate عشان يشوف «تم».
      unawaited(_cacheMembers());
      _clearActionError();
      _toast('تم');
    } catch (e) {
      debugPrint('memberAction($action) فشل: $e');
      if (!mounted) return;
      _showActionError(
        _errorText(e),
        onRetry: () => _runMemberCall(action, member),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// بيختار المالك مين ياخد الملكية. مفيش اختيار افتراضي: أول أدمن كان
  /// بيتسلّم الملكية من غير ما حد يسأله، والمستخدم مش عارف مين خدها.
  Future<ChatMemberInfo?> _pickHeir() async {
    final candidates = _members
        .where((m) => m.userId != widget.me.id)
        .toList(growable: false);
    if (candidates.isEmpty) return null;
    final picked = await showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      scrollBody: false,
      builder: (_) => _HeirPickerSheet(
        members: candidates,
        nameOf: _nameOf,
        handleOf: (m) => m.username,
      ),
    );
    if (picked == null) return null;
    for (final m in candidates) {
      if (m.userId == picked) return m;
    }
    return null;
  }

  Future<void> _leaveGroup() async {
    // المشرف الوحيد ماينفعش يخرج: المجموعة تفضل بلا مشرف.
    if (_isSoleAdmin) {
      _toast(soleAdminMessage);
      return;
    }
    // المالك بيسمّي الوارث قبل الخروج، والسيرفر بيعمل الاتنين في معاملة
    // واحدة (`leave_chat`). مفيش تسليم ملكية منفصل: لو الخروج فشل ما
    // بيحصلش تسليم أصلًا.
    ChatMemberInfo? heir;
    if (_isOwner) {
      heir = await _pickHeir();
      if (heir == null || !mounted) return;
    }
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تخرج من المجموعة؟'),
        content: Text(heir == null
            ? 'هتخرج ومش هيوصلك رسايل منها تاني. تقدر ترجع لو حد ضافك.'
            : 'الملكية هتتسلّم لـ ${_nameOf(heir)}، وهتخرج ومش هيوصلك '
                'رسايل منها تاني. تقدر ترجع لو حد ضافك.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'خروج',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true) return;
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.leaveChat(_chat.id, heir: heir?.userId);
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
    // المالك يقدر يخرج طول ما فيه عضو تاني ياخد الملكية — بختياره هو، مش
    // أول أدمن في اللستة. الحالة الوحيدة اللي الزرار بيتقفل فيها: مفيش
    // حد تاني في المجموعة أصلًا.
    final bool onlyMember = _members.length <= 1;
    final bool canLeave = !(onlyMember && _isOwner);
    // زي واتساب: هيدر بيتحرك فوق + شريط ٣ تابات مثبّت + محتوى تابع للتاب.
    return Scaffold(
      // المحفوظات مش مجموعة: العنوان «معلومات المحادثة» مش «معلومات المجموعة».
      appBar: SettingsAppBar(
        _saved ? 'معلومات المحادثة' : 'معلومات المجموعة',
        actions: <Widget>[_moreMenu()],
      ),
      // عمود بعرض أقصى ومتوسّط: التابات والمحتوى كانوا بيتفردوا على عرض
      // الشاشة كله (١٢٨٠). نفس سقف عمود القايمة والإعدادات.
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Layout.maxWidthList),
          child: DefaultTabController(
        // المحفوظات مالهاش تاب «الأعضاء»: مفيش أعضاء أصلًا.
        length: _saved ? 2 : GroupTabsMetrics.tabCount,
        child: NestedScrollView(
          headerSliverBuilder: (context, _) => <Widget>[
            if (_actionError != null)
              SliverToBoxAdapter(child: _actionErrorBanner(_actionError!)),
            SliverToBoxAdapter(child: _profileHeader(title)),
            SliverPersistentHeader(
              pinned: true,
              delegate: _GroupTabStripDelegate(_tabStrip(context)),
            ),
          ],
          body: TabBarView(
            children: <Widget>[
              if (!_saved) _membersTab(),
              _mediaTab(),
              _settingsTab(canLeave: canLeave),
            ],
          ),
        ),
          ),
        ),
      ),
    );
  }

  /// شريط التابات: ٣ أقسام بعرض متساوي (٢ في المحفوظات: مفيش أعضاء)،
  /// النص ١٤sp، والمؤشر خط أخضر ٢٨×٢ تحت النص المختار (`GroupTabsMetrics`).
  Widget _tabStrip(BuildContext context) {
    final base = context.typography.sectionHeader.copyWith(
      fontSize: GroupTabsMetrics.tabLabelSize,
    );
    return ColoredBox(
      color: context.colors.surface,
      child: TabBar(
        labelColor: context.colors.primary,
        unselectedLabelColor: context.colors.textSecondary,
        labelStyle: base.copyWith(fontWeight: FontWeight.w600),
        unselectedLabelStyle: base,
        labelPadding: EdgeInsets.zero,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: _FixedTabIndicator(color: context.colors.primary),
        dividerColor: context.colors.border,
        dividerHeight: Sizes.hairlineDivider,
        splashBorderRadius: BorderRadius.zero,
        tabs: <Widget>[
          if (!_saved)
            const Tab(height: GroupTabsMetrics.tabBarHeight, text: 'الأعضاء'),
          const Tab(height: GroupTabsMetrics.tabBarHeight, text: 'الوسائط'),
          const Tab(height: GroupTabsMetrics.tabBarHeight, text: 'الإعدادات'),
        ],
      ),
    );
  }

  /// هيدر الشاشة: صورة ٨٦، الاسم ١٧sp، «مجموعة · ١٠ أعضاء» ١٤sp،
  /// بعدها الوصف أو لينك «ضيف وصف للمجموعة» الأخضر، وبعدهم دواير
  /// الوسائط/البحث ٤٤ بمسافة ٦٢ من مركز لمركز.
  Widget _actionErrorBanner(String text) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        Space.u8,
        Space.u16,
        0,
      ),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u12,
          Space.u8,
          Space.u8,
          Space.u8,
        ),
        decoration: BoxDecoration(
          color: context.colors.danger.withValues(alpha: Opacities.a12),
          borderRadius: BorderRadius.circular(Radii.r12),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.error_outline_rounded,
                size: Sizes.iconSm, color: context.colors.danger),
            const SizedBox(width: Space.u8),
            Expanded(
              child: Text(
                text,
                style: context.typography.subtitle
                    .copyWith(color: context.colors.danger),
              ),
            ),
            if (_actionErrorRetry != null)
              TextButton(
                onPressed: () {
                  final VoidCallback? retry = _actionErrorRetry;
                  _clearActionError();
                  retry?.call();
                },
                child: const Text('جرّب تاني'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _profileHeader(String title) {
    final description = _description?.trim();
    final hasDescription = (description ?? '').isNotEmpty;
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        top: Space.u8,
        bottom: Space.u8,
        start: Space.u16,
        end: Space.u16,
      ),
      child: Column(
        children: <Widget>[
          Center(child: _photoHeader(title)),
          const SizedBox(height: Space.u8),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: context.typography.listTitle.copyWith(
              fontSize: GroupTabsMetrics.nameSize,
              fontWeight: FontWeight.w600,
              color: context.colors.textPrimary,
            ),
          ),
          const SizedBox(height: Space.u4),
          Text(
            // المحفوظات: مفيش أعضاء ولا «مجموعة» — دي محادثة مع نفسك.
            _saved
                ? 'أنت'
                : _chat.isGroup
                ? 'مجموعة · ${Ar.membersLabel(_members.length)}'
                : atHandle(
                    _members
                        .firstWhere(
                          (m) => m.userId != widget.me.id,
                          orElse: () => _members.first,
                        )
                        .username,
                  ),
            textAlign: TextAlign.center,
            style: context.typography.subtitle.copyWith(
              fontSize: GroupTabsMetrics.subtitleSize,
              color: context.colors.textSecondary,
            ),
          ),
          if (_chat.isGroup && !_saved)
            _descriptionLine(description, hasDescription),
          const SizedBox(height: Space.u16),
          _circles(),
        ],
      ),
    );
  }

  /// سطر الوصف تحت الاسم. الأدمن بيعدّل، والعضو بيقرا في شيت للقراءة بس.
  Widget _descriptionLine(String? description, bool hasDescription) {
    if (hasDescription) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(top: Space.u8),
        child: InkWell(
          onTap: _isAdmin
              ? (_busy ? null : _editDescription)
              : (_busy ? null : _readDescription),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: Space.u2,
              horizontal: Space.u8,
            ),
            child: Text(
              description!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: context.typography.subtitle.copyWith(
                fontSize: GroupTabsMetrics.linkSize,
                color: context.colors.textSecondary,
              ),
            ),
          ),
        ),
      );
    }
    // مفيش وصف: اللينك للأدمن بس — العضو مالوش حاجة يعملها هنا.
    if (!_isAdmin) return const SizedBox.shrink();
    // الميزة مش موجودة على السيرفر: مفيش لينك بيفتح على الفشل.
    if (_descriptionAvailable == false) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: Space.u8),
      child: InkWell(
        onTap: _busy ? null : _editDescription,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: Space.u4,
            horizontal: Space.u8,
          ),
          child: Text(
            'إضافة وصف للمجموعة',
            textAlign: TextAlign.center,
            style: context.typography.listTitle.copyWith(
              fontSize: GroupTabsMetrics.linkSize,
              color: context.colors.primary,
            ),
          ),
        ),
      ),
    );
  }

  /// دواير الهيدر. «اتصال» مش موجودة عن قصد: المكالمات في التطبيق فردية
  /// بس (`CallService.startCall` بترفض calleeId فاضي/نفسي)، فدايرة اتصال
  /// في مجموعة كانت هتبقى زرار ميّت.
  Widget _circles() {
    // الترتيب من اليمين للشمال: بحث ← الوسائط ← إضافة (فريم `g_022`).
    // واتساب بيحط «اتصال» في التالتة؛ إحنا بنحط «إضافة عضو» لأن مفيش
    // مكالمات جماعية، والترتيب نفسه زي الفريم.
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        _CircleAction(
          icon: Icons.search,
          label: 'بحث',
          onTap: _openSearch,
        ),
        const SizedBox(width: GroupTabsMetrics.circleGap),
        _CircleAction(
          icon: Icons.photo_library_outlined,
          label: 'الوسائط',
          onTap: _openMedia,
        ),
        // «أي حد يقدر يضيف» إعداد حقيقي على السيرفر (`anyoneCanAdd`)،
        // وكان الحقل موجود في الموديل ومحدش بيقراه: المدخلين دول كانوا
        // على `_isAdmin` بس، فالإعداد كان ميت في الواجهة.
        // المحفوظات مش مجموعة: زرار «إضافة» كان بيظهر لصاحب المحفوظات
        // (هو owner)، ولو ضاف حد السيرفر كان بيقبله — والعضو الجديد
        // بيشوف كل اللي الشخص حفظه لنفسه. الحماية على السيرفر في
        // patch_188، وده نفس المنع في الواجهة.
        if (!_saved && (_isAdmin || _chat.anyoneCanAdd)) ...<Widget>[
          const SizedBox(width: GroupTabsMetrics.circleGap),
          _CircleAction(
            icon: Icons.person_add_alt_1,
            label: 'إضافة',
            onTap: _busy || _isFull ? null : _addMember,
          ),
        ],
      ],
    );
  }

  void _openMedia() {
    Navigator.of(context).push(
      ChatMediaGalleryScreen.route(
        repository: widget.repository,
        chatId: _chat.id,
        chatTitle: _chat.titleFor(widget.me.id),
      ),
    );
  }

  /// بحث في رسايل المحادثة من هيدر معلومات المجموعة — نفس شيت البحث اللي
  /// في الشات، عشان النتيجة تفتح مكانها.
  Future<void> _openSearch() async {
    final ChatMessage? picked = await showAppSheet<ChatMessage>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SearchMessagesSheet(
        repository: widget.repository,
        chatId: _chat.id,
        localMessages: const <ChatMessage>[],
        senderNameOf: _chat.nameOf,
        myId: widget.me.id,
      ),
    );
    // الشيت بيرجّع الرسالة اللي المستخدم داس عليها. قبل كده النتيجة كانت
    // بتترمي (`showAppSheet<void>`)، فالضغط كان بيقفل البحث وبس — مش
    // بيوديه للرسالة. بنقفل معلومات المجموعة ونرجّع الـid للمحادثة،
    // والمحادثة هي اللي بتقفز على الرسالة وتعلّمها.
    if (picked == null || !mounted) return;
    Navigator.of(context).pop(picked.id);
  }

  /// تاب الأعضاء: بحث محلي في الأعضاء + «ضيف عضو» + صفوف الأعضاء.
  Widget _membersTab() {
    final query = _memberQuery.trim().toLowerCase();
    final visible = query.isEmpty
        ? _members
        : _members
            .where(
              (m) =>
                  m.displayName.toLowerCase().contains(query) ||
                  m.username.toLowerCase().contains(query),
            )
            .toList(growable: false);
    return ListView(
      padding: EdgeInsets.only(bottom: context.spacing.xxl),
      children: <Widget>[
        _membersSearchRow(),
        if (!_saved && (_isAdmin || _chat.anyoneCanAdd))
          GroupCard(children: <Widget>[
            GroupRow(
              icon: Icons.person_add_alt_1,
              title: 'ضيف عضو',
              subtitle: _isFull
                  ? 'المجموعة وصلت الحد الأقصى ($maxGroupMembers عضو)'
                  : 'عن طريق اسم المستخدم',
              onTap: _busy || _isFull ? null : _addMember,
            ),
          ]),
        GroupCard(
          children: <Widget>[
            for (final m in visible)
              GroupMemberRow(
                member: m,
                isMe: m.userId == widget.me.id,
                // المحفوظات: العضو الوحيد هو أنت — مفيش إدارة ولا ترقية.
                canManage: !_saved && _canManage(m),
                canTransfer: !_saved &&
                    _canTransferOwnership &&
                    _isOwner &&
                    m.userId != widget.me.id,
                canPromote: !_saved && _isOwner,
                onAction: (action) => _memberAction(action, m),
              ),
          ],
        ),

      ],
    );
  }

  /// «عرض تغييرات الأعضاء» — شاشة بتقرا رسايل النظام من السيرفر.
  Future<void> _openMemberChanges() async {
    await Navigator.of(context).push<Object?>(
      AppPageRoute<Object?>(
        builder: (_) => MemberChangesScreen(
          repository: widget.repository,
          chat: _chat,
          me: widget.me,
        ),
      ),
    );
  }

  /// «إدارة الأعضاء» — الإزالة بتتم من هنا، فبعد الرجوع بنعيد قراءة
  /// الأعضاء من السيرفر عشان القايمة والعدادات يبقوا مطابقين.
  Future<void> _openManageMembers() async {
    await Navigator.of(context).push<Object?>(
      AppPageRoute<Object?>(
        builder: (_) => ManageMembersScreen(
          repository: widget.repository,
          chat: _chat,
          me: widget.me,
        ),
      ),
    );
    if (!mounted) return;
    await _refreshChat();
  }

  /// صف فوق الأعضاء: عدّاد على اليمين وعدسة بحث على الشمال (زي الفريم).
  Widget _membersSearchRow() {
    if (_searching) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(
          start: Space.u16,
          end: Space.u16,
          top: Space.u8,
          bottom: Space.u4,
        ),
        child: TextField(
          controller: _memberSearch,
          autofocus: true,
          onChanged: (value) => setState(() => _memberQuery = value),
          decoration: InputDecoration(
            hintText: 'بحث في الأعضاء',
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: Sizes.iconSm),
            suffixIcon: IconButton(
              tooltip: 'قفل البحث',
              icon: const Icon(Icons.close, size: Sizes.iconSm),
              onPressed: () {
                _memberSearch.clear();
                setState(() {
                  _searching = false;
                  _memberQuery = '';
                });
              },
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: Space.u8,
        end: Space.u16,
        top: Space.u8,
        bottom: Space.u4,
      ),
      child: Row(
        children: <Widget>[
          Text(
            Ar.membersLabel(_members.length),
            style: context.typography.subtitle.copyWith(
              fontSize: GroupInfoMetrics.secondarySize,
              color: context.colors.textSecondary,
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'بحث في الأعضاء',
            onPressed: () => setState(() => _searching = true),
            icon: const Icon(Icons.search, size: Sizes.iconSm),
            color: context.colors.textSecondary,
          ),
        ],
      ),
    );
  }

  /// أول صفحة من معرض الصور — نفس النداء اللي شاشة المعرض بتستخدمه.
  Future<void> _loadMediaPreview() async {
    try {
      final page = await widget.repository.loadGallery(
        chatId: _chat.id,
        kind: GalleryKind.image,
        offset: 0,
        limit: 24,
      );
      if (!mounted) return;
      setState(() {
        _mediaItems = page.items;
        _mediaTotal = page.total;
        _mediaLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _mediaLoading = false);
    }
  }

  /// تاب الوسائط: صف المعرض + شبكة مصغرات فعلية من رسايل المحادثة،
  /// زي واتساب — مش صف واحد وشاشة فاضية.
  Widget _mediaTab() {
    return ListView(
      padding: EdgeInsets.only(bottom: context.spacing.xxl),
      children: <Widget>[
        GroupCard(children: <Widget>[
          GroupRow(
            icon: Icons.photo_library_outlined,
            title: 'وسائط وروابط ومستندات',
            subtitle: _mediaTotal > 0
                ? '${Ar.number(_mediaTotal)} عنصر'
                : 'صور وفيديو وملفات وروابط ورسايل صوتية',
            onTap: _openMedia,
          ),
        ]),
        if (_mediaLoading)
          const Padding(
            padding: EdgeInsets.all(Space.u24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_mediaItems.isNotEmpty)
          _mediaGrid(),
      ],
    );
  }

  Widget _mediaGrid() {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: Space.u16,
        vertical: Space.u4,
      ),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        itemCount: _mediaItems.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: Space.u4,
          crossAxisSpacing: Space.u4,
        ),
        itemBuilder: (context, index) {
          final item = _mediaItems[index];
          // نفس مسار المصغّرات اللي شغال في «جميع الوسائط» والشات:
          // `Image.network` على مسار التخزين كان بيفشل دايمًا (المسار مش URL،
          // والباكِت خاص) فالبلاطة كانت بتطلع أيقونة صورة مكسورة.
          final String? thumbPath =
              item.thumbnailPath ?? item.attachmentPath;
          final bool realThumb = thumbPath != item.attachmentPath;
          return InkWell(
            onTap: _openMedia,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Radii.r4),
              child: thumbPath == null
                  ? ColoredBox(
                      color: context.colors.card,
                      child: Icon(
                        Icons.image_outlined,
                        size: Sizes.iconMd,
                        color: context.colors.textSecondary,
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, tile) => CachedMediaImage(
                        path: thumbPath,
                        width: tile.maxWidth,
                        height: tile.maxHeight,
                        fit: BoxFit.cover,
                        alwaysLoad: realThumb,
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }

  /// تاب الإعدادات. الصفوف اللي تحت كلها بتعمل حاجة فعلية على المحادثة؛
  /// صفوف واتساب اللي مالهاش مقابل في التطبيق (قفل الدردشة، دردشة مقيدة،
  /// ترجمة الرسائل، إنشاء مجموعة مشابهة، المفضلة/القائمة، نقل الدردشة،
  /// إدارة التخزين) ما اترسمتش — زرار ميّت أسوأ من صف ناقص.
  Widget _settingsTab({required bool canLeave}) {
    return ListView(
      padding: EdgeInsets.only(bottom: context.spacing.xxl),
      children: <Widget>[
        GroupCard(children: <Widget>[
          // إشعارات المجموعة — واتساب بيحطها أول صف في الإعدادات، والكتم
          // موجود في الريبو أصلًا (`setChatMute`).
          GroupRow(
            key: const ValueKey<String>('group_notifications_row'),
            icon: _muted
                ? Icons.notifications_off_outlined
                : Icons.notifications_none,
            title: 'إشعارات المجموعة',
            subtitle: _muteLabel,
            onTap: _busy ? null : _pickMute,
          ),
          // «من يقدر يبعت» — إعداد على مستوى المجموعة (patch_137).
          // بيرسم بس لو العمود موجود على السيرفر **و** أنا مشرف: الصف
          // بيعرض قيمة قابلة للتغيير، وقيمة مش قادر أغيرها مش إعداد.
          if (_chat.isGroup && !_saved && _chat.hasSendPermission && _isAdmin)
            GroupRow(
              key: const ValueKey<String>('group_send_permission_row'),
              icon: Icons.forum_outlined,
              title: 'من يقدر يبعت',
              subtitle: ChatSendPermission.label(_chat.sendPermission),
              onTap: _busy ? null : _pickSendPermission,
            ),
          // «من يقدر يضيف أعضاء» — patch_143، نفس قاعدة الصف اللي فوقه.
          if (_chat.isGroup && !_saved && _chat.hasAddPermission && _isAdmin)
            GroupRow(
              key: const ValueKey<String>('group_add_permission_row'),
              icon: Icons.person_add_alt_outlined,
              title: 'من يقدر يضيف أعضاء',
              subtitle: ChatSendPermission.label(_chat.addPermission),
              onTap: _busy ? null : _pickAddPermission,
            ),
          GroupRow(
            icon: _locked ? Icons.lock_outline_rounded : Icons.lock_open_outlined,
            title: 'قفل الدردشة',
            subtitle: 'تختفي من الشاشة الرئيسية وتتفتح بالرقم السري',
            showChevron: false,
            onTap: () => setState(() => _locked = !_locked),
            trailing: Switch(
              value: _locked,
              onChanged: (bool v) {
                setState(() => _locked = v);
                unawaited(ChatLockStore.instance.setLocked(_chat.id, v));
                if (v && !AppLockService.instance.hasPin) {
                  _explain(
                    'قفل الدردشة',
                    'المحادثة هتختفي من القايمة الرئيسية، وهتلاقيها تحت '
                        '«المحادثات المقفولة». عشان القفل يمنع حد غيرك، '
                        'فعّل قفل التطبيق برقم سري من الإعدادات.',
                  );
                }
              },
            ),
          ),
          GroupRow(
            icon: Icons.visibility_outlined,
            title: 'إمكانية رؤية الوسائط',
            showChevron: false,
            onTap: () => setState(() => _mediaVisible = !_mediaVisible),
            trailing: Switch(
              value: _mediaVisible,
              onChanged: (bool v) {
                setState(() => _mediaVisible = v);
                unawaited(_setLocalBool(_mediaVisibleKey, v));
              },
            ),
          ),
          GroupRow(
            icon: Icons.verified_user_outlined,
            title: 'تشفير النقل',
            // subtitle اتشال: «إيقاف التشفير» كانت بتوحي بتحكم مفيش،
            // والضغط بيعرض توضيح بس. نفس اللي اتعمل في chat_info_screen.
            onTap: () => _explain(
              'التشفير',
              // نفس التصحيح: تشفير النقل مش طرف-لطرف.
              'رسايل المحادثة دي متشفّرة أثناء النقل بين جهازك والسيرفر '
                  '(TLS).',
            ),
          ),
          GroupRow(
            icon: Icons.timer_outlined,
            title: 'الرسائل ذاتية الاختفاء',
            subtitle: _disappearingLabel(_disappearing),
            onTap: _busy ? null : _pickDisappearing,
          ),
          GroupRow(
            icon: Icons.delete_outline,
            title: 'مسح محتوى الدردشة',
            subtitle: 'الرسايل هتختفي من عندك انت بس',
            color: context.colors.danger,
            onTap: _busy ? null : _clearChatContent,
          ),
          if (!_saved)
            GroupRow(
            icon: Icons.logout_rounded,
            title: 'مغادرة المجموعة',
            subtitle: canLeave
                ? 'هتفضل تقدر ترجع لو حد ضافك'
                : 'انت الوحيد في المجموعة — مفيش حد تسلّمه الملكية',
            color:
                canLeave ? context.colors.danger : context.colors.textDisabled,
            showChevron: false,
            onTap: canLeave && !_busy ? _leaveGroup : null,
          ),
          // «حذف المجموعة» — المالك بس، ولو الدالة موجودة (patch_145).
          // مش بديل عن «مغادرة»: دي بتشيل المجموعة من عند الكل.
          if (_chat.isGroup && _isOwner && _canDeleteChat)
            GroupRow(
              key: const ValueKey<String>('group_delete_row'),
              icon: Icons.delete_forever_outlined,
              // المحفوظات: الحذف بيمسح رسايلك لنفسك، مش مجموعة فيها ناس.
              title: _saved ? 'حذف المحادثة' : 'حذف المجموعة',
              subtitle: _saved
                  ? 'بتتشال من عندك انت بس — مفيش رجوع'
                  : 'بتتشال من عند كل الأعضاء — مفيش رجوع',
              color: context.colors.danger,
              showChevron: false,
              onTap: _busy ? null : _deleteGroup,
            ),
          if (!_saved)
            GroupRow(
            icon: Icons.flag_outlined,
            title: 'إبلاغ عن المجموعة',
            subtitle: 'بيتبعت لفريق المراجعة',
            color: context.colors.danger,
            onTap: _busy ? null : _reportGroup,
          ),
        ]),
        // درج جوه درج (ح-٤): «إدارة الأعضاء» و«عرض تغييرات الأعضاء».
        // مكانهم هنا مش في تاب الأعضاء عن قصد: تاب الأعضاء لازم يفضل
        // بنفس ارتفاعه وقايمته (اختبارات الصفوف بتوصل لآخر عضو بـ
        // ensureVisible، وأي كارت زيادة تحت القايمة بيخلّي الصف يلزق تحت
        // شريط التابات ويلتقط اللمسة الشريط مش الزر).
        GroupCard(children: <Widget>[
          if (!_saved)
            GroupRow(
            key: const ValueKey<String>('group_member_changes_row'),
            icon: Icons.history,
            title: 'عرض تغييرات الأعضاء',
            subtitle: 'مين انضم، مين خرج، ومين بقى مشرف',
            onTap: () => _openMemberChanges(),
          ),
          if (_isAdmin && !_saved)
            GroupRow(
              key: const ValueKey<String>('group_manage_members_row'),
              icon: Icons.manage_accounts_outlined,
              title: 'إدارة الأعضاء',
              subtitle: 'شيل أعضاء من المجموعة',
              onTap: () => _openManageMembers(),
            ),
        ]),
      ],
    );
  }

  /// المجموعة مكتومة؟ (نفس منطق `ChatSummary.muted`).
  bool get _muted => _flags.muted;

  /// نص الصف: «مكتومة ٨ ساعات» / «مكتومة أسبوع» / «مكتومة دائمًا» / «مفعّلة».
  String get _muteLabel {
    final until = _flags.mutedUntil;
    if (until == null || !until.isAfter(DateTime.now())) return 'مفعّلة';
    if (until.year >= 9000) return 'مكتومة دائمًا';
    final left = until.difference(DateTime.now());
    if (left.inHours <= 8) return 'مكتومة ٨ ساعات';
    if (left.inDays <= 7) return 'مكتومة أسبوع';
    return 'مكتومة';
  }

  /// شيت «من يقدر يضيف أعضاء» (patch_143). نفس منطق «من يقدر يبعت»:
  /// الحفظ على السيرفر، والفشل بيظهر بسببه والصف ما بيتغيرش.
  Future<void> _pickAddPermission() async {
    final current = _chat.addPermission;
    final picked = await showAppSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final String mode in <String>[
              ChatSendPermission.all,
              ChatSendPermission.admins,
            ])
              ListTile(
                key: ValueKey<String>('add_permission_$mode'),
                title: Text(ChatSendPermission.label(mode)),
                trailing: mode == current
                    ? Icon(Icons.check_rounded, color: context.colors.primary)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(mode),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted || picked == current) return;
    try {
      await widget.repository.setChatAddPermission(_chat.id, picked);
      if (!mounted) return;
      setState(() => _chat = _chat.copyWith(addPermission: picked));
    } catch (error) {
      _toast(_errorText(error));
    }
  }

  /// شيت «من يقدر يبعت»: كل المشاركين / المشرفين فقط.
  ///
  /// الحفظ بيروح لـ`set_chat_send_permission` (patch_137). لو الدالة مش
  /// موجودة على السيرفر (الترحيل ما اتطبّقش) النداء بيرجع خطأ والسيرفر
  /// مش بيغيّر حاجة — بنقول للمستخدم إنها ما اتحفظتش بدل ما نظهر علامة
  /// صح على إعداد ما اتحفظش.
  Future<void> _pickSendPermission() async {
    final current = _chat.sendPermission;
    final picked = await showAppSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final String mode in <String>[
              ChatSendPermission.all,
              ChatSendPermission.admins,
            ])
              ListTile(
                key: ValueKey<String>('send_permission_$mode'),
                title: Text(ChatSendPermission.label(mode)),
                trailing: mode == current
                    ? Icon(Icons.check_rounded, color: context.colors.primary)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(mode),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted || picked == current) return;
    try {
      await widget.repository.setChatSendPermission(_chat.id, picked);
      if (!mounted) return;
      setState(() => _chat = _chat.copyWith(sendPermission: picked));
    } catch (error) {
      _toast(_errorText(error));
    }
  }

  /// اختيار مدة الكتم — نفس خيارات قايمة المحادثات، وبيتحفظ على السيرفر
  /// بـ`setChatMute`.
  Future<void> _pickMute() async {
    final now = DateTime.now();
    final options = <String, DateTime?>{
      '٨ ساعات': now.add(const Duration(hours: 8)), // design-lint: ok (مدة كتم، مش حركة)
      'أسبوع': now.add(const Duration(days: 7)),
      'دائمًا': DateTime.utc(9999, 12, 31),
      if (_muted) 'إلغاء الكتم': null,
    };
    final picked = await showAppSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final entry in options.entries)
              ListTile(
                key: ValueKey<String>('mute_option_${entry.key}'),
                title: Text(entry.key),
                onTap: () => Navigator.of(sheetContext).pop(entry.key),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final until = options[picked];
    try {
      await widget.repository.setChatMute(_chat.id, until);
      if (!mounted) return;
      setState(() => _flags = ChatFlags(
            mutedUntil: until,
            pinnedAt: _flags.pinnedAt,
            wallpaper: _flags.wallpaper,
            archivedAt: _flags.archivedAt,
          ));
      _toast(until == null ? 'اتشال الكتم' : 'اتكتمت');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  String _disappearingLabel(int seconds) => switch (seconds) {
        86400 => '٢٤ ساعة',
        604800 => '٧ أيام',
        7776000 => '٩٠ يوم',
        _ => 'مقفولة',
      };

  /// اختيار مدة اختفاء الرسائل — نفس الخيارات اللي في الشات، وبتتحفظ على
  /// المحادثة (`setChatDisappearing`).
  Future<void> _pickDisappearing() async {
    const options = <int, String>{
      0: 'مقفولة',
      86400: '٢٤ ساعة',
      604800: '٧ أيام',
      7776000: '٩٠ يوم',
    };
    final picked = await showAppSheet<int>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final entry in options.entries)
              ListTile(
                leading: Icon(
                  entry.key == _disappearing
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: entry.key == _disappearing
                      ? sheetContext.colors.primary
                      : sheetContext.colors.textSecondary,
                ),
                title: Text(entry.value),
                onTap: () => Navigator.of(sheetContext).pop(entry.key),
              ),
          ],
        ),
      ),
    );
    if (picked == null || picked == _disappearing) return;
    try {
      await widget.repository.setChatDisappearing(_chat.id, picked);
      if (!mounted) return;
      setState(() => _disappearing = picked);
      _toast(
        picked == 0
            ? 'الرسايل المختفية اتقفلت'
            : 'الرسايل الجديدة هتختفي بعد ${_disappearingLabel(picked)}',
      );
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// مسح محتوى الدردشة عندي أنا بس — نفس تأكيد قايمة المحادثات ونفس
  /// النداء، عشان ما يبقاش فيه سلوكين مختلفين لنفس الزرار.
  Future<void> _clearChatContent() async {
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تمسح المحادثة؟'),
        content: const Text(
            'الرسايل هتختفي من عندك انت بس. الطرف التاني هيفضل شايفها.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'امسح',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await widget.repository.clearChat(_chat.id);
      if (mounted) _toast('اتمسحت');
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    }
  }

  /// إبلاغ عن المجموعة: شاشة الإبلاغ الكاملة (أسباب + كتابة + إرسال حقيقي)،
  /// وبعدها خيار مغادرة المجموعة — نفس ترتيب واتساب.
  Future<void> _reportGroup() async {
    await Navigator.of(context).push(AppPageRoute<void>(
      builder: (_) => ReportScreen(
        repository: widget.repository,
        subject: ReportSubject.chat,
        subjectId: _chat.id,
        chatId: _chat.id,
        subjectName: _chat.title,
        canLeave: true,
      ),
    ));
  }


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

  /// `⋮` في الهيدر (فريم `g_200`): تعديل الاسم، تعديل الوصف، إنشاء
  /// مجموعة مشابهة. «نقل الدردشة» مش موجودة عن قصد: مفيش تصدير/نقل
  /// محادثة في التطبيق، فالصف كان هيبقى ميّت.
  Widget _moreMenu() {
    // `AppMenuButton` بدل `PopupMenuButton`: نفس القايمة ونفس مكانها، بس
    // بخلفية معتمة وراها — القايمة كانت بتتراكب مع اسم المجموعة تحتها.
    return AppMenuButton<String>(
      key: const Key('group-info-more'),
      tooltip: 'المزيد',
      // القايمة بتفتح تحت الزرار (زي الفريم)، مش فوقه على الهيدر، وبعيد
      // شوية عن حرف الشاشة وبزوايا مدوّرة وظل.
      offset: const Offset(0, Space.u16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.r12),
      ),
      elevation: Elevations.menu,
      icon: Icons.more_vert,
      color: context.colors.textPrimary,
      onSelected: (value) {
        switch (value) {
          case 'name':
            unawaited(_renameGroup());
          case 'desc':
            unawaited(_editDescription());
          case 'similar':
            unawaited(_createSimilarGroup());
          case 'invite':
            unawaited(_openInviteSheet());
        }
      },
      itemBuilder: (context) => <PopupMenuEntry<String>>[
        if (_chat.isGroup && !_saved && _isAdmin)
          const PopupMenuItem<String>(
            value: 'name',
            child: Text('تعديل الاسم'),
          ),
        if (_chat.isGroup && _isAdmin && _descriptionAvailable != false)
          const PopupMenuItem<String>(
            value: 'desc',
            child: Text('تعديل الوصف'),
          ),
        if (_chat.isGroup && !_saved)
          const PopupMenuItem<String>(
            value: 'similar',
            child: Text('إنشاء مجموعة مشابهة'),
          ),
        // رابط الدعوة: مشرف/مالك بس، وبيظهر بس لو الدوال موجودة على
        // السيرفر (patch_142). سيرفر قديم = مفيش بند.
        if (_chat.isGroup && !_saved && _isAdmin && _invite?.available == true)
          const PopupMenuItem<String>(
            value: 'invite',
            child: Text('رابط الدعوة'),
          ),
      ],
    );
  }

  /// شيت «رابط الدعوة»، وبعد ما يقفل بنعيد قراءة الحالة (ممكن يكون
  /// المستخدم عمل رابط أو لغاه).
  Future<void> _openInviteSheet() async {
    await showGroupInviteSheet(
      context,
      repository: widget.repository,
      chatId: _chat.id,
      initialCode: _invite?.code,
    );
    if (mounted) unawaited(_loadInviteState());
  }

  /// تعديل الاسم — شاشة كاملة زي واتساب (`g_074`).
  Future<void> _renameGroup() async {
    if (_busy) return;
    final name = await Navigator.of(context).push(
      GroupNameScreen.route(
        repository: widget.repository,
        chatId: _chat.id,
        currentName: _chat.titleFor(widget.me.id),
      ),
    );
    if (name == null || name.isEmpty || !mounted) return;
    setState(() => _chat = _chat.copyWith(title: name));
    _toast('اتغير');
  }

  /// إنشاء مجموعة مشابهة: نفس الأعضاء بيبدأوا مختارين في شاشة المجموعة
  /// الجديدة، والمستخدم بيغيّر الاسم/الأعضاء زي ما يحب.
  Future<void> _createSimilarGroup() async {
    await Navigator.of(context).push<ChatSummary>(
      appVerticalPageRoute<ChatSummary>(
        (_) => NewGroupScreen(
          repository: widget.repository,
          me: widget.me,
          initialMembers: _members,
        ),
      ),
    );
  }

  /// صورة المجموعة + كاميرا. الصورة كانت بتتعرض من غير أي وسيلة
  /// لتغييرها، مع إن الرفع والحفظ موجودين أصلًا في `chats.photo_url`.
  Widget _photoHeader(String title) {
    // المحفوظات: مفيش «صورة مجموعة» تتغير — الصورة هي أيقونة المحفوظات.
    final canEdit = _chat.isGroup && !_saved && _isAdmin && !_busy;
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        if (_saved)
          Container(
            width: GroupTabsMetrics.avatar,
            height: GroupTabsMetrics.avatar,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.colors.primary.withValues(alpha: 0.12), // design-lint: ok — نفس خلفية أيقونة المحفوظات في القايمة
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.bookmark_rounded,
              color: context.colors.primary,
              size: GroupTabsMetrics.avatar / 2,
            ),
          )
        else
          UserAvatar(
            uid: null,
            chatId: _chat.id,
            isGroup: _chat.isGroup,
            name: title,
            path: _chat.photoUrl,
            radius: GroupTabsMetrics.avatar / 2,
            onTap: canEdit ? _changePhoto : null,
          ),
        if (canEdit)
          // ركن صندوق الصورة: برّه الدايرة بفاصل صغير، وجوه الحدود عشان
          // تفضل قابلة للضغط (نفس قاعدة شارة البروفايل).
          PositionedDirectional(
            bottom: 0,
            end: 0,
            child: AvatarEditBadge(
              onTap: _changePhoto,
              ringColor: context.colors.surface,
              tooltip: 'تغيير صورة المجموعة',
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
  bool _canManage(ChatMemberInfo m) {
    if (!_isAdmin || _busy) return false;
    if (m.role == ChatRole.owner) return false;
    // صفّي أنا: المشرف بيشوف «إلغاء كمشرف» بس (زي واتساب). المالك مابيشوفهاش
    // لأن دوره مختلف — تنزيله معناه تسليم الملكية، وده مساره التاني.
    if (m.userId == widget.me.id) return !_isOwner;
    return _isOwner || m.role != ChatRole.admin;
  }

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
    this.canTransfer = false,
  });

  final ChatMemberInfo member;
  final bool isMe;
  final bool canManage;

  /// الترقية لأدمن للمالك بس — الأدمن ما يقدرش يعمل أدمن تاني.
  final bool canPromote;

  /// «تسليم ملكية المجموعة» — للمالك بس، ولو الدالة موجودة على السيرفر
  /// (patch_144). عضو مش مالك مايشوفهاش.
  final bool canTransfer;
  final ValueChanged<String> onAction;

  String get _name =>
      member.displayName.isEmpty ? member.username : member.displayName;

  /// المالك والأدمن بيهمّهم نفس الشارة في واتساب.
  bool get _isAdminRole =>
      member.role == ChatRole.admin || member.role == ChatRole.owner;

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
              radius: GroupInfoMetrics.memberAvatar / 2,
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
                    // الأدمن/المالك دورهم بيبان في الشارة، فالسطر بيفضل
                    // اليوزرنيم (و«أنت» لو أنا).
                    child: HandleMetaRow(
                      handle: member.username,
                      labels: <String>[
                        if (!_isAdminRole) roleToArabic(member.role),
                        if (isMe) 'أنت',
                      ],
                      style: context.typography.subtitle.copyWith(
                        fontSize: GroupInfoMetrics.secondarySize,
                        color: context.colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // شارة «مشرف مجموعة» — نفس مكانها في فريم `g_118`: في آخر
            // الصف على الشمال، على نفس سطر الاسم.
            if (_isAdminRole) ...<Widget>[
              const SizedBox(width: Space.u8),
              GroupAdminBadge(role: member.role),
            ],
            if (canManage) ...<Widget>[
              const SizedBox(width: Space.u4),
              // نفس `⋮` بتاع القايمة: بخلفية معتمة، بدل ما القايمة تتراكب
              // مع صف العضو اللي فوقها والنصين يتقروا فوق بعض.
              AppMenuButton<String>(
                icon: Icons.more_vert,
                color: context.colors.textSecondary,
                tooltip: 'خيارات العضو',
                onSelected: onAction,
                itemBuilder: (_) => <PopupMenuEntry<String>>[
                  // صفّي أنا: «إلغاء كمشرف» بس — مفيش ترقية ولا إزالة لنفسي.
                  if (isMe)
                    const PopupMenuItem<String>(
                      value: 'member',
                      child: Text('إلغاء كمشرف'),
                    )
                  else ...<PopupMenuEntry<String>>[
                  if (canPromote && member.role != ChatRole.admin)
                    const PopupMenuItem<String>(
                      value: 'admin',
                      child: Text('خليه مشرف'),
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
                  if (canTransfer)
                    const PopupMenuItem<String>(
                      value: 'transfer',
                      child: Text('تسليم ملكية المجموعة'),
                    ),
                  const PopupMenuItem<String>(
                    value: 'remove',
                    child: Text('شيله من المجموعة'),
                  ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// أرقام هيدر معلومات المجموعة و٣ تاباتها.
///
/// الأساس: فريم واتساب `g_022` على جهاز بعرض 360dp — بكسل الفريم = 1dp
/// بالظبط، فالمقاسات المقاسة من الفريم نفسه مضبوطة. صفوف الأعضاء والكارت
/// والدايرة 40dp سايبين على أرقام الـAPK اللي فوق (`0x7f0e0a6a`,
/// `0x7f0e0aab`)؛ التابات والهيدر والداير بتاعة الأفعال مش ليهم layout id
/// في نسخة الـAPK اللي كانت معانا، فمقاسهم من الفريم.
abstract final class GroupTabsMetrics {
  /// صورة المجموعة في الهيدر (86dp في الفريم: الدايرة ٨٤–٨٦).
  static const double avatar = 86;

  /// اسم المجموعة ١٧sp (نفس ستايل `0x7f1502e4` بتاع صف العضو).
  static const double nameSize = 17;

  /// «مجموعة · ١٠ أعضاء» ١٤sp.
  static const double subtitleSize = 14;

  /// لينك «ضيف وصف للمجموعة» ١٤sp.
  static const double linkSize = 14;

  /// دواير الأفعال: ٤٤dp، والمسافة بين المراكز ٦٢dp (يعني فاصل ١٨).
  static const double circleSize = 44;
  static const double circlePitch = 62;
  static const double circleGap = circlePitch - circleSize;
  static const double circleLabelSize = 12;

  /// شريط التابات: ٣ تابات بعرض متساوي، نص ١٤sp، ارتفاع ٤٤dp.
  static const int tabCount = 3;
  static const double tabBarHeight = 44;
  static const double tabLabelSize = 14;

  /// المؤشر: خط أخضر ٢٨×٢ تحت نص التاب المختار (مقيس: x 219→245).
  static const double indicatorWidth = 28;
  static const double indicatorHeight = 2;
}

/// دايرة فعل في هيدر المجموعة: دايرة ٤٤ + ليبل ١٢sp تحتها.
class _CircleAction extends StatelessWidget {
  const _CircleAction({
    required this.icon,
    required this.label,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // الدواير دي أيقونة + ليبل تحتها؛ من غير العقدة دي قارئ الشاشة كان
    // بيلاقي زر من غير اسم (الأيقونة مش بتعلن حاجة).
    return Semantics(
      button: true,
      label: label,
      enabled: onTap != null,
      excludeSemantics: true,
      child: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Material(
          // #24292C في الفريم — رمادي محايد، مش لون التحديد الأخضر.
          color: context.colors.card,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: GroupTabsMetrics.circleSize,
              height: GroupTabsMetrics.circleSize,
              child: Icon(
                icon,
                size: Sizes.iconMd,
                color: context.colors.textPrimary,
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.u4),
        // الليبل نفسه كان بره مساحة اللمس: الضغط على «بحث» أو «الوسائط»
        // أو «إضافة» من تحت الدايرة ما كانش بيعمل حاجة. المستخدم بيدوس
        // على الكلمة، مش على الدايرة.
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Text(
            label,
            style: context.typography.subtitle.copyWith(
              fontSize: GroupTabsMetrics.circleLabelSize,
              color: context.colors.textSecondary,
            ),
          ),
        ),
      ],
      ),
    );
  }
}

/// مؤشر تاب بعرض ثابت ٢٨dp في نص التاب — الـTabBar الافتراضي بيرسم خط
/// بعرض التاب كله، وواتساب بيرسم خط قصير في النص.
class _FixedTabIndicator extends Decoration {
  const _FixedTabIndicator({required this.color});

  final Color color;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _FixedTabIndicatorPainter(color);
}

class _FixedTabIndicatorPainter extends BoxPainter {
  _FixedTabIndicatorPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null) return;
    final rect = Rect.fromLTWH(
      offset.dx + (size.width - GroupTabsMetrics.indicatorWidth) / 2,
      offset.dy + size.height - GroupTabsMetrics.indicatorHeight,
      GroupTabsMetrics.indicatorWidth,
      GroupTabsMetrics.indicatorHeight,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect,
        const Radius.circular(GroupTabsMetrics.indicatorHeight / 2),
      ),
      Paint()..color = color,
    );
  }
}

/// شريط التابات مثبّت فوق وهو بيتحرك مع السكرول (زي واتساب).
class _GroupTabStripDelegate extends SliverPersistentHeaderDelegate {
  const _GroupTabStripDelegate(this.child);

  final Widget child;

  @override
  double get minExtent =>
      GroupTabsMetrics.tabBarHeight + Sizes.hairlineDivider;

  @override
  double get maxExtent => minExtent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) =>
      SizedBox(height: maxExtent, child: child);

  @override
  bool shouldRebuild(covariant _GroupTabStripDelegate oldDelegate) =>
      oldDelegate.child != child;
}

/// اختيار وارث الملكية قبل الخروج.
///
/// مفيش اختيار مبدئي عن قصد: قبل كده أول أدمن في اللستة كان بياخد الملكية
/// من غير ما حد يسأله، وصاحب المجموعة ما كانش عارف مين خدها. الزر مقفول
/// لحد ما يختار، والشيت بيرجّع الـuid المختار.
class _HeirPickerSheet extends StatefulWidget {
  const _HeirPickerSheet({
    required this.members,
    required this.nameOf,
    required this.handleOf,
  });

  final List<ChatMemberInfo> members;
  final String Function(ChatMemberInfo) nameOf;
  final String Function(ChatMemberInfo) handleOf;

  @override
  State<_HeirPickerSheet> createState() => _HeirPickerSheetState();
}

class _HeirPickerSheetState extends State<_HeirPickerSheet> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final String? selected = _selected;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              context.spacing.lg,
              context.spacing.lg,
              context.spacing.lg,
              context.spacing.sm,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'مين ياخد الملكية بعد ما تخرج؟',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: widget.members.length,
              itemBuilder: (BuildContext rowContext, int i) {
                final ChatMemberInfo m = widget.members[i];
                final bool active = m.userId == selected;
                return ListTile(
                  key: ValueKey<String>('heir_${m.userId}'),
                  title: Text(widget.nameOf(m)),
                  subtitle: Text('@${widget.handleOf(m)}'),
                  trailing: active
                      ? Icon(Icons.check_rounded, color: context.colors.primary)
                      : null,
                  onTap: () => setState(() => _selected = m.userId),
                );
              },
            ),
          ),
          Padding(
            padding: EdgeInsets.all(context.spacing.lg),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: selected == null
                    ? null
                    : () => Navigator.of(context).pop(selected),
                child: const Text('التالي'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

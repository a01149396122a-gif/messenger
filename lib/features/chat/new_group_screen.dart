import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/contact_match_service.dart';
import '../../data/contacts_consent.dart';
import '../contacts/contacts_discovery.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/chat_summary.dart';
import '../../design/app_motion.dart';
import '../../theme/tokens.dart';
import '../common/user_avatar.dart';
import '../settings/settings_widgets.dart';
import 'group_info_screen.dart' show atHandle;
import 'group_invite_sheet.dart';
import 'group_photo.dart';
import 'group_name_screen.dart';

/// أرقام شاشة «مجموعة جديدة» — كلها من layouts الـAPK.
///
/// - صف جهة الاتصال: `contactpicker_row_container` في
///   `res/layout/APKTOOL_RENAMED_0x7f0e0522.xml` → `minHeight = 76dp`
///   (`0x7f070507`).
/// - أفاتار الصف: `contactpicker_row_photo` في نفس الـlayout → `48dp`
///   (`0x7f0703a4`).
/// - علامة الاختيار: `selection_check` → `24dp` (`0x7f070f56`) وبعدها عن
///   تحت `10dp` (`0x7f0703c2`).
/// - نهاية نص الصف: `contactpicker_text_container` →
///   `paddingEnd = 16dp` (`0x7f07093a`).
/// - عنوان القسم: ستايل `0x7f15025b` (14sp) + صف `0x7f150258`
///   (`paddingTop = 12dp`)، وفي `0x7f0e0aab` عنوان الأعضاء نفسه
///   `paddingTop = 16dp` / `paddingBottom = 12dp`.
/// - كارت: `InfoCard` ستايل `0x7f1502b0` → حشو رأسي `4dp` (`0x7f070874`).
abstract final class NewGroupMetrics {
  /// دايرة «التالي» (زي FAB واتساب) وحجم السهم جوّاها.
  static const double nextFab = 64;
  static const double nextFabIcon = 22;

  static const double rowMinHeight = Sizes.listTileMinHeight;
  static const double rowAvatar = Sizes.listAvatar;
  static const double checkSize = Space.u24;
  static const double rowEndPadding = Space.u16;
  static const double sectionTitleSize = 14;
  static const double nameTitleSize = 17;
  static const double secondarySize = 14;
}

/// خطوة اختيار الأعضاء: بترجّع قايمة الأصحاب من دفتر التليفونات.
typedef GroupContactsLoader = Future<List<ContactMatch>> Function(
  BuildContext context,
);

/// إنشاء مجموعة: اختيار الأعضاء، بعدين الاسم والصورة، بعدين الإنشاء.
///
/// كان قبل كده حوار بحقلين: «اسم» و«أعضاء» بأسماء مستخدمين مفصولة بفاصلة.
/// يعني المستخدم لازم يحفظ يوزرنيم كل واحد ويكتبهم بالإنجليزي، ومفيش صورة
/// ولا قايمة يختار منها — وواتساب بيعملها اختيار من قايمة، بعدين اسم.
class NewGroupScreen extends StatefulWidget {
  const NewGroupScreen({
    super.key,
    required this.repository,
    required this.me,
    this.contactsLoader,
    this.initialMembers = const <ChatMemberInfo>[],
  });

  final ChatRepository repository;
  final AppUser me;

  /// أعضاء بيبدأوا مختارين — «إنشاء مجموعة مشابهة» من معلومات المجموعة
  /// بيفتح الشاشة بيهم بدل ما المستخدم يعيد اختيارهم واحد واحد.
  final List<ChatMemberInfo> initialMembers;

  /// خطّاف للاختبارات: قراءة دفتر التليفونات بتحتاج بلجن أصلي.
  final GroupContactsLoader? contactsLoader;

  @override
  State<NewGroupScreen> createState() => _NewGroupScreenState();
}

enum _Step { members, name }

class _NewGroupScreenState extends State<NewGroupScreen> {
  final TextEditingController _search = TextEditingController();
  final TextEditingController _title = TextEditingController();

  _Step _step = _Step.members;
  List<ContactMatch> _contacts = const <ContactMatch>[];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  /// المختارين بالترتيب اللي اختارهم بيه — الترتيب بيبان في الشرائح.
  final List<ContactMatch> _picked = <ContactMatch>[];

  /// صورة المجموعة: بتتقص وتتضغط قبل الإنشاء، وبتترفع بعد ما المجموعة
  /// تتعمل (مسار الرفع محتاج `chat_id`).
  Uint8List? _photo;

  /// معرّف المجموعة بعد ما اتعملت على السيرفر.
  ///
  /// رفع الصورة بييجي بعد الإنشاء، ولو فشل (شبكة قطعت مثلًا) الشاشة بتفضل
  /// على خطوة الاسم — والدوسة التانية لازم تكرّر الرفع بس. من غير التثبيت
  /// ده كان الفشل بيرجّع `_busy` لـfalse من غير ما يسجّل إن المجموعة
  /// اتعملت، فالضغطة التانية بتنشئ مجموعة تانية بنفس الأعضاء.
  String? _createdChatId;

  /// المجموعة اتعملت خلاص: الاسم والأعضاء اتقفلوا على السيرفر، فتغييرهم
  /// هنا بيبقى وهمي — القايمة الراجعة لازم تطابق اللي اتعمل فعلًا.
  bool get _locked => _createdChatId != null;

  @override
  void initState() {
    super.initState();
    // «مجموعة مشابهة»: الأعضاء الحاليين بيبدأوا مختارين (من غيري أنا).
    for (final member in widget.initialMembers) {
      if (member.userId == widget.me.id) continue;
      _picked.add(ContactMatch(
        userId: member.userId,
        username: member.username,
        displayName: member.displayName,
        contactName: member.displayName,
      ));
    }
    _loadContacts();
  }

  @override
  void dispose() {
    _search.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _loadContacts() async {
    final loader = widget.contactsLoader;
    if (loader != null) {
      List<ContactMatch> injected = const <ContactMatch>[];
      try {
        if (!mounted) return;
        injected = await loader(context);
      } catch (_) {
        injected = const <ContactMatch>[];
      }
      if (!mounted) return;
      setState(() {
        _contacts = injected;
        _loading = false;
      });
      return;
    }

    // ١) اللي بينهم وبيني محادثة بالفعل — محلي وفوري، وبيشتغل على الويب
    // ومن غير إذن. قبل كده الشاشة كانت بترجع فاضية **قبل** ما تسأل خالص،
    // فالقايمة كانت تفضل فاضية والإضافة باليوزرنيم بس.
    List<ContactMatch> list = await _fromExistingChats();
    if (!mounted) return;
    setState(() {
      _contacts = list;
      _loading = false;
    });

    // ٢) مطابقة دفتر التليفونات (لو الإذن متاح) بتزوّد فوق القايمة من غير
    // ما تعطّلها: الشاشة بتفتح بالأصحاب اللي عندهم محادثة على طول.
    if (!await ContactsConsent.isEnabled()) return;
    if (!mounted) return;
    try {
      final ContactsDiscoveryResult result =
          await ContactsDiscovery.instance.run(
        repo: widget.repository,
        uid: widget.me.id,
      );
      if (!mounted || result.matches.isEmpty) return;
      setState(() => _contacts = _mergeContacts(_contacts, result.matches));
    } catch (_) {
      // المطابقة فشلت: القايمة اللي ظاهرة هي اللي بتفضل.
    }
  }

  /// دمج قايمتين من غير تكرار، واللي في [first] بيفضل في مكانه.
  static List<ContactMatch> _mergeContacts(
    List<ContactMatch> first,
    List<ContactMatch> second,
  ) {
    final Set<String> seen = <String>{for (final c in first) c.userId};
    return <ContactMatch>[
      ...first,
      for (final c in second)
        if (seen.add(c.userId)) c,
    ];
  }

  /// اللي بينهم وبيني محادثة بالفعل — مصدر بديل للأصحاب لما المطابقة ترجع
  /// فاضية (ويب من غير دفتر، أو إذن التليفونات مقفول).
  Future<List<ContactMatch>> _fromExistingChats() async {
    try {
      final List<ChatSummary> chats =
          await widget.repository.loadChats(limit: 50);
      final Set<String> seen = <String>{widget.me.id};
      final List<ContactMatch> out = <ContactMatch>[];
      for (final ChatSummary chat in chats) {
        if (chat.type != ChatType.direct) continue;
        for (final ChatMemberInfo member in chat.members) {
          if (!seen.add(member.userId)) continue;
          out.add(ContactMatch(
            userId: member.userId,
            username: member.username,
            displayName: member.displayName,
            contactName: member.displayName,
          ));
        }
      }
      return out;
    } catch (_) {
      return const <ContactMatch>[];
    }
  }

  /// قراءة الدفتر بعد موافقة المستخدم — من الزرار اللي في الحالة الفاضية.
  Future<void> _enableContacts() async {
    if (_busy) return;
    final agreed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تلاقي أصحابك من التليفونات؟'),
        content: const Text(
          'بنقرا أرقام التليفونات على جهازك، وبنحوّل كل رقم لبصمة على الموبايل نفسه — الرقم نفسه مش بيطلع ولا بيتخزن في أي مكان، والبصمات بس هي اللي بتطلع.\n\n'
          'مش بنبعت الأسماء ولا أي حاجة تانية. الغرض حاجة واحدة: نلاقي أصحابك اللي عندهم حساب في التطبيق. تقدر تقفلها في أي وقت من البروفايل.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('لا شكراً'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('موافق'),
          ),
        ],
      ),
    );
    if (agreed != true || !mounted) return;
    await ContactsConsent.enable();
    if (!mounted) return;
    setState(() => _loading = true);
    // الموافقة اتاخدت: نقرا الدفتر فعلًا، مش المطابقة المحفوظة.
    List<ContactMatch> list = const <ContactMatch>[];
    try {
      list = await _loadFromPhone();
    } catch (_) {
      list = const <ContactMatch>[];
    }
    if (!mounted) return;
    if (list.isEmpty) list = await _fromExistingChats();
    if (!mounted) return;
    setState(() {
      _contacts = list;
      _loading = false;
    });
  }

  /// نفس مصدر «من الأصحاب» في قايمة المحادثات: الدفتر المحفوظ الأول،
  /// والمطابقة المتخزنة بتتحدّث مرة كل ٢٤ ساعة بدل كل فتح للشاشة.
  Future<List<ContactMatch>> _loadFromPhone() async {
    final ContactsDiscoveryResult result = await ContactsDiscovery.instance.run(
      repo: widget.repository,
      uid: widget.me.id,
    );
    if (result.denied) return const <ContactMatch>[];
    return result.matches;
  }

  List<ContactMatch> get _visible {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return _contacts;
    return _contacts
        .where((c) =>
            c.displayName.toLowerCase().contains(q) ||
            c.username.toLowerCase().contains(q) ||
            c.contactName.toLowerCase().contains(q))
        .toList();
  }

  bool _isPicked(String uid) => _picked.any((c) => c.userId == uid);

  void _toggle(ContactMatch contact) {
    setState(() {
      _error = null;
      if (_isPicked(contact.userId)) {
        _picked.removeWhere((c) => c.userId == contact.userId);
      } else {
        _picked.add(contact);
      }
    });
  }

  /// البحث باليوزرنيم: صف بيظهر لما مفيش نتيجة مطابقة في القايمة، وبيعمل
  /// بحث حقيقي على السيرفر (`findByUsername`).
  Future<void> _addByUsername(String username) async {
    final name = username.trim().replaceFirst('@', '').toLowerCase();
    if (name.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = await widget.repository.findByUsername(name);
      if (!mounted) return;
      if (user == null) {
        // فحص كود الدعوة ثانوي: لو فشل، الرسالة تفضل «مفيش حد بالاسم ده»
        // بدل ما تتحول لخطأ عام مضلّل.
        bool? activated;
        try {
          activated = await AuthService().inviteActivated();
        } catch (_) {
          activated = null;
        }
        if (!mounted) return;
        setState(() {
          _error = activated == false
              ? 'فعّل كود الدعوة الأول عشان تقدر تلاقي حد.'
              : 'مفيش حد بالاسم ده';
        });
        return;
      }
      if (user.id == widget.me.id) {
        setState(() => _error = 'انت عضو في المجموعة أصلًا');
        return;
      }
      if (_isPicked(user.id)) {
        setState(() => _error = 'العضو ده مختار بالفعل');
        return;
      }
      setState(() {
        _picked.add(ContactMatch(
          userId: user.id,
          username: user.username,
          displayName: user.displayName,
          contactName: '',
        ));
        _search.clear();
      });
    } catch (e) {
      if (mounted) setState(() => _error = AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickPhoto() async {
    final bytes = await GroupPhoto.pick(context);
    if (bytes == null || !mounted) return;
    setState(() => _photo = bytes);
  }

  Future<void> _create() async {
    if (_busy) return;
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'اكتب اسم للمجموعة');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // الإنشاء مرة واحدة بس: بعد ما المجموعة تتعمل، إعادة المحاولة بترفع
      // الصورة بس على نفس المجموعة.
      final chatId = _createdChatId ??
          await widget.repository.createGroupChat(
            title,
            _picked.map((c) => c.userId).toList(),
          );
      _createdChatId = chatId;
      final photo = _photo;
      if (photo != null) {
        await GroupPhoto.upload(
          repository: widget.repository,
          chatId: chatId,
          uid: widget.me.id,
          jpeg: photo,
        );
      }
      if (!mounted) return;
      // الصف اللي على السيرفر هو الحقيقة، مش النسخة اللي بنيناها هنا:
      // المجموعة الجديدة بتاخد مدة الاختفاء الافتراضية بتاعة صاحب الحساب
      // من التريجر (`patch_132` في supabase/) بعد الإنشاء، والنسخة
      // المحلية دي مالهاش علاقة بالعمود ده — كانت بتخرج بصفر، فشاشة
      // المجموعة والشات بيعرضوا «مقفولة» والرسايل بتتمسح بعد ٧ أيام.
      final created = await _loadCreated(chatId);
      if (!mounted) return;
      // مين ما اتضافش؟ السيرفر بيشيل الأعضاء اللي إعداداتهم بتمنع الإضافة
      // (`can_add_to_group` في patch_135) **من غير ما يقول**. المقارنة بين
      // اللي اخترناه واللي بقى في المجموعة فعلاً هي المصدر الموثوق —
      // من غير أي دالة جديدة على القاعدة.
      final Set<String> actual = <String>{
        for (final ChatMemberInfo m in (created?.members ?? const <ChatMemberInfo>[]))
          m.userId,
      };
      // مفيش قايمة أعضاء (قراءة فشلت أو رجعت فاضية) = مش عارفين، مش «كله
      // اترفض»: الشيت مش بيتفتح على شك.
      final List<ContactMatch> rejected = created == null || actual.isEmpty
          ? const <ContactMatch>[]
          : _picked
              .where((ContactMatch c) => !actual.contains(c.userId))
              .toList(growable: false);
      if (rejected.isNotEmpty) {
        await _showRejected(rejected, noneAdded: actual.length <= 1, chatId: chatId);
        if (!mounted) return;
      }
      Navigator.of(context).pop(created ?? _localSummary(chatId, title));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        final text = AuthService.arabicError(e).trim();
        _error = _locked
            // المجموعة موجودة خلاص: الرسالة لازم تقول كده، وإلا المستخدم
            // فاكر إن الإنشاء فشل وبيجرّب من الأول.
            ? 'المجموعة اتعملت، بس الصورة مرفعتش. جرّب ترفعها تاني، '
                'مش هيتعمل مجموعة جديدة.${text.isEmpty ? '' : '\n$text'}'
            : (text.isEmpty ? 'مش قادر أنشئ المجموعة. جرّب تاني.' : text);
      });
    }
  }

  /// شيت «مين ما اتضافش». ما بيتقفلش بالضغط برّه ولا بالسحب: المستخدم لازم
  /// يشوف مين ناقص، وإلا يفتكر إن المجموعة كاملة.
  Future<void> _showRejected(
    List<ContactMatch> rejected, {
    required bool noneAdded,
    required String chatId,
  }) async {
    final String names = _joinNames(
      rejected.map((ContactMatch c) =>
          c.displayName.trim().isEmpty ? c.username : c.displayName.trim()),
    );
    final bool? invite = await showModalBottomSheet<bool>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u16, Space.u16, Space.u16, Space.u16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('تم إنشاء المجموعة', style: context.typography.pageTitle),
            const SizedBox(height: Space.u12),
            Text(
              noneAdded
                  ? 'تم إنشاء المجموعة بك وحدك. لم يُضَف أحد من الذين '
                      'اخترتهم. تقدر تبعتلهم رابط دعوة من جوه المجموعة.'
                  : 'لم يُضَف: $names — إعدادات الخصوصية عندهم لا تسمح '
                      'بالإضافة من غير جهات اتصالهم. تقدر تبعتلهم رابط '
                      'دعوة من جوه المجموعة.',
              style: context.typography.body,
            ),
            const SizedBox(height: Space.u16),
            AppFilledButton(
              onPressed: () => Navigator.of(sheetContext).pop(false),
              child: const Text('حسناً'),
            ),
            const SizedBox(height: Space.u8),
            TextButton(
              onPressed: () => Navigator.of(sheetContext).pop(true),
              child: const Text('إرسال رابط دعوة'),
            ),
          ],
        ),
      ),
    );
    if (invite == true && mounted) {
      await showGroupInviteSheet(
        context,
        repository: widget.repository,
        chatId: chatId,
      );
    }
  }

  /// «أ، ب، ج و د».
  static String _joinNames(Iterable<String> names) {
    final List<String> list = names.toList(growable: false);
    if (list.length <= 1) return list.join();
    return '${list.sublist(0, list.length - 1).join('، ')} و ${list.last}';
  }

  /// المجموعة زي ما هي على السيرفر دلوقتي — `null` لو القراءة نفسها فشلت
  /// (نت مثلًا).
  ///
  /// الفشل هنا مش فشل إنشاء: المجموعة اتعملت خلاص، فبنكمل بالنسخة المحلية
  /// بدل ما نقول للمستخدم جرّب تاني وتتعمل مجموعة تانية.
  Future<ChatSummary?> _loadCreated(String chatId) async {
    try {
      return await widget.repository.loadChat(chatId);
    } catch (_) {
      return null;
    }
  }

  /// نسخة محلية للشاشة اللي بعد الإنشاء: الاسم والأعضاء والدور من غير
  /// رحلة شبكة. مدة الاختفاء بتفضل صفر هنا لحد ما قراءة السيرفر توصل.
  ChatSummary _localSummary(String chatId, String title) => ChatSummary(
        id: chatId,
        type: ChatType.group,
        title: title,
        myRole: ChatRole.owner,
        seq: 0,
        members: <ChatMemberInfo>[
          ChatMemberInfo(
            userId: widget.me.id,
            role: ChatRole.owner,
            username: widget.me.username,
            displayName: widget.me.displayName,
          ),
          for (final c in _picked)
            ChatMemberInfo(
              userId: c.userId,
              role: ChatRole.member,
              username: c.username,
              displayName: c.displayName.isEmpty ? c.username : c.displayName,
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SettingsAppBar(
        _step == _Step.members ? 'مجموعة جديدة' : 'اسم المجموعة',
        actions: _step == _Step.name
            ? <Widget>[
                TextButton(
                  onPressed: _busy ? null : _create,
                  child: Text(_locked ? 'رفع' : 'إنشاء'),
                ),
              ]
            : null,
      ),
      body: DesktopSettingsBody(
        child: _step == _Step.members ? _membersStep() : _nameStep(),
      ),
    );
  }

  Widget _membersStep() {
    final visible = _visible;
    final query = _search.text.trim();
    final showUsernameRow = query.isNotEmpty && visible.isEmpty;
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u16,
            Space.u12,
            Space.u16,
            Space.u8,
          ),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              hintText: 'اسم أو @يوزرنيم',
              prefixIcon: Icon(Icons.search),
            ),
          ),
        ),
        if (_picked.isNotEmpty) _pickedChips(),
        if (_loading)
          const Expanded(
            child: Center(child: CircularProgressIndicator()),
          )
        else if (visible.isEmpty && !showUsernameRow)
          Expanded(child: _emptyContacts())
        else
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: <Widget>[
                if (showUsernameRow) _usernameRow(query) else
                  for (final c in visible) _contactRow(c),
              ],
            ),
          ),
        if (_error != null) _errorLine(_error!),
        _nextBar(),
      ],
    );
  }

  Widget _pickedChips() {
    // شريط المختارين: أفاتار 40 + سطر الاسم تحته. 88 عشان الاسم ما يتقصش
    // عند تكبير خط النظام (72 كانت بتفوض 8px).
    return SizedBox(
      height: Space.u88,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16,
          Space.u8,
          Space.u16,
          Space.u8,
        ),
        itemCount: _picked.length,
        separatorBuilder: (_, __) => const SizedBox(width: Space.u12),
        itemBuilder: (context, i) {
          final c = _picked[i];
          return SizedBox(
            width: Space.u64,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                UserAvatar(
                  uid: c.userId,
                  name: c.displayName.isEmpty ? c.username : c.displayName,
                  radius: Space.u20,
                  onTap: () => _toggle(c),
                ),
                const SizedBox(height: Space.u2),
                Text(
                  c.displayName.isEmpty ? c.username : c.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: context.typography.subtitle,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _contactRow(ContactMatch c) {
    final picked = _isPicked(c.userId);
    final name = c.displayName.isEmpty ? c.username : c.displayName;
    return InkWell(
      onTap: () => _toggle(c),
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(minHeight: NewGroupMetrics.rowMinHeight),
        child: Padding(
          padding: const EdgeInsetsDirectional.only(
            start: Space.u16,
            end: NewGroupMetrics.rowEndPadding,
          ),
          child: Row(
            children: <Widget>[
              UserAvatar(
                uid: c.userId,
                name: name,
                radius: NewGroupMetrics.rowAvatar / 2,
              ),
              const SizedBox(width: Space.u16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.listTitle.copyWith(
                        fontSize: NewGroupMetrics.nameTitleSize,
                        color: context.colors.textPrimary,
                      ),
                    ),
                    if (c.username.isNotEmpty)
                      Text(
                        atHandle(c.username),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.typography.subtitle.copyWith(
                          fontSize: NewGroupMetrics.secondarySize,
                          color: context.colors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: Space.u12),
              SizedBox(
                width: NewGroupMetrics.checkSize,
                height: NewGroupMetrics.checkSize,
                child: picked
                    ? Icon(
                        Icons.check_circle,
                        size: NewGroupMetrics.checkSize,
                        color: context.colors.primary,
                      )
                    : Icon(
                        Icons.radio_button_unchecked,
                        size: NewGroupMetrics.checkSize,
                        color: context.colors.textSecondary,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _usernameRow(String query) {
    return ListTile(
      minTileHeight: NewGroupMetrics.rowMinHeight,
      leading: const CircleAvatar(child: Icon(Icons.person_search)),
      title: Text('أضف @${query.replaceFirst('@', '')}'),
      subtitle: const Text('بحث باليوزرنيم'),
      onTap: _busy ? null : () => _addByUsername(query),
    );
  }

  Widget _emptyContacts() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.u24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              'مفيش حد من أصحابك ظاهر هنا. اكتب @يوزرنيم فوق وضيفه، أو دوّر على أصحابك من التليفونات.',
              textAlign: TextAlign.center,
              style: context.typography.subtitle.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
            const SizedBox(height: Space.u16),
            OutlinedButton.icon(
              onPressed: _busy ? null : _enableContacts,
              icon: const Icon(Icons.contacts_outlined, size: Sizes.iconSm),
              label: const Text('دوّر على أصحابك'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorLine(String text) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        Space.u8,
        Space.u16,
        Space.u8,
      ),
      child: Text(
        text,
        style: context.typography.subtitle.copyWith(
          color: context.colors.danger,
        ),
      ),
    );
  }

  /// زرار «التالي»: دايرة خضرا في ركن الشاشة بعدد المختارين جوّاها، زي
  /// واتساب أندرويد — مش شريط عريض بعرض الشاشة. الرقم جوّه الدايرة بيتغير
  /// مع كل اختيار، والدايرة رمادية ومعطّلة لحد ما يختار واحد.
  Widget _nextBar() {
    final int picked = _picked.length;
    final bool enabled = picked > 0;
    final Color fill =
        enabled ? context.colors.success : context.colors.border;
    final Color ink =
        enabled ? context.colors.onSuccess : context.colors.textDisabled;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.all(Space.u16),
        child: Align(
          alignment: AlignmentDirectional.bottomEnd,
          child: Semantics(
            button: true,
            enabled: enabled,
            label: 'التالي',
            child: Material(
              color: fill,
              shape: const CircleBorder(),
              child: InkWell(
                key: const Key('new-group-next'),
                customBorder: const CircleBorder(),
                onTap: enabled
                    ? () => setState(() {
                          _step = _Step.name;
                          _error = null;
                        })
                    : null,
                child: SizedBox(
                  width: NewGroupMetrics.nextFab,
                  height: NewGroupMetrics.nextFab,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      // السهم بيتقلب في RTL مع الاتجاه (matchTextDirection).
                      Icon(Icons.arrow_forward_rounded,
                          size: NewGroupMetrics.nextFabIcon, color: ink),
                      const SizedBox(width: Space.u4),
                      Text(
                        '$picked',
                        style: context.typography.button.copyWith(color: ink),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _nameStep() {
    final title = _title.text.trim();
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: Space.u24),
      children: <Widget>[
        Center(
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              GestureDetector(
                onTap: _busy ? null : _pickPhoto,
                child: _photo == null
                    ? UserAvatar(
                        isGroup: true,
                        name: title.isEmpty ? 'مجموعة' : title,
                        radius: Sizes.avatarLg / 2,
                      )
                    : ClipOval(
                        child: Image.memory(
                          _photo!,
                          width: Sizes.avatarLg,
                          height: Sizes.avatarLg,
                          fit: BoxFit.cover,
                        ),
                      ),
              ),
              PositionedDirectional(
                bottom: -Space.u2,
                end: -Space.u2,
                child: Material(
                  color: context.colors.primary,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _busy ? null : _pickPhoto,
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
          ),
        ),
        const SizedBox(height: Space.u16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.u16),
          child: TextField(
            controller: _title,
            autofocus: true,
            // الاسم اتقفل على السيرفر وقت الإنشاء؛ تعديله هنا بعد كده
            // بيدّي عنوان مش مطابق للمجموعة اللي اتفتحت.
            enabled: !_locked,
            maxLength: GroupNameScreen.maxLength,
            onChanged: (_) => setState(() => _error = null),
            decoration: const InputDecoration(
              labelText: 'اسم المجموعة',
              helperText: 'الأعضاء بيشوفوا الاسم ده',
            ),
          ),
        ),
        const SizedBox(height: Space.u8),
        // الرقم بيحسبني أنا كمان، فالقايمة لازم تعرضني — «الأعضاء (٢)»
        // وقايمة فيها عضو واحد تناقض بيخلّي المستخدم يشك في العدّ.
        SettingsSectionLabel('الأعضاء (${_picked.length + 1})'),
        SettingsCard(
          children: <Widget>[
            ListTile(
              minTileHeight: NewGroupMetrics.rowMinHeight,
              leading: UserAvatar(
                uid: widget.me.id,
                name: widget.me.displayName.isEmpty
                    ? widget.me.username
                    : widget.me.displayName,
                radius: NewGroupMetrics.rowAvatar / 2,
              ),
              title: Text(
                widget.me.displayName.isEmpty
                    ? widget.me.username
                    : widget.me.displayName,
                style: context.typography.listTitle.copyWith(
                  fontSize: NewGroupMetrics.nameTitleSize,
                  color: context.colors.textPrimary,
                ),
              ),
              subtitle: Text(
                'أنت',
                style: context.typography.subtitle.copyWith(
                  fontSize: NewGroupMetrics.secondarySize,
                  color: context.colors.textSecondary,
                ),
              ),
            ),
            for (final c in _picked)
              ListTile(
                minTileHeight: NewGroupMetrics.rowMinHeight,
                leading: UserAvatar(
                  uid: c.userId,
                  name: c.displayName.isEmpty ? c.username : c.displayName,
                  radius: NewGroupMetrics.rowAvatar / 2,
                ),
                title: Text(
                  c.displayName.isEmpty ? c.username : c.displayName,
                  style: context.typography.listTitle.copyWith(
                    fontSize: NewGroupMetrics.nameTitleSize,
                    color: context.colors.textPrimary,
                  ),
                ),
                subtitle: c.username.isEmpty
                    ? null
                    : Text(
                        atHandle(c.username),
                        style: context.typography.subtitle.copyWith(
                          fontSize: NewGroupMetrics.secondarySize,
                          color: context.colors.textSecondary,
                        ),
                      ),
                trailing: IconButton(
                  tooltip: 'شيله',
                  icon: const Icon(Icons.close),
                  // بعد الإنشاء، الشيل هنا مش بيوصل للسيرفر — بيقفل بدل ما
                  // يوعد بحاجة مش هتحصل.
                  onPressed: _busy || _locked
                      ? null
                      : () => setState(() => _picked.remove(c)),
                ),
              ),
          ],
        ),
        if (_error != null) _errorLine(_error!),
        Padding(
          padding: const EdgeInsets.all(Space.u16),
          child: SizedBox(
            width: double.infinity,
            height: Sizes.touchTargetMin,
            child: AppFilledButton(
              // الاسم فاضي = مفيش مجموعة. الزرار كان مفعّل (أخضر) والضغط
              // بيرفض بخطأ — دعوة للغلط. واتساب بيقفله.
              onPressed: _busy || (!_locked && _title.text.trim().isEmpty)
                  ? null
                  : _create,
              child: _busy
                  ? const SizedBox(
                      width: Space.u20,
                      height: Space.u20,
                      child: CircularProgressIndicator(strokeWidth: Sizes.borderWidth * 2),
                    )
                  : Text(_locked ? 'إعادة رفع الصورة' : 'إنشاء المجموعة'),
            ),
          ),
        ),
      ],
    );
  }
}

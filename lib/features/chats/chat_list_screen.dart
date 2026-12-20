import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../data/models/chat_summary.dart';
import '../../data/notification_service.dart';
import '../../data/permission_service.dart';
import '../../data/push_service.dart';
import '../permissions/permission_prompt.dart';
import '../permissions/xiaomi_guide_screen.dart';
import '../../theme/app_theme.dart';
import '../../data/contact_match_service.dart';
import '../../data/contacts_consent.dart';
import '../../data/draft_store.dart';
import '../../data/outbox.dart';
import '../../data/outbox_flusher.dart';
import '../../theme/design_tokens.dart';
import '../chat/chat_photo_avatar.dart';
import 'starred_screen.dart';
import '../chat/chat_screen.dart';
import '../profile/profile_screen.dart';

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({
    super.key,
    required this.repository,
    required this.auth,
    required this.me,
  });

  final ChatRepository repository;
  final AuthService auth;
  final AppUser me;

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> with WidgetsBindingObserver {
  List<ChatSummary>? _chats;
  Map<String, ChatFlags> _flags = <String, ChatFlags>{};

  /// مسودات مكتوبة ومش مبعوتة — بتتعرض في مكان آخر رسالة.
  Map<String, String> _drafts = <String, String>{};
  final DraftStore _draftStore = DraftStore();

  /// اللي أنا حاظرهم — محادثاتهم الفردية مش بتظهر في القايمة.
  Set<String> _blocked = <String>{};

  /// بحث في نص الرسايل عبر كل المحادثات (على السيرفر).
  List<MessageSearchHit> _hits = <MessageSearchHit>[];
  bool _hitsLoading = false;
  bool _hitsUnavailable = false;
  Timer? _searchDebounce;
  String _hitsQuery = '';

  /// فلاتر البحث: النوع والمدى الزمني. السيرفر بياخدها كبارامترات.
  String? _hitsType;
  int _hitsDays = 0;

  /// بحث في قايمة المحادثات — بالاسم أو بآخر رسالة.
  bool _searching = false;
  final TextEditingController _searchQuery = TextEditingController();
  String? _error;
  bool _loading = true;
  bool _busy = false;
  StreamSubscription<String>? _pushOpenSub;
  Timer? _refreshTimer;
  int _flushTick = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    unawaited(_loadDrafts());
    unawaited(_loadBlocked());
    _startTimer();
    // تسجيل توكن الإشعارات (لو Firebase مظبوط). أي فشل بيتبلع جوه الخدمة.
    unawaited(PushService.instance.start(widget.me.id, widget.repository));
    // الدوس على إشعار بيفتح المحادثة بتاعته — سواء التطبيق كان في الخلفية
    // أو مقفول خالص (getInitialMessage بترجّعها مرة واحدة عند الفتح).
    _pushOpenSub = PushService.instance.chatOpens.listen(_openFromPush);
    // إشعار اتفتح والتطبيق كان مقفول خالص: الحدث بييجي قبل ما الشاشة
    // تكون مستمعة، فبناخد المحادثة المستنية من PushService.
    final pending = PushService.instance.takePendingChat();
    if (pending != null) {
      unawaited(_openFromPush(pending));
    }
    // إذن الإشعارات بعد تسجيل الدخول، مش قبل أول إطار.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_askNotificationPermission());
      unawaited(_maybeShowXiaomiGuide());
    });
  }

  /// إذن الإشعارات بعد أول دخول.
  ///
  /// الخدمة الموحّدة هي اللي بتقرر: لو الإذن مفتوح مفيش أي حوار، ولو
  /// اتسأل قبل كده بتطلب من النظام على طول، ولو بقى مقفول نهائيًا بتقول
  /// للمستخدم يفتح الإعدادات بدل ما تزعجه كل مرة.
  Future<void> _askNotificationPermission() async {
    try {
      final service = PermissionService.instance;
      // من غير منصة (اختبار) مفيش حاجة تتطلب.
      if (!await service.supported) return;
      if (await service.status(AppPermission.notifications) ==
          PermissionState.granted) {
        if (mounted) {
          await NotificationService.instance.maybeAskBatteryExemption(context);
        }
        return;
      }
      // استنى شوية عشان الحوار ما يطلعش فوق شاشة بتتفتح لسه.
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (!mounted) return;
      final outcome = await askForPermission(
        context,
        AppPermission.notifications,
      );
      if (!mounted) return;
      if (outcome == PermissionOutcome.granted) {
        await NotificationService.instance.maybeAskBatteryExemption(context);
      }
    } catch (_) {
      // أي فشل هنا مش حرج
    }
  }

  /// توجيه شاومي: بيظهر مرة واحدة بس، وللمستخدمين اللي على شاومي.
  Future<void> _maybeShowXiaomiGuide() async {
    try {
      final service = PermissionService.instance;
      if (!await service.supported) return;
      if (!await service.shouldShowXiaomiGuide()) return;
      await Future<void>.delayed(const Duration(milliseconds: 1400));
      if (!mounted) return;
      await service.markXiaomiGuideSeen();
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const XiaomiGuideScreen()),
      );
    } catch (_) {
      // شاشة التوجيه تحسين، مش شرط
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    unawaited(_pushOpenSub?.cancel());
    super.dispose();
  }

  // القايمة مش مشتركة في realtime (عشان ما نستهلكش اتصالات): بنحدّثها كل 20
  // ثانية وهي مفتوحة، وأول ما التطبيق يرجع من الخلفية.
  void _startTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) {
        _load(silent: true);
        // كل تالت دورة (دقيقة) بنحاول نفرّغ الطابور كمان: الرسالة المستنية
        // ما ينفعش تستنى المستخدم يفتح الشات بالظبط.
        _flushTick++;
        if (_flushTick % 3 == 0) unawaited(_flushOutbox());
      },
    );
  }

  void _stopTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  // نبضة الحضور بقت في PresenceService: مالك واحد، كل 20 ثانية، من أول
  // تسجيل دخول لآخر خروج. الشاشة دي ما بقتش تبعت touch_last_seen خالص.

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load(silent: true);
      _startTimer();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _stopTimer();
    }
  }

  /// بيفرّغ طابور الرسايل المستنية لكل المحادثات.
  ///
  /// بيتنادى مع فتح القايمة (أول ما التطبيق يفتح والنت رجع) وكل دقيقة
  /// وهو شغال. قبل كده النص كان بيتبعت بس لو فتحت الشات، والصورة كانت
  /// بتضيع خالص.
  Future<void> _flushOutbox() async {
    final pending = await Outbox.instance.all();
    if (pending.isEmpty) return;
    await OutboxFlusher.flush(repository: widget.repository, uid: widget.me.id);
    if (mounted) _load(silent: true);
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _searchQuery.clear();
        _hits = <MessageSearchHit>[];
        _hitsQuery = '';
      }
    });
  }

  /// بحث في نص الرسايل: بعد ما المستخدم يسكت 400ms، وعلى السيرفر.
  void _scheduleSearch() {
    _searchDebounce?.cancel();
    final query = _searchQuery.text.trim();
    if (query.length < 2) {
      setState(() {
        _hits = <MessageSearchHit>[];
        _hitsQuery = '';
      });
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      unawaited(_runSearch(query));
    });
  }

  Future<void> _runSearch(String query) async {
    setState(() {
      _hitsLoading = true;
      _hitsQuery = query;
    });
    try {
      final hits = await widget.repository.searchAllMessages(
        query,
        type: _hitsType,
        from: _hitsDays == 0
            ? null
            : DateTime.now().subtract(Duration(days: _hitsDays)),
      );
      if (!mounted || _hitsQuery != query) return;
      setState(() {
        _hits = hits;
        _hitsLoading = false;
        _hitsUnavailable = false;
      });
    } catch (_) {
      if (!mounted) return;
      // الترحيل لسه ما اتطبقش: بنقولها صريح بدل ما نقول "مفيش نتايج".
      setState(() {
        _hits = <MessageSearchHit>[];
        _hitsLoading = false;
        _hitsUnavailable = true;
      });
    }
  }

  Future<void> _openHit(MessageSearchHit hit) async {
    final chats = _chats ?? <ChatSummary>[];
    ChatSummary? chat;
    for (final c in chats) {
      if (c.id == hit.chatId) chat = c;
    }
    if (chat == null) {
      _toast('المحادثة دي مش في القايمة');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          repository: widget.repository,
          me: widget.me,
          chat: chat!,
          initialMessageId: hit.messageId,
        ),
      ),
    );
    if (mounted) _load(silent: true);
  }

  /// القايمة بعد الفلترة. البحث محلي لأن القايمة كلها في الذاكرة أصلاً.
  ///
  /// المحادثات الفردية اللي حاظر طرفها مش بتظهر — الحظر لازم يبان في
  /// المكان اللي المستخدم بيتوقع يشوفه، مش بس يمنع الإرسال.
  List<ChatSummary> _filtered(List<ChatSummary> chats) {
    final visible = chats.where((c) {
      if (c.isGroup || _blocked.isEmpty) return true;
      for (final id in c.memberIds) {
        if (id != widget.me.id && _blocked.contains(id)) return false;
      }
      return true;
    }).toList();

    final q = _searchQuery.text.trim().toLowerCase();
    if (!_searching || q.isEmpty) return visible;
    return visible.where((c) {
      final title = c.titleFor(widget.me.id).toLowerCase();
      final last = c.lastMessageText.toLowerCase();
      return title.contains(q) || last.contains(q);
    }).toList();
  }

  /// فتح محادثة جاية من إشعار. لو القايمة لسه ما اتحمّلتش، بنحمّلها الأول.
  Future<void> _openFromPush(String chatId) async {
    var chats = _chats;
    if (chats == null) {
      try {
        chats = await widget.repository.loadChats();
      } catch (_) {
        return;
      }
    }
    final match = chats.where((c) => c.id == chatId).toList();
    if (match.isEmpty) return; // اتشالت أو مش عضو فيها
    if (!mounted) return;
    await _open(match.first);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final chats = await widget.repository.loadChats();
      // الحالة دي إضافية: لو الترحيل لسه ما اتطبقش، القائمة تفضل شغالة
      Map<String, ChatFlags> flags = <String, ChatFlags>{};
      try {
        flags = await widget.repository.loadChatFlags();
      } catch (_) {}
      if (!mounted) return;
      NotificationService.instance.setMutedChats(
        flags.entries.where((e) => e.value.muted).map((e) => e.key).toSet(),
      );
      // المثبّت الأول، وبعد كده الأحدث
      chats.sort((a, b) {
        final ap = flags[a.id]?.pinned ?? false;
        final bp = flags[b.id]?.pinned ?? false;
        if (ap != bp) return ap ? -1 : 1;
        final at = a.lastMessageAt;
        final bt = b.lastMessageAt;
        if (at == null && bt == null) return 0;
        if (at == null) return 1;
        if (bt == null) return -1;
        return bt.compareTo(at);
      });
      unawaited(_flushOutbox());
      setState(() {
        _chats = chats;
        _flags = flags;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent) _error = AuthService.arabicError(e);
      });
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _open(ChatSummary chat) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          repository: widget.repository,
          me: widget.me,
          chat: chat,
        ),
      ),
    );
    if (mounted) {
      _load(silent: true);
      unawaited(_loadDrafts());
      unawaited(_loadBlocked());
    }
  }

  Future<void> _loadBlocked() async {
    try {
      final ids = await widget.repository.myBlockedIds();
      if (!mounted) return;
      setState(() => _blocked = ids.toSet());
    } catch (_) {
      // مش حرج
    }
  }

  Future<void> _loadDrafts() async {
    final drafts = await _draftStore.loadAll();
    if (!mounted) return;
    setState(() => _drafts = drafts);
  }

  Future<void> _startDirect() async {
    final username = await _askUsername();
    if (username == null || username.isEmpty) return;

    setState(() => _busy = true);
    try {
      final user = await widget.repository.findByUsername(username);
      if (user == null) {
        _toast('مفيش حد بالاسم ده');
        return;
      }
      if (user.id == widget.me.id) {
        _toast('ده اسمك انت');
        return;
      }
      final chatId = await widget.repository.createDirectChat(user.id);
      if (!mounted) return;
      await _open(
        ChatSummary(
          id: chatId,
          type: ChatType.direct,
          title: '',
          myRole: ChatRole.owner,
          seq: 0,
          members: [
            ChatMemberInfo(
              userId: widget.me.id,
              role: ChatRole.owner,
              username: widget.me.username,
              displayName: widget.me.displayName,
            ),
            ChatMemberInfo(
              userId: user.id,
              role: ChatRole.member,
              username: user.username,
              displayName: user.displayName,
            ),
          ],
        ),
      );
    } catch (e) {
      _toast(AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// "من الأصحاب": بيقرا دفتر التليفونات، يبعت بصمات الأرقام، ويعرض
  /// اللي عندهم حساب. مفيش رقم بيطلع من الموبايل.
  /// شرح صريح لما بيطلع من الجهاز. مفيش وعد بالخصوصية هنا، لأن
  /// بصمة رقم موبايل سهلة المطابقة بالرقم بالتجربة.
  Future<bool> _askContactsConsent() async {
    if (await ContactsConsent.isEnabled()) return true;
    if (!mounted) return false;

    final agreed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تلاقي أصحابك من التليفونات؟'),
        content: const Text(
          'بنقرا أرقام التليفونات على جهازك، وبنحوّل كل رقم لبصمة (كود مشفّر) على الموبايل نفسه، والبصمات بس هي اللي بتطلع.\n\n'
          'البصمة مش الرقم، بس أي حد عنده البصمة يقدر يطابقها بالرقم بالتجربة. يعني اعتبرها معلومة عن الرقم، مش سر.\n\n'
          'مش بنبعت الأسماء ولا أي حاجة تانية. الغرض حاجة واحدة: نلاقي أصحابك اللي عندهم حساب في التطبيق. تقدر تقفلها في أي وقت من البروفايل.',
        ),
        actions: [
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

    if (agreed == true) {
      await ContactsConsent.enable();
      return true;
    }
    await ContactsConsent.disable();
    return false;
  }

  Future<void> _startFromContacts() async {
    final allowed = await _askContactsConsent();
    if (!allowed) {
      if (mounted) _toast('مقفولة. تقدر تفتحها من البروفايل لو حبيت.');
      return;
    }
    setState(() => _busy = true);
    List<ContactMatch> matches = const <ContactMatch>[];
    Map<String, String> names = <String, String>{};
    var denied = false;
    try {
      names = await ContactMatchService.instance.contactHashes();
      if (names.isEmpty) {
        denied = true;
      } else {
        // السيرفر بيقبل 500 بصمة في النداء الواحد — بنبعت أول 500 بدل
        // ما نضرب السقف ونرجع بخطأ.
        final found = await widget.repository.matchContacts(
          names.keys.take(500).toList(),
        );
        matches = found
            .map((m) => ContactMatch(
                  userId: m.userId,
                  username: m.username,
                  displayName: m.displayName,
                  contactName: names[m.hash] ?? '',
                  hash: m.hash,
                ))
            .toList();
      }
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;

    if (denied) {
      _toast('محتاج إذن التليفونات عشان نلاقي أصحابك');
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('من الأصحاب'),
        content: SizedBox(
          width: double.maxFinite,
          child: matches.isEmpty
              ? const Text('مفيش حد من أصحابك عنده حساب لسه. ابعتله كود دعوة.')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: matches.length,
                  itemBuilder: (_, index) {
                    final m = matches[index];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Tokens.accentCyanSoft,
                        child: Text(
                          m.displayName.isEmpty ? '?' : m.displayName.substring(0, 1),
                          style: const TextStyle(color: Tokens.accentCyan),
                        ),
                      ),
                      title: Text(m.displayName.isEmpty ? m.username : m.displayName),
                      subtitle: Text(
                        m.contactName.isEmpty
                            ? '@${m.username}'
                            : '@${m.username} · ${m.contactName}',
                        style: Tokens.caption,
                      ),
                      onTap: () {
                        Navigator.of(dialogContext).pop();
                        unawaited(_openWithUser(m));
                      },
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
  }

  /// فتح شات مباشر مع مستخدم عرفناه من المطابقة.
  Future<void> _openWithUser(ContactMatch match) async {
    setState(() => _busy = true);
    try {
      final chatId = await widget.repository.createDirectChat(match.userId);
      if (!mounted) return;
      await _open(
        ChatSummary(
          id: chatId,
          type: ChatType.direct,
          title: '',
          myRole: ChatRole.owner,
          seq: 0,
          members: [
            ChatMemberInfo(
              userId: widget.me.id,
              role: ChatRole.owner,
              username: widget.me.username,
              displayName: widget.me.displayName,
            ),
            ChatMemberInfo(
              userId: match.userId,
              role: ChatRole.member,
              username: match.username,
              displayName: match.displayName,
            ),
          ],
        ),
      );
    } catch (e) {
      _toast(AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startGroup() async {
    final draft = await _askGroup();
    if (draft == null) return;

    setState(() => _busy = true);
    try {
      final members = <AppUser>[];
      for (final name in draft.usernames) {
        final user = await widget.repository.findByUsername(name);
        if (user == null) {
          _toast('مش لاقي: $name');
          return;
        }
        if (user.id != widget.me.id) members.add(user);
      }
      if (members.isEmpty) {
        _toast('محتاج عضو واحد على الأقل');
        return;
      }

      final chatId = await widget.repository.createGroupChat(
        draft.title,
        members.map((m) => m.id).toList(),
      );
      if (!mounted) return;

      await _open(
        ChatSummary(
          id: chatId,
          type: ChatType.group,
          title: draft.title,
          myRole: ChatRole.owner,
          seq: 0,
          members: [
            ChatMemberInfo(
              userId: widget.me.id,
              role: ChatRole.owner,
              username: widget.me.username,
              displayName: widget.me.displayName,
            ),
            for (final m in members)
              ChatMemberInfo(
                userId: m.id,
                role: ChatRole.member,
                username: m.username,
                displayName: m.displayName,
              ),
          ],
        ),
      );
    } catch (e) {
      _toast(AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askUsername() {
    return showDialog<String>(
      context: context,
      builder: (_) => const _UsernameDialog(),
    );
  }

  Future<_GroupDraft?> _askGroup() {
    return showDialog<_GroupDraft>(
      context: context,
      builder: (_) => const _GroupDialog(),
    );
  }

  void _showNewChatSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_add_alt_1, color: Tokens.accentCyan),
              title: const Text('محادثة جديدة'),
              subtitle: const Text('باسم المستخدم'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _startDirect();
              },
            ),
            ListTile(
              leading: const Icon(Icons.people_outline, color: Tokens.accentCyan),
              title: const Text('من الأصحاب'),
              subtitle: const Text('اللي عندهم حساب في تليفونك'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _startFromContacts();
              },
            ),
            ListTile(
              leading: const Icon(Icons.group_add, color: Tokens.accentCyan),
              title: const Text('مجموعة جديدة'),
              subtitle: const Text('باسم + أعضاء'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _startGroup();
              },
            ),
          ],
        ),
      ),
    );
  }

  String _timeLabel(DateTime? at) {
    if (at == null) return '';
    final local = at.toLocal();
    final now = DateTime.now();
    final isToday = local.year == now.year && local.month == now.month && local.day == now.day;
    if (isToday) {
      return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    }
    final yesterday = now.subtract(const Duration(days: 1));
    final isYesterday =
        local.year == yesterday.year && local.month == yesterday.month && local.day == yesterday.day;
    if (isYesterday) return 'أمس';
    return '${local.day}/${local.month}';
  }

  /// قسم نتايج البحث في نص الرسايل.
  List<Widget> _buildHitSection() {
    final items = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(
          Tokens.s16, Tokens.s16, Tokens.s16, Tokens.s8,
        ),
        child: Text(
          'رسايل فيها "${_hitsQuery}"',
          style: Tokens.label,
        ),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Tokens.s16),
        child: Row(
          children: <Widget>[
            for (final entry in <String?, String>{
              null: 'الكل',
              'text': 'نص',
              'image': 'صور',
              'file': 'ملفات',
              'voice': 'صوت',
            }.entries)
              Padding(
                padding: const EdgeInsets.only(left: Tokens.s8),
                child: ChoiceChip(
                  label: Text(entry.value, style: Tokens.caption),
                  selected: _hitsType == entry.key,
                  onSelected: (_) {
                    setState(() => _hitsType = entry.key);
                    unawaited(_runSearch(_hitsQuery));
                  },
                ),
              ),
            for (final entry in <int, String>{
              0: 'أي وقت',
              1: 'اليوم',
              7: 'أسبوع',
              30: 'شهر',
            }.entries)
              Padding(
                padding: const EdgeInsets.only(left: Tokens.s8),
                child: ChoiceChip(
                  label: Text(entry.value, style: Tokens.caption),
                  selected: _hitsDays == entry.key,
                  onSelected: (_) {
                    setState(() => _hitsDays = entry.key);
                    unawaited(_runSearch(_hitsQuery));
                  },
                ),
              ),
          ],
        ),
      ),
    ];
    if (_hitsLoading) {
      items.add(const Padding(
        padding: EdgeInsets.all(Tokens.s16),
        child: Center(child: CircularProgressIndicator()),
      ));
      return items;
    }
    if (_hitsUnavailable) {
      items.add(Padding(
        padding: const EdgeInsets.all(Tokens.s16),
        child: Text(
          'البحث في الرسايل مش متاح دلوقتي — جرّب تاني بعد شوية.',
          style: Tokens.caption,
        ),
      ));
      return items;
    }
    if (_hits.isEmpty) {
      items.add(Padding(
        padding: const EdgeInsets.all(Tokens.s16),
        child: Text('مفيش رسالة فيها الكلمة دي', style: Tokens.caption),
      ));
      return items;
    }
    for (final hit in _hits) {
      items.add(ListTile(
        onTap: () => _openHit(hit),
        leading: const Icon(Icons.chat_bubble_outline, color: Tokens.textSecondary),
        title: Text(
          hit.chatTitle.isEmpty ? 'محادثة' : hit.chatTitle,
          style: Tokens.bodyStrong,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          hit.senderName.isEmpty ? hit.snippet : '${hit.senderName}: ${hit.snippet}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Tokens.caption,
        ),
        trailing: Text(
          _timeLabel(hit.createdAt),
          style: Tokens.caption.copyWith(color: Tokens.textSecondary),
        ),
      ));
    }
    return items;
  }

  Widget _buildTile(ChatSummary chat) {
    final title = chat.titleFor(widget.me.id);
    final preview = chat.lastMessageText.trim();
    final mine = chat.lastSenderId == widget.me.id;
    final draft = (_drafts[chat.id] ?? '').trim();
    final subtitle = draft.isNotEmpty
        ? 'مسودة: $draft'
        : preview.isEmpty
            ? (chat.isGroup ? '${chat.members.length} أعضاء' : 'ابدأ الكلام')
            : '${mine ? 'انت: ' : (chat.isGroup ? '${chat.nameOf(chat.lastSenderId ?? '')}: ' : '')}$preview';

    final unread = chat.unreadCount;

    return ListTile(
      onTap: () => _open(chat),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Tokens.s16,
        vertical: Tokens.s4,
      ),
      leading: chat.isGroup && (chat.photoUrl ?? '').isNotEmpty
          ? ChatPhotoAvatar(
              path: chat.photoUrl,
              radius: 26,
              fallback: const Icon(Icons.groups, color: Tokens.accentCyan, size: 24),
            )
          : CircleAvatar(
        radius: 26,
        backgroundColor: chat.isGroup ? Tokens.surface3 : Tokens.accentCyanSoft,
        child: chat.isGroup
            ? const Icon(Icons.groups, color: Tokens.accentCyan, size: 24)
            : title == deletedAccountLabel
                ? const Icon(
                    Icons.person_off_outlined,
                    color: Tokens.textSecondary,
                    size: 22,
                  )
                : Text(
                    title.isEmpty ? '?' : title.substring(0, 1),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Tokens.accentCyan,
                ),
              ),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Tokens.bodyStrong.copyWith(
                color: unread > 0 ? Tokens.textPrimary : Tokens.textUnreadPreview,
              ),
            ),
          ),
          if (_flags[chat.id]?.muted ?? false)
            const Padding(
              padding: EdgeInsets.only(right: Tokens.s4),
              child: Icon(Icons.notifications_off_outlined, size: 15, color: Tokens.textMuted),
            ),
          if (unread > 0)
            Container(
              margin: const EdgeInsets.only(right: Tokens.s6),
              padding: const EdgeInsets.symmetric(
                horizontal: Tokens.s6,
                vertical: 1,
              ),
              constraints: const BoxConstraints(minWidth: 20),
              decoration: BoxDecoration(
                color: Tokens.accentCrimson,
                borderRadius: BorderRadius.circular(Tokens.rBadge),
              ),
              child: Text(
                unread > 99 ? '99+' : '$unread',
                textAlign: TextAlign.center,
                style: Tokens.caption.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            ),
          const SizedBox(width: Tokens.s6),
          Text(
            _timeLabel(chat.lastMessageAt),
            style: Tokens.caption.copyWith(
              color: unread > 0 ? Tokens.accentCyan : Tokens.textSecondary,
            ),
          ),
        ],
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Tokens.label.copyWith(
          color: unread > 0 ? Tokens.textUnreadPreview : Tokens.textSecondary,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chats = _chats;
    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchQuery,
                autofocus: true,
                onChanged: (_) {
                  setState(() {});
                  _scheduleSearch();
                },
                style: Tokens.body,
                decoration: const InputDecoration(
                  hintText: 'دوّر على محادثة أو رسالة',
                  border: InputBorder.none,
                ),
              )
            : const Text('رسايل'),
        actions: [
          IconButton(
            tooltip: _searching ? 'اقفل البحث' : 'دوّر',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: _toggleSearch,
          ),
          IconButton(
            tooltip: 'المحفوظات',
            icon: const Icon(Icons.star_border),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => StarredScreen(repository: widget.repository),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'بروفايلك',
            icon: const Icon(Icons.person_outline),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ProfileScreen(
                    repository: widget.repository,
                    auth: widget.auth,
                    me: widget.me,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _busy ? null : _showNewChatSheet,
        backgroundColor: AppTheme.seed,
        child: const Icon(Icons.chat_bubble_outline, color: Colors.white),
      ),
      body: _buildBody(chats),
    );
  }

  Widget _buildBody(List<ChatSummary>? chats) {
    if (_loading && chats == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && chats == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: Colors.redAccent),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _load, child: const Text('جرّب تاني')),
            ],
          ),
        ),
      );
    }
    if (chats == null || chats.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.forum_outlined, size: 64, color: AppTheme.textMuted),
              SizedBox(height: 16),
              Text(
                'مفيش محادثات لسه',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              SizedBox(height: 8),
              Text(
                'دوس على الزرار تحت وابدأ محادثة باسم صاحبك.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textMuted, height: 1.6),
              ),
            ],
          ),
        ),
      );
    }

    final visible = _filtered(chats);
    final showHits = _searching && _hitsQuery.isNotEmpty;
    if (visible.isEmpty && _searching && !showHits) {
      return Center(
        child: Text('مفيش محادثة بالاسم ده', style: Tokens.caption),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: <Widget>[
          for (final chat in visible) _buildTile(chat),
          if (showHits) ..._buildHitSection(),
        ],
      ),
    );
  }
}

class _GroupDraft {
  const _GroupDraft(this.title, this.usernames);

  final String title;
  final List<String> usernames;
}

/// حوارات بتملك الـ controllers بتاعتها وبتتخلص منها مع نفسها.
class _UsernameDialog extends StatefulWidget {
  const _UsernameDialog();

  @override
  State<_UsernameDialog> createState() => _UsernameDialogState();
}

class _UsernameDialogState extends State<_UsernameDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('محادثة جديدة'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textDirection: TextDirection.ltr,
        decoration: const InputDecoration(labelText: 'اسم المستخدم', prefixText: '@'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('افتح'),
        ),
      ],
    );
  }
}

class _GroupDialog extends StatefulWidget {
  const _GroupDialog();

  @override
  State<_GroupDialog> createState() => _GroupDialogState();
}

class _GroupDialogState extends State<_GroupDialog> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _names = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _names.dispose();
    super.dispose();
  }

  void _submit() {
    final list = _names.text
        .split(',')
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toList();
    if (_title.text.trim().isEmpty || list.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pop(_GroupDraft(_title.text.trim(), list));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('مجموعة جديدة'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'اسم المجموعة'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _names,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'أعضاء',
              helperText: 'افصل بينهم بفاصلة: ali, sara',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(onPressed: _submit, child: const Text('أنشئ')),
      ],
    );
  }
}
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../data/models/chat_summary.dart';
import '../../data/notification_service.dart';
import '../../data/push_service.dart';
import '../../theme/app_theme.dart';
import '../../data/contact_match_service.dart';
import '../../data/contacts_consent.dart';
import '../../data/draft_store.dart';
import '../../data/outbox.dart';
import '../../data/outbox_flusher.dart';
import '../../theme/design_tokens.dart';
import '../chat/chat_photo_avatar.dart';
import 'starred_screen.dart';
import '../chat/chat_screen.dart';
import '../profile/profile_screen.dart';

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({
    super.key,
    required this.repository,
    required this.auth,
    required this.me,
  });

  final ChatRepository repository;
  final AuthService auth;
  final AppUser me;

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> with WidgetsBindingObserver {
  List<ChatSummary>? _chats;
  Map<String, ChatFlags> _flags = <String, ChatFlags>{};

  /// مسودات مكتوبة ومش مبعوتة — بتتعرض في مكان آخر رسالة.
  Map<String, String> _drafts = <String, String>{};
  final DraftStore _draftStore = DraftStore();

  /// اللي أنا حاظرهم — محادثاتهم الفردية مش بتظهر في القايمة.
  Set<String> _blocked = <String>{};

  /// بحث في نص الرسايل عبر كل المحادثات (على السيرفر).
  List<MessageSearchHit> _hits = <MessageSearchHit>[];
  bool _hitsLoading = false;
  bool _hitsUnavailable = false;
  Timer? _searchDebounce;
  String _hitsQuery = '';

  /// فلاتر البحث: النوع والمدى الزمني. السيرفر بياخدها كبارامترات.
  String? _hitsType;
  int _hitsDays = 0;

  /// بحث في قايمة المحادثات — بالاسم أو بآخر رسالة.
  bool _searching = false;
  final TextEditingController _searchQuery = TextEditingController();
  String? _error;
  bool _loading = true;
  bool _busy = false;
  StreamSubscription<String>? _pushOpenSub;
  Timer? _refreshTimer;
  int _flushTick = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    unawaited(_loadDrafts());
    unawaited(_loadBlocked());
    _startTimer();
    // تسجيل توكن الإشعارات (لو Firebase مظبوط). أي فشل بيتبلع جوه الخدمة.
    unawaited(PushService.instance.start(widget.me.id, widget.repository));
    // الدوس على إشعار بيفتح المحادثة بتاعته — سواء التطبيق كان في الخلفية
    // أو مقفول خالص (getInitialMessage بترجّعها مرة واحدة عند الفتح).
    _pushOpenSub = PushService.instance.chatOpens.listen(_openFromPush);
    // إشعار اتفتح والتطبيق كان مقفول خالص: الحدث بييجي قبل ما الشاشة
    // تكون مستمعة، فبناخد المحادثة المستنية من PushService.
    final pending = PushService.instance.takePendingChat();
    if (pending != null) {
      unawaited(_openFromPush(pending));
    }
    // إذن الإشعارات بعد تسجيل الدخول، مش قبل أول إطار.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_askNotificationPermission());
    });
  }

  /// إذن الإشعارات: شرح بالعربي الأول، وبعدين طلب النظام — مرة واحدة،
  /// وبعدها بنسأل النظام كل مرة (لو المستخدم رفض من إعدادات النظام).
  Future<void> _askNotificationPermission() async {
    const askedKey = 'notif_permission_asked_v1';
    try {
      // من غير بلجن إشعارات (اختبار أو جهاز غريب) مفيش حاجة تتطلب.
      if (!NotificationService.instance.available) return;
      // لو الإذن متفعّل خلاص، مفيش داعي لأي حوار.
      if (await NotificationService.instance.notificationsEnabled()) {
        if (mounted) {
          await NotificationService.instance.maybeAskBatteryExemption(context);
        }
        return;
      }
      // استنى شوية عشان الحوار ما يطلعش فوق شاشة بتتفتح لسه.
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (!mounted) return;
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(askedKey) == true) {
        await NotificationService.instance.requestPermission();
        if (mounted) {
          await NotificationService.instance.maybeAskBatteryExemption(context);
        }
        return;
      }
      if (!mounted) return;
      final allow = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('عشان الرسايل توصلك'),
          content: const Text(
            'محتاجين إذن الإشعارات عشان نعرفك بالرسالة الجديدة وقت ما التطبيق '
            'مقفول أو في الخلفية. لو رفضت، التطبيق شغال عادي — بس مش هيوصلك تنبيه.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('مش دلوقتي'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('سماح'),
            ),
          ],
        ),
      );
      await prefs.setBool(askedKey, true);
      if (allow == true) {
        await NotificationService.instance.requestPermission();
      }
      if (mounted) {
        await NotificationService.instance.maybeAskBatteryExemption(context);
      }
    } catch (_) {
      // أي فشل هنا مش حرج
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    unawaited(_pushOpenSub?.cancel());
    super.dispose();
  }

  // القايمة مش مشتركة في realtime (عشان ما نستهلكش اتصالات): بنحدّثها كل 20
  // ثانية وهي مفتوحة، وأول ما التطبيق يرجع من الخلفية.
  void _startTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) {
        _load(silent: true);
        // كل تالت دورة (دقيقة) بنحاول نفرّغ الطابور كمان: الرسالة المستنية
        // ما ينفعش تستنى المستخدم يفتح الشات بالظبط.
        _flushTick++;
        if (_flushTick % 3 == 0) unawaited(_flushOutbox());
      },
    );
  }

  void _stopTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  // نبضة الحضور بقت في PresenceService: مالك واحد، كل 20 ثانية، من أول
  // تسجيل دخول لآخر خروج. الشاشة دي ما بقتش تبعت touch_last_seen خالص.

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _load(silent: true);
      _startTimer();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _stopTimer();
    }
  }

  /// بيفرّغ طابور الرسايل المستنية لكل المحادثات.
  ///
  /// بيتنادى مع فتح القايمة (أول ما التطبيق يفتح والنت رجع) وكل دقيقة
  /// وهو شغال. قبل كده النص كان بيتبعت بس لو فتحت الشات، والصورة كانت
  /// بتضيع خالص.
  Future<void> _flushOutbox() async {
    final pending = await Outbox.instance.all();
    if (pending.isEmpty) return;
    await OutboxFlusher.flush(repository: widget.repository, uid: widget.me.id);
    if (mounted) _load(silent: true);
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _searchQuery.clear();
        _hits = <MessageSearchHit>[];
        _hitsQuery = '';
      }
    });
  }

  /// بحث في نص الرسايل: بعد ما المستخدم يسكت 400ms، وعلى السيرفر.
  void _scheduleSearch() {
    _searchDebounce?.cancel();
    final query = _searchQuery.text.trim();
    if (query.length < 2) {
      setState(() {
        _hits = <MessageSearchHit>[];
        _hitsQuery = '';
      });
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      unawaited(_runSearch(query));
    });
  }

  Future<void> _runSearch(String query) async {
    setState(() {
      _hitsLoading = true;
      _hitsQuery = query;
    });
    try {
      final hits = await widget.repository.searchAllMessages(
        query,
        type: _hitsType,
        from: _hitsDays == 0
            ? null
            : DateTime.now().subtract(Duration(days: _hitsDays)),
      );
      if (!mounted || _hitsQuery != query) return;
      setState(() {
        _hits = hits;
        _hitsLoading = false;
        _hitsUnavailable = false;
      });
    } catch (_) {
      if (!mounted) return;
      // الترحيل لسه ما اتطبقش: بنقولها صريح بدل ما نقول "مفيش نتايج".
      setState(() {
        _hits = <MessageSearchHit>[];
        _hitsLoading = false;
        _hitsUnavailable = true;
      });
    }
  }

  Future<void> _openHit(MessageSearchHit hit) async {
    final chats = _chats ?? <ChatSummary>[];
    ChatSummary? chat;
    for (final c in chats) {
      if (c.id == hit.chatId) chat = c;
    }
    if (chat == null) {
      _toast('المحادثة دي مش في القايمة');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          repository: widget.repository,
          me: widget.me,
          chat: chat!,
          initialMessageId: hit.messageId,
        ),
      ),
    );
    if (mounted) _load(silent: true);
  }

  /// القايمة بعد الفلترة. البحث محلي لأن القايمة كلها في الذاكرة أصلاً.
  ///
  /// المحادثات الفردية اللي حاظر طرفها مش بتظهر — الحظر لازم يبان في
  /// المكان اللي المستخدم بيتوقع يشوفه، مش بس يمنع الإرسال.
  List<ChatSummary> _filtered(List<ChatSummary> chats) {
    final visible = chats.where((c) {
      if (c.isGroup || _blocked.isEmpty) return true;
      for (final id in c.memberIds) {
        if (id != widget.me.id && _blocked.contains(id)) return false;
      }
      return true;
    }).toList();

    final q = _searchQuery.text.trim().toLowerCase();
    if (!_searching || q.isEmpty) return visible;
    return visible.where((c) {
      final title = c.titleFor(widget.me.id).toLowerCase();
      final last = c.lastMessageText.toLowerCase();
      return title.contains(q) || last.contains(q);
    }).toList();
  }

  /// فتح محادثة جاية من إشعار. لو القايمة لسه ما اتحمّلتش، بنحمّلها الأول.
  Future<void> _openFromPush(String chatId) async {
    var chats = _chats;
    if (chats == null) {
      try {
        chats = await widget.repository.loadChats();
      } catch (_) {
        return;
      }
    }
    final match = chats.where((c) => c.id == chatId).toList();
    if (match.isEmpty) return; // اتشالت أو مش عضو فيها
    if (!mounted) return;
    await _open(match.first);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final chats = await widget.repository.loadChats();
      // الحالة دي إضافية: لو الترحيل لسه ما اتطبقش، القائمة تفضل شغالة
      Map<String, ChatFlags> flags = <String, ChatFlags>{};
      try {
        flags = await widget.repository.loadChatFlags();
      } catch (_) {}
      if (!mounted) return;
      NotificationService.instance.setMutedChats(
        flags.entries.where((e) => e.value.muted).map((e) => e.key).toSet(),
      );
      // المثبّت الأول، وبعد كده الأحدث
      chats.sort((a, b) {
        final ap = flags[a.id]?.pinned ?? false;
        final bp = flags[b.id]?.pinned ?? false;
        if (ap != bp) return ap ? -1 : 1;
        final at = a.lastMessageAt;
        final bt = b.lastMessageAt;
        if (at == null && bt == null) return 0;
        if (at == null) return 1;
        if (bt == null) return -1;
        return bt.compareTo(at);
      });
      unawaited(_flushOutbox());
      setState(() {
        _chats = chats;
        _flags = flags;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent) _error = AuthService.arabicError(e);
      });
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _open(ChatSummary chat) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(
          repository: widget.repository,
          me: widget.me,
          chat: chat,
        ),
      ),
    );
    if (mounted) {
      _load(silent: true);
      unawaited(_loadDrafts());
      unawaited(_loadBlocked());
    }
  }

  Future<void> _loadBlocked() async {
    try {
      final ids = await widget.repository.myBlockedIds();
      if (!mounted) return;
      setState(() => _blocked = ids.toSet());
    } catch (_) {
      // مش حرج
    }
  }

  Future<void> _loadDrafts() async {
    final drafts = await _draftStore.loadAll();
    if (!mounted) return;
    setState(() => _drafts = drafts);
  }

  Future<void> _startDirect() async {
    final username = await _askUsername();
    if (username == null || username.isEmpty) return;

    setState(() => _busy = true);
    try {
      final user = await widget.repository.findByUsername(username);
      if (user == null) {
        _toast('مفيش حد بالاسم ده');
        return;
      }
      if (user.id == widget.me.id) {
        _toast('ده اسمك انت');
        return;
      }
      final chatId = await widget.repository.createDirectChat(user.id);
      if (!mounted) return;
      await _open(
        ChatSummary(
          id: chatId,
          type: ChatType.direct,
          title: '',
          myRole: ChatRole.owner,
          seq: 0,
          members: [
            ChatMemberInfo(
              userId: widget.me.id,
              role: ChatRole.owner,
              username: widget.me.username,
              displayName: widget.me.displayName,
            ),
            ChatMemberInfo(
              userId: user.id,
              role: ChatRole.member,
              username: user.username,
              displayName: user.displayName,
            ),
          ],
        ),
      );
    } catch (e) {
      _toast(AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// "من الأصحاب": بيقرا دفتر التليفونات، يبعت بصمات الأرقام، ويعرض
  /// اللي عندهم حساب. مفيش رقم بيطلع من الموبايل.
  /// شرح صريح لما بيطلع من الجهاز. مفيش وعد بالخصوصية هنا، لأن
  /// بصمة رقم موبايل سهلة المطابقة بالرقم بالتجربة.
  Future<bool> _askContactsConsent() async {
    if (await ContactsConsent.isEnabled()) return true;
    if (!mounted) return false;

    final agreed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تلاقي أصحابك من التليفونات؟'),
        content: const Text(
          'بنقرا أرقام التليفونات على جهازك، وبنحوّل كل رقم لبصمة (كود مشفّر) على الموبايل نفسه، والبصمات بس هي اللي بتطلع.\n\n'
          'البصمة مش الرقم، بس أي حد عنده البصمة يقدر يطابقها بالرقم بالتجربة. يعني اعتبرها معلومة عن الرقم، مش سر.\n\n'
          'مش بنبعت الأسماء ولا أي حاجة تانية. الغرض حاجة واحدة: نلاقي أصحابك اللي عندهم حساب في التطبيق. تقدر تقفلها في أي وقت من البروفايل.',
        ),
        actions: [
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

    if (agreed == true) {
      await ContactsConsent.enable();
      return true;
    }
    await ContactsConsent.disable();
    return false;
  }

  Future<void> _startFromContacts() async {
    final allowed = await _askContactsConsent();
    if (!allowed) {
      if (mounted) _toast('مقفولة. تقدر تفتحها من البروفايل لو حبيت.');
      return;
    }
    setState(() => _busy = true);
    List<ContactMatch> matches = const <ContactMatch>[];
    Map<String, String> names = <String, String>{};
    var denied = false;
    try {
      names = await ContactMatchService.instance.contactHashes();
      if (names.isEmpty) {
        denied = true;
      } else {
        // السيرفر بيقبل 500 بصمة في النداء الواحد — بنبعت أول 500 بدل
        // ما نضرب السقف ونرجع بخطأ.
        final found = await widget.repository.matchContacts(
          names.keys.take(500).toList(),
        );
        matches = found
            .map((m) => ContactMatch(
                  userId: m.userId,
                  username: m.username,
                  displayName: m.displayName,
                  contactName: names[m.hash] ?? '',
                  hash: m.hash,
                ))
            .toList();
      }
    } catch (e) {
      if (mounted) _toast(AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;

    if (denied) {
      _toast('محتاج إذن التليفونات عشان نلاقي أصحابك');
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('من الأصحاب'),
        content: SizedBox(
          width: double.maxFinite,
          child: matches.isEmpty
              ? const Text('مفيش حد من أصحابك عنده حساب لسه. ابعتله كود دعوة.')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: matches.length,
                  itemBuilder: (_, index) {
                    final m = matches[index];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Tokens.accentCyanSoft,
                        child: Text(
                          m.displayName.isEmpty ? '?' : m.displayName.substring(0, 1),
                          style: const TextStyle(color: Tokens.accentCyan),
                        ),
                      ),
                      title: Text(m.displayName.isEmpty ? m.username : m.displayName),
                      subtitle: Text(
                        m.contactName.isEmpty
                            ? '@${m.username}'
                            : '@${m.username} · ${m.contactName}',
                        style: Tokens.caption,
                      ),
                      onTap: () {
                        Navigator.of(dialogContext).pop();
                        unawaited(_openWithUser(m));
                      },
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
  }

  /// فتح شات مباشر مع مستخدم عرفناه من المطابقة.
  Future<void> _openWithUser(ContactMatch match) async {
    setState(() => _busy = true);
    try {
      final chatId = await widget.repository.createDirectChat(match.userId);
      if (!mounted) return;
      await _open(
        ChatSummary(
          id: chatId,
          type: ChatType.direct,
          title: '',
          myRole: ChatRole.owner,
          seq: 0,
          members: [
            ChatMemberInfo(
              userId: widget.me.id,
              role: ChatRole.owner,
              username: widget.me.username,
              displayName: widget.me.displayName,
            ),
            ChatMemberInfo(
              userId: match.userId,
              role: ChatRole.member,
              username: match.username,
              displayName: match.displayName,
            ),
          ],
        ),
      );
    } catch (e) {
      _toast(AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startGroup() async {
    final draft = await _askGroup();
    if (draft == null) return;

    setState(() => _busy = true);
    try {
      final members = <AppUser>[];
      for (final name in draft.usernames) {
        final user = await widget.repository.findByUsername(name);
        if (user == null) {
          _toast('مش لاقي: $name');
          return;
        }
        if (user.id != widget.me.id) members.add(user);
      }
      if (members.isEmpty) {
        _toast('محتاج عضو واحد على الأقل');
        return;
      }

      final chatId = await widget.repository.createGroupChat(
        draft.title,
        members.map((m) => m.id).toList(),
      );
      if (!mounted) return;

      await _open(
        ChatSummary(
          id: chatId,
          type: ChatType.group,
          title: draft.title,
          myRole: ChatRole.owner,
          seq: 0,
          members: [
            ChatMemberInfo(
              userId: widget.me.id,
              role: ChatRole.owner,
              username: widget.me.username,
              displayName: widget.me.displayName,
            ),
            for (final m in members)
              ChatMemberInfo(
                userId: m.id,
                role: ChatRole.member,
                username: m.username,
                displayName: m.displayName,
              ),
          ],
        ),
      );
    } catch (e) {
      _toast(AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askUsername() {
    return showDialog<String>(
      context: context,
      builder: (_) => const _UsernameDialog(),
    );
  }

  Future<_GroupDraft?> _askGroup() {
    return showDialog<_GroupDraft>(
      context: context,
      builder: (_) => const _GroupDialog(),
    );
  }

  void _showNewChatSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_add_alt_1, color: Tokens.accentCyan),
              title: const Text('محادثة جديدة'),
              subtitle: const Text('باسم المستخدم'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _startDirect();
              },
            ),
            ListTile(
              leading: const Icon(Icons.people_outline, color: Tokens.accentCyan),
              title: const Text('من الأصحاب'),
              subtitle: const Text('اللي عندهم حساب في تليفونك'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _startFromContacts();
              },
            ),
            ListTile(
              leading: const Icon(Icons.group_add, color: Tokens.accentCyan),
              title: const Text('مجموعة جديدة'),
              subtitle: const Text('باسم + أعضاء'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _startGroup();
              },
            ),
          ],
        ),
      ),
    );
  }

  String _timeLabel(DateTime? at) {
    if (at == null) return '';
    final local = at.toLocal();
    final now = DateTime.now();
    final isToday = local.year == now.year && local.month == now.month && local.day == now.day;
    if (isToday) {
      return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    }
    final yesterday = now.subtract(const Duration(days: 1));
    final isYesterday =
        local.year == yesterday.year && local.month == yesterday.month && local.day == yesterday.day;
    if (isYesterday) return 'أمس';
    return '${local.day}/${local.month}';
  }

  /// قسم نتايج البحث في نص الرسايل.
  List<Widget> _buildHitSection() {
    final items = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(
          Tokens.s16, Tokens.s16, Tokens.s16, Tokens.s8,
        ),
        child: Text(
          'رسايل فيها "${_hitsQuery}"',
          style: Tokens.label,
        ),
      ),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Tokens.s16),
        child: Row(
          children: <Widget>[
            for (final entry in <String?, String>{
              null: 'الكل',
              'text': 'نص',
              'image': 'صور',
              'file': 'ملفات',
              'voice': 'صوت',
            }.entries)
              Padding(
                padding: const EdgeInsets.only(left: Tokens.s8),
                child: ChoiceChip(
                  label: Text(entry.value, style: Tokens.caption),
                  selected: _hitsType == entry.key,
                  onSelected: (_) {
                    setState(() => _hitsType = entry.key);
                    unawaited(_runSearch(_hitsQuery));
                  },
                ),
              ),
            for (final entry in <int, String>{
              0: 'أي وقت',
              1: 'اليوم',
              7: 'أسبوع',
              30: 'شهر',
            }.entries)
              Padding(
                padding: const EdgeInsets.only(left: Tokens.s8),
                child: ChoiceChip(
                  label: Text(entry.value, style: Tokens.caption),
                  selected: _hitsDays == entry.key,
                  onSelected: (_) {
                    setState(() => _hitsDays = entry.key);
                    unawaited(_runSearch(_hitsQuery));
                  },
                ),
              ),
          ],
        ),
      ),
    ];
    if (_hitsLoading) {
      items.add(const Padding(
        padding: EdgeInsets.all(Tokens.s16),
        child: Center(child: CircularProgressIndicator()),
      ));
      return items;
    }
    if (_hitsUnavailable) {
      items.add(Padding(
        padding: const EdgeInsets.all(Tokens.s16),
        child: Text(
          'البحث في الرسايل مش متاح دلوقتي — جرّب تاني بعد شوية.',
          style: Tokens.caption,
        ),
      ));
      return items;
    }
    if (_hits.isEmpty) {
      items.add(Padding(
        padding: const EdgeInsets.all(Tokens.s16),
        child: Text('مفيش رسالة فيها الكلمة دي', style: Tokens.caption),
      ));
      return items;
    }
    for (final hit in _hits) {
      items.add(ListTile(
        onTap: () => _openHit(hit),
        leading: const Icon(Icons.chat_bubble_outline, color: Tokens.textSecondary),
        title: Text(
          hit.chatTitle.isEmpty ? 'محادثة' : hit.chatTitle,
          style: Tokens.bodyStrong,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          hit.senderName.isEmpty ? hit.snippet : '${hit.senderName}: ${hit.snippet}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Tokens.caption,
        ),
        trailing: Text(
          _timeLabel(hit.createdAt),
          style: Tokens.caption.copyWith(color: Tokens.textSecondary),
        ),
      ));
    }
    return items;
  }

  Widget _buildTile(ChatSummary chat) {
    final title = chat.titleFor(widget.me.id);
    final preview = chat.lastMessageText.trim();
    final mine = chat.lastSenderId == widget.me.id;
    final draft = (_drafts[chat.id] ?? '').trim();
    final subtitle = draft.isNotEmpty
        ? 'مسودة: $draft'
        : preview.isEmpty
            ? (chat.isGroup ? '${chat.members.length} أعضاء' : 'ابدأ الكلام')
            : '${mine ? 'انت: ' : (chat.isGroup ? '${chat.nameOf(chat.lastSenderId ?? '')}: ' : '')}$preview';

    final unread = chat.unreadCount;

    return ListTile(
      onTap: () => _open(chat),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Tokens.s16,
        vertical: Tokens.s4,
      ),
      leading: chat.isGroup && (chat.photoUrl ?? '').isNotEmpty
          ? ChatPhotoAvatar(
              path: chat.photoUrl,
              radius: 26,
              fallback: const Icon(Icons.groups, color: Tokens.accentCyan, size: 24),
            )
          : CircleAvatar(
        radius: 26,
        backgroundColor: chat.isGroup ? Tokens.surface3 : Tokens.accentCyanSoft,
        child: chat.isGroup
            ? const Icon(Icons.groups, color: Tokens.accentCyan, size: 24)
            : title == deletedAccountLabel
                ? const Icon(
                    Icons.person_off_outlined,
                    color: Tokens.textSecondary,
                    size: 22,
                  )
                : Text(
                    title.isEmpty ? '?' : title.substring(0, 1),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Tokens.accentCyan,
                ),
              ),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Tokens.bodyStrong.copyWith(
                color: unread > 0 ? Tokens.textPrimary : Tokens.textUnreadPreview,
              ),
            ),
          ),
          if (_flags[chat.id]?.muted ?? false)
            const Padding(
              padding: EdgeInsets.only(right: Tokens.s4),
              child: Icon(Icons.notifications_off_outlined, size: 15, color: Tokens.textMuted),
            ),
          if (unread > 0)
            Container(
              margin: const EdgeInsets.only(right: Tokens.s6),
              padding: const EdgeInsets.symmetric(
                horizontal: Tokens.s6,
                vertical: 1,
              ),
              constraints: const BoxConstraints(minWidth: 20),
              decoration: BoxDecoration(
                color: Tokens.accentCrimson,
                borderRadius: BorderRadius.circular(Tokens.rBadge),
              ),
              child: Text(
                unread > 99 ? '99+' : '$unread',
                textAlign: TextAlign.center,
                style: Tokens.caption.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
            ),
          const SizedBox(width: Tokens.s6),
          Text(
            _timeLabel(chat.lastMessageAt),
            style: Tokens.caption.copyWith(
              color: unread > 0 ? Tokens.accentCyan : Tokens.textSecondary,
            ),
          ),
        ],
      ),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Tokens.label.copyWith(
          color: unread > 0 ? Tokens.textUnreadPreview : Tokens.textSecondary,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chats = _chats;
    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchQuery,
                autofocus: true,
                onChanged: (_) {
                  setState(() {});
                  _scheduleSearch();
                },
                style: Tokens.body,
                decoration: const InputDecoration(
                  hintText: 'دوّر على محادثة أو رسالة',
                  border: InputBorder.none,
                ),
              )
            : const Text('رسايل'),
        actions: [
          IconButton(
            tooltip: _searching ? 'اقفل البحث' : 'دوّر',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: _toggleSearch,
          ),
          IconButton(
            tooltip: 'المحفوظات',
            icon: const Icon(Icons.star_border),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => StarredScreen(repository: widget.repository),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'بروفايلك',
            icon: const Icon(Icons.person_outline),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ProfileScreen(
                    repository: widget.repository,
                    auth: widget.auth,
                    me: widget.me,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _busy ? null : _showNewChatSheet,
        backgroundColor: AppTheme.seed,
        child: const Icon(Icons.chat_bubble_outline, color: Colors.white),
      ),
      body: _buildBody(chats),
    );
  }

  Widget _buildBody(List<ChatSummary>? chats) {
    if (_loading && chats == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && chats == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: Colors.redAccent),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(onPressed: _load, child: const Text('جرّب تاني')),
            ],
          ),
        ),
      );
    }
    if (chats == null || chats.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.forum_outlined, size: 64, color: AppTheme.textMuted),
              SizedBox(height: 16),
              Text(
                'مفيش محادثات لسه',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              SizedBox(height: 8),
              Text(
                'دوس على الزرار تحت وابدأ محادثة باسم صاحبك.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textMuted, height: 1.6),
              ),
            ],
          ),
        ),
      );
    }

    final visible = _filtered(chats);
    final showHits = _searching && _hitsQuery.isNotEmpty;
    if (visible.isEmpty && _searching && !showHits) {
      return Center(
        child: Text('مفيش محادثة بالاسم ده', style: Tokens.caption),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: <Widget>[
          for (final chat in visible) _buildTile(chat),
          if (showHits) ..._buildHitSection(),
        ],
      ),
    );
  }
}

class _GroupDraft {
  const _GroupDraft(this.title, this.usernames);

  final String title;
  final List<String> usernames;
}

/// حوارات بتملك الـ controllers بتاعتها وبتتخلص منها مع نفسها.
class _UsernameDialog extends StatefulWidget {
  const _UsernameDialog();

  @override
  State<_UsernameDialog> createState() => _UsernameDialogState();
}

class _UsernameDialogState extends State<_UsernameDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('محادثة جديدة'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textDirection: TextDirection.ltr,
        decoration: const InputDecoration(labelText: 'اسم المستخدم', prefixText: '@'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('افتح'),
        ),
      ],
    );
  }
}

class _GroupDialog extends StatefulWidget {
  const _GroupDialog();

  @override
  State<_GroupDialog> createState() => _GroupDialogState();
}

class _GroupDialogState extends State<_GroupDialog> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _names = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _names.dispose();
    super.dispose();
  }

  void _submit() {
    final list = _names.text
        .split(',')
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toList();
    if (_title.text.trim().isEmpty || list.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pop(_GroupDraft(_title.text.trim(), list));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('مجموعة جديدة'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'اسم المجموعة'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _names,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
              labelText: 'أعضاء',
              helperText: 'افصل بينهم بفاصلة: ali, sara',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(onPressed: _submit, child: const Text('أنشئ')),
      ],
    );
  }
}

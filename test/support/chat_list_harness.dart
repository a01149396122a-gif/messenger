// Harness للأحداث الحقيقية: سيرفر مصغّر فيه seq وlast_read وrealtime
// بيتأخر/يتكرر/يضيع — عشان التست يمسك عيوب زي «الشارة بتعدّ ١ في برست
// رسايل» بدل ما يؤكد داتا جاهزة.
//
// الاستخدام:
//   final h = ChatListHarness();
//   await h.pump(tester);
//   h.server.insertBurst('c1', count: 3);   // السيرفر: seq +3 في معاملة واحدة
//   h.emitMessageChanged('c1');             // العميل: حدث واحد زي البث الحقيقي
//   await h.settle(tester);
//   expect(h.badge('c1'), '٣');
//
// القاعدة: التست بيتكلم مع الـharness بس — مفيش fixture بيتبني في التست.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

/// صف محادثة على «السيرفر»: الحقيقة الوحيدة اللي العميل المفروض يعرضها.
class ServerChat {
  ServerChat({
    required this.id,
    required this.title,
    this.seq = 0,
    this.myLastRead = 0,
    this.lastMessageText = 'آخر رسالة',
    this.lastMessageAt,
    this.senderId = 'friend',
    this.memberIds = const <String>['me', 'friend'],
  });

  final String id;
  final String title;
  int seq;
  int myLastRead;
  String lastMessageText;
  DateTime? lastMessageAt;
  String senderId;
  final List<String> memberIds;

  /// غير المقروء الحقيقي: seq المحادثة ناقص آخر قراءة (زي الـview).
  int unreadFor(String viewer) =>
      viewer == 'me' ? (seq - myLastRead).clamp(0, 1 << 30) : 0;

  ChatSummary toSummary(String viewer) => ChatSummary(
        id: id,
        type: ChatType.direct,
        title: title,
        myRole: ChatRole.member,
        seq: seq,
        myLastReadSeq: myLastRead,
        unreadCount: unreadFor(viewer),
        members: [
          for (final m in memberIds)
            ChatMemberInfo(
              userId: m,
              role: m == 'me' ? ChatRole.owner : ChatRole.member,
              username: m,
              displayName: m,
            ),
        ],
        lastMessageText: lastMessageText,
        lastMessageAt: lastMessageAt ?? DateTime(2026, 12, 27, 12),
        lastSenderId: senderId,
      );
}

/// ريبو بيقرا من [ServerChat] الحيّة، وبيسجّل كل نداء.
class RealtimeRepository extends FakeRepository {
  RealtimeRepository(this.server) : super(chats: <ChatSummary>[]);

  final List<ServerChat> server;

  /// عدد القراءات اللي بترجع صف قديم (السيرفر لسه ما لحقش الـseq الجديد).
  /// ده اللي بيعمل «الشارة بتصحّ لوحدها لما رسالة جديدة توصل».
  int staleReads = 0;

  /// آخر صف اترجع لكل محادثة — التست بيقارن بيه.
  final Map<String, int> lastServedSeq = <String, int>{};

  ServerChat? _row(String id) {
    for (final c in server) {
      if (c.id == id) return c;
    }
    return null;
  }

  @override
  Future<List<ChatSummary>> loadChats({int offset = 0, int limit = 50}) async {
    // بنسجّل أول seq اتعرض للشاشة، عشان `staleReads` تعرف ترجّع «الصف
    // اللي كان على الشاشة قبل البرست» مش seq جديد.
    for (final c in server) {
      lastServedSeq.putIfAbsent(c.id, () => c.seq);
    }
    final rows = server.map((c) => c.toSummary(me.id)).toList();
    if (offset >= rows.length) return <ChatSummary>[];
    final end = (offset + limit) > rows.length ? rows.length : offset + limit;
    return rows.sublist(offset, end);
  }

  @override
  Future<ChatSummary?> loadChat(String id) async {
    final c = _row(id);
    if (c == null) return null;
    if (staleReads > 0) {
      staleReads--;
      // صف «قديم»: seq اللي كان على الشاشة قبل البرست (مش الجديد).
      // بنستخدم الـ constructor بدل copyWith لأنه مش مضمون على ChatSummary.
      final staleSeq =
          (lastServedSeq[id] ?? (c.seq > 0 ? c.seq - 1 : 0)).clamp(0, c.seq);
      // **مهم:** مش بنحدّث lastServedSeq هنا. لو حدّثناه، القراءة اللي بعدها
      // هتفتكر إن القديم هو الحالي والتصحيح مش هيبان.
      return ChatSummary(
        id: c.id,
        type: ChatType.direct,
        title: c.title,
        myRole: ChatRole.member,
        seq: staleSeq,
        myLastReadSeq: c.myLastRead,
        unreadCount: (staleSeq - c.myLastRead).clamp(0, 1 << 30),
        members: c.toSummary(me.id).members,
        lastMessageText: c.lastMessageText,
        lastMessageAt: c.lastMessageAt,
        lastSenderId: c.senderId,
      );
    }
    lastServedSeq[id] = c.seq;
    return c.toSummary(me.id);
  }

  @override
  Future<int> markRead({required String chatId, required int seq}) async {
    final c = _row(chatId);
    if (c == null) return 0;
    c.myLastRead = seq > c.seq ? c.seq : seq;
    return c.myLastRead;
  }
}

/// شاشة القايمة + السيرفر المصغّر + الأحداث، في كائن واحد.
class ChatListHarness {
  ChatListHarness({List<ServerChat>? chats})
      : server = chats ?? <ServerChat>[] {
    repository = RealtimeRepository(server);
  }

  final List<ServerChat> server;
  late final RealtimeRepository repository;

  final StreamController<Map<String, dynamic>> _messages =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _chatList =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<String> _reconnect = StreamController<String>.broadcast();

  /// أحداث واقفة: بيحاكي الشبكة اللي قطعت والـrealtime اللي وقف.
  /// الأحداث اللي بتتبعت وهو مقفول بتتضيّع (زي الحقيقة).
  bool dropEvents = false;

  /// رسالة واحدة وصلت (زي `message_changed`).
  void emitMessageChanged(String chatId) {
    if (dropEvents) return;
    _messages.add(<String, dynamic>{'chat_id': chatId});
  }

  /// حدث قديم وصل متأخر: seq أقدم من اللي على الشاشة.
  void emitStaleMessageChanged(String chatId) {
    if (dropEvents) return;
    _messages.add(<String, dynamic>{'chat_id': chatId, 'seq': 0});
  }

  /// المحادثة بقت موجودة عندي (جروب جديد) — `chat_changed`.
  void emitChatChanged(String chatId) =>
      _chatList.add(<String, dynamic>{'chat_id': chatId});

  /// النت رجع: الشاشة بتعيد التحميل وتفرّغ الطابور.
  void emitReconnect() {
    dropEvents = false;
    _reconnect.add('me');
  }

  /// برست: السيرفر بيزوّد seq بعدد الرسايل في «معاملة واحدة»، والعميل
  /// بياخد حدث واحد بس — ده السيناريو اللي الشارة بتغلط فيه.
  void burst(String chatId, {int count = 3, String? text}) {
    final c = server.firstWhere((x) => x.id == chatId);
    c.seq += count;
    c.lastMessageText = text ?? 'رسالة ${c.seq}';
    c.lastMessageAt = DateTime(2026, 12, 27, 12, c.seq % 60);
    emitMessageChanged(chatId);
  }

  Future<void> pump(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // مخزن «غير مقروء اليدوية» مقيّد بالمستخدم الحالي (`_scope`)، ومن غير
    // السطر ده العلامة بتتحفظ تحت 'anon' والشاشة بتقرا تحت 'me'.
    LocalMessageStore.currentUser = repository.me.id;
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repository,
        auth: AuthService(),
        me: repository.me,
        messageChanges: _messages.stream,
        chatListChanges: _chatList.stream,
        reconnections: _reconnect.stream,
      ),
    ));
    await tester.pumpAndSettle();
  }

  /// بيسيب الـdebounce (٤٠٠ مللي في الشاشة) والقوايم تمشي.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  /// نص الشارة الظاهرة، أو null لو مفيش شارة.
  ///
  /// بتتقرا بمفتاح ثابت على الشارة نفسها (`unread_badge_<id>`) — الـfinder
  /// القديم كان بيدوّر على أول Text أرقام في الصف، وبيغلط لو فيه وقت أو
  /// اسم بأرقام.
  String? badge(String chatId) {
    final f = find.byKey(ValueKey<String>('unread_badge_$chatId'));
    if (f.evaluate().isEmpty) return null;
    final w = f.evaluate().first.widget;
    if (w is Text) return w.data?.trim();
    final inner = find.descendant(of: f, matching: find.byType(Text));
    if (inner.evaluate().isEmpty) return null;
    return (inner.evaluate().first.widget as Text).data?.trim();
  }

  /// ٥ أحداث لنفس الرسالة: ممنوع يعملوا ٥ نداءات ولا يزوّدوا الشارة.
  void emitDuplicateEvents(String chatId, {int times = 5}) {
    for (var i = 0; i < times; i++) {
      emitMessageChanged(chatId);
    }
  }

  /// أنا بعتّ من جهاز تاني: seq بيزيد وآخر قراءة بتزيد معاه، فالشارة صفر.
  void burstFromMe(String chatId, {int count = 2}) {
    final c = server.firstWhere((x) => x.id == chatId);
    c.seq += count;
    c.myLastRead = c.seq;
    c.senderId = 'me';
    c.lastMessageText = 'رسالة مني';
    emitMessageChanged(chatId);
  }

  /// آخر رسالة اتمسحت (حذف ناعم): seq ما بيرجعش، والنص بيتفضّى.
  void deleteLastMessage(String chatId) {
    final c = server.firstWhere((x) => x.id == chatId);
    c.lastMessageText = '';
    emitMessageChanged(chatId);
  }

  Future<void> dispose() async {
    LocalMessageStore.currentUser = null;
    await _messages.close();
    await _chatList.close();
    await _reconnect.close();
  }
}

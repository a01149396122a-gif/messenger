// خلفية محاكية بـ`seq` حقيقي.
//
// `FakeRepository` بياخد الرسايل جاهزة وبيرجّع `unreadCount` محسوب قبل كده،
// فمستحيل يحاكي الحالة اللي بتكشف عدّاد غلط: رسالة بتوصل و`seq` بيزيد
// والسيرفر لسه مامشاش على `chats.seq`.
//
// الكلاس ده بيبني فوقه وبيـoverride ست دوال بس، وبيحسب غير المقروء من
// البيانات نفسها:
//   unread = عدد الرسايل اللي seq بتاعها > lastReadSeq و sender != me
// و`markRead` بيقص السقف على `serverSeq` — قراءة قديمة ماتمسحش رسالة
// لسه ماجتش.
import 'dart:async';

import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';

import 'fake_repository.dart';

class FakeSeqBackend extends FakeRepository {
  FakeSeqBackend({required super.chats, required super.messages, super.me});

  /// آخر seq على السيرفر لكل محادثة.
  final Map<String, int> serverSeq = <String, int>{};

  /// آخر seq اتقرا لكل محادثة.
  final Map<String, int> lastReadSeq = <String, int>{};

  /// كل الرسايل على السيرفر (مرتبة بالـseq).
  final Map<String, List<ChatMessage>> serverMessages =
      <String, List<ChatMessage>>{};

  final Map<String, StreamController<List<ChatMessage>>> _watchers =
      <String, StreamController<List<ChatMessage>>>{};

  void seed(String chatId, {int seq = 0, int readSeq = 0, List<ChatMessage>? rows}) {
    serverSeq[chatId] = seq;
    lastReadSeq[chatId] = readSeq;
    serverMessages[chatId] = List<ChatMessage>.of(rows ?? const <ChatMessage>[]);
  }

  /// رسالة جديدة على السيرفر: الـseq بتاعها هو اللي في الرسالة (التست
  /// بيحدده)، والسيرفر بيمشي عليه، وبتتبعت للمستمعين فورًا.
  ChatMessage deliver(ChatMessage message) {
    final int seq = message.seq;
    if (seq > (serverSeq[message.chatId] ?? 0)) {
      serverSeq[message.chatId] = seq;
    }
    serverMessages.putIfAbsent(message.chatId, () => <ChatMessage>[]).add(message);
    _watchers[message.chatId]
        ?.add(List<ChatMessage>.of(serverMessages[message.chatId]!));
    return message;
  }

  /// عدد غير المقروء الحقيقي: الرسايل اللي بعد آخر قراءة ومش مني.
  int unreadOf(String chatId) {
    final int read = lastReadSeq[chatId] ?? 0;
    final String meId = me.id;
    return serverMessages[chatId]
            ?.where((ChatMessage m) => m.seq > read && m.senderId != meId)
            .length ??
        0;
  }

  ChatSummary _summary(ChatSummary base, String chatId) {
    final List<ChatMessage> rows = serverMessages[chatId] ?? const <ChatMessage>[];
    final ChatMessage? last = rows.isEmpty ? null : rows.last;
    return base.copyWith(
      seq: serverSeq[chatId] ?? base.seq,
      myLastReadSeq: lastReadSeq[chatId] ?? 0,
      unreadCount: unreadOf(chatId),
      lastMessageText: last?.content ?? base.lastMessageText,
      lastMessageAt: last?.createdAt ?? base.lastMessageAt,
    );
  }

  @override
  Future<List<ChatSummary>> loadChats({int offset = 0, int limit = 50}) async {
    final List<ChatSummary> all = await super.loadChats(offset: 0, limit: 1000);
    final List<ChatSummary> out = all
        .map((ChatSummary c) => _summary(c, c.id))
        .toList(growable: false);
    if (offset >= out.length) return <ChatSummary>[];
    final int end = (offset + limit) > out.length ? out.length : offset + limit;
    return out.sublist(offset, end);
  }

  @override
  Future<ChatSummary?> loadChat(String chatId) async {
    final ChatSummary? base = await super.loadChat(chatId);
    if (base == null) return null;
    return _summary(base, chatId);
  }

  @override
  Stream<List<ChatMessage>> watchMessages(
    String chatId, {
    int limit = 30,
    int afterSeq = 0,
    int afterRevision = 0,
  }) {
    final StreamController<List<ChatMessage>> controller =
        StreamController<List<ChatMessage>>.broadcast();
    _watchers[chatId] = controller;
    controller.add(List<ChatMessage>.of(serverMessages[chatId] ?? const <ChatMessage>[]));
    return controller.stream;
  }

  @override
  Future<int> markRead({required String chatId, required int seq}) async {
    final int capped = seq > (serverSeq[chatId] ?? 0) ? (serverSeq[chatId] ?? 0) : seq;
    final int current = lastReadSeq[chatId] ?? 0;
    if (capped > current) lastReadSeq[chatId] = capped;
    return lastReadSeq[chatId]!;
  }

  @override
  Future<int> markChatRead(String chatId) async {
    lastReadSeq[chatId] = serverSeq[chatId] ?? 0;
    return lastReadSeq[chatId]!;
  }

  @override
  Future<int> fetchReadCeiling(String chatId) async => lastReadSeq[chatId] ?? 0;
}

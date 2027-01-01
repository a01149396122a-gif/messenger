import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// قائمة محادثات مخصصة: اسم + المحادثات اللي جواها.
///
/// واتساب بيسمّيها «قوائم» (Lists): المستخدم بيجمع فيها ناس معيّنين ويشوفهم
/// كشريحة لوحدهم فوق قايمة المحادثات. هنا القايمة **محلية على الجهاز** زي
/// باقي تفضيلات القايمة (`ChatListsPrefs`): مفيش جدول قوائم في الـschema،
/// والقايمة شكل عرض مش بيانات بتتزامن مع حد تاني.
@immutable
class ChatCustomList {
  const ChatCustomList({
    required this.id,
    required this.name,
    required this.chatIds,
  });

  final String id;
  final String name;

  /// معرّفات المحادثات اللي في القايمة، بترتيب الإضافة.
  final List<String> chatIds;

  bool contains(String chatId) => chatIds.contains(chatId);

  ChatCustomList copyWith({String? name, List<String>? chatIds}) =>
      ChatCustomList(
        id: id,
        name: name ?? this.name,
        chatIds: chatIds ?? this.chatIds,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'chatIds': chatIds,
      };

  /// بيرجّع `null` لأي صف تالف (نسخة قديمة أو ملف اتقصّ) بدل ما يرمي.
  static ChatCustomList? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['id'];
    final Object? name = raw['name'];
    if (id is! String || id.isEmpty) return null;
    if (name is! String || name.trim().isEmpty) return null;
    final Object? ids = raw['chatIds'];
    final List<String> chatIds = ids is List
        ? ids.whereType<String>().where((String s) => s.isNotEmpty).toList()
        : <String>[];
    return ChatCustomList(id: id, name: name, chatIds: chatIds);
  }
}

/// تخزين القوائم المخصصة.
///
/// الشاشات بتقرا [lists] عن طريق `ValueListenableBuilder`، فإضافة قايمة أو
/// تغيير عضويتها بيبان في شرائح القايمة وقوائم المحادثة على طول من غير
/// إعادة تحميل.
class ChatCustomListsStore {
  ChatCustomListsStore._();

  static final ChatCustomListsStore instance = ChatCustomListsStore._();

  static const String storageKey = 'chat.custom_lists.v1';

  /// أطول اسم قايمة معقول — زي حد واتساب (٢٥ حرف).
  static const int maxNameLength = 25;

  final ValueNotifier<List<ChatCustomList>> lists =
      ValueNotifier<List<ChatCustomList>>(const <ChatCustomList>[]);

  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return;
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return;
      lists.value = decoded
          .map(ChatCustomList.fromJson)
          .whereType<ChatCustomList>()
          .toList(growable: false);
    } catch (_) {
      // تخزين تالف: بنبدأ من فاضي بدل ما الشاشة تقع.
    }
  }

  ChatCustomList? byId(String id) {
    for (final ChatCustomList list in lists.value) {
      if (list.id == id) return list;
    }
    return null;
  }

  /// بتنشئ قايمة جديدة بالاسم والمحادثات اللي فيها.
  ///
  /// الاسم الفاضي بيترجع `null`: قايمة من غير اسم مش قايمة.
  Future<ChatCustomList?> create(
    String name, {
    Iterable<String> chatIds = const <String>[],
  }) async {
    final String clean = name.trim();
    if (clean.isEmpty) return null;
    final ChatCustomList list = ChatCustomList(
      id: 'list_${DateTime.now().microsecondsSinceEpoch}',
      name: clean.length > maxNameLength
          ? clean.substring(0, maxNameLength)
          : clean,
      chatIds: <String>[
        for (final String id in chatIds)
          if (id.isNotEmpty) id,
      ],
    );
    await _save(<ChatCustomList>[...lists.value, list]);
    return list;
  }

  Future<void> rename(String id, String name) async {
    final String clean = name.trim();
    if (clean.isEmpty) return;
    await _save(<ChatCustomList>[
      for (final ChatCustomList list in lists.value)
        list.id == id
            ? list.copyWith(
                name: clean.length > maxNameLength
                    ? clean.substring(0, maxNameLength)
                    : clean,
              )
            : list,
    ]);
  }

  Future<void> remove(String id) async {
    await _save(<ChatCustomList>[
      for (final ChatCustomList list in lists.value)
        if (list.id != id) list,
    ]);
  }

  /// بتحط محادثة في القايمة أو بتشيلها.
  Future<void> setMember(String listId, String chatId, bool member) async {
    await _save(<ChatCustomList>[
      for (final ChatCustomList list in lists.value)
        if (list.id == listId)
          list.copyWith(
            chatIds: member
                ? <String>[
                    ...list.chatIds,
                    if (!list.chatIds.contains(chatId)) chatId,
                  ]
                : <String>[
                    for (final String id in list.chatIds)
                      if (id != chatId) id,
                  ],
          )
        else
          list,
    ]);
  }

  /// بتنشئ قايمة جديدة وفيها المحادثة دي على طول («إضافة إلى القائمة ←
  /// قائمة جديدة» في قايمة المحادثة).
  Future<ChatCustomList?> createWithChat(String name, String chatId) =>
      create(name, chatIds: <String>[chatId]);

  /// للاختبارات: بترجع للحالة الفاضية وتخلي `load` تقرا من التخزين تاني.
  @visibleForTesting
  Future<void> resetForTest() async {
    _loaded = false;
    lists.value = const <ChatCustomList>[];
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKey);
    } catch (_) {
      // مفيش تخزين في التست: الحالة الفاضية كفاية.
    }
  }

  Future<void> _save(List<ChatCustomList> next) async {
    lists.value = List<ChatCustomList>.unmodifiable(next);
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        storageKey,
        jsonEncode(<Map<String, Object?>>[
          for (final ChatCustomList list in next) list.toJson(),
        ]),
      );
    } catch (_) {
      // الحفظ فشل: التغيير بيفضل للجلسة دي، والقايمة مش بتبوظ.
    }
  }
}

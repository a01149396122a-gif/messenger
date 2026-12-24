import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// المحادثات المفضّلة: مجموعة معرّفات محلية.
///
/// **ليه محلي؟** زي شرائح القايمة (`ChatListsPrefs`): التنظيم الشخصي مش
/// بيانات بيشوفها الطرف التاني، ومفيش عمود ليه في السكيمة.
///
/// **مين بيقرا منها؟** `ChatListScreen` — شريحة «المفضلة» بتفلتر عليها،
/// وصف المحادثة فيه «أضف للمفضلة» / «شيل من المفضلة».
class ChatFavouritesStore {
  ChatFavouritesStore({SharedPreferences? prefs}) : _prefs = prefs;

  static final ChatFavouritesStore instance = ChatFavouritesStore();

  static const String storageKey = 'chat_favourites_v1';

  SharedPreferences? _prefs;

  /// المجموعة الحالية — الشاشة بتسمع عليها عشان الشريحة تتحدّث فورًا.
  final ValueNotifier<Set<String>> ids = ValueNotifier<Set<String>>(<String>{});

  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      final list = prefs.getStringList(storageKey);
      if (list != null) ids.value = list.toSet();
    } catch (_) {
      // مفيش تخزين: المجموعة الفاضية كفاية.
    }
  }

  bool contains(String chatId) => ids.value.contains(chatId);

  Future<void> toggle(String chatId) async {
    final next = <String>{...ids.value};
    if (!next.remove(chatId)) next.add(chatId);
    await _save(next);
  }

  /// محادثة اتمسحت/اتقفلت: بتتشال من المفضلة عشان مايفضلش معرّف ميّت.
  Future<void> forget(String chatId) async {
    if (!ids.value.contains(chatId)) return;
    final next = <String>{...ids.value}..remove(chatId);
    await _save(next);
  }

  Future<void> _save(Set<String> next) async {
    ids.value = next;
    try {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      await prefs.setStringList(storageKey, next.toList(growable: false));
    } catch (_) {
      // الحفظ فشل: الاختيار بيفضل للجلسة دي.
    }
  }
}

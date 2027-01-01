import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// المحادثات المقفولة: مجموعة معرّفات محلية.
///
/// **ليه محلي؟** زي [ChatFavouritesStore]: القفل تنظيم شخصي على الجهاز،
/// مالوش عمود في السكيمة ومش بيتبعت للسيرفر.
///
/// **ليه مجموعة واحدة مش مفتاح لكل محادثة؟** قبل كده كان
/// `chat_lock_<id>` بولي بيتكتب من شاشة «معلومات المحادثة» وبيتقرا منها
/// هي بس — يعني المفتاح كان بيحفظ حالة، ومفيش أي حد بيفلتر عليها، فالقفل
/// كان مفتاح شكله شغال ومش بيعمل حاجة. المجموعة دي بتقراها قايمة
/// المحادثات، فالقفل بقى بيخفي المحادثة فعلًا.
class ChatLockStore {
  ChatLockStore({SharedPreferences? prefs}) : _prefs = prefs;

  static final ChatLockStore instance = ChatLockStore();

  static const String storageKey = 'chat_locks_v1';

  /// مفتاح النسخة القديمة: بولي لكل محادثة. بنقراه مرة واحدة عند التحميل
  /// عشان أي محادثة اتقفلت قبل التحديث ما تضيعش، وبعدها بنمسحه.
  static const String legacyPrefix = 'chat_lock_';

  SharedPreferences? _prefs;

  /// المجموعة الحالية — القايمة بتسمع عليها عشان تتحدّث فورًا.
  final ValueNotifier<Set<String>> ids = ValueNotifier<Set<String>>(<String>{});

  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      final Set<String> next = (prefs.getStringList(storageKey) ?? <String>[])
          .toSet();
      final List<String> dead = <String>[];
      for (final String key in prefs.getKeys()) {
        if (!key.startsWith(legacyPrefix)) continue;
        if (prefs.getBool(key) == true) {
          next.add(key.substring(legacyPrefix.length));
        }
        dead.add(key);
      }
      ids.value = next;
      // المفاتيح القديمة بتتشال بعد ما القيمة اتنقلت، وإلا كان كل فتح
      // بيرجّع قفل اتشال من المجموعة.
      for (final String key in dead) {
        await prefs.remove(key);
      }
    } catch (_) {
      // مفيش تخزين: المجموعة الفاضية كفاية.
    }
  }

  bool contains(String chatId) => ids.value.contains(chatId);

  Future<void> setLocked(String chatId, bool locked) async {
    if (contains(chatId) == locked) return;
    final Set<String> next = <String>{...ids.value};
    if (locked) {
      next.add(chatId);
    } else {
      next.remove(chatId);
    }
    await _save(next);
  }

  Future<void> toggle(String chatId) => setLocked(chatId, !contains(chatId));

  /// محادثة اتمسحت: بتتشال من المجموعة عشان مايفضلش معرّف ميّت.
  Future<void> forget(String chatId) async {
    if (!contains(chatId)) return;
    final Set<String> next = <String>{...ids.value}..remove(chatId);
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

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// شريحة فلتر في قايمة المحادثات — دي اللي المستخدم بيشوفها فوق القايمة.
///
/// «الكل» مش هنا: هي أول شريحة دايمًا ومش بتتشال (من غيرها القايمة مالهاش
/// معنى). اللي هنا هي الشرائح الاختيارية اللي شاشة «القوائم» بتتحكم فيها.
enum ChatListChip {
  unread('غير مقروءة'),
  favourites('المفضلة'),
  groups('المجموعات');

  const ChatListChip(this.label);

  /// النص اللي بيتكتب على الشريحة.
  final String label;
}

/// قوائم المحادثات: أي شرائح تظهر فوق القايمة وبأي ترتيب.
///
/// **ليه محلي؟** زي باقي تفضيلات الجهاز في [AppSettingsStore]: الشكل اللي
/// المستخدم عايز يشوف بيه قايمته مش بيانات بتتزامن مع حد تاني.
///
/// **مين بيقرا منها؟** `ChatListScreen` — بيبني الشرائح من [chips] بدل ما
/// يكونوا مكتوبين بالإيد، فإطفاء شريحة من الإعدادات بيشيلها من القايمة فعلًا
/// وإعادة الترتيب بتغيّر ترتيبها.
class ChatListsPrefs {
  ChatListsPrefs._();

  static final ChatListsPrefs instance = ChatListsPrefs._();

  /// مفتاح التخزين: أسماء الشرائح بترتيبها، مفصولة بفاصلة.
  static const String keyChips = 'chat.list_chips';

  /// الشرائح الظاهرة بترتيبها. الافتراضي: الاتنين زي ما كانوا.
  final ValueNotifier<List<ChatListChip>> chips =
      ValueNotifier<List<ChatListChip>>(<ChatListChip>[
    ChatListChip.unread,
    ChatListChip.favourites,
    ChatListChip.groups,
  ]);

  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(keyChips);
      if (raw == null) return;
      chips.value = _decode(raw);
    } catch (_) {
      // مفيش تخزين: الافتراضي فوق كفاية.
    }
  }

  /// بتظهر الشريحة أو تتشال. «الكل» مش داخلة هنا خالص.
  Future<void> setVisible(ChatListChip chip, bool visible) async {
    final List<ChatListChip> next = List<ChatListChip>.of(chips.value);
    if (visible) {
      if (next.contains(chip)) return;
      next.add(chip);
    } else {
      if (!next.contains(chip)) return;
      next.remove(chip);
    }
    await _save(next);
  }

  /// بتحرّك الشريحة خطوة لفوق أو لتحت في الترتيب.
  Future<void> move(ChatListChip chip, int delta) async {
    final List<ChatListChip> next = List<ChatListChip>.of(chips.value);
    final int from = next.indexOf(chip);
    if (from < 0) return;
    final int to = from + delta;
    if (to < 0 || to >= next.length) return;
    next.removeAt(from);
    next.insert(to, chip);
    await _save(next);
  }

  /// للاختبارات: ترجع للحالة الافتراضية.
  Future<void> reset() async {
    _loaded = true;
    await _save(<ChatListChip>[
      ChatListChip.unread,
      ChatListChip.favourites,
      ChatListChip.groups,
    ]);
  }

  Future<void> _save(List<ChatListChip> next) async {
    chips.value = next;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          keyChips, next.map((ChatListChip c) => c.name).join(','));
    } catch (_) {
      // الحفظ فشل: الاختيار بيفضل للجلسة دي.
    }
  }

  /// بترجّع الشرائح من نص التخزين، وبتتجاهل أي اسم مش معروف (نسخة قديمة).
  static List<ChatListChip> _decode(String raw) {
    final List<ChatListChip> out = <ChatListChip>[];
    for (final String name in raw.split(',')) {
      for (final ChatListChip chip in ChatListChip.values) {
        if (chip.name == name.trim() && !out.contains(chip)) out.add(chip);
      }
    }
    return out;
  }
}

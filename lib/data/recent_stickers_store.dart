import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'sticker_store.dart';

/// آخر الملصقات اللي المستخدم بعتها، محفوظة على الجهاز نفسه.
///
/// ليه محلية ومش على السيرفر: تاب «الأخيرة» لازم يفتح فورًا من غير نداء
/// شبكة، ولو النت قطع الشيت بيفضل شغال. عشان كده بنخزّن المسار والـemoji
/// مع الـid، فالتاب بيترسم حتى لو الحزم لسه ما اتحمّلتش من السيرفر.
class RecentStickersStore {
  RecentStickersStore({SharedPreferences? prefs}) : _prefs = prefs;

  static const String _storageKey = 'recent_stickers_v1';

  /// المفتاح الفعلي: مربوط بمعرّف المستخدم.
  ///
  /// قبل كده كان ثابت، فحساب تاني على نفس الجهاز بيشوف آخر ملصقات الحساب
  /// الأول — ودي بيانات استخدام مش بيانات جهاز. لو مفيش مستخدم (اختبار
  /// أو قبل تسجيل الدخول) بنرجع للمفتاح القديم عشان السلوك ما يتغيّرش.
  String get _key {
    String? uid;
    try {
      uid = Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      // Supabase لسه ما اتهيّأش (اختبار): مفيش مفتاح مستخدم.
    }
    if (uid == null || uid.isEmpty) return _storageKey;
    return '${_storageKey}_$uid';
  }

  /// سقف القايمة. ٣٦ = ٦ صفوف في شبكة الملصقات بمقاس ٨٨.
  static const int maxItems = 36;

  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  /// من الأحدث للأقدم. أي صف تالف بيتشال بدل ما يوقّع الشيت.
  Future<List<StickerItem>> load() async {
    final prefs = await _instance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const <StickerItem>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <StickerItem>[];
      final items = <StickerItem>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        final id = entry['id'];
        final path = entry['path'];
        if (id is! String || path is! String) continue;
        final emojis = entry['emojis'];
        items.add(StickerItem(
          id: id,
          path: path,
          emojis: emojis is String ? emojis : '',
        ));
        if (items.length >= maxItems) break;
      }
      return items;
    } catch (_) {
      // قيمة قديمة أو مكتوبة بنسخة تانية: بنرجّع فاضي بدل ما نكسر الشيت.
      return const <StickerItem>[];
    }
  }

  /// بيحط الملصق في الأول. لو كان موجود قبل كده بيتشال من مكانه القديم،
  /// فمفيش تكرار في التاب.
  Future<List<StickerItem>> record(StickerItem sticker) async {
    final current = await load();
    final updated = <StickerItem>[
      sticker,
      ...current.where((item) => item.id != sticker.id),
    ];
    final capped = updated.length > maxItems
        ? updated.sublist(0, maxItems)
        : updated;

    final prefs = await _instance();
    await prefs.setString(
      _key,
      jsonEncode(<Map<String, String>>[
        for (final item in capped)
          <String, String>{
            'id': item.id,
            'path': item.path,
            'emojis': item.emojis,
          },
      ]),
    );
    return capped;
  }
}

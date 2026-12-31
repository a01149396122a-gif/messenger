import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// مفضلة الملصقات اللي **مش** على السيرفر: المدمجة (Fluent) والمستوردة
/// على الجهاز.
///
/// ليه محلية: جدول `sticker_favorites` بيشاور على صف في `stickers`، والملصق
/// المدمج مالوش صف هناك. قبل كده الشيت كان بيمنع «المفضلة» عن أي ملصق مش
/// على السيرفر، فمستخدم جديد (مالوش غير الحزمة المدمجة) كان تاب «المفضلة»
/// عنده فاضي للأبد والنجمة مش موجودة أصلًا.
///
/// المفتاح مربوط بمعرّف المستخدم زي [RecentStickersStore]: حساب تاني على
/// نفس الجهاز مايشوفش مفضلة الأول.
class LocalStickerFavorites {
  LocalStickerFavorites({SharedPreferences? prefs}) : _prefs = prefs;

  static const String _storageKey = 'sticker_favorites_local_v1';

  static final LocalStickerFavorites instance = LocalStickerFavorites();

  SharedPreferences? _prefs;

  String get _key {
    String? uid;
    try {
      uid = Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      // Supabase لسه ما اتهيّأش (اختبار): مفتاح عام.
    }
    if (uid == null || uid.isEmpty) return _storageKey;
    return '${_storageKey}_$uid';
  }

  Future<SharedPreferences> _instance() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  /// كل الملصقات المفضّلة محليًا، الأحدث الأول.
  Future<List<String>> load() async {
    try {
      final prefs = await _instance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return const <String>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <String>[];
      return <String>[
        for (final item in decoded)
          if (item is String && item.isNotEmpty) item,
      ];
    } catch (_) {
      // تخزين تالف أو مش متاح: المفضلة تبقى فاضية بدل ما الشيت يقع.
      return const <String>[];
    }
  }

  /// إضافة/شيل ملصق. بيرمي لو التخزين فشل، عشان الشيت يرجّع الحالة
  /// المعروضة ويقول للمستخدم إنها ما اتحفظتش.
  Future<void> set(String stickerId, {required bool favorite}) async {
    if (stickerId.isEmpty) return;
    final prefs = await _instance();
    final current = <String>[
      for (final id in await load())
        if (id != stickerId) id,
    ];
    final next = favorite ? <String>[stickerId, ...current] : current;
    final ok = await prefs.setString(_key, jsonEncode(next));
    if (!ok) throw StateError('sticker favorites write failed');
  }
}

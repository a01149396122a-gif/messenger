import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// جهة اتصال في المفضلة: عشان نقدر نتصل بيها تاني من غير ما ندور عليها.
class FavouriteCall {
  const FavouriteCall({
    required this.peerId,
    required this.chatId,
    required this.name,
    this.callId = '',
  });

  final String peerId;
  final String chatId;
  final String name;

  /// رقم المكالمة اللي اتنجّمت. النجمة صف-بصف في سجل المكالمات: نفس الشخص
  /// ممكن يكون له عشر مكالمات، ونجمة واحدة ما تنجّمهمش كلهم.
  /// فاضي = مفضّل قديم محفوظ بالجهة بس (قبل الإصلاح).
  final String callId;

  /// مفتاح التنجيم: رقم المكالمة لو موجود، وإلا جهة الاتصال.
  String get key => callId.isNotEmpty ? callId : peerId;

  Map<String, Object?> toJson() => <String, Object?>{
        'peerId': peerId,
        'chatId': chatId,
        'name': name,
        if (callId.isNotEmpty) 'callId': callId,
      };

  static FavouriteCall? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? peerId = raw['peerId'];
    final Object? chatId = raw['chatId'];
    if (peerId is! String || peerId.isEmpty) return null;
    if (chatId is! String || chatId.isEmpty) return null;
    return FavouriteCall(
      peerId: peerId,
      chatId: chatId,
      name: raw['name'] is String ? raw['name'] as String : '',
      callId: raw['callId'] is String ? raw['callId'] as String : '',
    );
  }

  @override
  bool operator ==(Object other) => other is FavouriteCall && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// مخزن المفضلة: قايمة صغيرة في SharedPreferences على الجهاز.
///
/// ليه محلي ومش على السيرفر؟ لأن المفضلة قرار شخصي بيخص المستخدم على
/// جهازه، ومفيش جدول ليها في الـschema. لو اتحوّلت لجدول بعدين، الواجهة
/// بتتكلم مع [CallFavouritesStore] بس والتبديل يبقى في مكان واحد.
class CallFavouritesStore {
  CallFavouritesStore({SharedPreferences? prefs}) : _prefs = prefs;

  static final CallFavouritesStore instance = CallFavouritesStore();

  static const String storageKey = 'calls.favourites.v1';

  SharedPreferences? _prefs;

  Future<SharedPreferences> get _store async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<List<FavouriteCall>> load() async {
    final prefs = await _store;
    final String? raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return const <FavouriteCall>[];
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return const <FavouriteCall>[];
      return decoded
          .map(FavouriteCall.fromJson)
          .whereType<FavouriteCall>()
          .toList(growable: false);
    } catch (_) {
      // بيانات بايظة ما تكسرش الشاشة: بنعتبرها فاضية.
      return const <FavouriteCall>[];
    }
  }

  Future<bool> isFavourite(String peerId) async {
    final list = await load();
    return list.any((FavouriteCall f) => f.peerId == peerId);
  }

  /// بيشيل جهة الاتصال كلها من المفضلة (كل مكالماتها المنجّمة).
  ///
  /// شاشة المفضلة بتعرض جهة واحدة لكل شخص، فالشيل منها لازم يشيل صفوفها
  /// كلها وإلا الصف بيرجع يظهر تاني بعد إعادة التحميل.
  Future<void> removePeer(String peerId) async {
    final list = <FavouriteCall>[...await load()]
      ..removeWhere((FavouriteCall f) => f.peerId == peerId);
    final prefs = await _store;
    await prefs.setString(
      storageKey,
      jsonEncode(list.map((FavouriteCall f) => f.toJson()).toList()),
    );
  }

  /// بيفوّر أو بيشيل. بيرجّع الحالة الجديدة (true = بقى مفضّل).
  Future<bool> toggle(FavouriteCall favourite) async {
    final list = <FavouriteCall>[...await load()];
    final int at = list.indexWhere((FavouriteCall f) => f.key == favourite.key);
    final bool added;
    if (at >= 0) {
      list.removeAt(at);
      added = false;
    } else {
      list.insert(0, favourite);
      added = true;
    }
    final prefs = await _store;
    await prefs.setString(
      storageKey,
      jsonEncode(list.map((FavouriteCall f) => f.toJson()).toList()),
    );
    return added;
  }
}

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// جهة اتصال في المفضلة: عشان نقدر نتصل بيها تاني من غير ما ندور عليها.
class FavouriteCall {
  const FavouriteCall({
    required this.peerId,
    required this.chatId,
    required this.name,
  });

  final String peerId;
  final String chatId;
  final String name;

  Map<String, Object?> toJson() => <String, Object?>{
        'peerId': peerId,
        'chatId': chatId,
        'name': name,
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
    );
  }

  @override
  bool operator ==(Object other) => other is FavouriteCall && other.peerId == peerId;

  @override
  int get hashCode => peerId.hashCode;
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

  /// بيفوّر أو بيشيل. بيرجّع الحالة الجديدة (true = بقى مفضّل).
  Future<bool> toggle(FavouriteCall favourite) async {
    final list = <FavouriteCall>[...await load()];
    final int at = list.indexWhere((FavouriteCall f) => f.peerId == favourite.peerId);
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

/// المصدر الحقيقي لحزم تيليجرام: Edge Function اسمها `telegram-stickers`.
///
/// التوكن (`TELEGRAM_BOT_TOKEN`) عايش في Supabase secrets وبس. الدالة
/// بترجّع روابط بترجع لنفسها (بروكسي) عشان التوكن ميوصلش للتطبيق أبدًا،
/// والتطبيق بينزّل من الروابط دي زي أي صورة.
library;

import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'telegram_sticker_service.dart';

class EdgeTelegramPackSource implements TelegramPackSource {
  EdgeTelegramPackSource({SupabaseClient? client, this.functionName = 'telegram-stickers'})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  final String functionName;

  @override
  Future<TelegramPackPreview> fetch(String setName) async {
    final Object? body;
    try {
      final response = await _client.functions.invoke(
        functionName,
        body: <String, Object?>{'setName': setName},
      );
      body = response.data;
    } catch (error) {
      // الدالة مش منشورة، أو السيرفر رد بخطأ، أو الشبكة قطعت. الرسالة
      // اللي بتوصل المستخدم لازم تفرّق بين «مش متاح» و«الحزمة مش موجودة».
      throw TelegramImportException(
        _failureFromError(error),
        detail: error.runtimeType.toString(),
      );
    }
    if (body is! Map) {
      throw const TelegramImportException(TelegramImportFailure.network, detail: 'bad body');
    }

    final Object? error = body['error'];
    if (error is String && error.isNotEmpty) {
      throw TelegramImportException(_failureFromCode(error), detail: error);
    }

    final Object? rawStickers = body['stickers'];
    if (rawStickers is! List) {
      throw const TelegramImportException(TelegramImportFailure.network, detail: 'no stickers');
    }
    final List<String> urls = <String>[
      for (final Object? item in rawStickers)
        if (item is Map && item['url'] is String) item['url'] as String,
    ];
    final String title = (body['title'] as String?)?.trim().isNotEmpty == true
        ? (body['title'] as String).trim()
        : setName;
    final String publisher = (body['publisher'] as String?)?.trim().isNotEmpty == true
        ? (body['publisher'] as String).trim()
        : 'تيليجرام';
    return TelegramPackPreview(
      setName: setName,
      title: title,
      publisher: publisher,
      isAnimated: body['isAnimated'] == true,
      stickerUrls: urls,
    );
  }

  static TelegramImportFailure _failureFromCode(String code) {
    switch (code) {
      case 'pack_not_found':
        return TelegramImportFailure.packNotFound;
      case 'animated_pack':
        return TelegramImportFailure.animated;
      case 'not_configured':
        return TelegramImportFailure.notAvailable;
      case 'bad_request':
        return TelegramImportFailure.badLink;
      default:
        return TelegramImportFailure.network;
    }
  }

  static TelegramImportFailure _failureFromError(Object error) {
    final String text = error.toString();
    // الدالة مش منشورة على المشروع: الخطأ بييجي من الـgateway مش من الكود.
    if (text.contains('404') || text.contains('not found')) {
      return TelegramImportFailure.notAvailable;
    }
    return TelegramImportFailure.network;
  }
}

/// قراءة آمنة لرد JSON لو احتجنا نفكّه بأنفسنا (اختبارات/تشخيص).
Map<String, Object?>? decodeTelegramBody(Object? data) {
  if (data is Map) return Map<String, Object?>.from(data);
  if (data is String && data.isNotEmpty) {
    final decoded = jsonDecode(data);
    if (decoded is Map) return Map<String, Object?>.from(decoded);
  }
  return null;
}

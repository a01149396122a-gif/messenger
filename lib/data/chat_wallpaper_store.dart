import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_repository.dart';
import 'local_message_store.dart';
import '../domain/models/chat_wallpaper.dart';

/// خلفيات المحادثات: محلية أولًا، ومتزامنة مع السيرفر لما يقدر.
///
/// ليه محلية أولًا؟ الخلفية حاجة بصرية لازم تظهر في نفس اللحظة اللي الشات
/// بيفتح فيها؛ لو استنينا الشبكة كانت الشاشة هتفتح سودة وبعدين تتلوّن.
/// القراءة من التخزين المحلي، والكتابة بتحاول السيرفر في الخلفية — ولو
/// فشلت (نت أو العمود لسه ما اتطبّقش) بتفضل محفوظة على الجهاز وبتتحاول
/// تاني في أول فرصة.
class ChatWallpaperStore {
  ChatWallpaperStore({ChatRepository? repository}) : _repository = repository;

  final ChatRepository? _repository;

  static String? _userOverride;
  static String get _scope => _userOverride ?? LocalMessageStore.currentUser ?? 'anon';

  /// للتجربة: بيتستبدل بدالة بتتأخر في الرد عشان نتأكد إن تغيير المستخدم
  /// في نص الطلب مش بيكتب (أو بيقرا) في مكان حساب تاني.
  @visibleForTesting
  static Future<SharedPreferences> Function() debugPrefs =
      SharedPreferences.getInstance;

  String _defaultKeyFor(String scope) => 'wallpaper_default_v1_$scope';

  String _key(String chatId, String scope) => 'wallpaper_v1_${scope}_$chatId';

  /// بيتنادى لما المستخدم يتغير (دخول/خروج).
  static void resetScope() => _userOverride = null;

  Future<ChatWallpaper> get(String chatId) async {
    // النطاق والمفتاح بيتحسبوا قبل الـawait: الحساب ممكن يتغير في النص،
    // وساعتها القراءة دي كانت هتاخد خلفية حساب تاني.
    final scope = _scope;
    final key = _key(chatId, scope);
    final defaultKey = _defaultKeyFor(scope);
    try {
      final prefs = await debugPrefs();
      if (scope != _scope) return const ChatWallpaper.inherit();
      return ChatWallpaper.tryParse(prefs.getString(key)) ??
          ChatWallpaper.tryParse(prefs.getString(defaultKey)) ??
          const ChatWallpaper.inherit();
    } catch (_) {
      return const ChatWallpaper.inherit();
    }
  }

  Future<void> setDefault(ChatWallpaper wallpaper) async {
    final scope = _scope;
    final key = _defaultKeyFor(scope);
    final prefs = await debugPrefs();
    // الحساب اتغير في نص الطلب: الكتابة كانت هتروح لمفتاح حساب تاني
    // (باقي الدوال في الكلاس بتفحص ده بعد كل await).
    if (scope != _scope) return;
    final encoded = wallpaper.toJson();
    if (encoded == null) {
      if (!await prefs.remove(key)) throw StateError('wallpaper not saved');
    } else {
      if (!await prefs.setString(key, jsonEncode(encoded))) throw StateError('wallpaper not saved');
    }
  }

  /// بيحفظ محليًا فورًا، وبيحاول يزامن مع السيرفر من غير ما يعطّل الواجهة.
  Future<void> set(String chatId, ChatWallpaper wallpaper) async {
    final scope = _scope;
    final key = _key(chatId, scope);
    final prefs = await debugPrefs();
    // المستخدم اتغير في نص الطلب: الكتابة دي بقت في مكان حساب تاني.
    if (scope != _scope) return;
    if (wallpaper.isInherit) {
      await prefs.remove(key);
    } else {
      final encoded = wallpaper.toJson();
      if (encoded == null) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, jsonEncode(encoded));
      }
    }
    final repository = _repository;
    if (repository == null) return;
    try {
      await repository.setChatWallpaper(
        chatId: chatId,
        wallpaper: wallpaper.toJson(),
      );
    } catch (_) {
      // السيرفر مش متاح أو العمود لسه ما اتطبّقش: المحلي كفاية دلوقتي،
      // والمحاولة الجاية (فتح الشات) بتزامن تاني.
    }
  }

  /// مزامنة من قايمة الخلفيات اللي جت مع `my_chat_flags`.
  Future<void> syncFromServer(Map<String, ChatWallpaper> server) async {
    if (server.isEmpty) return;
    final scope = _scope;
    final prefs = await debugPrefs();
    // الحساب اتغير في نص الطلب: الخلفيات دي بتاعة حساب تاني.
    if (scope != _scope) return;
    for (final entry in server.entries) {
      final local =
          ChatWallpaper.tryParse(prefs.getString(_key(entry.key, scope)));
      // السيرفر بيكسب إلا لو المحلي أحدث منه ومش متزامن — بنبسّطها:
      // لو مفيش محلي، ناخد السيرفر. لو فيه، نسيب المحلي (المستخدم شافه).
      if (local == null && !entry.value.isInherit) {
        final encoded = entry.value.toJson();
        if (encoded != null) {
          await prefs.setString(_key(entry.key, scope), jsonEncode(encoded));
        }
      }
    }
  }

  /// حفظ صورة خلفية محلية (من غير رفع). بترجع البصمة.
  Future<String?> saveCustomImage(File source) async {
    final scope = _scope;
    try {
      final bytes = await source.readAsBytes();
      final digest = sha256.convert(bytes).toString();
      final dir = Directory('${(await getApplicationSupportDirectory()).path}/wallpapers/$scope');
      if (!await dir.exists()) await dir.create(recursive: true);
      final target = File('${dir.path}/$digest.img');
      if (!await target.exists()) {
        await target.writeAsBytes(bytes, flush: true);
      }
      return digest;
    } catch (_) {
      return null;
    }
  }

  /// بصمة SHA-256 صالحة: ٦٤ حرف hex صغير بس.
  ///
  /// الفحص ضروري قبل تركيب المسار: القيمة بتيجي من الـmetadata (اللي
  /// بتتزامن من السيرفر)، وأي `../` أو `/` جواها بتخلي المسار يخرج من
  /// مجلد الخلفيات ويقرا ملف تاني على الجهاز.
  static final RegExp _validDigest = RegExp(r'^[0-9a-f]{64}$');

  Future<File?> customImageFile(String sha256) async {
    final scope = _scope;
    if (!_validDigest.hasMatch(sha256)) return null;
    try {
      final dir = Directory('${(await getApplicationSupportDirectory()).path}/wallpapers/$scope');
      final file = File('${dir.path}/$sha256.img');
      return await file.exists() ? file : null;
    } catch (_) {
      return null;
    }
  }
}

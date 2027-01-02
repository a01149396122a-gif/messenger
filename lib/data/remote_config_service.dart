import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueNotifier, debugPrint;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// الإعدادات الحيّة من السيرفر: صف `app_remote_config` (مفتاح `global`).
///
/// قبل الملف ده كان الصف ده بيتكتب من لوحة المالك ومحدش بيقراه في التطبيق
/// خالص — يعني كل مفتاح فيه (وأخطرهم `maintenance.enabled`) كان ديكور.
/// اللي **متوصّل فعليًا** دلوقتي حاجتين بس، والباقي متعلّم عليه «مش متوصل»
/// في تاب «إعدادات عن بعد»:
///   * `maintenance` (تشغيل/إيقاف + رسالة الصيانة) — بوابة في `main.dart`.
///   * `branding.support_whatsapp` — رقم الدعم في شاشة الإعدادات.
///
/// القاعدة الحاكمة: **fail-open**. أي فشل في القراءة (مفيش نت، مفيش جلسة،
/// الجدول مش موجود، الرد مش بالشكل المتوقع) بيرجّع آخر قيمة معروفة أو `null`،
/// والتطبيق بيكمل شغله عادي. إعداد عن بعد ميتقفلش التطبيق على المستخدم.
class RemoteConfig {
  const RemoteConfig({
    this.version = 0,
    this.maintenanceEnabled = false,
    this.maintenanceMessage = '',
    this.supportWhatsapp = '',
    this.fromServer = false,
  });

  /// `config_version` — بيزيد تلقائيًا مع كل تعديل على السيرفر (trigger).
  final int version;

  /// `maintenance.enabled`.
  final bool maintenanceEnabled;

  /// `maintenance.message_ar` — رسالة الصيانة اللي بتتعرض للمستخدم.
  final String maintenanceMessage;

  /// `branding.support_whatsapp` — رقم الدعم بالصيغة الدولية.
  final String supportWhatsapp;

  /// القراءة دي جت من السيرفر في التشغيل الحالي (مش من الكاش المحلي).
  ///
  /// البوابة بتقفل **بس** على قراءة طازة من السيرفر: قيمة قديمة متكاشة
  /// معناها «مش عارفين الوضع دلوقتي»، والقاعدة إن الشك مش سبب قفل.
  final bool fromServer;

  /// مفيش أي إعداد معروف (أول تشغيل، النت واقف، ولا كاش).
  static const RemoteConfig none = RemoteConfig();

  /// بيحوّل صف الجدول (أو نسخة الكاش) لكائن. `null` = الصف مش بالشكل
  /// المتوقع (مفيش `payload` كائن)، وده فشل قراءة مش إعدادات فاضية.
  static RemoteConfig? fromRow(
    Map<String, Object?> row, {
    bool fromServer = false,
  }) {
    final Object? rawPayload = row['payload'];
    if (rawPayload is! Map) return null;
    final Map<String, Object?> payload = rawPayload.map(
      (Object? key, Object? value) => MapEntry<String, Object?>('$key', value),
    );
    final Map<String, Object?> maintenance = _section(payload, 'maintenance');
    final Map<String, Object?> branding = _section(payload, 'branding');
    return RemoteConfig(
      version: _int(row['config_version']),
      maintenanceEnabled: _bool(maintenance['enabled']),
      maintenanceMessage: _text(maintenance['message_ar']),
      supportWhatsapp: _text(branding['support_whatsapp']),
      fromServer: fromServer,
    );
  }

  /// نفس الحقول في شكل الحمولة، عشان الكاش المحلي يتقرا بنفس المسار.
  Map<String, Object?> toPayload() => <String, Object?>{
        'maintenance': <String, Object?>{
          'enabled': maintenanceEnabled,
          'message_ar': maintenanceMessage,
        },
        'branding': <String, Object?>{
          'support_whatsapp': supportWhatsapp,
        },
      };

  static Map<String, Object?> _section(
    Map<String, Object?> payload,
    String name,
  ) {
    final Object? value = payload[name];
    if (value is! Map) return const <String, Object?>{};
    return value.map(
      (Object? key, Object? value) => MapEntry<String, Object?>('$key', value),
    );
  }

  /// قيم الـjsonb بتيجي bool أصلًا، بس بنستحمل نص/رقم لو حد كتبها بالإيد
  /// في SQL Editor.
  static bool _bool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final String text = value.trim().toLowerCase();
      return text == 'true' || text == '1';
    }
    return false;
  }

  static int _int(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? 0;
    return 0;
  }

  static String _text(Object? value) => value is String ? value.trim() : '';
}

/// قارئ `app_remote_config` — قراءة واحدة عند الإقلاع، وكاش محلي بالنسخة.
///
/// كل حاجة قابلة للحقن (الصف، فحص المالك، التخزين) عشان التست يشتغل من غير
/// شبكة ومن غير Supabase متهيّأة.
class RemoteConfigService {
  RemoteConfigService({
    Future<Map<String, Object?>?> Function()? rowLoader,
    Future<bool?> Function()? ownerLoader,
    Future<SharedPreferences> Function()? prefsLoader,
  })  : _rowLoader = rowLoader,
        _ownerLoader = ownerLoader,
        _prefsLoader = prefsLoader;

  /// النسخة اللي التطبيق بيستخدمها.
  static final RemoteConfigService instance = RemoteConfigService();

  /// مفتاح كاش الحمولة في `SharedPreferences`.
  static const String cachePayloadKey = 'remote_config.payload';

  /// مفتاح كاش رقم النسخة.
  static const String cacheVersionKey = 'remote_config.version';

  final Future<Map<String, Object?>?> Function()? _rowLoader;
  final Future<bool?> Function()? _ownerLoader;
  final Future<SharedPreferences> Function()? _prefsLoader;

  /// آخر قيمة معروفة. الشاشات بتقرا منها بدل ما تعمل طلب كل مرة.
  final ValueNotifier<RemoteConfig?> current =
      ValueNotifier<RemoteConfig?>(null);

  Future<RemoteConfig?>? _inflight;

  Future<SharedPreferences> _prefs() =>
      _prefsLoader != null ? _prefsLoader() : SharedPreferences.getInstance();

  /// بيقرا الصف من السيرفر مرة واحدة في الجلسة، وبعد كده بيرجّع نفس القيمة.
  ///
  /// [force] = اقرا من السيرفر تاني (زرار «جرّب تاني» في بوابة الصيانة).
  /// لو القراءة فشلت بيرجع آخر قيمة متكاشة (لو موجودة)، وإلا `null`.
  Future<RemoteConfig?> load({bool force = false}) async {
    final RemoteConfig? known = current.value;
    if (!force && known != null && known.fromServer) return known;
    final Future<RemoteConfig?>? running = _inflight;
    if (running != null) return running;
    final Future<RemoteConfig?> started = _read();
    _inflight = started;
    try {
      return await started;
    } finally {
      _inflight = null;
    }
  }

  /// هل المستخدم الحالي مالك التطبيق (`is_app_owner`)؟
  ///
  /// `null` = مش عارفين: مفيش جلسة، الدالة مش منشورة، أو الشبكة وقعت.
  /// البوابة بتعتبر `null` «كمّل» — المالك مش هيتقفل برّه التطبيق عشان
  /// طلب فشل.
  Future<bool?> isOwner() async {
    try {
      final Object? result =
          _ownerLoader != null ? await _ownerLoader() : await _rpcOwner();
      return result is bool ? result : null;
    } catch (error) {
      debugPrint('remote_config: فحص المالك فشل — التطبيق بيكمل: $error');
      return null;
    }
  }

  Future<RemoteConfig?> _read() async {
    RemoteConfig? fresh;
    try {
      final Map<String, Object?>? row =
          _rowLoader != null ? await _rowLoader() : await _fetchRow();
      if (row != null) {
        fresh = RemoteConfig.fromRow(row, fromServer: true);
        if (fresh == null) {
          debugPrint('remote_config: الصف مش بالشكل المتوقع — بنكمّل بالكاش');
        }
      }
    } catch (error) {
      // ده مش عطل: النت واقف أو الجلسة لسه ما رجعتش. بيتسجّل عشان يبان في
      // اللوج، والتطبيق بيكمل بالإعدادات اللي معاه.
      debugPrint('remote_config: القراءة فشلت — بنكمّل بالكاش: $error');
    }
    if (fresh != null) {
      current.value = fresh;
      unawaited(_saveCache(fresh));
      return fresh;
    }
    final RemoteConfig? cached = await _readCache();
    if (cached != null) current.value = cached;
    return cached;
  }

  /// صف `global` من الجدول. أعمدة مسمّاة مش `select()`: أي عمود يتضاف
  /// للجدول بعد كده (زي `updated_by`) مايتقراش بالغلط لكل المستخدمين.
  Future<Map<String, Object?>?> _fetchRow() async {
    final SupabaseClient client = Supabase.instance.client;
    // من غير جلسة الطلب بيطلع بمفتاح anon، وسياسة `app_remote_config`
    // للـauthenticated بس — فالسيرفر بيرد permission denied. بنمنع الطلب
    // أصلًا ونكمّل بالكاش بدل ما نحرق محاولة فاشلة في كل إقلاع.
    if (client.auth.currentSession == null) {
      debugPrint('remote_config: مفيش جلسة — بنقرا من الكاش');
      return null;
    }
    final Object? row = await client
        .from('app_remote_config')
        .select('config_version, payload')
        .eq('config_key', 'global')
        .maybeSingle();
    if (row is! Map) return null;
    return row.map(
      (Object? key, Object? value) => MapEntry<String, Object?>('$key', value),
    );
  }

  Future<Object?> _rpcOwner() async {
    final SupabaseClient client = Supabase.instance.client;
    if (client.auth.currentSession == null) return null;
    return client.rpc('is_app_owner');
  }

  Future<void> _saveCache(RemoteConfig config) async {
    try {
      final SharedPreferences prefs = await _prefs();
      await prefs.setInt(cacheVersionKey, config.version);
      await prefs.setString(cachePayloadKey, jsonEncode(config.toPayload()));
    } catch (error) {
      // الكاش رفاهية: من غيره بنقرا من السيرفر كل إقلاع. مش سبب فشل.
      debugPrint('remote_config: كتابة الكاش فشلت: $error');
    }
  }

  Future<RemoteConfig?> _readCache() async {
    try {
      final SharedPreferences prefs = await _prefs();
      final String? raw = prefs.getString(cachePayloadKey);
      if (raw == null || raw.isEmpty) return null;
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return RemoteConfig.fromRow(<String, Object?>{
        'config_version': prefs.getInt(cacheVersionKey) ?? 0,
        'payload': decoded,
      });
    } catch (error) {
      debugPrint('remote_config: قراءة الكاش فشلت: $error');
      return null;
    }
  }
}

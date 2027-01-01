import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/services.dart';

import 'media_service.dart';
import 'web_link_parse.dart';

/// حاجة جاية من بره التطبيق: مشاركة من تطبيق تاني، أو لينك بيفتح محادثة.
class IncomingIntent {
  const IncomingIntent({
    required this.kind,
    this.text,
    this.path,
    this.mime,
    this.name,
    this.url,
    this.paths = const <String>[],
    this.names = const <String>[],
    this.error,
    this.partial = false,
    this.identifier,
    this.publisher,
    this.authority,
  });

  static const String shareKind = 'share';
  static const String linkKind = 'link';

  /// عرض «أضف الحزمة» من تطبيق ملصقات تاني (بث ENABLE_STICKER_PACK).
  /// الكوتلن بيفك ضغط الملف ويحطه في الكاش وبيبعت مساره هنا.
  static const String stickerPackKind = 'sticker_pack';

  final String kind;
  final String? text;
  final String? path;
  final String? mime;
  final String? name;
  final String? url;

  /// ملفات المشاركة الواحدة (أكتر من صورة في نفس المشاركة).
  final List<String> paths;
  final List<String> names;

  /// حاجة منعت المشاركة (ملف كبير، أو النسخ فشل) — بتتعرض للمستخدم.
  final String? error;

  /// جزء من الملفات اتخطّى (كان أكبر من الحد) والباقي وصل.
  final bool partial;

  /// بيانات عرض حزمة: معرّف الحزمة عند التطبيق التاني، ومؤلفها، وسلطة
  /// الـContentProvider بتاعه (للعرض في الحوار بس — إحنا بنستورد الملف).
  final String? identifier;
  final String? publisher;
  final String? authority;

  /// أندرويد بيبعت خريطة والقيم بتيجي Object?.
  static IncomingIntent? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, Object?>.from(raw);
    final kind = map['kind']?.toString();
    if (kind != shareKind && kind != linkKind && kind != stickerPackKind) {
      return null;
    }
    String? str(String key) {
      final value = map[key]?.toString().trim();
      return (value == null || value.isEmpty) ? null : value;
    }

    List<String> list(String key) {
      final value = map[key];
      if (value is! List) return const <String>[];
      return value
          .map((Object? item) => item?.toString() ?? '')
          .where((String item) => item.isNotEmpty)
          .toList();
    }

    return IncomingIntent(
      kind: kind!,
      text: str('text'),
      path: str('path'),
      mime: str('mime'),
      name: str('name'),
      url: str('url'),
      paths: list('paths'),
      names: list('names'),
      error: str('error'),
      partial: map['partial'] == true,
      identifier: str('identifier'),
      publisher: str('publisher'),
      authority: str('authority'),
    );
  }

  /// هل الملف الجاي ده حزمة واتساب؟ (بالامتداد — التحقق الحقيقي بيحصل
  /// في قراءة الملف نفسها)
  bool get isWastickers {
    final candidate = name ?? path;
    if (candidate == null) return false;
    return candidate.toLowerCase().endsWith('.wastickers');
  }

  /// id المحادثة من لينك `messenger://chat/<id>` (أو `messenger:///chat/<id>`)،
  /// أو من رابط الويب `https://<الدومين>/#/chat/<id>` (App Link).
  String? get chatId {
    final raw = url;
    if (raw == null) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null) return null;
    // رابط ويب: نفس تحليل روابط الويب عشان الشكل يبقى واحد في التطبيقين.
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      return chatIdFromWebUrl(raw);
    }
    if (uri.scheme != 'messenger') return null;
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (uri.host == 'chat') return segments.isEmpty ? null : segments.first;
    if (segments.length >= 2 && segments.first == 'chat') return segments[1];
    return null;
  }

  /// كود دعوة المجموعة من `messenger://join/<code>` أو من رابط الويب
  /// `https://<الدومين>/#/join/<code>`.
  String? get inviteCode {
    final raw = url;
    if (raw == null) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null) return null;
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      return inviteCodeFromWebUrl(raw);
    }
    if (uri.scheme != 'messenger') return null;
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (uri.host == 'join') return segments.isEmpty ? null : segments.first;
    if (segments.length >= 2 && segments.first == 'join') return segments[1];
    return null;
  }

  /// كل ملفات المشاركة كميديا جاهزة للإرسال.
  List<PickedMedia> asPickedMediaList() {
    final single = asPickedMedia();
    if (single != null) return <PickedMedia>[single];
    final result = <PickedMedia>[];
    for (var i = 0; i < paths.length; i++) {
      final file = File(paths[i]);
      if (!file.existsSync()) continue;
      final type = mime ?? 'application/octet-stream';
      final fallback = paths[i].split('/').last;
      result.add(PickedMedia(
        file: file,
        name: i < names.length && names[i].isNotEmpty ? names[i] : fallback,
        mime: type,
        size: file.lengthSync(),
        isImage: type.startsWith('image/'),
        isVideo: type.startsWith('video/'),
      ));
    }
    return result;
  }

  /// الملف المرفق كميديا جاهزة للإرسال. null لو مفيش ملف أو اتمسح.
  PickedMedia? asPickedMedia() {
    final filePath = path;
    if (filePath == null) return null;
    final file = File(filePath);
    if (!file.existsSync()) return null;
    final type = mime ?? 'application/octet-stream';
    return PickedMedia(
      file: file,
      name: name ?? filePath.split('/').last,
      mime: type,
      size: file.lengthSync(),
      isImage: type.startsWith('image/'),
      isVideo: type.startsWith('video/'),
    );
  }
}

/// القناة اللي أندرويد بيبلّغ عليها بالمشاركات واللينكات الجاية.
class IncomingIntentService {
  IncomingIntentService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'messenger/incoming';

  static final IncomingIntentService instance = IncomingIntentService();

  /// الاختبارات بتشتغل على لينكس: بتتخطى فحص النظام من غير ما تغيّر
  /// أي حاجة في الإنتاج.
  @visibleForTesting
  static bool debugForceAndroid = false;

  // على الويب مفيش intents ولا dart:io: الفحص الأول يمنع UnsupportedError.
  static bool get _supported =>
      !kIsWeb && (Platform.isAndroid || debugForceAndroid);

  final MethodChannel _channel;
  final StreamController<IncomingIntent> _events =
      StreamController<IncomingIntent>.broadcast();

  Stream<IncomingIntent> get events => _events.stream;

  bool _bound = false;

  /// بيربط القناة وبياخد أي طلب كان مستني من وقت فتح التطبيق.
  Future<void> bind() async {
    if (_bound || !_supported) return;
    _bound = true;
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'incoming') _emit(call.arguments);
      return null;
    });
    try {
      _emit(await _channel.invokeMethod<Object?>('take'));
    } catch (_) {
      // القناة مش موجودة (ويب أو نسخة قديمة): مفيش حاجة تتعمل.
    }
  }

  void _emit(Object? raw) {
    final intent = IncomingIntent.fromMap(raw);
    if (intent != null) _events.add(intent);
  }

  @visibleForTesting
  void emitForTest(IncomingIntent intent) => _events.add(intent);
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../data/auto_download_settings.dart';
import '../../data/avatar_store.dart';
import '../../data/media_cache.dart';
import '../../data/media_download_preferences.dart';
import '../../data/media_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/avatar_palette.dart';

/// هل القيمة دي مسار تخزين حقيقي (avatar/<uid>/<file> أو chat/...)؟
///
/// أي حاجة تانية — لينك http قديم، أو لينك لخدمة صور بديلة — بتتعامل
/// كأنها «مفيش صورة»، فالافتراضي (الدايرة الرمادية وأيقونة الشخص) هو
/// اللي بيظهر. مفيش صور بديلة ولا نصوص بتوصل للمستخدم.
bool isStorageAvatarPath(String? value) {
  final path = (value ?? '').trim();
  if (path.isEmpty) return false;
  if (path.contains('://')) return false;
  return path.startsWith('avatar/') || path.startsWith('chat/');
}

/// كاش لينكات التوقيع على الويب.
///
/// [MediaService.signedUrl] نداء شبكة، والودجت الواحد بيطلب الصورة أكتر من
/// مرة (إعادة بناء، تغيير في المتجر، نفس الشخص في أكتر من مكان)، وكان كل
/// طلب بيستنى الشبكة من الأول — فالصورة كانت تتأخر وتفضل الأيقونة
/// الافتراضية مكانها. اللينك الموقّع صالح فترة، فبنحتفظ بيه.
class _SignedUrlCache {
  _SignedUrlCache._();

  static const Duration _ttl = Duration(minutes: 45);
  static const int _maxEntries = 64;
  static final Map<String, _SignedUrlEntry> _entries =
      <String, _SignedUrlEntry>{};

  static String? get(String path) {
    final _SignedUrlEntry? entry = _entries[path];
    if (entry == null) return null;
    if (DateTime.now().difference(entry.at) > _ttl) {
      _entries.remove(path);
      return null;
    }
    return entry.url;
  }

  static void put(String path, String url) {
    if (_entries.length >= _maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    _entries[path] = _SignedUrlEntry(url, DateTime.now());
  }
}

class _SignedUrlEntry {
  const _SignedUrlEntry(this.url, this.at);

  final String url;
  final DateTime at;
}

/// صورة بروفايل/جروب زي واتساب:
///
/// - بتتحمّل من الكاش على القرص (مرة واحدة في عمر الجهاز).
/// - الافتراضي (مفيش صورة / لسه بتتحمّل / التحميل فشل): **دايرة سطح
///   الثيم وفيها أيقونة شخص** — مفيش دايرة بيضا ومفيش حرف للشخص.
/// - الجروب اللي بلا صورة: حرفين من اسمه على لون مشتق من الاسم.
/// - بتتحدّث لوحدها لما حد يغيّر صورته (realtime عن طريق [AvatarStore]).
class UserAvatar extends StatefulWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.uid,
    this.path,
    this.chatId,
    this.isGroup = false,
    this.radius = 20,
    this.online = false,
    this.onlineColor,
    this.onlineBorderColor,
    this.borderColor,
    this.onTap,
  });

  /// اسم صاحب الصورة (اللون والحرف بيتحسبوا منه).
  final String name;

  /// صاحب الصورة. بيخلّي الصورة تتحدّث لحظيًا لما يغيّرها.
  final String? uid;

  /// مسار التخزين المعروف من بيانات الشاشة (`avatar/<uid>/<file>`).
  final String? path;

  /// صورة جروب: بيتابع تغييرها من [AvatarStore] باسم المحادثة.
  final String? chatId;

  /// جروب = حرفين، ومفيش نقطة اتصال.
  final bool isGroup;

  final double radius;

  /// نقطة «متصل الآن» (في هيدر المحادثة).
  final bool online;
  final Color? onlineColor;
  final Color? onlineBorderColor;

  /// حلقة حوالين الصورة (شاشة المكالمة بتستخدمها).
  final Color? borderColor;

  final VoidCallback? onTap;

  @override
  State<UserAvatar> createState() => _UserAvatarState();
}

class _UserAvatarState extends State<UserAvatar> {
  final AvatarStore _store = AvatarStore.instance;

  String? _path;
  Object? _imageSource;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _store.version.addListener(_onStoreChanged);
    AutoDownloadSettings.instance.revision.addListener(_onStoreChanged);
    unawaited(_resolve());
  }

  @override
  void didUpdateWidget(UserAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid ||
        oldWidget.path != widget.path ||
        oldWidget.chatId != widget.chatId ||
        oldWidget.name != widget.name) {
      unawaited(_resolve());
    }
  }

  @override
  void dispose() {
    _store.version.removeListener(_onStoreChanged);
    AutoDownloadSettings.instance.revision.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (!mounted) return;
    unawaited(_resolve());
  }

  /// المسار من [AvatarStore] (الأحدث) — و`null` لو المتجر شايف إن مفيش صورة.
  ///
  /// المتجر هو اللي بيستقبل التغييرات اللحظية، فكلامه بيسبق بيانات
  /// الشاشة اللي ممكن تكون قديمة.
  String? _pathFromStore() {
    final chatId = widget.chatId;
    if (chatId != null && _store.hasChat(chatId))
      return _store.chatPath(chatId);
    final uid = widget.uid;
    if (uid != null && _store.hasUser(uid)) return _store.userPath(uid);
    return null;
  }

  bool get _storeKnows =>
      (widget.chatId != null && _store.hasChat(widget.chatId!)) ||
      (widget.uid != null && _store.hasUser(widget.uid!));

  Future<void> _resolve() async {
    final token = ++_loadToken;
    var path = _pathFromStore();
    if (path == null && !_storeKnows) {
      final uid = widget.uid;
      // مسار الصف مش تصريح عرض. في الجلسة الحية نسأل المسار الخاضع
      // للخصوصية قبل ما نعرض نسخة من الكاش أو نطلب لينك جديد.
      path = uid != null && _store.started
          ? await _store.resolveUser(uid)
          : widget.path;
      if (!mounted || token != _loadToken) return;
    }
    // أي قيمة مش مسار تخزين (لينك http قديم مثلاً) = «مفيش صورة»،
    // فالافتراضي بيفضل الدايرة الرمادية + أيقونة الشخص.
    final next = isStorageAvatarPath(path) ? path : null;
    if (next == _path && (_imageSource != null || next == null)) return;
    // بنسيب الصورة القديمة معروضة لحد ما الجديدة تجهز. قبل كده كنا
    // بنفضّي المصدر مع كل تغيير مسار أو إعادة تحميل، فالصورة الشخصية
    // كانت تختفي وتظهر كل شوية كأنها بتنزل من النت من الأول.
    setState(() {
      if (next == null) _imageSource = null;
      _path = next;
    });
    if (next == null) return;
    // صور البروفايل صور: بتتحمّل لوحدها مع كل رسالة، فبتخضع لإعداد
    // التنزيل التلقائي. مقفول = بنعرض الأيقونة الافتراضية بدل ما نستهلك
    // نت من غير إذن، ولما المستخدم يفعّل الصور الصورة بتيجي لوحدها.
    if (!MediaDownloadPreferences.instance.allowsKind(MediaKind.images)) {
      return;
    }
    // على الموبايل المصدر ملف محلي (File) وبيترسم بـImage.file، وعلى الويب
    // لينك موقّع (String) وبيترسم بـImage.network.
    Object? source;
    if (kIsWeb) {
      String? url = _SignedUrlCache.get(next);
      if (url == null) {
        url = await MediaService.instance.signedUrl(next);
        if (url != null) _SignedUrlCache.put(next, url);
      }
      source = url;
    } else {
      // الملف المحلي نفسه، مش مساره: `Image.network` على مسار ملف
      // (/data/user/0/...) بيفشل دايمًا ويرجّع الأيقونة الافتراضية، فالصورة
      // (صورة البروفايل أو صورة المجموعة) ما كانتش بتظهر خالص على الموبايل.
      source = await MediaCache.instance.get(next);
    }
    if (!mounted || token != _loadToken) return;
    // فشل التنزيل مش سبب كافٍ إن الصورة اللي معروضة تختفي.
    if (source == null && _imageSource != null) return;
    setState(() => _imageSource = source);
  }

  /// الافتراضي: صورة ← حرف أول على لون هادئ حسب [UserAvatar.uid] ← أيقونة
  /// (شخص/مجموعة) لو الاسم فاضي.
  ///
  /// قبل كده كان دايرة رمادية فاضية في كل الشاشات: صورة مش متاحة =
  /// دائرة مختفية، والمستخدم مش عارف مين مين.
  Widget _fallback(BuildContext context) {
    final double diameter = widget.radius * 2;
    final String label = widget.name.trim();
    if (label.isEmpty) {
      return Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: context.colors.border,
        ),
        alignment: Alignment.center,
        child: Icon(
          widget.isGroup ? Icons.groups : Icons.person,
          size: widget.radius * 1.15,
          color: context.colors.textSecondary,
        ),
      );
    }
    // الشخص اللي بلا صورة: دايرة سطح وأيقونة شخص — زي واتساب. الكومنت
    // فوق بيقول «مفيش حرف للشخص» والكود كان بيرسم الحرف، فالصورة كانت
    // بتبان كأنها بقت حرف في نص التحميل. الحرف فضل للجروبات بس.
    if (!widget.isGroup) {
      return Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: context.colors.border,
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.person,
          size: widget.radius * 1.15,
          color: context.colors.textSecondary,
        ),
      );
    }
    final AvatarColorPair pair =
        AvatarPalette.colorForUser(widget.uid ?? label);
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: pair.background,
      ),
      alignment: Alignment.center,
      child: Text(
        AvatarPalette.initial(label),
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: pair.foreground,
          fontSize: widget.radius * 0.95,
          fontWeight: FontWeight.w600,
          height: 1,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final initials = _fallback(context);
    final source = _imageSource;
    final dot = widget.online && !widget.isGroup;

    final circle = SizedBox(
      width: widget.radius * 2,
      height: widget.radius * 2,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          if (source == null)
            initials
          else
            ClipOval(
              child: source is String
                  ? Image.network(
                      source,
                      width: widget.radius * 2,
                      height: widget.radius * 2,
                      fit: BoxFit.cover,
                      // لينك موقّع جديد = مفتاح جديد في الكاش؛ من غير ده
                      // الصورة بتفضى لحظة التبديل.
                      gaplessPlayback: true,
                      // الأفاتار بيتعرض في 40-80dp: فك الترميز بمقاسه
                      // المعروض بدل مقاس الصورة الأصلي.
                      cacheWidth: (widget.radius *
                              2 *
                              MediaQuery.devicePixelRatioOf(context))
                          .round(),
                      cacheHeight: (widget.radius *
                              2 *
                              MediaQuery.devicePixelRatioOf(context))
                          .round(),
                      errorBuilder: (_, __, ___) => initials,
                    )
                  : Image.file(
                      source as File,
                      width: widget.radius * 2,
                      height: widget.radius * 2,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      // نفس سبب فرع الشبكة فوق: الأفاتار بيتعرض في 40–80dp
                      // (والملف المحلي بيوصل 512px من الضغط)، فالفك بمقاسه
                      // المعروض بدل مقاس الملف الأصلي.
                      cacheWidth: (widget.radius *
                              2 *
                              MediaQuery.devicePixelRatioOf(context))
                          .round(),
                      cacheHeight: (widget.radius *
                              2 *
                              MediaQuery.devicePixelRatioOf(context))
                          .round(),
                      errorBuilder: (_, __, ___) => initials,
                    ),
            ),
          if (dot)
            PositionedDirectional(
              bottom: 0,
              start: 0,
              child: Container(
                width: widget.radius * 0.5,
                height: widget.radius * 0.5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.onlineColor ?? context.colors.success,
                  border: Border.all(
                    color: widget.onlineBorderColor ?? context.colors.surface,
                    width: 2,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    final ringed = widget.borderColor == null
        ? circle
        : AnimatedContainer(
            // حلقة الحالة: لونها بينتقل في 320ms لما تتشاهد (صف ٢٣)،
            // من غير أي دوران مستمر — البطارية بتفضل ساكنة.
            duration: context.motion.slow,
            curve: context.motion.standardCurve,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: widget.borderColor!, width: 2),
            ),
            child: circle,
          );

    if (widget.onTap == null) return ringed;
    return GestureDetector(onTap: widget.onTap, child: ringed);
  }
}

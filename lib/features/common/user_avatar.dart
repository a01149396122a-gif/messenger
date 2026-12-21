import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../data/avatar_store.dart';
import '../../data/media_cache.dart';
import '../../data/media_service.dart';
import '../../design/app_design.dart';
import '../../theme/app_theme.dart';

/// ألوان دوائر الحروف: نفس الاسم = نفس اللون على كل الأجهزة وفي
/// الوضعين (فاتح وغامق). اللون بيتحسب من الاسم نفسه (FNV-1a)، مش من
/// ترتيب الصف في القايمة، فمفيش لون بيتغير لما حد يبعت رسالة.

/// بصمة FNV-1a على الاسم: ثابتة، سريعة، وبتوزّع الأسماء على الألوان.
int avatarColorSeed(String name) {
  var hash = 0x811c9dc5;
  final normalized = name.trim().toLowerCase();
  for (final unit in normalized.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}

/// لون دائرة الاسم. أبيض على لون غامق كفاية في الوضعين.
Color avatarColorFor(String name) {
  if (name.trim().isEmpty) return appAvatarPalette[0];
  return appAvatarPalette[avatarColorSeed(name) % appAvatarPalette.length];
}

/// أول حرف أو حرفين من الاسم.
///
/// شخص: أول حرف. جروب: أول حرف من أول كلمتين، وكلمة واحدة → أول حرفين
/// بعد ما نشيل «ال» التعريف عشان الحرفين يبقوا معبّرين بدل «ال».
String avatarInitials(String name, {int max = 1}) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '؟';
  final words =
      trimmed.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '؟';
  String firstChar(String word) => String.fromCharCode(word.runes.first);

  if (max <= 1) return firstChar(words.first);

  var first = words.first;
  if (first.startsWith('ال') && first.runes.length > 3) {
    first = first.substring(2);
  }
  if (words.length >= 2) {
    var second = words[1];
    if (second.startsWith('ال') && second.runes.length > 3) {
      second = second.substring(2);
    }
    return firstChar(first) + firstChar(second);
  }
  return String.fromCharCodes(first.runes.take(2));
}

/// هل القيمة دي مسار تخزين حقيقي (avatar/<uid>/<file> أو chat/...)؟
///
/// أي حاجة تانية — لينك http قديم، أو لينك لخدمة صور بديلة — بتتعامل
/// كأنها «مفيش صورة»، عشان ما نعرضش صورة بديلة أو نص غريب للمستخدم.
bool isStorageAvatarPath(String? value) {
  final path = (value ?? '').trim();
  if (path.isEmpty) return false;
  if (path.contains('://')) return false;
  return path.startsWith('avatar/') || path.startsWith('chat/');
}

/// الأفاتار الافتراضي: دايرة بحرف الاسم الأول (أو حرفين للجروب) على لون
/// مشتق من الاسم. بيستخدم في كل مكان بدل أي أيقونة أو صورة بديلة.
Widget avatarLetterFallback({
  required String name,
  required double radius,
  bool isGroup = false,
}) =>
    AvatarInitials(
      name: name,
      radius: radius,
      maxLetters: isGroup ? 2 : 1,
    );

/// دائرة الاسم: اللون مشتق من الاسم، والحرف أبيض.
class AvatarInitials extends StatelessWidget {
  const AvatarInitials({
    super.key,
    required this.name,
    required this.radius,
    this.maxLetters = 1,
    this.borderColor,
  });

  final String name;
  final double radius;
  final int maxLetters;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final color = avatarColorFor(name);
    // لون الحرف بيتحسب من خلفية الدايرة نفسها، مش من الثيم: الحرف لازم
    // يبان على اللون ده في الوضعين (اختبار التباين في شاشة المكالمة
    // بيفشل لو اللونين قريبين).
    // ألوان الدواير كلها غامقة، فالأبيض هو اللون اللي يبان عليها.
    // design-lint: ok — لون الحرف بيتحسب من خلفية الدايرة نفسها
    final onColor = Colors.white;
    final fontSize = radius * (maxLetters > 1 ? 0.66 : 0.8);
    // Material مش Container: الخلفية بتاعة الدايرة لازم تكون معروفة
    // كخلفية فعلية (اختبارات التباين بتقراها، والـ ink بيشتغل عليها).
    return Material(
      color: color,
      shape: CircleBorder(
        side: borderColor == null
            ? BorderSide.none
            : BorderSide(color: borderColor!, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: Center(
          child: Text(
            avatarInitials(name, max: maxLetters),
            maxLines: 1,
            style: TextStyle(
              color: onColor,
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

/// صورة بروفايل/جروب زي واتساب:
///
/// - بتتحمّل من الكاش على القرص (مرة واحدة في عمر الجهاز).
/// - الافتراضي (مفيش صورة / لسه بتتحمّل / التحميل فشل): **دايرة بحرف
///   الاسم الأول** على لون مشتق من الاسم — مفيش أيقونة رمادية ومفيش
///   صورة بديلة.
/// - الجروب اللي بلا صورة: حرفين من اسمه على نفس النوع من الدواير.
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
    final next = isStorageAvatarPath(path) ? path : null;
    if (next == _path && (_imageSource != null || next == null)) return;
    setState(() {
      if (_path != next) _imageSource = null;
      _path = next;
    });
    if (next == null) return;
    final source = kIsWeb
        ? await MediaService.instance.signedUrl(next)
        : await MediaCache.instance.get(next);
    if (!mounted || token != _loadToken) return;
    setState(() => _imageSource = source);
  }

  /// الافتراضي (ومكان فشل التحميل): دايرة بحرف الاسم الأول على لون
  /// مشتق من الاسم. مفيش أيقونة رمادية ومفيش صورة بديلة.
  Widget _fallback(BuildContext context) => avatarLetterFallback(
        name: widget.name,
        radius: widget.radius,
        isGroup: widget.isGroup,
      );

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
        : Container(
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

import 'dart:convert';

import 'package:flutter/widgets.dart';

/// زوج ألوان الأفاتار: خلفية هادئة داكنة + لون حرف فاتح.
class AvatarColorPair {
  const AvatarColorPair({required this.background, required this.foreground});

  final Color background;
  final Color foreground;
}

/// لوحة ألوان الأفاتار الموحّدة.
///
/// المشكلة اللي بتحلها: كل شاشة كانت بتعمل الأفاتار بطريقتها — دواير رمادية
/// فاضية في القايمة، دواير بنفس لون الكارت (مختفية) في البروفايل وأعضاء
/// المجموعة، وأخضر نيون متطابق في جهات الاتصال. النتيجة: المستخدم مش عارف
/// مين مين، والتباين مع الأبيض على النيون ~2.4:1.
///
/// القاعدة هنا: اللون بيتحدد من الـid (FNV-1a 32-bit)، فالشخص الواحد بياخد
/// نفس اللون في كل شاشة على كل جهاز. الخلفيات داكنة (L 0.04–0.057) فبتفصل
/// عن خلفية الشاشة #0B1014، والحرف فيها تباينه 7.3–7.9:1.
///
/// الألوان هنا بس لأنها توكنز — ممنوع نسخ أي لون من دول جوه شاشة.
abstract final class AvatarPalette {
  const AvatarPalette._();

  static const List<AvatarColorPair> pairs = <AvatarColorPair>[
    // تيل مطفي
    AvatarColorPair(background: Color(0xFF244848), foreground: Color(0xFFB4ECEC)),
    // أزرق رمادي
    AvatarColorPair(background: Color(0xFF2A3C58), foreground: Color(0xFFC4D6F0)),
    // بنفسجي مغبّر
    AvatarColorPair(background: Color(0xFF3C3454), foreground: Color(0xFFD6C8F0)),
    // برقوقي مغبّر
    AvatarColorPair(background: Color(0xFF503040), foreground: Color(0xFFF0C8D6)),
    // تراكوتا
    AvatarColorPair(background: Color(0xFF54342D), foreground: Color(0xFFF0D0C4)),
    // مغرة دافئة
    AvatarColorPair(background: Color(0xFF4C3C24), foreground: Color(0xFFECDCC4)),
    // زيتوني مطفي
    AvatarColorPair(background: Color(0xFF38482D), foreground: Color(0xFFD0E6BE)),
    // سيج صنوبري
    AvatarColorPair(background: Color(0xFF244838), foreground: Color(0xFFBEECE0)),
  ];

  /// FNV-1a 32-bit على UTF-8 لـ`userId.trim().toLowerCase()`.
  ///
  /// الضرب مكتوب يدوي بالـ16-بت المشطور عشان النتيجة تبقى واحدة على الـVM
  /// والـAOT وعلى كل المنصات (ضرب 32-بت مش موثوق في Dart web).
  static int fnv1a32(String userId) {
    var hash = 0x811c9dc5;
    for (final int b in utf8.encode(userId.trim().toLowerCase())) {
      hash ^= b;
      hash = _mulUint32(hash, 0x01000193);
    }
    return hash;
  }

  static int _mulUint32(int a, int b) {
    final int aLo = a & 0xFFFF;
    final int aHi = a >>> 16;
    final int bLo = b & 0xFFFF;
    final int bHi = b >>> 16;
    final int lo = aLo * bLo;
    final int mid = (aLo * bHi + aHi * bLo) & 0xFFFF;
    return (lo + (mid << 16)) & 0xFFFFFFFF;
  }

  /// 2^32 بتقسم على ٨ بالتساوي، فمفيش انحياز ناحية لون.
  static int indexForUser(String userId) => fnv1a32(userId) % pairs.length;

  static AvatarColorPair colorForUser(String userId) =>
      pairs[indexForUser(userId)];

  /// توزيع ألوان مجموعة: كل عضو بيبدأ من لونه، ولو اتخانق مع عضو قبله
  /// (نفس السلوت) بيدور على أقل سلوت استخدامًا. لحد ٨ أعضاء = صفر تعارض.
  static Map<String, AvatarColorPair> assignForGroup(Iterable<String> memberIds) {
    final List<String> sorted = memberIds.toSet().toList()..sort();
    final List<int> counts = List<int>.filled(pairs.length, 0);
    final Map<String, AvatarColorPair> result = <String, AvatarColorPair>{};
    for (final String id in sorted) {
      final int base = indexForUser(id);
      int bestIdx = base;
      int bestCount = counts[base];
      for (int step = 1; step < pairs.length; step++) {
        final int cand = (base + step) % pairs.length;
        if (counts[cand] < bestCount) {
          bestIdx = cand;
          bestCount = counts[cand];
        }
        if (bestCount == 0) break;
      }
      counts[bestIdx]++;
      result[id] = pairs[bestIdx];
    }
    return result;
  }

  /// أول حرف فعلي من الاسم — بنشيل المسافات والرموز («~»، «+»، «@») عشان
  /// ما نرسمش علامة بدل حرف.
  static String initial(String? name) {
    final String trimmed = (name ?? '').trim();
    if (trimmed.isEmpty) return '';
    for (final int rune in trimmed.runes) {
      final String char = String.fromCharCode(rune);
      if (RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(char)) {
        return char.toUpperCase();
      }
    }
    return String.fromCharCode(trimmed.runes.first);
  }
}

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_contacts/flutter_contacts.dart';

/// صاحب من دفتر التليفونات طابق حساب موجود.
class ContactMatch {
  const ContactMatch({
    required this.userId,
    required this.username,
    required this.displayName,
    required this.contactName,
    this.hash,
  });

  final String userId;
  final String username;
  final String displayName;
  final String contactName;

  /// البصمة اللي طابقت — منها بنعرف اسم صاحبها في الدفتر.
  final String? hash;
}

/// مطابقة دفتر التليفونات — الرقم نفسه مبيطلعش من الموبايل أبدًا.
///
/// كل رقم بيتحوّل لـ SHA-256 هنا على الجهاز، والبصمات بس اللي بتتبعت.
class ContactMatchService {
  ContactMatchService._();

  static final ContactMatchService instance = ContactMatchService._();

  /// بيحوّل رقم مكتوب بأي شكل لصيغة E.164.
  ///
  /// الافتراضي مصر (+20) لأن ده اللي هيستخدمه: 01012345678 يبقى
  /// +201012345678. أي رقم دولي بيبدأ بـ + بيفضل زي ما هو.
  /// بيرجع null لو الرقم مش منطقي.
  static String? normalizeE164(String raw, {String defaultCountry = '+20'}) {
    var digits = raw.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.isEmpty) return null;

    if (digits.startsWith('+')) {
      final rest = digits.substring(1);
      if (rest.length < 8 || rest.length > 15) return null;
      return '+$rest';
    }

    if (digits.startsWith('00')) {
      digits = digits.substring(2);
      if (digits.length < 8 || digits.length > 15) return null;
      return '+$digits';
    }

    final country = defaultCountry.replaceAll('+', '');
    // 01012345678 → نشيل الصفر المحلي ونحط كود البلد
    if (digits.startsWith('0')) {
      final local = digits.replaceFirst(RegExp(r'^0+'), '');
      if (local.length < 7) return null;
      return '+$country$local';
    }

    if (digits.startsWith(country) && digits.length > country.length + 6) {
      return '+$digits';
    }

    if (digits.length < 8 || digits.length > 15) return null;
    return '+$country$digits';
  }

  /// بصمة الرقم: sha256 على صيغة E.164.
  static String? hashPhone(String raw, {String defaultCountry = '+20'}) {
    final e164 = normalizeE164(raw, defaultCountry: defaultCountry);
    if (e164 == null) return null;
    return sha256.convert(utf8.encode(e164)).toString();
  }

  /// بيقرا دفتر التليفونات ويرجّع (بصمة → اسم صاحبها في الدفتر).
  ///
  /// بيرجع map فاضي لو الإذن مرفوض — الشاشة بتتعامل مع ده عادي.
  Future<Map<String, String>> contactHashes() async {
    final granted = await FlutterContacts.requestPermission(readonly: true);
    if (!granted) return <String, String>{};

    final contacts = await FlutterContacts.getContacts(
      withProperties: true,
      withPhoto: false,
    );

    final out = <String, String>{};
    for (final c in contacts) {
      final name = c.displayName.isEmpty ? 'بدون اسم' : c.displayName;
      for (final phone in c.phones) {
        final hash = hashPhone(phone.number);
        if (hash == null) continue;
        out.putIfAbsent(hash, () => name);
      }
    }
    return out;
  }
}

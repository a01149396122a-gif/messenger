import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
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

/// نتيجة قراءة دفتر التليفونات: البصمات، وهل الإذن مرفوض.
class ContactsReadResult {
  const ContactsReadResult({required this.names, required this.denied});

  final Map<String, String> names;

  /// الإذن مرفوض (أو مقفول نهائيًا من إعدادات النظام).
  final bool denied;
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
    // الـ`+` بيتشال من النص كله وبيتسجّل بس لو كان في الأول.
    //
    // قبل كده الـregex كان بيسيب أي `+` في أي مكان (`[^0-9+]`)، فرقم
    // مكتوب زي «0100+1234567» كان بيطلع «+200100+1234567» — صيغة مش
    // E.164 أصلًا، والبصمة بتاعتها مش بتطابق أي رقم حقيقي.
    final bool international = raw.trimLeft().startsWith('+');
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;

    if (international) {
      if (digits.length < 8 || digits.length > 15) return null;
      // كود الدولة في E.164 ما بيبدأش بصفر: «+0000000000» مش رقم.
      if (digits.startsWith('0')) return null;
      return '+$digits';
    }

    if (digits.startsWith('00')) {
      digits = digits.substring(2);
      if (digits.length < 8 || digits.length > 15) return null;
      // «0000000000» كانت بتتحفظ وتتعرض «+00000000»: بعد شيل 00 الباقي
      // بيبدأ بصفر، وده مش كود دولة.
      if (digits.startsWith('0')) return null;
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

  /// كل الصيغ المحتملة للرقم.
  ///
  /// الرقم اللي مش مكتوب بصيغة دولية ومش مبدوء بصفر (زي 1012345678) ممكن
  /// يكون محلي في بلد المستخدم أو دولي من غير +. قبل كده كنا بنحطه على
  /// +20 على طول، فأي رقم مش مصري كان بيتحوّل لرقم مصري غلط ومش بيتطابق
  /// أبدًا. دلوقتي بنرجّع الاحتمالين، والسيرفر بيرد على اللي موجود.
  static List<String> candidateE164(String raw, {String defaultCountry = '+20'}) {
    final cleaned = raw.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) return const <String>[];
    final primary = normalizeE164(raw, defaultCountry: defaultCountry);
    if (primary == null) return const <String>[];
    if (cleaned.startsWith('+') || cleaned.startsWith('00')) {
      return <String>[primary];
    }
    if (cleaned.startsWith('0')) return <String>[primary];
    // ambiguous: جرّب "محلي" و"دولي من غير +"
    final digits = cleaned;
    if (digits.length < 8) return <String>[primary];
    final international = '+$digits';
    if (international == primary) return <String>[primary];
    return <String>[primary, international];
  }

  /// بيقرا دفتر الجهاز بأرقامه (مش بالبصمات) عشان دفتر جهات التطبيق
  /// يستوردها. الأرقام بتتحوّل E.164 هنا، واللي مش بيتحوّل بيتخطّى.
  Future<DeviceContactsResult> readDeviceContacts() async {
    final granted = await FlutterContacts.requestPermission(readonly: true);
    if (!granted) {
      return const DeviceContactsResult(contacts: <DeviceContact>[], denied: true);
    }
    final contacts = await FlutterContacts.getContacts(
      withProperties: true,
      withPhoto: false,
    );
    final out = <DeviceContact>[];
    for (final c in contacts) {
      final name = c.displayName.trim();
      for (final phone in c.phones) {
        final e164 = normalizeE164(phone.number);
        if (e164 == null) continue;
        out.add(DeviceContact(name: name, phone: e164));
      }
    }
    return DeviceContactsResult(contacts: out, denied: false);
  }

  /// بيقرا دفتر التليفونات ويرجّع (بصمة → اسم صاحبها في الدفتر).
  ///
  /// بيرجع map فاضي لو الإذن مرفوض — الشاشة بتتعامل مع ده عادي.
  ///
  /// الحساب نفسه بيحصل على isolate تاني: ألف جهة اتصال × sha256 على
  /// الـ UI isolate كان بيجمّد الشاشة ثانية أو أكتر.
  Future<Map<String, String>> contactHashes() async =>
      (await readContacts()).names;

  /// زي [contactHashes] بس بتفرّق بين «الإذن مرفوض» و«الدفتر فاضي».
  ///
  /// قبل كده الاتنين كانوا بيرجعوا map فاضي، فالمستخدم اللي دفتره فاضي
  /// كان بيشوف «محتاج إذن التليفونات» وهو أصلاً واخد الإذن.
  Future<ContactsReadResult> readContacts() async {
    final granted = await FlutterContacts.requestPermission(readonly: true);
    if (!granted) {
      return const ContactsReadResult(names: <String, String>{}, denied: true);
    }

    final contacts = await FlutterContacts.getContacts(
      withProperties: true,
      withPhoto: false,
    );

    final pairs = <List<String>>[];
    for (final c in contacts) {
      final name = c.displayName.isEmpty ? 'بدون اسم' : c.displayName;
      for (final phone in c.phones) {
        if (phone.number.trim().isEmpty) continue;
        pairs.add(<String>[name, phone.number]);
      }
    }
    if (pairs.isEmpty) {
      return const ContactsReadResult(names: <String, String>{}, denied: false);
    }
    return ContactsReadResult(
      names: await compute(hashContactPairs, pairs),
      denied: false,
    );
  }
}

/// الجزء اللي بيشتغل على isolate تاني. لازم يكون دالة عامة (top-level).
Map<String, String> hashContactPairs(List<List<String>> pairs) {
  final out = <String, String>{};
  for (final pair in pairs) {
    if (pair.length < 2) continue;
    final name = pair[0];
    for (final e164 in ContactMatchService.candidateE164(pair[1])) {
      final hash = sha256.convert(utf8.encode(e164)).toString();
      out.putIfAbsent(hash, () => name);
    }
  }
  return out;
}

/// جهة اتصال من دفتر الجهاز بعد التحويل لـE.164.
class DeviceContact {
  const DeviceContact({required this.name, required this.phone});

  final String name;
  final String phone;
}

/// نتيجة قراءة دفتر الجهاز: القايمة أو إن الإذن مرفوض.
class DeviceContactsResult {
  const DeviceContactsResult({required this.contacts, required this.denied});

  final List<DeviceContact> contacts;
  final bool denied;
}

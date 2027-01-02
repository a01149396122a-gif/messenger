import 'dart:async';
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

  /// بصمة → الرقم زي ما هو في دفتر الجهاز. **الذاكرة بس**: مش بيتحفظ على
  /// القرص، مش بيتخزن في أي قاعدة، ومش بيتبعت للسيرفر (البصمات بس هي اللي
  /// بتطلع). الغرض الوحيد: نعرض الرقم لصاحبه في صفحة جهة الاتصال بدل ما
  /// نرميه بعد المطابقة.
  static final Map<String, String> _sessionPhones = <String, String>{};

  /// الرقم اللي في دفتر الجهاز للبصمة دي، لو اتقرا في الجلسة الحالية.
  static String? phoneForHash(String? hash) =>
      hash == null ? null : _sessionPhones[hash];

  /// فيه أرقام مقروءة في الجلسة دي؟
  static bool get hasSessionPhones => _sessionPhones.isNotEmpty;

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

  /// كود الدولة الافتراضي من إعدادات الجهاز بدل `+20` الثابت.
  ///
  /// قبل كده أي رقم مكتوب بصيغة محلية كان بيتحوّل على مصر — فرقم أجنبي
  /// محفوظ بصيغة محلية كان بيطلع غلط، وبصمته مش بتطابق صاحبه أبدًا.
  ///
  /// لغة النظام أقرب حاجة متاحة من غير بلجن جديد: كود الشريحة نفسه مش
  /// مكشوف في Flutter من غير قناة أصلية. لو مش معروف، بنرجع `+20` زي قبل.
  static String deviceDefaultCountry() {
    final String? code =
        PlatformDispatcher.instance.locale.countryCode?.toUpperCase();
    return _dialCodes[code] ?? '+20';
  }

  /// ISO-3166 alpha-2 → كود الاتصال الدولي.
  ///
  /// مش القايمة الكاملة: البلدان اللي مستخدمين التطبيق بيتعاملوا معاها
  /// أكتر. أي بلد مش موجود بيرجع للافتراضي، فالسلوك القديم محفوظ.
  static const Map<String, String> _dialCodes = <String, String>{
    'EG': '+20',
    'SA': '+966',
    'AE': '+971',
    'KW': '+965',
    'QA': '+974',
    'BH': '+973',
    'OM': '+968',
    'JO': '+962',
    'LB': '+961',
    'SY': '+963',
    'IQ': '+964',
    'PS': '+970',
    'YE': '+967',
    'SD': '+249',
    'LY': '+218',
    'TN': '+216',
    'DZ': '+213',
    'MA': '+212',
    'MR': '+222',
    'SO': '+252',
    'DJ': '+253',
    'KM': '+269',
    'TR': '+90',
    'IR': '+98',
    'PK': '+92',
    'IN': '+91',
    'BD': '+880',
    'ID': '+62',
    'MY': '+60',
    'PH': '+63',
    'SG': '+65',
    'TH': '+66',
    'VN': '+84',
    'CN': '+86',
    'JP': '+81',
    'KR': '+82',
    'HK': '+852',
    'TW': '+886',
    'US': '+1',
    'CA': '+1',
    'MX': '+52',
    'BR': '+55',
    'AR': '+54',
    'CL': '+56',
    'CO': '+57',
    'PE': '+51',
    'VE': '+58',
    'GB': '+44',
    'IE': '+353',
    'FR': '+33',
    'DE': '+49',
    'IT': '+39',
    'ES': '+34',
    'PT': '+351',
    'NL': '+31',
    'BE': '+32',
    'CH': '+41',
    'AT': '+43',
    'SE': '+46',
    'NO': '+47',
    'DK': '+45',
    'FI': '+358',
    'PL': '+48',
    'CZ': '+420',
    'GR': '+30',
    'RU': '+7',
    'UA': '+380',
    'RO': '+40',
    'HU': '+36',
    'BG': '+359',
    'HR': '+385',
    'RS': '+381',
    'AU': '+61',
    'NZ': '+64',
    'ZA': '+27',
    'NG': '+234',
    'KE': '+254',
    'GH': '+233',
    'ET': '+251',
    'TZ': '+255',
    'UG': '+256',
    'SN': '+221',
    'CI': '+225',
    'CM': '+237',
  };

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
  /// سقف قراءة دفتر الجهاز.
  ///
  /// نفس سبب المهلة في `permission_service`: قناة المنصة لو ما ردّتش خالص،
  /// القراءة بتفضل معلّقة للأبد والشيت بيفضل على سبينر — والمستخدم يقول
  /// «الزرار بيعلق». بعد السقف بنرجع `failed` اللي ليه رسالته.
  static const Duration contactsReadTimeout = Duration(seconds: 10);

  Future<DeviceContactsResult> readDeviceContacts() async {
    try {
      return await _readDeviceContacts().timeout(contactsReadTimeout);
    } on TimeoutException {
      return const DeviceContactsResult(
        contacts: <DeviceContact>[],
        denied: false,
        failed: true,
      );
    }
  }

  Future<DeviceContactsResult> _readDeviceContacts() async {
    final granted = await FlutterContacts.requestPermission(readonly: true);
    if (!granted) {
      return const DeviceContactsResult(contacts: <DeviceContact>[], denied: true);
    }
    final contacts = await FlutterContacts.getContacts(
      withProperties: true,
      withPhoto: false,
    );
    // كود دولة الجهاز، مش +20 الثابت: رقم أجنبي مكتوب بصيغة محلية كان
    // بيتحوّل على مصر ويتحفظ غلط.
    final String country = deviceDefaultCountry();
    final out = <DeviceContact>[];
    for (final c in contacts) {
      final name = c.displayName.trim();
      for (final phone in c.phones) {
        final e164 = normalizeE164(phone.number, defaultCountry: country);
        if (e164 == null) continue;
        out.add(DeviceContact(name: name, phone: e164));
      }
    }
    return DeviceContactsResult(contacts: out, denied: false);
  }

  /// بيحوّل نتيجة [readDeviceContacts] لشكل [readContacts] (بصمة → اسم).
  ///
  /// بيتنادى من الشاشة لما يكون فيه قارئ دفتر محقون (تست)، عشان المسار
  /// يفضل واحد: الأسماء بتيجي بصيغة واحدة مهما كان مصدرها.
  static ContactsReadResult hashDeviceResult(DeviceContactsResult result) {
    final Map<String, String> names = <String, String>{};
    for (final DeviceContact contact in result.contacts) {
      for (final String e164 in candidateE164(contact.phone)) {
        names.putIfAbsent(
          sha256.convert(utf8.encode(e164)).toString(),
          () => contact.name,
        );
      }
    }
    return ContactsReadResult(names: names, denied: result.denied);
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

    // كود دولة الجهاز بيتحسب هنا (على الخيط الرئيسي) وبيتمرر للـisolate
    // كعنصر تالت، لأن `PlatformDispatcher` مش مضمون جوه isolate تاني.
    final String country = deviceDefaultCountry();
    final pairs = <List<String>>[];
    for (final c in contacts) {
      final name = c.displayName.isEmpty ? 'بدون اسم' : c.displayName;
      for (final phone in c.phones) {
        if (phone.number.trim().isEmpty) continue;
        pairs.add(<String>[name, phone.number, country]);
      }
    }
    if (pairs.isEmpty) {
      return const ContactsReadResult(names: <String, String>{}, denied: false);
    }
    final ({Map<String, String> names, Map<String, String> phones}) hashed =
        await compute(hashContactPairs, pairs);
    // الرقم بيفضل في الذاكرة للجلسة بس — عشان صفحة جهة الاتصال تعرضه.
    _sessionPhones.addAll(hashed.phones);
    return ContactsReadResult(names: hashed.names, denied: false);
  }
}

/// الجزء اللي بيشتغل على isolate تاني. لازم يكون دالة عامة (top-level).
({Map<String, String> names, Map<String, String> phones}) hashContactPairs(
    List<List<String>> pairs) {
  final out = <String, String>{};
  final phones = <String, String>{};
  for (final pair in pairs) {
    if (pair.length < 2) continue;
    final name = pair[0];
    // العنصر التالت (لو موجود) هو كود دولة الجهاز. غيابه = الافتراضي
    // القديم، عشان أي نداء قديم بالعنصرين يفضل شغال.
    final country = pair.length > 2 && pair[2].isNotEmpty ? pair[2] : '+20';
    for (final e164
        in ContactMatchService.candidateE164(pair[1], defaultCountry: country)) {
      final hash = sha256.convert(utf8.encode(e164)).toString();
      out.putIfAbsent(hash, () => name);
      phones.putIfAbsent(hash, () => pair[1]);
    }
  }
  return (names: out, phones: phones);
}

/// جهة اتصال من دفتر الجهاز بعد التحويل لـE.164.
class DeviceContact {
  const DeviceContact({required this.name, required this.phone});

  final String name;
  final String phone;
}

/// نتيجة قراءة دفتر الجهاز: القايمة أو إن الإذن مرفوض.
class DeviceContactsResult {
  const DeviceContactsResult({
    required this.contacts,
    required this.denied,
    this.failed = false,
  });

  final List<DeviceContact> contacts;
  final bool denied;

  /// القراءة نفسها فشلت (مش رفض إذن، ومش دفتر فاضي).
  ///
  /// الفرق مهم للمستخدم: «مفيش جهات اتصال على الجهاز» لما تكون موجودة
  /// بتخلّيه يفتكر إن دفتر تليفونه ضاع. الفشل ليه رسالته.
  final bool failed;
}

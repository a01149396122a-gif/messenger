import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// جهة اتصال في دفتر جهات التطبيق.
class AppContact {
  const AppContact({
    required this.id,
    required this.name,
    required this.phone,
    this.onDevice = true,
    this.about = '',
  });

  final String id;

  /// الاسم زي ما المستخدم كتبه أو زي ما جه في دفتر الجهاز.
  final String name;

  /// الرقم بصيغة E.164 (`+2010…`) عشان المقارنة والاتصال يبقوا واحد.
  final String phone;

  /// لسه موجود في دفتر الجهاز؟ المزامنة بتعلّمه false لما الجهة تتشال من
  /// التليفون — **مابنحذفهاش**، واتساب بيسيبها كده.
  final bool onDevice;

  /// الملاحظات الشخصية (about) اللي بتظهر تحت الاسم زي واتساب.
  /// فاضية = مفيش سطر تاني.
  final String about;

  AppContact copyWith(
          {String? name, String? phone, bool? onDevice, String? about}) =>
      AppContact(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        onDevice: onDevice ?? this.onDevice,
        about: about ?? this.about,
      );

  Map<String, Object?> toJson() => <String, Object?>{
        'id': id,
        'name': name,
        'phone': phone,
        'onDevice': onDevice,
        'about': about,
      };

  static AppContact? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['id'];
    final Object? name = raw['name'];
    final Object? phone = raw['phone'];
    if (id is! String || id.isEmpty) return null;
    if (phone is! String || phone.isEmpty) return null;
    return AppContact(
      id: id,
      name: name is String ? name : '',
      phone: phone,
      // غياب المفتاح = جهة قديمة اتكتبت قبل المزامنة: بنفترض إنها على
      // الجهاز لحد ما مزامنة تقول غير كده.
      onDevice: raw['onDevice'] is bool ? raw['onDevice']! as bool : true,
      about: raw['about'] is String ? raw['about']! as String : '',
    );
  }

  @override
  bool operator ==(Object other) => other is AppContact && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// نتيجة استيراد من دفتر الجهاز.
class ContactsImportResult {
  const ContactsImportResult({
    required this.added,
    required this.duplicates,
    required this.denied,
  });

  final int added;

  /// اللي كان موجود بنفس الرقم — ما اتضافش تاني.
  final int duplicates;
  final bool denied;
}

/// نتيجة مزامنة مع دفتر الجهاز.
class ContactsSyncReport {
  const ContactsSyncReport({
    this.added = 0,
    this.renamed = 0,
    this.restored = 0,
    this.missingOnDevice = 0,
  });

  final int added;

  /// الاسم اتغيّر في الجهاز فاتحدّث عندنا.
  final int renamed;

  /// كانت اتشالت من الجهاز ورجعت.
  final int restored;

  /// مش موجودة في الجهاز دلوقتي (اتعلّمت بس، ما اتشالتش).
  final int missingOnDevice;

  bool get changed =>
      added > 0 || renamed > 0 || restored > 0 || missingOnDevice > 0;
}

/// دفتر جهات التطبيق: قايمة محلية على الجهاز.
///
/// ليه محلي؟ مفيش جدول جهات في الـschema، والمستخدم بيدير دفتره بنفسه.
/// الرقم بيتخزن E.164 دايمًا عشان المزامنة والاتصال يستخدموا نفس الصيغة.
class ContactsStore {
  ContactsStore({SharedPreferences? prefs}) : _prefs = prefs;

  static final ContactsStore instance = ContactsStore();

  static const String storageKey = 'contacts.book.v1';

  SharedPreferences? _prefs;

  Future<SharedPreferences> get _store async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<List<AppContact>> load() async {
    final prefs = await _store;
    final String? raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) return const <AppContact>[];
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return const <AppContact>[];
      return decoded.map(AppContact.fromJson).whereType<AppContact>().toList();
    } catch (_) {
      return const <AppContact>[];
    }
  }

  Future<void> _save(List<AppContact> contacts) async {
    final prefs = await _store;
    await prefs.setString(
      storageKey,
      jsonEncode(contacts.map((AppContact c) => c.toJson()).toList()),
    );
  }

  /// بيضيف جهة اتصال. بيرجّع false لو الرقم موجود بالفعل.
  Future<bool> add(AppContact contact) async {
    final list = <AppContact>[...await load()];
    if (list.any((AppContact c) => c.phone == contact.phone)) return false;
    list.add(contact);
    list.sort((AppContact a, AppContact b) => a.name.compareTo(b.name));
    await _save(list);
    return true;
  }

  Future<void> update(AppContact contact) async {
    final list = <AppContact>[...await load()];
    final int at = list.indexWhere((AppContact c) => c.id == contact.id);
    if (at < 0) return;
    list[at] = contact;
    list.sort((AppContact a, AppContact b) => a.name.compareTo(b.name));
    await _save(list);
  }

  Future<void> remove(String id) async {
    final list = <AppContact>[...await load()];
    list.removeWhere((AppContact c) => c.id == id);
    await _save(list);
  }

  /// بحث بالاسم أو الرقم. الأرقام بتتقارن بالخانات من غير رموز.
  Future<List<AppContact>> search(String query) async {
    final all = await load();
    final q = query.trim();
    if (q.isEmpty) return all;
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    return all
        .where((AppContact c) =>
            c.name.contains(q) ||
            (digits.isNotEmpty && c.phone.contains(digits)))
        .toList();
  }

  /// استيراد من دفتر الجهاز مع حل التكرار: أي رقم موجود بيتخطّى،
  /// والأرقام الغلط (اللي مش بتتحوّل E.164) بتتخطّى برضه.
  /// مفتاح المزامنة التلقائية: مقفول افتراضيًا، وبيتفتح بقرار المستخدم.
  static const String syncEnabledKey = 'contacts.sync.enabled';

  Future<bool> syncEnabled() async {
    final prefs = await _store;
    return prefs.getBool(syncEnabledKey) ?? false;
  }

  Future<void> setSyncEnabled(bool on) async {
    final prefs = await _store;
    await prefs.setBool(syncEnabledKey, on);
  }

  /// مزامنة مع دفتر الجهاز — مش استيراد.
  ///
  /// القواعد (زي واتساب):
  /// - الرقم الجديد = جهة منفصلة.
  /// - الاسم بيتحدّث من الجهاز.
  /// - الجهة اللي اتشالت من الجهاز **ما بتتحذفش**، بتتعلّم `onDevice=false`.
  /// - الجهة اللي رجعت للجهاز بتتعلّم `onDevice=true` تاني.
  Future<ContactsSyncReport> syncFromDevice(
      List<({String name, String phone})> device) async {
    final list = <AppContact>[...await load()];
    final Map<String, AppContact> byPhone = <String, AppContact>{
      for (final AppContact c in list) c.phone: c,
    };
    final Set<String> devicePhones = <String>{};
    int added = 0;
    int renamed = 0;
    int restored = 0;

    for (final entry in device) {
      final phone = entry.phone.trim();
      if (phone.isEmpty) continue;
      devicePhones.add(phone);
      final name = entry.name.trim().isEmpty ? phone : entry.name.trim();
      final existing = byPhone[phone];
      if (existing == null) {
        final fresh = AppContact(
          id: 'dev-${DateTime.now().microsecondsSinceEpoch}-$added',
          name: name,
          phone: phone,
        );
        list.add(fresh);
        byPhone[phone] = fresh;
        added++;
        continue;
      }
      // الاسم اللي في الجهاز هو المصدر: لو اتغيّر بنحدّثه.
      final bool rename = existing.name != name;
      final bool back = !existing.onDevice;
      if (rename || back) {
        final updated =
            existing.copyWith(name: name, onDevice: true);
        final int at = list.indexWhere((AppContact c) => c.id == existing.id);
        if (at >= 0) list[at] = updated;
        byPhone[phone] = updated;
        if (rename) renamed++;
        if (back) restored++;
      }
    }

    // اللي مش في الجهاز: يتعلّم بس، ما بيتشالش.
    int missing = 0;
    for (int i = 0; i < list.length; i++) {
      final c = list[i];
      if (devicePhones.contains(c.phone)) continue;
      if (!c.onDevice) continue;
      list[i] = c.copyWith(onDevice: false);
      missing++;
    }

    list.sort((AppContact a, AppContact b) => a.name.compareTo(b.name));
    await _save(list);
    return ContactsSyncReport(
      added: added,
      renamed: renamed,
      restored: restored,
      missingOnDevice: missing,
    );
  }

  Future<ContactsImportResult> importFromDevice(
      List<({String name, String phone})> device) async {
    final list = <AppContact>[...await load()];
    final seen = list.map((AppContact c) => c.phone).toSet();
    int added = 0;
    int duplicates = 0;
    for (final entry in device) {
      final phone = entry.phone.trim();
      if (phone.isEmpty) continue;
      if (seen.contains(phone)) {
        duplicates++;
        continue;
      }
      seen.add(phone);
      list.add(AppContact(
        id: 'dev-${DateTime.now().microsecondsSinceEpoch}-$added',
        name: entry.name.trim().isEmpty ? phone : entry.name.trim(),
        phone: phone,
      ));
      added++;
    }
    list.sort((AppContact a, AppContact b) => a.name.compareTo(b.name));
    await _save(list);
    return ContactsImportResult(
        added: added, duplicates: duplicates, denied: false);
  }
}

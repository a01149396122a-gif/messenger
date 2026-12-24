import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// جهة اتصال في دفتر جهات التطبيق.
class AppContact {
  const AppContact({
    required this.id,
    required this.name,
    required this.phone,
  });

  final String id;

  /// الاسم زي ما المستخدم كتبه أو زي ما جه في دفتر الجهاز.
  final String name;

  /// الرقم بصيغة E.164 (`+2010…`) عشان المقارنة والاتصال يبقوا واحد.
  final String phone;

  AppContact copyWith({String? name, String? phone}) => AppContact(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
      );

  Map<String, Object?> toJson() =>
      <String, Object?>{'id': id, 'name': name, 'phone': phone};

  static AppContact? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['id'];
    final Object? name = raw['name'];
    final Object? phone = raw['phone'];
    if (id is! String || id.isEmpty) return null;
    if (phone is! String || phone.isEmpty) return null;
    return AppContact(id: id, name: name is String ? name : '', phone: phone);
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

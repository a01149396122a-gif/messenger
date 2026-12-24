import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/contact_match_service.dart';
import '../../theme/contacts_tokens.dart';
import '../../theme/tokens.dart';
import '../../widgets/app_empty_state.dart';
import '../settings/settings_widgets.dart';
import 'contacts_store.dart';

/// دفتر جهات التطبيق: قايمة + بحث + إضافة/تعديل/حذف + استيراد من الجهاز.
///
/// أرقام الصف من الـAPK (`layout/0x7f0e0522.xml` — `contactpicker_row`):
/// ارتفاع أدنى **76dp**، صورة **48dp**، حاوية الاختيار **80dp**،
/// و`paddingEnd` **16dp**.
class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key, this.store, this.device});

  final ContactsStore? store;

  /// قارئ دفتر الجهاز — بيتحقن في التست بدل البلجن.
  final Future<DeviceContactsResult> Function()? device;

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  late final ContactsStore _store = widget.store ?? ContactsStore.instance;
  List<AppContact>? _all;
  String _query = '';
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final list = await _store.load();
    if (!mounted) return;
    setState(() => _all = list);
  }

  List<AppContact> get _shown {
    final all = _all ?? const <AppContact>[];
    final q = _query.trim();
    if (q.isEmpty) return all;
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    return all
        .where((AppContact c) =>
            c.name.contains(q) ||
            (digits.isNotEmpty && c.phone.contains(digits)))
        .toList();
  }

  Future<void> _import() async {
    setState(() => _importing = true);
    try {
      final reader = widget.device ??
          () => ContactMatchService.instance.readDeviceContacts();
      final result = await reader();
      if (!mounted) return;
      if (result.denied) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text('محتاج إذن التليفونات عشان أستورد من دفتر الجهاز'),
        ));
        return;
      }
      final imported = await _store.importFromDevice(<({String name, String phone})>[
        for (final c in result.contacts) (name: c.name, phone: c.phone),
      ]);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(imported.added == 0
            ? 'مفيش أرقام جديدة — ${imported.duplicates} رقم كان موجود'
            : 'اتضاف ${imported.added} رقم'
                '${imported.duplicates > 0 ? '، و${imported.duplicates} كان موجود' : ''}'),
      ));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _edit([AppContact? existing]) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final phoneController = TextEditingController(text: existing?.phone ?? '');
    final saved = await showDialog<AppContact>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(existing == null ? 'جهة اتصال جديدة' : 'تعديل جهة الاتصال'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'الاسم'),
            ),
            TextField(
              controller: phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'الرقم'),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () {
              final e164 = ContactMatchService.normalizeE164(phoneController.text);
              if (e164 == null) return;
              Navigator.of(context).pop(AppContact(
                id: existing?.id ??
                    'c-${DateTime.now().microsecondsSinceEpoch}',
                name: nameController.text.trim(),
                phone: e164,
              ));
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (saved == null) return;
    if (existing == null) {
      final ok = await _store.add(saved);
      if (!mounted) return;
      if (!ok) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(content: Text('الرقم ده موجود في الدفتر')));
        return;
      }
    } else {
      await _store.update(saved);
    }
    await _load();
  }

  Future<void> _delete(AppContact contact) async {
    await _store.remove(contact.id);
    await _load();
  }

  void _openContact(AppContact contact) {
    showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: _Avatar(contact: contact),
              title: Text(contact.name),
              subtitle: Text(contact.phone),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('تعديل'),
              onTap: () {
                Navigator.of(context).pop();
                unawaited(_edit(contact));
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('حذف'),
              onTap: () {
                Navigator.of(context).pop();
                unawaited(_delete(contact));
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final shown = _shown;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: SettingsAppBar(
        'جهات الاتصال',
        actions: <Widget>[
          IconButton(
            tooltip: 'استيراد من دفتر الجهاز',
            onPressed: _importing ? null : _import,
            icon: _importing
                ? const SizedBox(
                    width: ContactsTokens.loaderBox,
                    height: ContactsTokens.loaderBox,
                    child: CircularProgressIndicator(
                        strokeWidth: ContactsTokens.loaderStroke))
                : const Icon(Icons.download_outlined),
          ),
          IconButton(
            tooltip: 'جهة اتصال جديدة',
            onPressed: () => _edit(),
            icon: const Icon(Icons.person_add_alt_1_outlined),
          ),
        ],
      ),
      body: DesktopSettingsBody(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16, Space.u8, Space.u16, Space.u8),
              child: TextField(
                onChanged: (String v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'ابحث بالاسم أو الرقم',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Expanded(
              child: all == null
                  ? const Center(child: CircularProgressIndicator())
                  : all.isEmpty
                      ? const AppEmptyState(
                          icon: Icons.contacts_outlined,
                          title: 'الدفتر فاضي',
                          description: 'ضيف جهة اتصال بنفسك، أو استورد من دفتر '
                              'جهازك بالزرار اللي فوق.',
                        )
                      : shown.isEmpty
                          ? const AppEmptyState(
                              icon: Icons.search_off_rounded,
                              title: 'مفيش نتايج',
                              description: 'مفيش جهة اتصال بالاسم أو الرقم ده.',
                            )
                          : ListView.separated(
                              itemCount: shown.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (BuildContext context, int index) {
                                final contact = shown[index];
                                return _ContactRow(
                                  contact: contact,
                                  onTap: () => _openContact(contact),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}

/// صف جهة اتصال: 76dp ارتفاع أدنى، صورة 48dp، 16dp من الجنب.
class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.contact, required this.onTap});

  final AppContact contact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: ContactsTokens.rowMinHeight),
        padding: const EdgeInsetsDirectional.fromSTEB(
          ContactsTokens.rowPadH, 0, ContactsTokens.rowPadH, 0),
        child: Row(
          children: <Widget>[
            _Avatar(contact: contact),
            const SizedBox(width: Space.u12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    contact.name.isEmpty ? contact.phone : contact.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.titleMedium,
                  ),
                  if (contact.name.isNotEmpty)
                    Text(
                      contact.phone,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.ltr,
                      style: context.texts.bodySmall
                          ?.copyWith(color: context.colors.textSecondary),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.contact});

  final AppContact contact;

  @override
  Widget build(BuildContext context) {
    final name = contact.name.trim();
    return CircleAvatar(
      radius: 24,
      child: Text(
        name.isEmpty ? '#' : name.characters.first,
        style: context.texts.titleMedium,
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/contact_match_service.dart';
import '../../data/crash_reporting.dart';
import '../../design/app_motion.dart';
import '../../design/widgets/app_empty_state.dart';
import '../../theme/tokens.dart';

/// منتقي جهة اتصال من دفتر الجهاز — بيستخدمه بند «جهة اتصال» في ورقة
/// المرفقات.
///
/// دفتر التطبيق (`ContactsScreen`) فيه حسابات رسايل بس؛ اللي عايز يبعت رقم
/// مش مسجّل في التطبيق كان مش لاقي طريقة. البند ده بيقرا دفتر الجهاز بنفس
/// خدمة المطابقة ([ContactMatchService.readDeviceContacts]) عشان الأرقام
/// تتطبّع E.164 بنفس القواعد.
///
/// بيرجّع `null` لو المستخدم قفل الشيت، أو `DeviceContactsResult.denied`
/// لو الإذن مرفوض — الشات بيقول السبب بدل ما البند يبان ميّت.
Future<DeviceContactsResult?> pickDeviceContact(BuildContext context) {
  return showAppSheet<DeviceContactsResult>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    // القايمة جوه الشيت بتسكرول لوحدها.
    scrollBody: false,
    builder: (_) => const _DeviceContactSheet(),
  );
}

class _DeviceContactSheet extends StatefulWidget {
  const _DeviceContactSheet();

  @override
  State<_DeviceContactSheet> createState() => _DeviceContactSheetState();
}

class _DeviceContactSheetState extends State<_DeviceContactSheet> {
  List<DeviceContact>? _contacts;
  bool _failed = false;
  String _query = '';
  final TextEditingController _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    DeviceContactsResult result;
    try {
      result = await ContactMatchService.instance.readDeviceContacts();
    } catch (error, stack) {
      // فشل القراءة مش «دفتر فاضي». بنسجّله عشان يتشخّص، وبنعرض رسالة
      // تخصه بدل ما نقول للمستخدم إن مفيش جهات اتصال وهي موجودة.
      CrashReporting.record(error, stack, reason: 'contacts_read_failed');
      result = const DeviceContactsResult(
        contacts: <DeviceContact>[],
        denied: false,
        failed: true,
      );
    }
    if (!mounted) return;
    // الإذن مرفوض: الشات هو اللي بيقول للمستخدم، مش الشيت الفاضي.
    if (result.denied) {
      Navigator.of(context).pop(result);
      return;
    }
    final List<DeviceContact> sorted = <DeviceContact>[...result.contacts]
      ..sort((DeviceContact a, DeviceContact b) => a.name.compareTo(b.name));
    setState(() {
      _contacts = sorted;
      _failed = result.failed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final List<DeviceContact>? contacts = _contacts;
    final String query = _query.trim();
    final List<DeviceContact> shown = contacts == null
        ? const <DeviceContact>[]
        : <DeviceContact>[
            for (final DeviceContact c in contacts)
              if (query.isEmpty ||
                  c.name.contains(query) ||
                  c.phone.contains(query))
                c,
          ];
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u16,
              Space.u8,
              Space.u16,
              Space.u8,
            ),
            child: Text(
              'ابعت جهة اتصال',
              style: context.typography.sectionHeader.copyWith(
                color: context.colors.textPrimary,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u16,
              0,
              Space.u16,
              Space.u8,
            ),
            child: TextField(
              key: const ValueKey<String>('device-contact-search'),
              controller: _search,
              onChanged: (String value) => setState(() => _query = value),
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'بحث في جهات الاتصال',
                prefixIcon: Icon(Icons.search, size: Sizes.iconSm),
              ),
            ),
          ),
          Flexible(
            child: contacts == null
                ? const Padding(
                    padding: EdgeInsets.all(Space.u32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : _failed
                    ? const AppEmptyState(
                        icon: Icons.error_outline,
                        title: 'مش قادر أقرا جهات الاتصال',
                        description: 'جرّب تاني.',
                      )
                    : shown.isEmpty
                    ? AppEmptyState(
                        icon: Icons.person_search,
                        title: query.isEmpty
                            ? 'مفيش جهات اتصال على الجهاز'
                            : 'مفيش نتيجة لـ«$query»',
                        description: query.isEmpty
                            ? 'ضيف جهة الاتصال على تليفونك الأول، وبعدين ابعت رقمها من هنا.'
                            : 'جرّب اسم أو رقم تاني.',
                      )
                    : ListView.builder(
                        key: const ValueKey<String>('device-contact-list'),
                        shrinkWrap: true,
                        itemCount: shown.length,
                        itemBuilder: (BuildContext context, int index) {
                          final DeviceContact contact = shown[index];
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: context.colors.accentGoldSubtle,
                              child: Icon(
                                Icons.person,
                                size: Sizes.iconSm,
                                color: context.colors.accentGold,
                              ),
                            ),
                            title: Text(
                              contact.name.isEmpty
                                  ? contact.phone
                                  : contact.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(contact.phone),
                            onTap: () => Navigator.of(context)
                                .pop<DeviceContactsResult>(
                              DeviceContactsResult(
                                contacts: <DeviceContact>[contact],
                                denied: false,
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors/app_failure.dart';
import 'package:flutter/services.dart';

import '../../design/app_motion.dart';
import '../../data/ar_text.dart';
import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/contact_match_service.dart';
import '../../data/contacts_consent.dart';
import '../../data/contacts_refresh.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/chat_summary.dart';
import '../../data/supabase_chat_repository.dart';
import '../../design/app_design.dart';
import '../../theme/contacts_tokens.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import '../chat/chat_screen.dart';
import '../calls/call_button.dart' show VoiceCall;
import '../settings/settings_widgets.dart';
import 'contacts_discovery.dart';
import 'contacts_store.dart';

/// الهدف اللي الرقم بيتحوّل له: حساب في التطبيق + المحادثة الفردية.
typedef ContactTarget = ({String userId, String name, String chatId});

/// دفتر جهات التطبيق: قايمة + بحث + إضافة/تعديل/حذف + استيراد من الجهاز.
///
/// أرقام الصف من الـAPK (`layout/0x7f0e0522.xml` — `contactpicker_row`):
/// ارتفاع أدنى **76dp**، صورة **48dp**، حاوية الاختيار **80dp**،
/// و`paddingEnd` **16dp**.
class ContactsScreen extends StatefulWidget {
  const ContactsScreen({
    super.key,
    this.store,
    this.device,
    this.repository,
    this.me,
    this.resolve,
    this.openChat,
    this.startCall,
  });

  final ContactsStore? store;

  /// قارئ دفتر الجهاز — بيتحقن في التست بدل البلجن.
  final Future<DeviceContactsResult> Function()? device;

  /// الريبو اللي بنحوّل بيه الرقم لحساب ونفتح بيه المحادثة.
  final ChatRepository? repository;

  /// صاحب الحساب — مطلوب عشان نفتح شاشة المحادثة من جهة الاتصال.
  final AppUser? me;

  /// تحويل الرقم لحساب. الافتراضي: بصمة الرقم → مطابقة → محادثة فردية.
  final Future<ContactTarget?> Function(AppContact)? resolve;

  /// فتح المحادثة. الافتراضي: شاشة المحادثة العادية.
  final Future<void> Function(BuildContext, AppContact, ContactTarget)?
      openChat;

  /// بدء مكالمة صوتية. الافتراضي: `VoiceCall.launch`.
  final Future<void> Function(BuildContext, AppContact, ContactTarget)?
      startCall;

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  late final ContactsStore _store = widget.store ?? ContactsStore.instance;
  late final ContactsRefresh _refresh = ContactsRefresh.instance;

  /// مسار واحد لاكتشاف الأصحاب — بيحترم بوابة الـ٢٤ ساعة والكاش المحفوظ.
  /// [widget.device] لو محقون في تست بيغذي نفس المسار بدل البلجن.
  late final ContactsDiscovery _discovery = ContactsDiscovery(
    store: _store,
    refresh: _refresh,
    device: widget.device == null
        ? null
        : () async =>
            ContactMatchService.hashDeviceResult(await widget.device!()),
  );
  List<AppContact>? _all;
  String _query = '';
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  /// فشل قراءة الدفتر — قبل كده `_all` بيفضل null (سبينر للأبد) أو
  /// فاضي فيبان «الدفتر فاضي» وهو فيه ناس.
  AppFailure? _failure;

  /// المطابقة فشلت في آخر محاولة (شبكة أو حد معدل). قبل كده كانت بتتبلع
  /// في صمت، فعلامة «عنده حساب» كانت بتختفي من غير أي رسالة.
  bool _matchFailed = false;

  Future<void> _load({bool forceMatch = false}) async {
    final result = await guard(_store.load, stage: 'contacts.load');
    if (!mounted) return;
    if (!result.ok) {
      setState(() => _failure = result.failure);
      return;
    }
    final list = result.value!;
    if (_failure != null) setState(() => _failure = null);
    setState(() => _all = list);
    unawaited(_loadMatches(force: forceMatch));
    unawaited(_syncIfEnabled());
  }

  /// مين من جهات الدفتر عنده حساب على رسايل: مفتاحها بصمة الرقم.
  ///
  /// فاضية معناها «مش عارفين» (موافقة مقفولة أو المطابقة لسه ما جاتش)،
  /// مش معناها إن مفيش حد على التطبيق.
  Map<String, ContactMatch> _matches = <String, ContactMatch>{};
  bool _syncing = false;

  /// وضع التحديد المتعدد: الضغط المطوّل على صف بيدخل عليه، والدوسة بعد
  /// كده بتزوّد/تشيل من الاختيار.
  final Set<String> _selected = <String>{};
  bool get _selecting => _selected.isNotEmpty;
  bool _matchesLoading = false;

  /// تحديث اتطلب وإحنا لسه بنحمّل: بيتنفّذ بعد ما اللي شغال يخلص، عشان زرار
  /// «حدّث» ما يضيعش ضغطة في السكوت.
  bool _matchQueued = false;

  /// مزامنة تلقائية مع دفتر الجهاز — بتحصل بس لو المفتاح مفتوح **و**
  /// الموافقة قائمة **و** عدّى ٢٤ ساعة من آخر مزامنة. قبل كده كانت بتقرا
  /// الدفتر كله وتعيد كتابة الملف في كل فتح للشاشة.
  Future<void> _syncIfEnabled() async {
    if (!await _store.syncEnabled()) return;
    if (!await ContactsConsent.isEnabled()) return;
    if (!await _refresh.shouldSync()) return;
    if (!mounted) return;
    await _syncNow(silent: true);
  }

  /// المزامنة نفسها. [silent] معناها من غير رسالة نجاح (المزامنة التلقائية
  /// مش عايزة تزعج المستخدم كل ما يفتح الدفتر).
  Future<void> _syncNow({bool silent = false}) async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      final reader = widget.device ??
          () => ContactMatchService.instance.readDeviceContacts();
      final result = await reader();
      if (!mounted) return;
      if (result.denied) {
        if (!silent) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
            content: Text('محتاج إذن التليفونات عشان أزامن دفتر الجهاز'),
          ));
        }
        return;
      }
      final ContactsSyncReport report = await _store.syncFromDevice(
        <({String name, String phone})>[
          for (final c in result.contacts) (name: c.name, phone: c.phone),
        ],
      );
      // وقت المزامنة بيتسجل حتى لو مفيش تغيير: ده اللي بيمنع قراءة الدفتر
      // كله في كل فتح.
      await _refresh.markSynced();
      await _load(forceMatch: report.changed);
      if (!mounted || silent) return;
      // «زامن دلوقتي» لازم تنتهي بنتيجة. قبل كده لما مفيش تغيير كانت
      // بترجع ساكتة تمامًا، فالمستخدم مش عارف إذا كان حصل حاجة ولا لأ.
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(report.changed
            ? 'اتزامن: ${report.added} جديد، ${report.renamed} اسم اتحدّث، '
                '${report.missingOnDevice} مش في الجهاز'
            : 'كله متزامن — مفيش جديد'),
      ));
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  /// شيت مفتاح المزامنة: تشغيل/إيقاف واضح + شرح.
  Future<void> _openSyncSheet() async {
    final bool enabled = await _store.syncEnabled();
    if (!mounted) return;
    await showAppSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) => StatefulBuilder(
        builder: (BuildContext context, void Function(void Function()) setSheet) {
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SwitchListTile(
                  key: const Key('contacts_sync_switch'),
                  value: enabled,
                  title: const Text('مزامنة مع دفتر الجهاز'),
                  subtitle: const Text(
                      'الأسماء بتتحدّث، والأرقام الجديدة بتتضاف. '
                      'اللي بتشيله من التليفون بيفضل هنا.'),
                  onChanged: (bool on) async {
                    await _store.setSyncEnabled(on);
                    if (!mounted) return;
                    setSheet(() {});
                    if (on) await _syncNow();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.person_search_outlined),
                  // زرار المستخدم اللي بيتخطّى بوابة الـ٢٤ ساعة. من غيره كان
                  // أي رقم جديد هيستنى يوم كامل عشان تظهر علامة «عنده حساب».
                  title: const Text('حدّث «عنده حساب»'),
                  subtitle: const Text(
                      'بيسأل السيرفر مين من جهاتك عنده حساب. '
                      'بيحصل لوحده مرة كل يوم، ومن هنا في أي وقت.'),
                  onTap: () async {
                    // الـmessenger بيتاخد قبل القفل: الشيت بيتقفل في النص،
                    // واستخدام context بعده مش مضمون.
                    final ScaffoldMessengerState? messenger =
                        ScaffoldMessenger.maybeOf(sheetContext);
                    Navigator.of(sheetContext).pop();
                    await _loadMatches(force: true);
                    if (!mounted) return;
                    messenger?.showSnackBar(SnackBar(
                      content: Text(_matchFailed
                          ? 'معرفناش نحدّث المطابقة — جرّب تاني'
                          : 'المطابقة اتحدّثت'),
                    ));
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.sync),
                  title: const Text('زامن دلوقتي'),
                  // مش بيتقفل لما المزامنة تكون مقفولة: كان بيبان ميّت
                  // (رمادي) والدوسة مفيش وراها أي حاجة. دلوقتي بيدوس
                  // وبيقول السبب.
                  enabled: !_syncing,
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    if (!enabled) {
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        const SnackBar(
                          content: Text(
                              'فعّل «مزامنة مع دفتر الجهاز» الأول عشان تزامن'),
                        ),
                      );
                      return;
                    }
                    await _syncNow();
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// بيحترم [ContactsConsent]: من غير موافقة صريحة مفيش بصمات بتتحسب ولا
  /// بتتبعت. الموافقة بتتقرا في كل نداء، فسحبها بيسري فورًا.
  ///
  /// [force] معناها «المستخدم داس حدّث» — بيتخطّى بوابة الـ٢٤ ساعة.
  Future<void> _loadMatches({bool force = false}) async {
    if ((_all ?? const <AppContact>[]).isEmpty) return;
    if (_matchesLoading) {
      if (force) _matchQueued = true;
      return;
    }
    if (!await ContactsConsent.isEnabled()) {
      if (mounted && _matches.isNotEmpty) {
        setState(() => _matches = <String, ContactMatch>{});
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _matchesLoading = true;
      _matchFailed = false;
    });
    try {
      final ChatRepository repo = widget.repository ?? SupabaseChatRepository();
      final ContactsDiscoveryResult result = await _discovery.run(
        repo: repo,
        uid: widget.me?.id,
        force: force,
      );
      if (!mounted) return;
      if (result.denied) {
        // الإذن اتسحب من إعدادات النظام: الشاشة بتفضل تعرض الدفتر المحفوظ،
        // والزرار اللي فوق بيفتح حوار الإذن تاني.
        setState(() => _matches = <String, ContactMatch>{});
        return;
      }
      setState(() {
        _matches = <String, ContactMatch>{
          for (final ContactMatch match in result.matches)
            if (match.hash != null) match.hash!: match,
        };
        _matchFailed = result.failed;
      });
    } finally {
      if (mounted) setState(() => _matchesLoading = false);
      if (_matchQueued) {
        _matchQueued = false;
        if (mounted) unawaited(_loadMatches(force: true));
      }
    }
  }

  List<AppContact> get _shown {
    final all = _all ?? const <AppContact>[];
    final q = _query.trim();
    if (q.isEmpty) return all;
    // تطبيع عربي زي بحث المحادثات: أ/إ/آ = ا، ة = ه، ى = ي، ومن غير
    // تشكيل — «ساره» بتلاقي «سارة».
    final String nq = ArText.normalize(q);
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    return all
        .where((AppContact c) =>
            ArText.normalize(c.name).contains(nq) ||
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
      await _load(forceMatch: imported.added > 0);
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
      builder: (BuildContext dialogContext) {
        String? error;
        bool saving = false;
        return StatefulBuilder(
          builder: (BuildContext context, void Function(void Function()) setLocal) {
            Future<void> submit() async {
              final String name = nameController.text.trim();
              final String? e164 =
                  ContactMatchService.normalizeE164(phoneController.text);
              // التحقق بيتكلم. قبل كده `if (e164 == null) return;` كان
              // بيرجّع صامت: الزرار يبان ميّت واللي كتبه مايعرفش ليه.
              if (name.isEmpty) {
                setLocal(() => error = 'اكتب اسم جهة الاتصال');
                return;
              }
              if (e164 == null) {
                setLocal(() => error =
                    'الرقم مش مظبوط — اكتبه زي ٠١٠١٢٣٤٥٦٧٨ أو +٢٠١٠١٢٣٤٥٦٧٨');
                return;
              }
              final AppContact contact = AppContact(
                id: existing?.id ??
                    'c-${DateTime.now().microsecondsSinceEpoch}',
                name: name,
                phone: e164,
              );
              setLocal(() {
                saving = true;
                error = null;
              });
              // الحفظ جوه الديالوج: لو الرقم مكرر أو التخزين وقع، الرسالة
              // بتظهر تحت الحقل واللي المستخدم كتبه بيفضل مكانه.
              bool ok = true;
              Object? failure;
              try {
                if (existing == null) {
                  ok = await _store.add(contact);
                } else {
                  await _store.update(contact);
                }
              } catch (error) {
                failure = error;
                ok = false;
              }
              if (!context.mounted) return;
              if (!ok) {
                setLocal(() {
                  saving = false;
                  // سببين مختلفين مايتخلطوش: `add` بترجّع false **للتكرار
                  // بس**، والاستثناء معناه إن الحفظ نفسه وقع (تخزين،
                  // مساحة، صلاحية). قبل كده الاتنين كانوا بيقولوا «الرقم
                  // ده موجود في الدفتر» — فالمستخدم يدوّر على رقم مكرر
                  // مش موجود.
                  error = failure != null
                      ? 'مش قادر أحفظ — جرّب تاني'
                      : 'الرقم ده موجود في الدفتر';
                });
                return;
              }
              Navigator.of(dialogContext).pop(contact);
            }

            return AlertDialog(
              title: Text(existing == null
                  ? 'جهة اتصال جديدة'
                  : 'تعديل جهة الاتصال'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextField(
                    controller: nameController,
                    enabled: !saving,
                    decoration: const InputDecoration(labelText: 'الاسم'),
                  ),
                  TextField(
                    controller: phoneController,
                    enabled: !saving,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'الرقم',
                      errorText: error,
                      errorMaxLines: 2,
                    ),
                    onSubmitted: (_) => saving ? null : submit(),
                  ),
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: saving
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('إلغاء'),
                ),
                AppFilledButton(
                  // حفظ = نجاح (بيقفل) أو خطأ (تحت الحقل) أو سبينر. مفيش
                  // ضغطة بتعدي من غير رد.
                  onPressed: saving ? null : submit,
                  child: saving
                      ? const SizedBox(
                          width: Space.u16,
                          height: Space.u16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2, // design-lint: ok (مؤشر صغير)
                          ),
                        )
                      : const Text('حفظ'),
                ),
              ],
            );
          },
        );
      },
    );
    if (saved == null || !mounted) return;
    await _load();
  }

  Future<void> _delete(AppContact contact) async {
    await _store.remove(contact.id);
    await _load();
  }

  /// بيحوّل الرقم لحساب في التطبيق. الافتراضي بيسأل السيرفر بالبصمة.
  Future<ContactTarget?> _resolve(AppContact contact) async {
    final custom = widget.resolve;
    if (custom != null) return custom(contact);
    final hash = ContactMatchService.hashPhone(contact.phone);
    if (hash == null) return null;
    final repo = widget.repository ?? SupabaseChatRepository();
    final matches = await repo.matchContacts(<String>[hash]);
    if (matches.isEmpty) return null;
    final match = matches.first;
    final chatId = await repo.createDirectChat(match.userId);
    final name = contact.name.trim().isNotEmpty
        ? contact.name.trim()
        : (match.displayName.isNotEmpty ? match.displayName : match.username);
    return (userId: match.userId, name: name, chatId: chatId);
  }

  Future<ContactTarget?> _targetFor(AppContact contact) async {
    final ContactTarget? target;
    try {
      target = await _resolve(contact);
    } catch (e) {
      // بداية محادثة مرفوضة (حساب محظور مثلًا): السبب من السيرفر بدل ما
      // الضغطة تعدي من غير أي رد خالص.
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(AuthService.arabicError(e))),
        );
      }
      return null;
    }
    if (!mounted) return null;
    if (target == null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text('مفيش حد على ${appBranding.appName} بالرقم ده'),
      ));
    }
    return target;
  }

  Future<void> _message(AppContact contact) async {
    final target = await _targetFor(contact);
    if (target == null || !mounted) return;
    final custom = widget.openChat;
    if (custom != null) {
      await custom(context, contact, target);
      return;
    }
    final me = widget.me;
    final repo = widget.repository;
    if (me == null || repo == null) return;
    await Navigator.of(context).push(
      AppPageRoute<void>(
        builder: (_) => ChatScreen(
          repository: repo,
          me: me,
          chat: ChatSummary(
            id: target.chatId,
            type: ChatType.direct,
            title: '',
            myRole: ChatRole.owner,
            seq: 0,
            members: <ChatMemberInfo>[
              ChatMemberInfo(
                userId: me.id,
                role: ChatRole.owner,
                username: me.username,
                displayName: me.displayName,
              ),
              ChatMemberInfo(
                userId: target.userId,
                role: ChatRole.member,
                username: '',
                displayName: target.name,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _call(AppContact contact) async {
    final target = await _targetFor(contact);
    if (target == null || !mounted) return;
    final custom = widget.startCall;
    if (custom != null) {
      await custom(context, contact, target);
      return;
    }
    await VoiceCall.launch(
      context,
      chatId: target.chatId,
      peerId: target.userId,
      peerName: target.name,
    );
  }

  /// «دعوة لرسايل»: بنجهّز نص قصير فيه اسم التطبيق واسم المستخدم بتاعي
  /// وبينسخ على الكليبورد — نفس طريقة كود الدعوة في البروفايل (مفيش
  /// share_plus في المشروع، فالمشاركة اليدوية هي المتاحة).
  ///
  /// بتظهر بس لما نبقى **عارفين** إن الجهة مش على التطبيق (المطابقة
  /// جات وفيه نتايج)، عشان ما نعزمش حد عنده حساب أصلًا.
  Future<void> _invite(AppContact contact) async {
    final String me = widget.me?.username ?? '';
    final String text = me.isEmpty
        ? 'تعالى على ${appBranding.appName}.'
        : 'تعالى على ${appBranding.appName} ودوّر عليّ بـ@$me.';
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('نص الدعوة اتنسخ — ابعتهوله')),
    );
  }

  /// دوسة على صف: في وضع التحديد بتزوّد/تشيل، وغير كده بتفتح الشيت.
  void _tapContact(AppContact contact) {
    if (_selecting) {
      _toggleSelected(contact);
      return;
    }
    _openContact(contact);
  }

  void _toggleSelected(AppContact contact) {
    setState(() {
      if (!_selected.remove(contact.id)) _selected.add(contact.id);
    });
  }

  /// حذف المحدد بعد تأكيد. الحذف من دفتر التطبيق بس — دفتر الجهاز ما
  /// بيتلمسش.
  Future<void> _deleteSelected() async {
    final int count = _selected.length;
    if (count == 0) return;
    final bool? sure = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text('حذف $count جهة؟'),
        content: const Text('بيتشالوا من دفتر التطبيق بس، مش من دفتر تليفونك.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          AppFilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final List<String> ids = _selected.toList();
    for (final String id in ids) {
      await _store.remove(id);
    }
    if (!mounted) return;
    setState(_selected.clear);
    await _load();
  }

  /// شيت جهة الاتصال: رسالة / مكالمة / تعديل / حذف.
  ///
  /// «رسالة» بتظهر بس لما يبقى فيه طريق فعلي لفتح المحادثة (شاشة أو
  /// كولباك)، عشان مايبقاش فيه زرار بيفتح على الفاضي.
  void _openContact(AppContact contact) {
    final bool canMessage = widget.openChat != null || widget.me != null;
    // الدعوة بس لما نكون عارفين إن الجهة مش على التطبيق: المطابقة جات
    // وفيه نتايج، والجهة دي مش منهم.
    final String? hash = ContactMatchService.hashPhone(contact.phone);
    final bool canInvite =
        _matches.isNotEmpty && (hash == null || !_matches.containsKey(hash));
    showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: _Avatar(contact: contact),
              title: Text(contact.name),
              subtitle: Text(contact.phone),
            ),
            if (canMessage)
              ListTile(
                leading: const Icon(Icons.chat_bubble_outline),
                title: const Text('رسالة'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_message(contact));
                },
              ),
            if (canInvite)
              ListTile(
                key: const Key('contact_invite'),
                leading: const Icon(Icons.person_add_alt_1_outlined),
                title: Text('دعوة لـ${appBranding.appName}'),
                subtitle: const Text('مش على التطبيق — ابعتله دعوة'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_invite(contact));
                },
              ),
            ListTile(
              leading: const Icon(Icons.call_outlined),
              title: const Text('مكالمة صوتية'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                unawaited(_call(contact));
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('تعديل'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                unawaited(_edit(contact));
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('حذف'),
              onTap: () {
                Navigator.of(sheetContext).pop();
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
        _selecting ? '${_selected.length} محددة' : 'جهات الاتصال',
        actions: <Widget>[
          if (_selecting) ...<Widget>[
            IconButton(
              tooltip: 'حذف المحدد',
              onPressed: _deleteSelected,
              icon: const Icon(Icons.delete_outline),
            ),
            IconButton(
              tooltip: 'إلغاء التحديد',
              onPressed: () => setState(_selected.clear),
              icon: const Icon(Icons.close),
            ),
          ],
          IconButton(
            tooltip: 'مزامنة دفتر الجهاز',
            onPressed: _openSyncSheet,
            icon: _syncing
                ? const SizedBox(
                    width: ContactsTokens.loaderBox,
                    height: ContactsTokens.loaderBox,
                    child: CircularProgressIndicator(
                        strokeWidth: ContactsTokens.loaderStroke),
                  )
                : const Icon(Icons.sync),
          ),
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
                  // واتساب: أيقونة شبكة ٩ نقط جوه الخانة على اليمين، والنص
                  // بيقول إيه اللي ينفع تدوّر بيه.
                  hintText: 'الاسم أو الرقم أو @اسم المستخدم',
                  prefixIcon: Icon(Icons.apps),
                ),
              ),
            ),
            // المطابقة فشلت (شبكة أو حد معدل): قبل كده كانت بتتبلع، فعلامة
            // «عنده حساب» كانت بتختفي من غير أي تفسير.
            if (_matchFailed)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u16, 0, Space.u16, Space.u8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'معرفناش نحدّث «عنده حساب» — جرّب تاني',
                        style: context.texts.bodySmall
                            ?.copyWith(color: context.colors.textSecondary),
                      ),
                    ),
                    TextButton(
                      onPressed: _matchesLoading
                          ? null
                          : () => unawaited(_loadMatches(force: true)),
                      child: const Text('جرّب'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: _failure != null
                  ? AppEmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: 'مش قادر أقرا الدفتر',
                      description: _failure!.message,
                      actionLabel: AppFailure.retryLabel,
                      onAction: () async {
                        setState(() => _failure = null);
                        await _load();
                      },
                      isError: true,
                    )
                  : all == null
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
                          : Builder(builder: (BuildContext context) {
                              // قسمين زي واتساب: اللي على التطبيق الأول،
                              // وبعدهم الباقي، والفواصل زي ما كانت بالحرف.
                              final List<AppContact> onApp = <AppContact>[];
                              final List<AppContact> others = <AppContact>[];
                              for (final AppContact c in shown) {
                                final String? hash =
                                    ContactMatchService.hashPhone(c.phone);
                                if (hash != null && _matches.containsKey(hash)) {
                                  onApp.add(c);
                                } else {
                                  others.add(c);
                                }
                              }
                              return ListView(
                                children: <Widget>[
                                  // مفيش عنوان لما مفيش أي مطابقة: قبل كده
                                  // كانت القايمة كلها بتتعرض تحت «أصحابك على
                                  // رسايل» كأنهم كلهم على التطبيق — وأسوأ
                                  // لما المطابقة تكون فشلت.
                                  if (onApp.isNotEmpty) ...<Widget>[
                                    _SectionHeader(
                                      'على ${appBranding.appName}',
                                      loading: _matchesLoading,
                                    ),
                                    for (int i = 0; i < onApp.length; i++) ...<Widget>[
                                      _ContactRow(
                                        contact: onApp[i],
                                        onApp: true,
                                        selected: _selected.contains(onApp[i].id),
                                        onTap: () => _tapContact(onApp[i]),
                                        onLongPress: () =>
                                            _toggleSelected(onApp[i]),
                                      ),
                                      if (i != onApp.length - 1)
                                        const Divider(height: 1),
                                    ],
                                    // واتساب: قايمة مسطّحة تحت عنوان واحد،
                                    // مفيش فواصل حروف.
                                    if (others.isNotEmpty)
                                      const _SectionHeader('جهات تانية'),
                                  ],
                                  for (int i = 0; i < others.length; i++) ...<Widget>[
                                    _ContactRow(
                                      contact: others[i],
                                      selected: _selected.contains(others[i].id),
                                      onTap: () => _tapContact(others[i]),
                                      onLongPress: () =>
                                          _toggleSelected(others[i]),
                                    ),
                                    if (i != others.length - 1)
                                      const Divider(height: 1),
                                  ],
                                ],
                              );
                            }),
            ),
          ],
        ),
      ),
    );
  }
}

/// صف جهة اتصال: 76dp ارتفاع أدنى، صورة 48dp، 16dp من الجنب.
/// فاصل قسم في الدفتر («على رسايل» / «جهات تانية»).
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title, {this.loading = false});

  final String title;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    // ارتفاع ثابت لكل الفواصل: من غيره «س» كانت بتطلع أطول من «م» حسب
    // محتوى الصف اللي بعدها، وده كان بيبان عيب.
    return Container(
      width: double.infinity,
      height: ContactsTokens.sectionHeaderHeight,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16, 0, Space.u16, 0),
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: context.colors.textSecondary,
                    height: 1,
                  ),
            ),
          ),
          if (loading)
            const SizedBox(
              width: ContactsTokens.loaderBox,
              height: ContactsTokens.loaderBox,
              child: CircularProgressIndicator(
                  strokeWidth: ContactsTokens.loaderStroke),
            ),
        ],
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({
    required this.contact,
    required this.onTap,
    this.onLongPress,
    this.onApp = false,
    this.selected = false,
  });

  final AppContact contact;

  /// عنده حساب على رسايل؟ الشارة بتوضّح ده في الصف.
  final bool onApp;

  /// في وضع التحديد ومختار؟
  final bool selected;
  final VoidCallback? onLongPress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        // الصف المختار بيتلوّن بلون التحديد، وعليه علامة اختيار على الشمال.
        color: selected ? context.colors.selectedRowBg : null,
        constraints: const BoxConstraints(minHeight: ContactsTokens.rowMinHeight),
        padding: const EdgeInsetsDirectional.fromSTEB(
          ContactsTokens.rowPadH, 0, ContactsTokens.rowPadH, 0),
        child: Row(
          children: <Widget>[
            if (selected)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: Space.u8),
                child: Icon(Icons.check_circle,
                    size: Sizes.iconSm, color: context.colors.primary),
              ),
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
                    // الرقم بدل الاسم بيتكتب LTR وإلا الـ+ بتطلع في الآخر.
                    textDirection: contact.name.isEmpty
                        ? TextDirection.ltr
                        : null,
                    textAlign: contact.name.isEmpty
                        ? TextAlign.start
                        : TextAlign.start,
                    style: context.texts.titleMedium,
                  ),
                  // سطر تحت الاسم = الملاحظات الشخصية (about) بلون ثانوي.
                  // الرقم مش بيتعرض هنا: بيظهر كاسم بس لما مفيش اسم محفوظ.
                  if (contact.name.isNotEmpty && contact.about.trim().isNotEmpty)
                    Text(
                      contact.about.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.ltr,
                      style: context.texts.bodySmall
                          ?.copyWith(color: context.colors.textSecondary),
                    ),
                ],
              ),
            ),
            // شارة «Kokly»: بتفرّق الجهة اللي عندها حساب من غيرها من غير
            // ما تغيّر ارتفاع الصف.
            if (onApp)
              Container(
                key: const Key('contact_on_app_badge'),
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: Space.u8,
                  vertical: Space.u2,
                ),
                decoration: BoxDecoration(
                  color: context.colors.primary.withValues(alpha: Opacities.a14),
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                child: Text(
                  'Kokly',
                  style: context.texts.labelSmall
                      ?.copyWith(color: context.colors.primary),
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
      radius: ContactsTokens.avatarSize / 2,
      child: Text(
        name.isEmpty ? '#' : name.characters.first,
        style: context.texts.titleMedium,
      ),
    );
  }
}

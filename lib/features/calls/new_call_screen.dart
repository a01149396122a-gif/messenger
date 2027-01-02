// نفس استيراد material المستخدم في باقي الملفات (الترحيل لـmaterial_ui مش
// جزء من الشغل ده)، فبنمنع تكرار نفس الملاحظة هنا.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../design/app_design.dart';
import '../../design/app_motion.dart';
import '../../design/widgets/app_empty_state.dart';
import '../../design/widgets/app_field.dart';
import '../../theme/call_tokens.dart';
import '../../theme/tokens.dart';
import '../common/user_avatar.dart';
import '../contacts/contacts_screen.dart';
import '../contacts/contacts_store.dart';
import '../settings/settings_widgets.dart';
import 'call_button.dart' show VoiceCall;
import 'call_dialer_screen.dart';
import 'call_models.dart';
import 'call_repository.dart';

/// منتقي «مكالمة جديدة» — الشكل من فريم واتساب `docs/wa-reference/wa_060.jpg`:
/// خانة بحث فوق («الاسم أو الرقم أو @اسم المستخدم أو المجموعة»)، عنوان
/// «جهات الاتصال في …»، وصف لكل جهة فيه أفاتار واسم و**دايرة اختيار واحدة**
/// (اختيار واحد بس، مش تشيك بوكس متعدد)، وزرار دايرة أخضر في تحت الشمال
/// بيفتح المكالمة مع اللي اتختار.
///
/// ليه شاشة جديدة: تبويب «المكالمات» كان رايح من الزر العائم على لوحة
/// الأرقام على طول، والاقتراحات هناك بترشّح بالرقم المكتوب بس (أول ٣ جهات).
/// يعني اللي عايز يتصل بواحد بالاسم من غير ما يفتكر رقمه ما كانش عنده طريق.
///
/// **مش بديل** لأي مسار موجود: الزر العائم لسه بيفتح لوحة الأرقام، والحالة
/// الفاضية لسه بتروح للوحة الأرقام، والشاشة دي بتتفتح من إجراء في هيدر
/// تبويب المكالمات.
class NewCallScreen extends StatefulWidget {
  const NewCallScreen({
    super.key,
    this.contacts,
    this.resolve,
    this.launchCall,
    this.embedded = false,
  });

  /// الشاشة محطوطة جوّه تاب في شاشة المكالمة الجديدة: مفيش هيدر ولا
  /// زر عائم — التاب هو اللي بيدير الشريط.
  final bool embedded;

  /// دفتر جهات التطبيق — بيتحقن في التست بدل `SharedPreferences`.
  final ContactsStore? contacts;

  /// بيحوّل رقم جهة الاتصال لهدف مكالمة (محادثة + حساب). الافتراضي نفس
  /// مسار لوحة الأرقام ([resolveDialerTarget]) عشان القواعد تفضل واحدة.
  final Future<DialerTarget?> Function(String phone)? resolve;

  /// بدء المكالمة نفسها — بيتحقن في التست بدل `CallService`/الشبكة.
  final Future<void> Function(BuildContext context, DialerTarget target)?
      launchCall;

  @override
  State<NewCallScreen> createState() => _NewCallScreenState();
}

class _NewCallScreenState extends State<NewCallScreen> {
  late final ContactsStore _book = widget.contacts ?? ContactsStore.instance;
  final TextEditingController _search = TextEditingController();

  /// `null` = لسه بنقرا الدفتر؛ القايمة بتظهر بعد أول قراءة.
  List<AppContact>? _contacts;

  /// سجل المكالمات لحساب «تواصل معهم باستمرار».
  final CallRepository _history = CallRepository();
  List<_FrequentPeer> _frequent = const <_FrequentPeer>[];
  String _query = '';
  String? _selectedId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_loadFrequent());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    List<AppContact> list;
    try {
      list = await _book.load();
    } catch (_) {
      // دفتر مش مقروء ≠ دفتر فاضي: بنقول للمستخدم إن مفيش جهات اتقريت،
      // والشاشة بتفضل شغالة بدل ما تفضل سبينر للأبد.
      list = const <AppContact>[];
    }
    if (!mounted) return;
    final sorted = <AppContact>[...list]
      ..sort((AppContact a, AppContact b) => a.name.compareTo(b.name));
    setState(() => _contacts = sorted);
  }

  /// البحث بالاسم أو بالرقم. الرقم بيتقارن بالخانات من غير رموز، زي
  /// لوحة الأرقام، عشان «0100» يلاقي «+20100…».
  List<AppContact> get _shown {
    final all = _contacts ?? const <AppContact>[];
    final query = _query.trim();
    if (query.isEmpty) return all;
    final digits = query.replaceAll(RegExp(r'[^0-9]'), '');
    final lower = query.toLowerCase();
    return all
        .where((AppContact c) =>
            c.name.toLowerCase().contains(lower) ||
            (digits.isNotEmpty &&
                c.phone.replaceAll(RegExp(r'[^0-9]'), '').contains(digits)))
        .toList();
  }

  AppContact? get _selected {
    final id = _selectedId;
    if (id == null) return null;
    for (final AppContact c in _contacts ?? const <AppContact>[]) {
      if (c.id == id) return c;
    }
    return null;
  }

  void _select(AppContact contact) {
    setState(() => _selectedId = contact.id);
  }

  Future<void> _call() async {
    final AppContact? selected = _selected;
    if (selected == null || _busy) return;
    setState(() => _busy = true);
    try {
      final target =
          await (widget.resolve ?? resolveDialerTarget)(selected.phone);
      if (!mounted) return;
      if (target == null) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text('مفيش حد على ${appBranding.appName} بالرقم ده'),
        ));
        return;
      }
      final launch = widget.launchCall;
      if (launch != null) {
        await launch(context, target);
        return;
      }
      await VoiceCall.launch(
        context,
        chatId: target.chatId,
        peerId: target.peerId,
        peerName: target.name,
      );
    } catch (e) {
      // نفس سبب لوحة الأرقام: سبب السيرفر بالعربي بدل ما الضغطة تعدي في صمت.
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(AuthService.arabicError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openDialer() {
    Navigator.of(context).push(
      AppPageRoute<void>(builder: (_) => const CallDialerScreen()),
    );
  }

  /// «تواصل معهم باستمرار»: من **سجل المكالمات الحقيقي** — الأكثر
  /// مكالمات، ولو التعادل الأحدث. السجل فاضي أو مش مقروء = القسم مش
  /// بيظهر خالص (مفيش قسم فاضي).
  Future<void> _loadFrequent() async {
    List<CallSession> sessions;
    try {
      sessions = await _history.recentCalls(limit: 50);
    } catch (_) {
      return;
    }
    final String mine = _history.myUid ?? '';
    if (mine.isEmpty || sessions.isEmpty) return;
    final Map<String, int> counts = <String, int>{};
    final Map<String, DateTime> lastAt = <String, DateTime>{};
    final Map<String, String> chatOf = <String, String>{};
    for (final CallSession call in sessions) {
      final String peer = call.peerOf(mine);
      if (peer.isEmpty) continue;
      counts[peer] = (counts[peer] ?? 0) + 1;
      chatOf[peer] = call.chatId;
      final DateTime at = call.startedAt;
      if (lastAt[peer] == null || at.isAfter(lastAt[peer]!)) lastAt[peer] = at;
    }
    if (counts.isEmpty) return;
    Map<String, String> names;
    try {
      names = await _history.namesFor(counts.keys);
    } catch (_) {
      names = const <String, String>{};
    }
    if (!mounted) return;
    final List<String> peers = counts.keys.toList()
      ..sort((String a, String b) {
        final int byCount = counts[b]!.compareTo(counts[a]!);
        if (byCount != 0) return byCount;
        return lastAt[b]!.compareTo(lastAt[a]!);
      });
    setState(() => _frequent = peers
        .take(5)
        .map((String peer) => _FrequentPeer(
              peerId: peer,
              chatId: chatOf[peer] ?? '',
              name: names[peer] ?? '',
              calls: counts[peer]!,
            ))
        .toList());
  }

  Future<void> _callPeer(_FrequentPeer peer) async {
    if (peer.chatId.isEmpty) return;
    try {
      await VoiceCall.launch(
        context,
        chatId: peer.chatId,
        peerId: peer.peerId,
        peerName: peer.name,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(AuthService.arabicError(e))),
      );
    }
  }

  /// صف «تواصل معهم باستمرار»: أفاتار 40dp + الاسم، بارتفاع صف واتساب.
  Widget _frequentRow(_FrequentPeer peer) {
    final String name = peer.name.isEmpty ? 'مستخدم' : peer.name;
    return InkWell(
      key: Key('frequent-${peer.peerId}'),
      onTap: () => unawaited(_callPeer(peer)),
      child: SizedBox(
        height: CallTokens.newCallRowHeight,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: CallTokens.newCallPadH),
          child: Row(
            children: <Widget>[
              UserAvatar(name: name, radius: CallTokens.newCallFrequentAvatar),
              const SizedBox(width: Space.u12),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: CallTokens.newCallLabelSize,
                    color: context.p.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openContacts() {
    Navigator.of(context).push(
      AppPageRoute<void>(builder: (_) => const ContactsScreen()),
    );
  }

  /// صف إجراء زي واتساب: دايرة خضرا 34dp على حرف الشاشة والنص 16sp
  /// (RTL)، والصف ارتفاعه 60dp — مقاسات من لقطة الشاشة.
  Widget _actionRow({
    Key? key,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      child: SizedBox(
        height: CallTokens.newCallRowHeight,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
              horizontal: CallTokens.newCallPadH),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.start,
                  style: TextStyle(
                    fontSize: CallTokens.newCallLabelSize,
                    color: context.p.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: Space.u12),
              Container(
                width: CallTokens.newCallCircle,
                height: CallTokens.newCallCircle,
                decoration: const BoxDecoration(
                  color: CallTokens.newCallCircleGreen,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: CallTokens.newCallIcon,
                  color: IconInk.onColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _clearSearch() {
    setState(() {
      _search.clear();
      _query = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final List<AppContact>? contacts = _contacts;
    final List<AppContact> shown = _shown;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      // شريط زي واتساب: رجوع + عنوان، مفيش أيقونات في أي حالة.
      appBar: widget.embedded ? null : SettingsAppBar('مكالمة جديدة'),
      floatingActionButton:
          widget.embedded ? null : _callButton(context.p),
      // الفريم: الزرار تحت الشمال، وده آخر السطر في RTL.
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: DesktopSettingsBody(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16, Space.u8, Space.u16, Space.u8),
              child: AppField(
                controller: _search,
                hintText: 'الاسم أو الرقم أو @اسم المستخدم أو المجموعة',
                leadingIcon: Icons.search,
                semanticLabel: 'بحث عن جهة اتصال',
                // حقول البحث في واتساب ارتفاعها 40 مش 52.
                minHeight: Space.u40,
                onChanged: (String value) => setState(() => _query = value),
              ),
            ),
            // تلميح واتساب تحت البحث، والفاصل تحته.
            Text(
              'يمكنك إضافة أشخاص يصل عددهم إلى ٣٣',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: CallTokens.newCallHintSize,
                color: context.p.textMuted,
              ),
            ),
            const SizedBox(height: Space.u8),
            const Divider(
              height: 1,
              thickness: 1,
              color: CallTokens.newCallDivider,
            ),
            _actionRow(
              icon: Icons.dialpad_rounded,
              label: 'الاتصال برقم',
              onTap: _openDialer,
            ),
            _actionRow(
              icon: Icons.contacts_outlined,
              label: 'جهات الاتصال',
              key: const Key('open-contacts'),
              onTap: _openContacts,
            ),
            if (_frequent.isNotEmpty) ...<Widget>[
              const SizedBox(height: Space.u8),
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: CallTokens.newCallPadH),
                child: Text(
                  'تواصل معهم باستمرار',
                  style: TextStyle(
                    fontSize: CallTokens.newCallHintSize,
                    color: context.p.textMuted,
                  ),
                ),
              ),
              for (final _FrequentPeer peer in _frequent) _frequentRow(peer),
            ],
            const SizedBox(height: Space.u8),
            Expanded(child: _content(contacts, shown)),
          ],
        ),
      ),
    );
  }

  Widget _content(List<AppContact>? contacts, List<AppContact> shown) {
    if (contacts == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (contacts.isEmpty) {
      return AppEmptyState(
        icon: Icons.contacts_outlined,
        title: 'مفيش جهات اتصال',
        description: 'دفتر جهات التطبيق فاضي، فمفيش حد تختاره من هنا. '
            'تقدر تتصل برقم من لوحة الأرقام.',
        actionLabel: 'لوحة الأرقام',
        onAction: _openDialer,
      );
    }
    if (shown.isEmpty) {
      return AppEmptyState(
        icon: Icons.search_off_rounded,
        title: 'مفيش نتايج',
        description: 'مفيش جهة اتصال بالاسم أو الرقم ده.',
        actionLabel: 'مسح البحث',
        onAction: _clearSearch,
      );
    }
    final colors = context.p;
    return ListView.builder(
      // الصف الأول عنوان المجموعة، وبعده الجهات.
      itemCount: shown.length + 1,
      itemBuilder: (BuildContext context, int index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u16, Space.u8, Space.u16, Space.u4),
            child: Text(
              'جهات الاتصال في ${appBranding.appName}',
              style: context.typography.sectionHeader
                  .copyWith(color: colors.textMuted),
            ),
          );
        }
        final AppContact contact = shown[index - 1];
        return _row(contact, contact.id == _selectedId);
      },
    );
  }

  Widget _row(AppContact contact, bool selected) {
    final colors = context.p;
    final name = contact.name.isEmpty ? contact.phone : contact.name;
    return InkWell(
      key: Key('new-call-row-${contact.id}'),
      onTap: () => _select(contact),
      child: Container(
        constraints: const BoxConstraints(minHeight: Sizes.rowMinHeight),
        padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u16, Space.u8, Space.u16, Space.u8),
        child: Row(
          children: <Widget>[
            UserAvatar(name: name, radius: Sizes.iconMd),
            const SizedBox(width: Space.u12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.typography.listTitle,
                  ),
                  if (contact.phone.isNotEmpty)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(top: Space.u2),
                      child: Text(
                        contact.phone,
                        // الرقم بيتعرض LTR: في RTL علامة + بتقفز لآخر
                        // السطر («201001234567+») والرقم يبقى مش مقروء.
                        textDirection: TextDirection.ltr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.typography.subtitle
                            .copyWith(color: colors.textMuted),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: Space.u12),
            CallPickRadio(
              key: Key('new-call-radio-${contact.id}'),
              selected: selected,
            ),
          ],
        ),
      ),
    );
  }

  Widget _callButton(AppPalette palette) {
    final enabled = _selected != null && !_busy;
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'اتصل',
      child: Material(
        // المعطّل بيبهت مش بيختفي: المستخدم لازم يشوف إن فيه زرار اتصال
        // بس محتاج يختار الأول.
        color: enabled
            ? palette.accent
            : palette.accent.withValues(alpha: Opacities.a25),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('new-call-call-button'),
          onTap: enabled ? () => unawaited(_call()) : null,
          child: SizedBox(
            width: Sizes.fab,
            height: Sizes.fab,
            child: Icon(
              // الفريم بيرسم سهم (خطوة لقدّام) مش سماعة؛ الاتجاه بيتقلب
              // مع RTL لوحده.
              Icons.arrow_forward_rounded,
              size: Sizes.iconLg,
              color: palette.bg,
            ),
          ),
        ),
      ),
    );
  }
}

/// دايرة الاختيار الواحدة في صف جهة الاتصال.
///
/// `Radio` بتاعة Material بترسم حلقة رفيعة على خلفية التطبيق وبتاخد مساحة
/// لمس لوحدها؛ هنا الدايرة بتترسم بنفس مقاسات صفوف واتساب (24) واللمس
/// كله على الصف. `selected` مقروءة من التست، والـSemantics بتقولها لقارئ
/// الشاشة.
class CallPickRadio extends StatelessWidget {
  const CallPickRadio({super.key, required this.selected});

  final bool selected;

  /// قطر الدايرة — نفس مقاس اختيار واتساب في القوايم.
  static const double diameter = Space.u24;

  @override
  Widget build(BuildContext context) {
    final colors = context.p;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? colors.accent : Colors.transparent,
          border: Border.all(
            color: selected ? colors.accent : colors.textMuted,
            width: Sizes.borderWidth * 2,
          ),
        ),
        child: selected
            ? Icon(Icons.check_rounded, size: Sizes.iconXs, color: colors.bg)
            : null,
      ),
    );
  }
}

/// طرف متكرر في سجل المكالمات — بيانات حقيقية من `CallRepository`.
class _FrequentPeer {
  const _FrequentPeer({
    required this.peerId,
    required this.chatId,
    required this.name,
    required this.calls,
  });

  final String peerId;
  final String chatId;
  final String name;
  final int calls;
}

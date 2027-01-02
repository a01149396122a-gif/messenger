import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/haptics/app_haptics.dart';
import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../design/app_design.dart';
import '../../data/contact_match_service.dart';
import '../../data/supabase_chat_repository.dart';
import '../../theme/call_tokens.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';
import 'call_button.dart' show VoiceCall;
import '../contacts/contacts_store.dart';
import 'favourites_store.dart';
import 'call_history_screen.dart';
import 'call_repository.dart';
import 'new_call_screen.dart';

/// نتيجة البحث عن رقم: مين صاحبه وأي محادثة نبدأ منها المكالمة.
class DialerTarget {
  const DialerTarget({
    required this.chatId,
    required this.peerId,
    required this.name,
  });

  final String chatId;
  final String peerId;
  final String name;
}

/// المسار الافتراضي لتحويل رقم لهدف مكالمة: بصمة الرقم → مطابقة جهات
/// الاتصال → فتح محادثة مباشرة.
///
/// بره الشاشة عشان «مكالمة جديدة» ([NewCallScreen] في
/// `new_call_screen.dart`) تستخدمه هي كمان: قواعد تحويل الرقم لازم تفضل
/// واحدة في المكانين، وإلا رقم يلاقي صاحبه من لوحة الأرقام وما يلاقيهوش
/// من منتقي الجهات.
Future<DialerTarget?> resolveDialerTarget(String number) async {
  final hash = ContactMatchService.hashPhone(number);
  if (hash == null) return null;
  final ChatRepository repo = SupabaseChatRepository();
  final matches = await repo.matchContacts(<String>[hash]);
  if (matches.isEmpty) return null;
  final match = matches.first;
  final chatId = await repo.createDirectChat(match.userId);
  final name = match.contactName.isNotEmpty
      ? match.contactName
      : (match.displayName.isNotEmpty ? match.displayName : match.username);
  return DialerTarget(chatId: chatId, peerId: match.userId, name: name);
}

/// لوحة الأرقام. الشاشة دي مش كانت موجودة قبل كده خالص — مبنية بأرقام
/// الـAPK: `layout/0x7f0e1941.xml` (`InCallDialPadView`).
///
/// `keypad_display` = 30sp سطر واحد، والشبكة 4×3 وكل زرار 88dp.
class CallDialerScreen extends StatefulWidget {
  const CallDialerScreen({
    super.key,
    this.resolve,
    this.contacts,
    this.favouritesStore,
    this.callFavourite,
    this.clipboard,
    this.historyRepository,
  });

  /// سجل المكالمات في تاب «الأحدث» — بيتحقن في التست بدل الشبكة.
  final CallRepository? historyRepository;

  /// بيحوّل الرقم المكتوب لهدف مكالمة. الافتراضي: بصمة الرقم → مطابقة
  /// جهات الاتصال → فتح محادثة مباشرة. التست بيحقن نسخته.
  final Future<DialerTarget?> Function(String number)? resolve;

  /// دفتر الجهات اللي الاقتراحات بتقرا منه وقت الكتابة.
  final ContactsStore? contacts;

  /// مخزن المفضلة — بيتحقن في التست.
  final CallFavouritesStore? favouritesStore;

  /// بدء مكالمة من المفضلة — بيتحقن في التست بدل الشبكة.
  final Future<void> Function(BuildContext context, FavouriteCall favourite)?
      callFavourite;

  /// قراءة الحافظة — بيتحقن في التست بدل المنصة.
  final Future<String?> Function()? clipboard;

  @override
  State<CallDialerScreen> createState() => _CallDialerScreenState();
}

class _CallDialerScreenState extends State<CallDialerScreen> {
  String _number = '';
  bool _busy = false;
  late final ContactsStore _contacts = widget.contacts ?? ContactsStore.instance;
  late final CallFavouritesStore _favouritesStore =
      widget.favouritesStore ?? CallFavouritesStore.instance;
  List<AppContact> _matches = const <AppContact>[];
  List<FavouriteCall> _favourites = const <FavouriteCall>[];
  bool _favouriteBusy = false;

  /// تاب شاشة المكالمة الجديدة: 0 المفتاح، 1 الأحدث، 2 جهات الاتصال.
  int _tab = 0;

  /// التابات اللي اتفتحت مرة واحدة على الأقل: البناء كسول عشان سجل
  /// المكالمات ما يعملش استعلام وهو مش ظاهر.
  final Set<int> _opened = <int>{0};

  void _selectTab(int index) {
    if (index == _tab) return;
    setState(() {
      _tab = index;
      _opened.add(index);
    });
  }

  /// مفاتيح اللوحة زي الـAPK: `one..nine`, `star`, `zero`, `pound`.
  /// `0` و`*` و`#` من غير سطر حروف (`has_letters=false` في الـAPK).
  static const List<List<String>> _letters = <List<String>>[
    <String>['1', ''],
    <String>['2', 'ABC'],
    <String>['3', 'DEF'],
    <String>['4', 'GHI'],
    <String>['5', 'JKL'],
    <String>['6', 'MNO'],
    <String>['7', 'PQRS'],
    <String>['8', 'TUV'],
    <String>['9', 'WXYZ'],
    <String>['*', ''],
    <String>['0', '+'],
    <String>['#', ''],
  ];

  void _append(String digit) {
    AppHaptics.trigger(AppHaptic.selection);
    setState(() => _number = '$_number$digit');
    unawaited(_refreshMatches());
  }

  /// اقتراحات دفتر الجهات وقت الكتابة: بنطابق بالخانات من غير رموز.
  Future<void> _refreshMatches() async {
    final digits = _number.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      if (_matches.isNotEmpty) setState(() => _matches = const <AppContact>[]);
      return;
    }
    final all = await _contacts.load();
    final typed = _number.trim();
    final onlyDigits = RegExp(r'^[0-9]+$').hasMatch(typed);
    // الرقم بيتطابق من أوله (بعد شيل الرموز)، مش بأي جزء منه: «123» كانت
    // بتقترح أي جهة اتصال رقمها فيه 123 في النص — يعني أغلب دفتر التليفون.
    final found = all
        .where((AppContact c) {
      final phone = c.phone.replaceAll(RegExp(r'[^0-9]'), '');
      // من أول الرقم أو من آخره (الرقم المحلي بدون كود الدولة): «0100…»
      // بتلاقي «+20100…». مش «في أي حتة في النص» — «123» كانت بتقترح أي
      // جهة اتصال رقمها فيه 123، يعني أغلب الدفتر.
      if (digits.isNotEmpty &&
          (phone.startsWith(digits) ||
              (digits.length >= 2 && phone.endsWith(digits)))) {
        return true;
      }
      // الاسم يتطابق بالحروف بس: وانت بتكتب أرقام مش عايزين اقتراحات أسماء.
      return !onlyDigits && c.name.contains(typed);
    }).take(3).toList();
    if (!mounted) return;
    setState(() => _matches = found);
  }

  /// الضغط المطول على 0 بيكتب `+` (زي الـAPK).
  void _longPressZero() {
    AppHaptics.trigger(AppHaptic.medium);
    setState(() => _number = '$_number+');
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadFavourites());
  }

  Future<void> _loadFavourites() async {
    final list = await _favouritesStore.load();
    if (!mounted) return;
    setState(() => _favourites = list);
  }

  /// مسح الرقم كله (ضغطة مطوّلة على المسح) — زي واتساب.
  void _clearNumber() {
    if (_number.isEmpty) return;
    AppHaptics.trigger(AppHaptic.medium);
    setState(() => _number = '');
    unawaited(_refreshMatches());
  }

  void _backspace() {
    if (_number.isEmpty) return;
    AppHaptics.trigger(AppHaptic.selection);
    setState(() => _number = _number.substring(0, _number.length - 1));
    unawaited(_refreshMatches());
  }

  Future<DialerTarget?> _resolve(String number) async {
    final custom = widget.resolve;
    if (custom != null) return custom(number);
    return resolveDialerTarget(number);
  }

  /// لصق رقم من الحافظة. واتساب بيعملها بضغطة مطولة على الرقم المعروض،
  /// فبنعمل نفس الحاجة: مفيش زرار زيادة، والإيماءة موجودة في نفس المكان
  /// اللي المستخدم بيتوقعها.
  Future<void> _paste() async {
    String? raw;
    try {
      raw = await (widget.clipboard?.call() ??
          Clipboard.getData(Clipboard.kTextPlain)
              .then((ClipboardData? d) => d?.text));
    } catch (_) {
      raw = null;
    }
    if (!mounted) return;
    final digits = _digitsOf(raw ?? '');
    if (digits.isEmpty) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
        content: Text('مفيش رقم في الحافظة'),
      ));
      return;
    }
    setState(() => _number = digits);
    unawaited(_refreshMatches());
  }

  /// بياخد أول رقم من نص ملزوق: «+20 100 123 4567» → «+201001234567».
  /// لو فيه أكتر من رقم، بناخد الأول (أقرب توقع للمستخدم).
  static String _digitsOf(String raw) {
    final match =
        RegExp(r'\+?[0-9][0-9\s\-()]{5,}').firstMatch(raw);
    if (match == null) return '';
    final value = match.group(0)!;
    final hasPlus = value.startsWith('+');
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    return hasPlus ? '+$digits' : digits;
  }

  /// نجمّة: بتحوّل الرقم لحساب (نفس مسار الاتصال) وبتضيفه/بتشيله من
  /// المفضلة. مفيش حساب = رسالة واضحة، مفيش إضافة وهمية.
  Future<void> _toggleFavourite() async {
    if (_number.isEmpty || _favouriteBusy) return;
    setState(() => _favouriteBusy = true);
    try {
      final target = await _resolve(_number);
      if (!mounted) return;
      if (target == null) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text('مفيش حد على ${appBranding.appName} بالرقم ده'),
        ));
        return;
      }
      final added = await _favouritesStore.toggle(FavouriteCall(
        peerId: target.peerId,
        chatId: target.chatId,
        name: target.name,
      ));
      await _loadFavourites();
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(added
            ? 'اتضاف للمفضلة'
            : 'اتشال من المفضلة'),
      ));
    } catch (e) {
      // رقم حسابه محظور: السبب من السيرفر بدل ما الضغطة تعدي في صمت.
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(AuthService.arabicError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _favouriteBusy = false);
    }
  }

  /// مكالمة من المفضلة: المفضلة معاها `chatId` و`peerId`، فبتتصل على طول
  /// من غير ما تدوّر على الرقم تاني.
  Future<void> _callFavourite(FavouriteCall favourite) async {
    final custom = widget.callFavourite;
    if (custom != null) {
      await custom(context, favourite);
      return;
    }
    await VoiceCall.launch(
      context,
      chatId: favourite.chatId,
      peerId: favourite.peerId,
      peerName: favourite.name,
    );
  }

  Future<void> _call() async {
    if (_number.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final target = await _resolve(_number);
      if (!mounted) return;
      if (target == null) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text('مفيش حد على ${appBranding.appName} بالرقم ده'),
        ));
        return;
      }
      await VoiceCall.launch(
        context,
        chatId: target.chatId,
        peerId: target.peerId,
        peerName: target.name,
      );
    } catch (e) {
      // نفس السبب: بداية محادثة مع حساب محظور بترجع من السيرفر برسالة
      // عربية، وكانت بتضيع والزرار يبان كأنه ماعملش حاجة.
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(AuthService.arabicError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// واتساب: وانت بتكتب رقم الزرار بيتحوّل سهم، والسهم بيفتح اختيار
  /// المكالمة قبل ما يتصل. مكالمات الفيديو مش موجودة في التطبيق أصلاً،
  /// فمفيش زرار ليها — زرار مش شغال ممنوع.
  Future<void> _openCallSheet() async {
    if (_number.isEmpty || _busy) return;
    final String? action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (BuildContext sheetContext) {
        final c = sheetContext.colors;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u16, 0, Space.u16, Space.u8),
                child: Text(
                  _number,
                  key: const Key('call-sheet-number'),
                  textDirection: TextDirection.ltr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: CallTokens.dialerNumberSize,
                    fontWeight: FontWeight.w400,
                    color: c.textPrimary,
                  ),
                ),
              ),
              ListTile(
                key: const Key('call-sheet-voice'),
                leading: Icon(Icons.call_rounded, color: c.success),
                title: const Text('مكالمة صوتية'),
                onTap: () => Navigator.of(sheetContext).pop('voice'),
              ),
              ListTile(
                key: const Key('call-sheet-cancel'),
                leading: Icon(Icons.close_rounded, color: c.textSecondary),
                title: const Text('إلغاء'),
                onTap: () => Navigator.of(sheetContext).pop(),
              ),
            ],
          ),
        );
      },
    );
    if (!mounted || action != 'voice') return;
    await _call();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      // شريط زي واتساب: رجوع + عنوان، والتابات تحته زي شاشة «مكالمة
      // جديدة» في واتساب أندرويد.
      appBar: SettingsAppBar('لوحة الأرقام'),
      body: Column(
        children: <Widget>[
          _DialerTabs(index: _tab, onChanged: _selectTab),
          Expanded(child: _tabBody(context)),
        ],
      ),
    );
  }

  Widget _tabBody(BuildContext context) {
    return IndexedStack(
      index: _tab,
      children: <Widget>[
        _keypadBody(context),
        // «الأحدث» و«جهات الاتصال» بيعيدوا استخدام الشاشتين الموجودتين
        // جوّه التاب — مش نسخة تانية منهم. والبناء كسول: تاب ما اتفتحش
        // ما بيتحمّلش، فسجل المكالمات ما بيعملش استعلام وهو مش ظاهر.
        if (_opened.contains(1))
          CallHistoryScreen(
            embedded: true,
            showBack: false,
            repository: widget.historyRepository,
          )
        else
          const SizedBox.shrink(),
        if (_opened.contains(2))
          NewCallScreen(embedded: true, contacts: widget.contacts)
        else
          const SizedBox.shrink(),
      ],
    );
  }

  Widget _keypadBody(BuildContext context) {
    final c = context.colors;
    // عمود بعرض أقصى ومتوسّط: على الشاشات العريضة لوحة الأرقام كانت
    // بتتفرد على العرض كله (٤ أعمدة متباعدة على ١٢٨٠). نفس سقف عمود
    // النماذج (`Layout.maxWidthForm`).
    return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Layout.maxWidthForm),
          child: SafeArea(
        child: Column(
          children: <Widget>[
            // `keypad_display`: 36sp، سطر واحد. الصندوق ده كان ارتفاعه
            // ثابت (26% من الشاشة، 96–200dp) ومحتواه متغيّر: بيسيب فراغ ميت
            // على الشاشات الطويلة، وبيزاحم اللوحة ويفيض على القصيرة ومع
            // تكبير الخط. دلوقتي بياخد اللي محتاجه بس، وسقفه 26% من الشاشة.
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u16,
                CallTokens.dialpadDisplayPadTop,
                Space.u16,
                CallTokens.dialpadDisplayPadBottom,
              ),
              child: Semantics(
                label: 'الرقم المكتوب — اضغط مطولًا للصق رقم من الحافظة',
                child: GestureDetector(
                  // واتساب: ضغطة مطولة على الرقم بتلزق. نفس الإيماءة هنا.
                  onLongPress: () => unawaited(_paste()),
                  behavior: HitTestBehavior.opaque,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: (MediaQuery.sizeOf(context).height *
                              CallTokens.dialerKeypadTopFraction)
                          .clamp(72.0, 200.0)
                          .toDouble(),
                      minWidth: double.infinity,
                    ),
                    // التمرير بديل الفيض: لو المحتوى (رقم + تلميح) زاد عن
                    // السقف بيتحرّك جوّه الصندوق بدل ما يفيض بره.
                    child: SingleChildScrollView(
                      reverse: true,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          // `DialerNumberView`: 36sp وسط الشاشة (0x7f070562).
                          Text(
                            _number,
                            key: const Key('dialpad-display'),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontSize: CallTokens.dialerNumberSize,
                              fontWeight: FontWeight.w400,
                              color: c.textPrimary,
                            ),
                          ),
                          // التلميح: 12sp وفوقه 24dp (0x7f070566).
                          if (_number.isEmpty)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(
                                  top: CallTokens.dialerHintTopGap),
                              child: Text(
                                'أدخل اسم جهة الاتصال أو رقمها',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: CallTokens.dialerHintSize,
                                  color: c.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // المفضلة فوق اللوحة: آخر ناس اتصلت بيهم بضغطة واحدة.
            if (_favourites.isNotEmpty) _favouritesStrip(context),
            if (_matches.isNotEmpty)
              // «تدوس على اسم من الدايلر»: بيحط رقمه في الشاشة جاهز للاتصال.
              // `Flexible` + `ListView`: تلات اقتراحات بارتفاع كامل كانت
              // بتفيض على الشاشات القصيرة.
              Flexible(
                fit: FlexFit.loose,
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: <Widget>[
                    for (final contact in _matches)
                      ListTile(
                      dense: true,
                      leading: const Icon(Icons.person_outline, size: CallTokens.dialerContactIcon),
                      title: Text(contact.name.isEmpty
                          ? contact.phone
                          : contact.name),
                      subtitle: contact.name.isEmpty
                          ? null
                          : Text(contact.phone,
                              textDirection: TextDirection.ltr),
                      onTap: () {
                        setState(() => _number = contact.phone);
                        unawaited(_refreshMatches());
                      },
                      ),
                  ],
                ),
              ),
            // اللوحة وسطر الأزرار في نفس العمود، والعمود كله ملزوق تحت:
            // الفراغ الميت فوق اللوحة (بين حقل الرقم وأول صف) مش تحتها.
            // قبل كده كان الفراغ تحت الزرار (~١٧٠px على ٣٦٠) واللوحة
            // طالعة فوق — عكس واتساب. شوف لقطة wa_dialer_412. MC-1.
            Expanded(
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  // سطر الأزرار ارتفاعه ثابت (دايرة 48 + حشوة u16 فوق وتحت)،
                  // فبنطرحه من المساحة المتاحة قبل ما نوزّع الصفوف.
                  final double rowHeight = ((constraints.maxHeight -
                              _actionsHeight) /
                          CallTokens.dialpadRows)
                      .clamp(0.0, CallTokens.dialpadKeyHeight);
                  // اللوحة كلها ملزوقة في آخر الشاشة: الفراغ الميت فوق
                  // اللوحة (بين حقل الرقم وأول صف)، والزرار آخر حاجة تحت
                  // آخر صف بمسافة u16 — زي واتساب بالحرف.
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      _pad(context, rowHeight),
                      _actions(context),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
          ),
        ),
      );
  }

  /// شريط المفضلة: أفاتار + اسم، ودوسة واحدة بتبدأ مكالمة.
  ///
  /// مش بديل لشاشة «المفضلة» (اللي فيها الحذف والتفاصيل) — دي اختصار
  /// سريع في نفس شاشة اللوحة.
  Widget _favouritesStrip(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: CallTokens.dialerFavouritesHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u16, 0, Space.u16, 0),
        itemCount: _favourites.length,
        separatorBuilder: (_, __) => const SizedBox(width: Space.u16),
        itemBuilder: (BuildContext context, int index) {
          final favourite = _favourites[index];
          final initial =
              favourite.name.trim().isEmpty ? '?' : favourite.name.trim()[0];
          return Semantics(
            button: true,
            label: 'اتصل بـ${favourite.name}',
            child: InkWell(
              key: Key('dialer-favourite-${favourite.peerId}'),
              borderRadius: BorderRadius.circular(Radii.r12),
              onTap: () => unawaited(_callFavourite(favourite)),
              child: SizedBox(
                width: CallTokens.dialerFavouriteWidth,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    CircleAvatar(
                      radius: CallTokens.dialerFavouriteAvatar / 2,
                      backgroundColor: c.card,
                      child: Text(initial,
                          style: TextStyle(color: c.textPrimary)),
                    ),
                    const SizedBox(height: Space.u4),
                    Text(
                      favourite.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: CallTokens.dialerFavouriteLabel,
                          color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// ارتفاع سطر الأزرار: دايرة الاتصال 48dp + حشوة u16 فوق وتحت.
  static const double _actionsHeight = CallTokens.dialerKeyCircle + 32;

  Widget _pad(BuildContext context, double rowHeight) {
    // صفوف بارتفاع ثابت 88dp — نفس `DialpadButton` في الـAPK. الارتفاع
    // بييجي محسوب من الأب (المتاح ناقص سطر الأزرار) عشان الزرار يلزق
    // تحت آخر صف، والقياس نفسه ما اتغيّرش.
    // الأرقام لازم تفضل 1-2-3 من الشمال لليمين مهما كانت لغة الواجهة:
    // الذاكرة العضلية للمستخدم مبنية على الترتيب ده، وفي RTL كان بيطلع
    // 3-2-1 وده بيكسر الاتصال من اللوحة.
    // الارتفاع المثالي 88dp، لكن لو الشاشة قصيرة الصفوف بتقصر بالتساوي
    // بدل ما تعمل overflow.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        children: <Widget>[
          for (int row = 0; row < CallTokens.dialpadRows; row++)
            SizedBox(
              height: rowHeight,
              child: Row(
                children: <Widget>[
                  for (int col = 0; col < CallTokens.dialpadCols; col++)
                    Expanded(
                      key: Key(
                          'dial-key-${_letters[row * CallTokens.dialpadCols + col][0]}'),
                      child: _DialKey(
                        digit: _letters[row * CallTokens.dialpadCols + col][0],
                        letters: _letters[row * CallTokens.dialpadCols + col][1],
                        onTap: () => _append(
                            _letters[row * CallTokens.dialpadCols + col][0]),
                        onLongPress:
                            _letters[row * CallTokens.dialpadCols + col][0] == '0'
                                ? _longPressZero
                                : null,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _actions(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16, Space.u8, Space.u16, Space.u16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          // المسح: بيبان بس لما فيه رقم، وبيفضل في مكانه عشان الصف ما يتزحلقش.
          SizedBox(
            width: CallTokens.dialerBalanceGap,
            child: _number.isEmpty
                ? null
                // ضغطة: حرف واحد. ضغطة مطوّلة: الرقم كله — زي واتساب.
                // `InkResponse` (مش `IconButton`) لأنها بتمسك الإيماءتين على
                // نفس الويدجت: `IconButton` مفيهاش `onLongPress`، واللفّ
                // بـ`GestureDetector` حوالينها ما اشتغلش — الـInkResponse
                // الداخلية كانت بتكسب الـarena والضغط المطوّل ما بيوصلش.
                : Tooltip(
                    message: 'امسح',
                    child: InkResponse(
                      onTap: _backspace,
                      onLongPress: _clearNumber,
                      radius: CallTokens.dialerKeyCircle / 2,
                      child: Padding(
                        padding: const EdgeInsets.all(Space.u8),
                        child: Icon(Icons.backspace_outlined,
                            color: c.textSecondary),
                      ),
                    ),
                  ),
          ),
          _CallKey(
            busy: _busy,
            enabled: _number.isNotEmpty,
            typed: _number.isNotEmpty,
            onTap: _openCallSheet,
          ),
          // النجمة: إضافة الرقم للمفضلة. بتظهر بس لما فيه رقم، وبتشتغل
          // بس لما الرقم يتحوّل لحساب حقيقي — مفيش إضافة وهمية.
          SizedBox(
            width: CallTokens.dialerBalanceGap,
            child: _number.isEmpty
                ? null
                : IconButton(
                    tooltip: 'أضف للمفضلة',
                    onPressed: _favouriteBusy ? null : _toggleFavourite,
                    icon: Icon(
                      _favourites.any((FavouriteCall f) =>
                              f.name == (_matches.isNotEmpty
                                  ? _matches.first.name
                                  : _number))
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: c.textSecondary,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// زرار رقم واحد. `88dp` ارتفاع من الـAPK، والرقم فوقه الحروف.
class _DialKey extends StatelessWidget {
  const _DialKey({
    required this.digit,
    required this.letters,
    required this.onTap,
    this.onLongPress,
  });

  final String digit;
  final String letters;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      customBorder: const CircleBorder(),
      // الدايرة الرمادية اللي كانت بتفضل على ٨ و# هي `highlight` بتاعة
      // الـInkWell اللي بتعلق بعد أول ضغطة. واتساب بيرسم موجة بتنتهي،
      // مفيش خلفية ثابتة — فالتظليل بيتقفل والموجة بتفضل.
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      // `overlayColor` كمان: الضغطة كانت بتسيب حالة hover/pressed مرسومة
      // على ٨ و# بعد أول لمس، فالدايرة تفضل ظاهرة.
      overlayColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      // `FittedBox`: الصف بيقصر على الشاشات القصيرة وبيطول مع تكبير الخط،
      // والمحتوى (رقم 34sp + حروف) كان بيفيض بره المفتاح ويتقصّ. دلوقتي
      // بيتصغّر ليناسب ارتفاع الصف بدل ما يفيض.
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                digit,
                style: TextStyle(
                  fontSize: CallTokens.dialerDigitSize,
                  fontWeight: FontWeight.w400,
                  color: c.textPrimary,
                ),
              ),
              if (letters.isNotEmpty)
                Text(
                  letters,
                  style: TextStyle(
                    fontSize: CallTokens.dialerLettersSize,
                    letterSpacing: 1.5,
                    color: c.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// زرار الاتصال الأخضر: دايرة تليفون والرقم فاضي، وسهم وانت بتكتب —
/// زي واتساب، والسهم بيفتح اختيار المكالمة.
class _CallKey extends StatelessWidget {
  const _CallKey({
    required this.busy,
    required this.enabled,
    required this.onTap,
    this.typed = false,
  });

  final bool busy;

  /// الرقم فاضي = الزرار معطّل وباهت، مش زرار فعّال بيرجع بصمت.
  final bool enabled;

  /// فيه رقم مكتوب = سهم بدل دايرة التليفون.
  final bool typed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'اتصل',
      child: Material(
        color: enabled
            ? context.colors.success
            : context.colors.success.withValues(alpha: CallTokens.disabledFillAlpha),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: (busy || !enabled) ? null : onTap,
          child: SizedBox(
            width: CallTokens.dialerKeyCircle,
            height: CallTokens.dialerKeyCircle,
            child: Icon(
              typed ? Icons.arrow_forward_rounded : Icons.call_rounded,
              size: CallTokens.callIconSize,
              color: enabled
                  ? context.colors.onSuccess
                  : context.colors.onSuccess.withValues(alpha: CallTokens.disabledIconAlpha),
            ),
          ),
        ),
      ),
    );
  }
}

/// تابات شاشة «مكالمة جديدة» زي واتساب أندرويد: نص بس، والتاب النشط
/// تحته خط. نفس نمط تابات معلومات الجروب الموجودة في التطبيق.
class _DialerTabs extends StatelessWidget {
  const _DialerTabs({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  /// مقاسات التابات (اتفاقية واتساب أندرويد: شريط 48dp، نص 15sp، خط 3dp).
  static const double _tabsHeight = 48;
  static const double _tabLabelSize = 15;
  static const double _tabIndicator = 3;

  /// أرضية حجم خط التاب. التلات تابات بيتوزّعوا بالتساوي، ولو النص مش
  /// داخل الحاجة بتصغّر لحد 11sp وبعدها بس بتقصّر. 11sp أصغر من نص
  /// واتساب، بس لسه مقروء — أقل من كده مش مقروء، وساعتها القص أهون.
  static const double _tabLabelMin = 11;
  static const double _tabLabelPad = 4;

  static const List<String> _labels = <String>[
    'المفتاح',
    'الأحدث',
    'جهات الاتصال',
  ];

  /// أكبر حجم خط (≤ [_tabLabelSize]) بيدخل [label] في [maxWidth] من غير
  /// قص. القياس بـ`TextPainter` بنفس `textScaler` بتاع النظام وبنفس
  /// [style] اللي هيتكتب بيها (عيلة الخط والوزن)، عشان التكبير (١.٣)
  /// يتحسب قبل ما نقرر — مش بعد ما النص يتقصّر.
  static double _labelSize(
    BuildContext context,
    String label,
    double maxWidth,
    TextStyle style,
  ) {
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    for (double size = _tabLabelSize; size > _tabLabelMin; size -= 0.5) {
      final TextPainter painter = TextPainter(
        text: TextSpan(text: label, style: style.copyWith(fontSize: size)),
        textDirection: TextDirection.rtl,
        maxLines: 1,
        textScaler: scaler,
      )..layout();
      final bool fits = painter.width <= maxWidth;
      painter.dispose();
      if (fits) return size;
    }
    return _tabLabelMin;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      height: _tabsHeight,
      color: c.surface,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          // كل تاب بياخد تلت العرض بالتساوي، والنص بياخد اللي فاضل بعد
          // الحشوة. على ٣٢٠ مع تكبير ١.٣ «جهات الاتصال» كان بيتقصّر
          // لـ«جهات ال...»؛ دلوقتي الخط بيصغّر الأول (لحد [_tabLabelMin]).
          final double slotWidth = constraints.maxWidth / _labels.length;
          final double labelWidth = slotWidth - _tabLabelPad * 2;
          return Row(
            children: <Widget>[
              for (int i = 0; i < _labels.length; i++)
                Expanded(
                  child: InkWell(
                    key: Key('dialer-tab-$i'),
                    onTap: () => onChanged(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        Expanded(
                          child: Center(
                            child: Builder(
                              builder: (BuildContext context) {
                                // الستايل الافتراضي (جواه عيلة الخط) + وزن
                                // ولون التاب، والقرار على الحجم بنفس الستايل.
                                final TextStyle style =
                                    DefaultTextStyle.of(context).style.merge(
                                  TextStyle(
                                    fontWeight: i == index
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: i == index
                                        ? c.textPrimary
                                        : c.textSecondary,
                                  ),
                                );
                                return Text(
                                  _labels[i],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: style.copyWith(
                                    fontSize: _labelSize(context, _labels[i],
                                        labelWidth, style),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        // الخط تحت التاب النشط.
                        Container(
                          height: _tabIndicator,
                          width: double.infinity,
                          color: i == index ? c.primary : Colors.transparent,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

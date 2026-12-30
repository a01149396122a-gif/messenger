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
  });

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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      // شريط زي واتساب بالظبط: رجوع + عنوان، مفيش أيقونات زيادة
      // (`WDSToolbar` في `res/idj.xml`). جهات الاتصال ليها تاب، ونغمة
      // الرنين في إعدادات المكالمات، والمفضلة من شريط المفضلة تحت الرقم.
      appBar: SettingsAppBar('لوحة الأرقام'),
      // عمود بعرض أقصى ومتوسّط: على الشاشات العريضة لوحة الأرقام كانت
      // بتتفرد على العرض كله (٤ أعمدة متباعدة على ١٢٨٠). نفس سقف عمود
      // النماذج (`Layout.maxWidthForm`).
      body: Center(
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
            Expanded(child: _pad(context)),
                // سطر الأزرار يثبت على حافة الشاشة بهامش ثابت؛ النسبة
                // القديمة كانت تسيبه عائمًا كل ما الشاشة طولت.
                // المواصفة: حشوة أفقية sm–md (12) ورأسية u12.
            _actions(context),
          ],
        ),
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

  Widget _pad(BuildContext context) {
    // صفوف بارتفاع ثابت 88dp — نفس `DialpadButton` في الـAPK. استخدمت
    // Column بدل GridView عشان الارتفاع يفضل 88 بالظبط مش بيتوزّع على
    // المساحة الفاضية.
    // الأرقام لازم تفضل 1-2-3 من الشمال لليمين مهما كانت لغة الواجهة:
    // الذاكرة العضلية للمستخدم مبنية على الترتيب ده، وفي RTL كان بيطلع
    // 3-2-1 وده بيكسر الاتصال من اللوحة.
    // الارتفاع المثالي 88dp، لكن لو الشاشة قصيرة (بعد حقل 26% وصف
    // الأزرار 90%) الصفوف بتقصر بالتساوي بدل ما تعمل overflow.
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double rowHeight =
            (constraints.maxHeight / CallTokens.dialpadRows)
                .clamp(0.0, CallTokens.dialpadKeyHeight);
        return Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
      // الصفوف بتلزق في القاع جنب زرار الاتصال: كانت بتفضل فوق وتسيب
      // فراغ ميت كبير بين آخر صف والزرار على أي شاشة أطول من اللوحة.
      mainAxisAlignment: MainAxisAlignment.end,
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
                      onTap: () =>
                          _append(_letters[row * CallTokens.dialpadCols + col][0]),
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
      },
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
                : IconButton(
                    tooltip: 'امسح',
                    onPressed: _backspace,
                    icon: const Icon(Icons.backspace_outlined),
                    color: c.textSecondary,
                  ),
          ),
          _CallKey(busy: _busy, enabled: _number.isNotEmpty, onTap: _call),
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

/// زرار الاتصال الأخضر.
class _CallKey extends StatelessWidget {
  const _CallKey({
    required this.busy,
    required this.enabled,
    required this.onTap,
  });

  final bool busy;

  /// الرقم فاضي = الزرار معطّل وباهت، مش زرار فعّال بيرجع بصمت.
  final bool enabled;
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
              Icons.call_rounded,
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

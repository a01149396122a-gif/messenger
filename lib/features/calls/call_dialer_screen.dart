import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/haptics/app_haptics.dart';
import '../../data/chat_repository.dart';
import '../../data/contact_match_service.dart';
import '../../data/supabase_chat_repository.dart';
import '../../design/app_motion.dart';
import '../../theme/call_tokens.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';
import 'call_button.dart' show VoiceCall;
import 'call_favourites_screen.dart';
import '../contacts/contacts_screen.dart';
import '../contacts/contacts_store.dart';
import 'call_ringtone_screen.dart';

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

/// لوحة الأرقام. الشاشة دي مش كانت موجودة قبل كده خالص — مبنية بأرقام
/// الـAPK: `layout/0x7f0e1941.xml` (`InCallDialPadView`).
///
/// `keypad_display` = 30sp سطر واحد، والشبكة 4×3 وكل زرار 88dp.
class CallDialerScreen extends StatefulWidget {
  const CallDialerScreen({super.key, this.resolve, this.contacts});

  /// بيحوّل الرقم المكتوب لهدف مكالمة. الافتراضي: بصمة الرقم → مطابقة
  /// جهات الاتصال → فتح محادثة مباشرة. التست بيحقن نسخته.
  final Future<DialerTarget?> Function(String number)? resolve;

  /// دفتر الجهات اللي الاقتراحات بتقرا منه وقت الكتابة.
  final ContactsStore? contacts;

  @override
  State<CallDialerScreen> createState() => _CallDialerScreenState();
}

class _CallDialerScreenState extends State<CallDialerScreen> {
  String _number = '';
  bool _busy = false;
  late final ContactsStore _contacts = widget.contacts ?? ContactsStore.instance;
  List<AppContact> _matches = const <AppContact>[];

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
    final found = all
        .where((AppContact c) => c.phone.contains(digits) ||
            c.name.contains(_number))
        .take(3)
        .toList();
    if (!mounted) return;
    setState(() => _matches = found);
  }

  /// الضغط المطول على 0 بيكتب `+` (زي الـAPK).
  void _longPressZero() {
    AppHaptics.trigger(AppHaptic.medium);
    setState(() => _number = '$_number+');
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

  Future<void> _call() async {
    if (_number.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final target = await _resolve(_number);
      if (!mounted) return;
      if (target == null) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text('مفيش حد على رسايل بالرقم ده'),
        ));
        return;
      }
      await VoiceCall.launch(
        context,
        chatId: target.chatId,
        peerId: target.peerId,
        peerName: target.name,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: SettingsAppBar(
        'لوحة الأرقام',
        actions: <Widget>[
          IconButton(
            tooltip: 'جهات الاتصال',
            icon: const Icon(Icons.contacts_outlined),
            onPressed: () => Navigator.of(context).push(
              AppPageRoute<void>(builder: (_) => const ContactsScreen()),
            ),
          ),
          IconButton(
            tooltip: 'المفضلة',
            icon: const Icon(Icons.star_outline_rounded),
            onPressed: () => Navigator.of(context).push(
              AppPageRoute<void>(
                builder: (_) => const CallFavouritesScreen(),
              ),
            ),
          ),
          IconButton(
            tooltip: 'نغمة الرنين',
            icon: const Icon(Icons.music_note_outlined),
            onPressed: () => Navigator.of(context).push(
              AppPageRoute<void>(builder: (_) => const CallRingtoneScreen()),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            // `keypad_display`: 30sp، سطر واحد، ellipsize من الأول.
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u16,
                CallTokens.dialpadDisplayPadTop,
                Space.u16,
                CallTokens.dialpadDisplayPadBottom,
              ),
              child: SizedBox(
                width: double.infinity,
                child: Text(
                  _number.isEmpty ? '' : _number,
                  key: const Key('dialpad-display'),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    fontSize: CallTokens.dialpadDisplaySize,
                    fontWeight: FontWeight.w300,
                    height: 1 + (CallTokens.dialpadDisplayLineSpacing / CallTokens.dialpadDisplaySize),
                    color: c.textPrimary,
                  ),
                ),
              ),
            ),
            if (_matches.isNotEmpty)
              // «تدوس على اسم من الدايلر»: بيحط رقمه في الشاشة جاهز للاتصال.
              Column(
                mainAxisSize: MainAxisSize.min,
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
            Expanded(child: _pad(context)),
            _actions(context),
          ],
        ),
      ),
    );
  }

  Widget _pad(BuildContext context) {
    // صفوف بارتفاع ثابت 88dp — نفس `DialpadButton` في الـAPK. استخدمت
    // Column بدل GridView عشان الارتفاع يفضل 88 بالظبط مش بيتوزّع على
    // المساحة الفاضية.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (int row = 0; row < CallTokens.dialpadRows; row++)
          SizedBox(
            height: CallTokens.dialpadKeyHeight,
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
          const SizedBox(width: CallTokens.dialerBalanceGap),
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
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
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

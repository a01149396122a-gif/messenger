// أداة تدقيق (جولة ٢): بتدوس كل عنصر تفاعلي **مرتين** وبتقارن الحالة
// الاتجاهين: دوسة → الحالة اتغيّرت → دوسة تانية → الحالة رجعت.
// عنصر ماغيّرش حاجة في الدوستين = وهمي.
//
// بتسجّل كمان: الإعدادات (الستور + AppSettings)، الـprefs الحقيقية،
// نداءات الريبو، عدد الشاشات المفتوحة، والحوارات/الشيتات — عشان
// «بيعمل إيه فعلاً» يبقى دليل من الأداة نفسها مش تخمين.
//
// الاستخدام: flutter test test/audit/dead_controls_verdict_test.dart
// المخرجات: VERDICT|screen|idx|label|verdict|first|second|prefs
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/app_settings_store.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/sticker_long_press_sheet.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/chats/starred_screen.dart';
import 'package:messenger/features/permissions/permissions_screen.dart';
import 'package:messenger/features/profile/blocked_users_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/features/settings/account_settings_screen.dart';
import 'package:messenger/features/settings/appearance_screen.dart';
import 'package:messenger/features/settings/chats_settings_screen.dart';
import 'package:messenger/features/settings/data_storage_screen.dart';
import 'package:messenger/features/settings/help_screen.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/features/settings/privacy_contacts_screen.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../fake_repository.dart';
import '../fake_status_repository.dart';

class _Obs extends NavigatorObserver {
  int pushes = 0;
  int pops = 0;
  final List<String> routes = <String>[];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previous) {
    pushes++;
    routes.add(route.settings.name ?? route.runtimeType.toString());
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previous) {
    pops++;
  }
}

bool _isTappable(Widget w) {
  if (w is InkWell) return w.onTap != null || w.onLongPress != null;
  if (w is GestureDetector) return w.onTap != null;
  if (w is ListTile) return w.onTap != null || w.onLongPress != null;
  if (w is IconButton) return w.onPressed != null;
  if (w is TextButton) return w.onPressed != null;
  if (w is ElevatedButton) return w.onPressed != null;
  if (w is FilledButton) return w.onPressed != null;
  if (w is OutlinedButton) return w.onPressed != null;
  if (w is FloatingActionButton) return w.onPressed != null;
  if (w is SwitchListTile) return w.onChanged != null;
  if (w is Switch) return w.onChanged != null;
  if (w is CheckboxListTile) return w.onChanged != null;
  if (w is RadioListTile) return w.onChanged != null;
  return false;
}

class _Control {
  _Control(this.index, this.label, this.kind, this.where, this.top,
      this.inIgnorePointer);
  final int index;
  final String label;
  final String kind;
  final String where;

  /// أعلى العنصر على الشاشة: أقل من ارتفاع الهيدر = الهيدر غطّاه بعد التمرير.
  final double top;

  /// جوه IgnorePointer (صف بيتسكرول): الأداة مش قادرة تدوسه، فمفيش حكم.
  final bool inIgnorePointer;
}

/// سلسلة الأب/الابن (أنواع الودجتس) + المقاس: عشان نعرف العنصر ده فين
/// في الكود من غير ما نشوف الشجرة.
String _whereOf(Element el) {
  final chain = <String>[el.widget.runtimeType.toString()];
  el.visitAncestorElements((a) {
    if (chain.length >= 12) return false;
    chain.add(a.widget.runtimeType.toString());
    return true;
  });
  final box = el.renderObject;
  var rect = '';
  if (box is RenderBox && box.hasSize) {
    final tl = box.localToGlobal(Offset.zero);
    rect =
        '${tl.dx.round()},${tl.dy.round()} ${box.size.width.round()}x${box.size.height.round()}';
  }
  return '${chain.join('>')} @$rect';
}

String _labelOf(Element el) {
  final parts = <String>[];
  void walk(Element e) {
    final w = e.widget;
    if (w is Text && (w.data ?? '').trim().isNotEmpty) parts.add(w.data!.trim());
    if (w is Icon) parts.add('ic:${w.icon?.codePoint ?? 0}');
    if (w is Tooltip && (w.message ?? '').isNotEmpty) parts.add('tip:${w.message}');
    if (w is Semantics) {
      final label = w.properties.label;
      if (label != null && label.isNotEmpty) parts.add('sem:$label');
    }
    e.visitChildElements(walk);
  }

  walk(el);
  final text = parts.where((p) => p.isNotEmpty).take(4).join(' / ');
  return text.isEmpty ? '?' : text;
}

bool _hasTappableChild(Element el) {
  var found = false;
  void walk(Element e) {
    if (found) return;
    if (_isTappable(e.widget)) {
      found = true;
      return;
    }
    e.visitChildElements(walk);
  }

  el.visitChildElements(walk);
  return found;
}

List<_Control> _controls(WidgetTester tester) {
  final finder = find.byWidgetPredicate(_isTappable);
  final out = <_Control>[];
  final els = finder.evaluate().toList();
  final view = tester.view.physicalSize / tester.view.devicePixelRatio;
  for (var i = 0; i < els.length; i++) {
    final el = els[i];
    if (_hasTappableChild(el)) continue;
    final box = el.renderObject;
    if (box is! RenderBox || !box.hasSize) continue;
    final topLeft = box.localToGlobal(Offset.zero);
    final rect = topLeft & box.size;
    if (rect.center.dy < 0 ||
        rect.center.dy > view.height ||
        rect.center.dx < 0 ||
        rect.center.dx > view.width) {
      continue;
    }
    // هل الدوسة على مركز العنصر توصل له فعلًا؟ لو فيه حاجة فوقه (هيدر،
    // شيت، IgnorePointer) الأداة مش قادرة تدوسه والحكم يبقى «مقدرناش».
    var reachable = true;
    final render = el.renderObject;
    if (render is RenderBox && render.hasSize) {
      final hit = tester.hitTestOnBinding(
          render.localToGlobal(render.size.center(Offset.zero)));
      final path = hit.path.map((e) => e.target).toSet();
      reachable = path.contains(render);
    }
    out.add(_Control(i, _labelOf(el), el.widget.runtimeType.toString(),
        _whereOf(el), rect.top, !reachable));
  }
  return out;
}

int _overlays() => find
    .byWidgetPredicate((w) =>
        w is Dialog ||
        w.runtimeType.toString().contains('BottomSheet') ||
        w is SnackBar ||
        w is PopupMenuItem<dynamic> ||
        w is PopupMenuButton<dynamic>)
    .evaluate()
    .length;

/// الحالة الكاملة للشاشة + الإعدادات + التخزين.
Future<Map<String, String>> _state(
  WidgetTester tester,
  FakeRepository repo,
  _Obs obs,
) async {
  final m = <String, String>{};
  m['push'] = '${obs.pushes}';
  m['pop'] = '${obs.pops}';
  m['overlay'] = '${_overlays()}';
  m['repo'] = repo.calls.join(',');
  final s = AppSettingsStore.instance;
  m['autoplayNext'] = '${s.autoplayNext.value}';
  m['earpieceProximity'] = '${s.earpieceProximity.value}';
  m['bitrateMode'] = '${s.bitrateMode.value}';
  m['hapticsEnabled'] = '${s.hapticsEnabled.value}';
  m['reduceMotion'] = '${s.reduceMotion.value}';
  m['enterSends'] = '${s.enterSends.value}';
  m['autodownloadMobile'] = '${s.autodownloadMobile.value}';
  m['autodownloadWifi'] = '${s.autodownloadWifi.value}';
  m['cacheMaxMb'] = '${s.cacheMaxMb.value}';
  m['dynamicNotifications'] = '${s.dynamicNotifications.value}';
  m['hidePreview'] = '${s.hidePreview.value}';
  m['presenceVisible'] = '${s.presenceVisible.value}';
  m['typingBroadcast'] = '${s.typingBroadcast.value}';
  m['readReceipts'] = '${s.readReceipts.value}';
  final a = AppSettings.instance;
  m['sound'] = '${a.notificationSound.value}';
  m['vibrate'] = '${a.notificationVibrate.value}';
  m['preview'] = '${a.notificationPreview.value}';
  m['textScale'] = '${a.textScale.value}';
  m['videoOriginal'] = '${a.videoOriginalQuality.value}';
  m['imageOriginal'] = '${a.imageOriginalQuality.value}';
  m['theme'] = '${ThemeModeService.instance.mode.value}';
  final texts = <String>[];
  for (final e in find.byType(Text).evaluate()) {
    final w = e.widget as Text;
    if ((w.data ?? '').isNotEmpty) texts.add(w.data!);
  }
  texts.sort();
  m['texts'] = texts.join('~');
  // حاجات مرئية مش نصوص: عين كلمة السر (obscureText)، وأيقونات بتتبدّل
  // (عين مفتوحة/مقفولة، سهم فتح/قفل صف).
  final obscure = <String>[];
  for (final e in find.byType(EditableText).evaluate()) {
    final w = e.widget as EditableText;
    obscure.add('${w.obscureText}');
  }
  m['obscure'] = obscure.join(',');
  final icons = <String>[];
  for (final e in find.byType(Icon).evaluate()) {
    final w = e.widget as Icon;
    icons.add('${w.icon?.codePoint ?? 0}');
  }
  // بترتيب الشجرة مش مترتبة: نقل علامة «مختار» من عنصر لعنصر لازم يبان.
  m['icons'] = icons.join(',');
  final deco = <String>[];
  for (final e in find.byType(DecoratedBox).evaluate()) {
    final w = e.widget as DecoratedBox;
    final d = w.decoration;
    if (d is BoxDecoration) deco.add('${d.color?.toARGB32() ?? 0}');
  }
  m['deco'] = deco.take(120).join(',');
  final prefs = await SharedPreferences.getInstance();
  final keys = prefs.getKeys().toList()..sort();
  m['prefs'] = keys.map((k) => '$k=${prefs.get(k)}').join(';');
  return m;
}

List<String> _diff(Map<String, String> a, Map<String, String> b) {
  final out = <String>[];
  for (final k in a.keys) {
    if (k == 'texts' || k == 'prefs' || k == 'repo') continue;
    if (a[k] != b[k]) out.add('$k:${a[k]}→${b[k]}');
  }
  if (a['repo'] != b['repo']) {
    final before = a['repo']!.isEmpty ? <String>[] : a['repo']!.split(',');
    final after = b['repo']!.isEmpty ? <String>[] : b['repo']!.split(',');
    final added = after.sublist(before.length.clamp(0, after.length));
    out.add('repo:+${added.take(3).join('/')}');
  }
  if (a['texts'] != b['texts']) out.add('texts');
  if (a['prefs'] != b['prefs']) {
    final before = <String, String>{};
    for (final p in a['prefs']!.split(';')) {
      if (p.isEmpty) continue;
      final i = p.indexOf('=');
      before[p.substring(0, i)] = p.substring(i + 1);
    }
    final after = <String, String>{};
    for (final p in b['prefs']!.split(';')) {
      if (p.isEmpty) continue;
      final i = p.indexOf('=');
      after[p.substring(0, i)] = p.substring(i + 1);
    }
    final changed = <String>[];
    for (final k in {...before.keys, ...after.keys}) {
      if (before[k] != after[k]) changed.add('$k=${after[k]}');
    }
    out.add('prefs:${changed.join(',')}');
  }
  return out;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(seconds: 2));
  tester.takeException();
}

Future<void> _pump(
  WidgetTester tester,
  Widget Function() build,
  _Obs obs, {
  double scroll = 0,
}) async {
  // الشاشة بتترسم فوق راوت أساسي: في التطبيق الحقيقي كل الشاشات دي بتتفتح
  // بـpush، وسهم الرجوع بيقفل. من غير راوت تحته، pop مابيعملش حاجة
  // فالسهم كان بيتحسب «وهمي» وهو شغال.
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      navigatorObservers: <NavigatorObserver>[obs],
      home: const Scaffold(body: Center(child: Text('AUDIT-ROOT'))),
    ),
  );
  await tester.pump();
  tester.state<NavigatorState>(find.byType(Navigator)).push(
        MaterialPageRoute<void>(builder: (_) => build()),
      );
  await _settle(tester);
  if (scroll > 0) {
    final scrollable = find.byType(Scrollable);
    if (scrollable.evaluate().isNotEmpty) {
      var moved = 0.0;
      while (moved < scroll) {
        await tester.drag(scrollable.first, const Offset(0, -200),
            warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 20));
        moved += 200;
      }
      await _settle(tester);
    }
  }
}

String _join(List<String> parts) {
  final text = parts.join(' + ');
  return text.length > 160 ? '${text.substring(0, 160)}…' : text;
}

Future<void> _audit(
  WidgetTester tester,
  String screen,
  Widget Function(FakeRepository repo) build, {
  double scroll = 0,
}) async {
  FakeRepository fresh() =>
      FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);

  // تسخين: أول بناء بيسيب آثار من الشاشة اللي قبله (تمرير/أنيميشن)،
  // فقايمة العناصر بتتقري من البناء التاني.
  await _pump(tester, () => build(fresh()), _Obs(), scroll: scroll);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await _pump(tester, () => build(fresh()), _Obs(), scroll: scroll);
  final controls = _controls(tester);
  if (controls.isEmpty) {
    // ignore: avoid_print
    print('VERDICT|$screen|-|(مفيش عناصر تفاعلية)|EMPTY|||');
  }

  for (final control in controls) {
    final repo = fresh();
    final obs = _Obs();
    await _pump(tester, () => build(repo), obs, scroll: scroll);
    if (_controls(tester).length != controls.length) {
      await _pump(tester, () => build(repo), obs, scroll: scroll);
      if (_controls(tester).length != controls.length) {
        // ignore: avoid_print
        print('VERDICT|$screen|${control.index}|${control.label}|UNSTABLE|||');
        continue;
      }
    }
    final s0 = await _state(tester, repo, obs);
    final finder = find.byWidgetPredicate(_isTappable);
    var note = '';
    try {
      await tester.tap(finder.at(control.index), warnIfMissed: false);
      await _settle(tester);
    } catch (error) {
      note = 'tap1:${error.runtimeType}';
    }
    final thrown = tester.takeException();
    if (thrown != null) note = 'exc:${thrown.runtimeType}';
    final s1 = await _state(tester, repo, obs);
    final d1 = _diff(s0, s1);

    var verdict = '';
    var second = <String>[];
    if (d1.isEmpty) {
      // الدوسة الأولى ماغيّرتش حاجة: ندوس تاني ونتأكد.
      try {
        final live = _controls(tester);
        if (live.length != controls.length) {
          note = '${note}nav2';
        } else {
          await tester.tap(finder.at(control.index), warnIfMissed: false);
          await _settle(tester);
        }
      } catch (error) {
        note = '${note}tap2:${error.runtimeType}';
      }
      final thrown2 = tester.takeException();
      if (thrown2 != null) note = 'exc:${thrown2.runtimeType}';
      final s2 = await _state(tester, repo, obs);
      second = _diff(s0, s2);
      verdict = second.isEmpty ? 'DEAD' : 'SECOND-TAP';
    } else if (s1['pop'] != s0['pop']) {
      verdict = 'CLOSES';
    } else if (s1['push'] != s0['push'] || s1['overlay'] != s0['overlay']) {
      verdict = 'OPENS';
    } else {
      try {
        final live = _controls(tester);
        if (live.length != controls.length) {
          note = '${note}nav2';
        } else {
          await tester.tap(finder.at(control.index), warnIfMissed: false);
          await _settle(tester);
        }
      } catch (error) {
        note = '${note}tap2:${error.runtimeType}';
      }
      final thrown2 = tester.takeException();
      if (thrown2 != null) note = 'exc:${thrown2.runtimeType}';
      final s2 = await _state(tester, repo, obs);
      final back = _diff(s0, s2);
      final between = _diff(s1, s2);
      if (back.isEmpty) {
        verdict = 'TOGGLE-BACK';
      } else if (between.isEmpty) {
        verdict = 'ONEWAY';
      } else {
        verdict = 'TOGGLE3';
      }
      second = between;
    }
    if (verdict == 'DEAD' && control.inIgnorePointer) {
      verdict = 'BLOCKED';
    }
    if (control.top < 60 && verdict == 'DEAD') {
      verdict = 'COVERED';
    }
    // ignore: avoid_print
    print('VERDICT|$screen|${control.index}|${control.label}'
        '|${control.kind}|$verdict|${_join(d1)}|${_join(second)}|$note'
        '|${control.where}');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }
  await tester.pump(const Duration(seconds: 6));
}


/// بيفتح شيت الضغط المطوّل على ملصق بعد أول فريم، عشان المشّاية تلاقيه
/// مفتوح وتدوس على بنوده زي أي شاشة.
class _StickerSheetHost extends StatefulWidget {
  const _StickerSheetHost({
    required this.canAddToPack,
    required this.canEdit,
    this.onAddToPack,
    this.onEdit,
  });

  final bool canAddToPack;
  final bool canEdit;
  final Future<void> Function()? onAddToPack;
  final Future<void> Function()? onEdit;

  @override
  State<_StickerSheetHost> createState() => _StickerSheetHostState();
}

class _StickerSheetHostState extends State<_StickerSheetHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showStickerActions(
        context,
        pack: const StickerPack(id: 'pack-1', name: 'حزمة عبدالله', ownerId: 'me'),
        sticker: const StickerItem(
            id: 'sticker-1', path: 'stickers/me/1.webp', emojis: '😀'),
        isFavorite: false,
        canFavorite: true,
        canReorder: true,
        canDelete: true,
        canAddToPack: widget.canAddToPack,
        canEdit: widget.canEdit,
        onToggleFavorite: () async {},
        onOpenPack: () {},
        onMoveToTop: () async {},
        onDelete: () async {},
        onAddToPack: widget.onAddToPack ?? () async {},
        onEdit: widget.onEdit ?? () async {},
      );
    });
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: SizedBox.expand());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    try {
      await Supabase.initialize(
        url: 'https://audit.supabase.co',
        anonKey: 'audit-anon-key',
      );
    } catch (_) {}
  });

  setUp(() {
    // التلميح بيتخزن في `voice_hint_seen_v1`: لو مش محطوط، أول بناء بيعرض
    // البانر واللي بعده لأ، فقايمة العناصر بتختلف بين البومبتين والنتيجة
    // تطلع UNSTABLE. التلميح نفسه ليه بروب مخصوص في probe_verdicts.
    SharedPreferences.setMockInitialValues(<String, Object>{
      'voice_hint_seen_v1': true,
    });
  });

  final auth = AuthService();

  testWidgets('verdict: settings screens', (tester) async {
    await _audit(
        tester,
        'settings',
        (repo) => SettingsScreen(
            repository: repo, auth: auth, me: repo.me, onSignOut: () async {}));
    await _audit(
        tester,
        'settings+scroll',
        (repo) => SettingsScreen(
            repository: repo, auth: auth, me: repo.me, onSignOut: () async {}),
        scroll: 420);
    await _audit(tester, 'privacy',
        (repo) => PrivacySettingsScreen(repository: repo));
    await _audit(tester, 'privacy-contacts',
        (repo) => PrivacyContactsScreen(repository: repo));
    await _audit(
        tester, 'data-storage', (repo) => DataStorageScreen(repository: repo));
    await _audit(
        tester, 'notifications', (_) => const NotificationsSettingsScreen());
    await _audit(tester, 'chats-settings',
        (repo) => ChatsSettingsScreen(repository: repo));
    await _audit(tester, 'appearance', (_) => const AppearanceScreen());
    await _audit(
        tester,
        'account-settings',
        (repo) => AccountSettingsScreen(
            repository: repo, auth: auth, me: repo.me, initialName: 'عبدالله'));
    await _audit(tester, 'help', (_) => const HelpScreen());
    await _audit(tester, 'permissions', (_) => const PermissionsScreen());
  });

  testWidgets('verdict: profile and lists', (tester) async {
    await _audit(
        tester,
        'profile',
        (repo) => ProfileScreen(repository: repo, auth: auth, me: repo.me));
    await _audit(
        tester,
        'profile+scroll',
        (repo) => ProfileScreen(repository: repo, auth: auth, me: repo.me),
        scroll: 700);
    await _audit(tester, 'blocked',
        (repo) => BlockedUsersScreen(repository: repo));
    await _audit(tester, 'starred', (repo) => StarredScreen(repository: repo));
    await _audit(tester, 'call-history', (_) => const CallHistoryScreen());
    await _audit(tester, 'sign-in', (_) => SignInScreen(auth: auth));
  });

  testWidgets('verdict: chats and chat', (tester) async {
    await _audit(
        tester,
        'chat-list',
        (repo) => ChatListScreen(
              repository: repo,
              auth: auth,
              me: repo.me,
              statusRepository: FakeStatusRepository(),
            ));
    await _audit(
        tester,
        'chat',
        (repo) => ChatScreen(repository: repo, me: repo.me, chat: directChat()));
    await _audit(
        tester,
        'group-info',
        (repo) =>
            GroupInfoScreen(repository: repo, chat: groupChat(), me: repo.me));
    await _audit(tester, 'status-composer',
        (_) => StatusComposerScreen(repository: FakeStatusRepository()));
  });

  testWidgets('verdict: شيت الضغط المطوّل على ملصق', (tester) async {
    // الباتش مطبَّق: البندين لازم يبانوا.
    await _audit(
      tester,
      'sticker-sheet',
      (_) => _StickerSheetHost(canAddToPack: true, canEdit: true),
    );
  });

  testWidgets('verdict: شيت الملصق من غير patch_140', (tester) async {
    // الباتش مش مطبَّق: البندين ما يبانوش خالص.
    await _audit(
      tester,
      'sticker-sheet-off',
      (_) => _StickerSheetHost(canAddToPack: false, canEdit: false),
    );
  });
}

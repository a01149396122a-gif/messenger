import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../design/app_design.dart';
import '../../design/app_motion.dart';

import '../../data/app_version.dart';
import '../../data/auth_service.dart';
import '../../data/avatar_store.dart';
import '../../data/chat_repository.dart';
import '../../data/push_service.dart';
import '../../data/remote_config_service.dart';
import '../../data/ar_text.dart';
import 'cache_diagnostics_tile.dart';
import '../../domain/models/app_user.dart';
import '../../data/theme_mode_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/settings_header_tokens.dart';
import '../../design/widgets/app_header.dart';
import '../common/user_avatar.dart';
import '../profile/profile_screen.dart';
import '../../design/widgets/avatar_edit_badge.dart';
import '../../data/app_update.dart';
import '../../data/update_service.dart';
import '../update/update_gate.dart';
import '../update/update_settings_screen.dart';
import '../update/update_sheet.dart';
import 'help_screen.dart';
import 'keyboard_shortcuts_screen.dart';
import 'account_settings_screen.dart';
import 'app_lock_settings_screen.dart';
import 'accessibility_settings_screen.dart';
import '../calls/call_settings_screen.dart';
import 'controls_settings_screen.dart';
import 'lists_settings_screen.dart';
import 'appearance_screen.dart';
import 'chats_settings_screen.dart';
import 'data_storage_screen.dart';
import 'notifications_settings_screen.dart';
import '../admin/admin_console_tile.dart';
import '../admin/admin_reports_tile.dart';
import '../business/business_profile_edit_screen.dart';
import 'linked_devices_screen.dart';
import 'privacy_settings_screen.dart';
import 'settings_cover_backdrop.dart';
import 'settings_widgets.dart';

/// شاشة الإعدادات الكاملة — نفس ترتيب واتساب:
/// الحساب، الخصوصية، الإشعارات، البيانات والتخزين، المظهر، المحادثات.
///
/// القاعدة اللي ماشية على الشاشة دي: أي حاجة بتخص خصوصيتك بين الناس
/// (آخر ظهور/الصورة/النبذة/الحالة/علامات القراءة) بتتحفظ في السيرفر
/// (`privacy_settings`)، والسيرفر هو اللي بيفرضها. اللي بيخص الجهاز
/// (نغمة/اهتزاز/حجم خط) بيتحفظ محليًا.

/// فلترة صفوف الإعدادات حسب البحث — **منطق خالص** عشان يتست لوحده.
///
/// بيدوّر في العنوان والعنوان الفرعي بنفس تطبيع [ArText] اللي الشاشة
/// بتستخدمه، وبيرجّع الصفوف المطابقة بس (أي ودجت مش [SettingsTile]
/// بيتشال).
List<Widget> filterSettingsRows(List<Widget> rows, String query) {
  final trimmed = query.trim();
  if (trimmed.isEmpty) return rows;
  return rows
      .where((Widget row) =>
          row is SettingsTile &&
          (ArText.matches(row.title, trimmed) ||
              ArText.matches(row.subtitle ?? '', trimmed)))
      .toList();
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.repository,
    required this.auth,
    required this.me,
    this.onSignOut,
    this.signOutAsksConfirmation = true,
  });

  final ChatRepository repository;
  final AuthService auth;
  final AppUser me;
  final Future<void> Function()? onSignOut;

  /// الردّاد (`onSignOut`) بيسأل بنفسه قبل الخروج؟ البروفايل بيسأل في ديالوج
  /// فيه خيار مسح الكاش، فبنمرر `false` من هناك عشان المستخدم مايتسألش مرتين.
  final bool signOutAsksConfirmation;

  /// نص «كام جهاز» بالعربي: 0 = مفيش غيره، 1 = واحد، 2 = اتنين، وأكتر.
  static String otherDevicesLabel(int others) {
    if (others <= 0) return 'الجهاز ده بس';
    if (others == 1) return 'الجهاز ده وجهاز تاني واحد';
    if (others == 2) return 'الجهاز ده وجهازين تانيين';
    if (others <= 10) return 'الجهاز ده و$others أجهزة تانية';
    return 'الجهاز ده و$others جهاز تاني';
  }

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// رقم الدعم الافتراضي بيتحدد وقت البناء بـ`--dart-define=SUPPORT_PHONE`،
  /// فاللي عايز بايلد من غير رقم بيبني بـ`--dart-define=SUPPORT_PHONE=`
  /// من غير أي تعديل كود.
  ///
  /// **الافتراضي هو الرقم الأصلي:** اتشال في `6b893b70` من غير موافقة
  /// عبدالله، واترجّع بأمره (`التراجع الفوري`). الرقم ده رقمه الشخصي
  /// وبيظهر في سطر «حقوق التطوير والدعم» لكل مستخدم — القرار إنه يفضل
  /// أو يتشال قراره هو، مش قرار وكيل. لو الكارت فاضي، الرقم كان فاضي
  /// وقت البناء والسطرة بتختفي.
  static const String _defaultSupportPhone =
      String.fromEnvironment('SUPPORT_PHONE', defaultValue: '+201120269070');

  /// الرقم اللي بيتعرض فعلًا: بيبدأ بالافتراضي فوق، وبيتحدّث من
  /// `branding.support_whatsapp` في صف `app_remote_config` لما القراءة
  /// تنجح. لو النت واقف أو القيمة فاضية بيفضل على الافتراضي.
  String _supportPhone = _defaultSupportPhone;

  late String _displayName = widget.me.displayName;
  late String _username = widget.me.username;
  String? _about;

  /// الصورة اللي الهيدر بيعرضها. بتيجي من الشاشة نفسها (المتجر أو
  /// السيرفر) مش من `widget.me` اللي بيفضل على القيمة اللي الأب بعتها
  /// وقت ما الشاشة اتفتحت — فالصورة كانت تفضل قديمة بعد تغييرها.
  late String? _avatarPath = widget.me.avatarUrl;
  String? _version;
  bool _signingOut = false;
  final ScrollController _scroll = ScrollController();

  /// البحث في الإعدادات: الحقل في الهيدر، والقايمة بتتفلتر بالكلمة.
  bool _searching = false;
  String _query = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _scroll.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_loadAvatar());
    unawaited(_loadVersion());
    unawaited(_loadSupportPhone());
  }

  /// رقم الدعم من السيرفر (صف `app_remote_config`). فشل القراءة مش عطل:
  /// الرقم اللي في الكود بيفضل معروض زي الأول.
  Future<void> _loadSupportPhone() async {
    final RemoteConfig? config = await RemoteConfigService.instance.load();
    if (!mounted || config == null) return;
    final String phone = config.supportWhatsapp.trim();
    if (phone.isEmpty || phone == _supportPhone) return;
    setState(() => _supportPhone = phone);
  }

  @override
  void didUpdateWidget(SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // الأب ممكن يبعت مستخدم محدّث والشاشة مفتوحة: من غير ده الهيدر بيفضل
    // على الاسم والصورة القديمين.
    if (oldWidget.me.id != widget.me.id) {
      _displayName = widget.me.displayName;
      _username = widget.me.username;
      _avatarPath = widget.me.avatarUrl;
      unawaited(_load());
      unawaited(_loadAvatar());
      return;
    }
    if (oldWidget.me.displayName != widget.me.displayName) {
      _displayName = widget.me.displayName;
    }
    if (oldWidget.me.username != widget.me.username) {
      _username = widget.me.username;
    }
    if (oldWidget.me.avatarUrl != widget.me.avatarUrl) {
      _avatarPath = widget.me.avatarUrl;
    }
  }

  Future<void> _load() async {
    try {
      final card = await widget.repository.profileCard(widget.me.id);
      if (card == null || !mounted) return;
      setState(() {
        _displayName = card.displayName;
        _username = card.username;
        _about = card.about;
      });
    } catch (_) {
      // Keep the last known profile if network is unavailable.
    }
  }

  /// مسار الصورة من المتجر (أحدث قيمة وصلت لحظيًا)، وإلا من السيرفر مرة
  /// واحدة. المتجر بيجمّع النداءات، فمفيش طلب زيادة لكل مكان بيعرض
  /// الصورة.
  Future<void> _loadAvatar() async {
    final uid = widget.me.id;
    String? path = AvatarStore.instance.userPath(uid);
    path ??= await AvatarStore.instance.resolveUser(uid);
    if (!mounted || path == null || path == _avatarPath) return;
    setState(() => _avatarPath = path);
  }

  bool _checkingUpdate = false;

  /// فحص عند الطلب: بيقرا السيرفر، ولو فيه نسخة أحدث بيفتح شاشة التحديث.
  ///
  /// لو الفحص نفسه فشل (نت أو سيرفر) لازم تظهر رسالة: قبل كده كان
  /// السبينر بيقف وبس، والمستخدم مش عارف إذا كان في تحديث ولا لأ.
  Future<void> _checkUpdate() async {
    setState(() => _checkingUpdate = true);
    try {
      // الشاشة دي مش جوّه بوابة التحديث دايمًا (الإعدادات بتتفتح من
      // مسارات كتير)، و«مش قادر أفحص من الشاشة دي» كانت بتخلي الزرار
      // يبان ميّت. الفحص مالوش علاقة بالبوابة: بنقرا الخدمة على طول،
      // والبوابة (لو موجودة) هي اللي بتفتح الشاشة بنفسها.
      final UpdateGateState? gate = UpdateGateScope.maybeOf(context);
      final UpdateCheck? result =
          gate != null ? await gate.check(force: true) : await UpdateService().check();
      if (!mounted) return;
      if (result == null) {
        _updateResult('الفحص ما رجعش نتيجة — جرّب تاني.');
        return;
      }
      final AppUpdate? update = result.update;
      if (update == null) {
        _updateResult('أنت على آخر نسخة.');
        return;
      }
      if (gate != null) {
        await gate.openSheet(update, blocking: result.blocking);
      } else {
        // من غير بوابة: نفس شاشة التحديث اللي بتفتح من قايمة المحادثات.
        await UpdateSheet.show(context, update: update, blocking: result.blocking);
      }
    } on SocketException catch (error) {
      debugPrint('update check: no network → $error');
      if (mounted) _updateResult('مفيش نت — التحديث محتاج اتصال.');
    } on TimeoutException catch (error) {
      debugPrint('update check: timeout → $error');
      if (mounted) _updateResult('خدمة التحديثات بطيئة — جرّب تاني.');
    } catch (error, stack) {
      // مش كل فشل سببه الشبكة: خطأ في شكل الرد أو كود HTTP مش 200 كان
      // بيطلع نفس رسالة «اتأكد من النت» والنت شغال تمام.
      debugPrint('update check failed: $error\n$stack');
      if (mounted) {
        _updateResult('تعذّر فحص التحديث (خطأ في الخدمة).');
      }
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  /// نتيجة الفحص بتظهر كسطر عائم مش لازق فوق صف «النسخة الحالية».
  void _updateResult(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(Space.u16),
          duration: AppTiming.base.resultHold,
        ),
      );
  }

  Future<void> _loadVersion() async {
    final label = await AppVersion.label();
    if (mounted && label != null) setState(() => _version = label);
  }

  Future<void> _signOut() async {
    final signOut = widget.onSignOut;
    if (signOut == null || _signingOut) return;
    // تأكيد قبل الخروج: نفس سؤال مسار البروفايل. قبل كده الضغطة كانت
    // بتطلع المستخدم على طول — وفي المسار الأساسي الصف كان مقفول أصلًا
    // لأن `onSignOut` مكان بيتمرر من `chat_list_screen`.
    if (widget.signOutAsksConfirmation) {
      final bool? sure = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تسجيل خروج'),
        content: const Text(
          'الرسايل هتفضل على حسابك في السيرفر. لما تدخل تاني هتلاقيها.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'خروج',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
      if (sure != true || !mounted) return;
    }
    setState(() => _signingOut = true);
    try {
      // قبل الخروج: التوكن بيتشال من السيرفر وهو لسه شغال. بعده النداء
      // بيرجع «مش داخل» والخطأ بيتاكل، فالصف يفضل في device_tokens
      // والجهاز يستقبل نص رسايل حساب خرج منه في الإشعار.
      //
      // **وفشل إلغاء التسجيل مايمنعش الخروج.** قبل كده كان `await` عريان
      // جوه نفس الـtry، فأي فشل فيه (بلجن مش جاهز، شبكة قطعت) بيروح للـcatch
      // و`signOut()` عمره ما بيتنفذ — المستخدم يدوس «تسجيل الخروج» ويطلع
      // على رسالة «الخروج مكملش» وهو لسه داخل.
      try {
        await _unregisterPush();
      } catch (_) {
        // التوكن هيتشال مع أول تسجيل للحساب الجديد على نفس الجهاز.
      }
      await signOut();
    } catch (_) {
      _toast('الخروج مكملش. جرّب تاني.');
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  /// خروج من كل الأجهزة — بيسأل الأول، وبيقول كام جهاز هيتطرد.
  Future<void> _signOutEverywhere() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    final count = await widget.auth.sessionCount();
    if (!mounted) return;
    setState(() => _signingOut = false);
    // count بيشمل الجهاز ده، فالتانيين = count - 1.
    final others = count == null ? null : (count - 1).clamp(0, 99);
    final scope = others == null
        ? 'هيتم خروجك من الجهاز ده ومن كل جهاز تاني داخل بنفس الحساب.'
        : 'هيتم خروجك من ${SettingsScreen.otherDevicesLabel(others)}.';
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('اخرج من كل الأجهزة'),
        content: Text(
          '$scope\n\n'
          'الرسايل محفوظة على حسابك، وهترجع تلاقيها لما تدخل تاني. '
          'أي جهاز تاني هيتقفل ومش هيقدر يفتح من غير كلمة السر.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(context,
              label: 'اخرج من الكل',
              onPressed: () => Navigator.of(dialogContext).pop(true)),
        ],
      ),
    );
    if (sure != true || !mounted) return;

    setState(() => _signingOut = true);
    try {
      // نفس الترتيب: «خروج من كل الأجهزة» بيموت الجلسة على طول، فالتوكن
      // بيتشال الأول وإلا كل الأجهزة دي تفضل مسجلة.
      await _unregisterPush();
      await widget.auth.signOutEverywhere();
    } catch (e) {
      _toast(AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  /// بيلغي توكن الإشعارات للجهاز ده. الفشل ما يمنعش الخروج.
  Future<void> _unregisterPush() async {
    try {
      await PushService.instance.unregister(widget.repository);
    } catch (_) {
      // نت أو صلاحيات: الخروج أهم، والتوكن هيتشال في أول دخول تاني.
    }
  }

  /// سنيك بار موحّد: عائم بنفس الهامش في كل الشاشة.
  ///
  /// رسايل الفشل (خروج مكملش / خطأ في الخروج من الكل) كانت بتطلع ملزوقة
  /// تحت الشاشة وبتغطي زر «تسجيل خروج» نفسه — نفس الحاجة اللي اتصلحت في
  /// سنيك بار فحص التحديث.
  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(Space.u16),
      ),
    );
  }

  /// نسخ رقم الدعم. على الويب `Clipboard.setData` ممكن يرمي (متصفح منع
  /// الـclipboard) — لازم رد للمستخدم بدل ما الضغطة تعدّي صامتة.
  Future<void> _copySupportPhone() async {
    try {
      await Clipboard.setData(ClipboardData(text: _supportPhone));
      _toast('اتنسخ رقم الدعم');
    } catch (_) {
      _toast('مش قادر أنسخ الرقم');
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(
      AppPageRoute<void>(builder: (_) => screen),
    );
    if (mounted) unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
        appBar: SettingsAppBar(
          'الإعدادات',
          divider: true,
          search: _searching
              ? AppHeaderSearch(
                  controller: _searchController,
                  onClose: _toggleSearch,
                  hintText: 'دوّر في الإعدادات',
                  onChanged: (String value) => setState(() => _query = value),
                )
              : null,
          headerActions: <AppHeaderAction>[
            if (!_searching)
              AppHeaderAction(
                icon: Icons.search_rounded,
                tooltip: 'بحث في الإعدادات',
                onPressed: _toggleSearch,
              ),
          ],
        ),
        body: DesktopSettingsBody(
            child: SettingsScrollFade(
                child: Scrollbar(
                    controller: _scroll,
                    thumbVisibility: true,
                    child: ListView(
                      controller: _scroll,
                      padding: EdgeInsets.only(bottom: Space.u24),
                      children: <Widget>[
                        if (!_searching) _buildHeader(context),
                        ..._sectionWidgets(context),
                        if (!_searching) _buildDeveloperCard(context),
                        // تذييل: الإصدار في النص، وزر الخروج في كارت لوحده بلون danger.
                        if (!_searching)
                          Padding(
                          padding: EdgeInsetsDirectional.only(
                            top: Space.u20,
                            bottom: Space.u12,
                          ),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                // نفس أيقونة التطبيق (نفس اللي على الشاشة
                                // الرئيسية)، مش العلامة المجرّدة.
                                const AppLogo(size: 56, asset: appIconAsset),
                                SizedBox(height: Space.u8),
                                // LRI/PDI حوالين الرقم بدل Directionality على السطر كله: كده
                                // الكلمة عربي والرقم بترتيبه اللاتيني من غير قلب.
                                Text(
                              _version == null
                                  ? ''
                                  : 'Kokly \u2066$_version\u2069',
                                  textAlign: TextAlign.center,
                                  // رقم النسخة سطر معلوماتي بيتقري، فبياخد textSecondary.
                                  style: context.typography.caption
                                      .copyWith(color: context.colors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (!_searching)
                          SettingsCard(children: _signOutTiles()),
                      ],
                    )))),
      ),
    );
  }

  /// هيدر الإعدادات زي واتساب (فريم ١٠٤): غلاف بنقشة ورق الحائط،
  /// وأفاتار دائري متداخل في حرفه السفلي، والاسم و@username على الخلفية
  /// العادية تحت الغلاف، وسهم يتوسّع.
  ///
  /// الغلاف والأفاتار مش في الـAPK (التصميم أحدث من البيلد اللي معانا)،
  /// فالمقاسين مقيسين من الفريم وموجودين في `SettingsHeaderMetrics`.
  Widget _buildHeader(BuildContext context) {
    // شاشة قصيرة (موبايل أفقي 568×320): الغلاف والأفاتار والاسم والنبذة
    // كانوا بياكلوا الشاشة كلها، فأول بند إعدادات ماكانش بيبان. هنا
    // الغلاف والأفاتار بيصغروا والنبذة بتتشال، عشان صفين إعدادات يبانوا.
    final bool tight = MediaQuery.sizeOf(context).height < 480;
    final double avatar = tight
        ? SettingsHeaderMetrics.avatarCompact
        : SettingsHeaderMetrics.avatar;
    final double cover = tight
        ? SettingsHeaderMetrics.coverHeightCompact
        : SettingsHeaderMetrics.coverHeight;
    final String? about = _about;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _openAccount,
        child: Column(
          children: <Widget>[
            // ارتفاع الغلاف + نص الأفاتار: الأفاتار بيتداخل في حد الغلاف
            // السفلي (زي واتساب)، وكان بيتحط بـ`bottom: -avatar/2` جوّه
            // `SizedBox(coverHeight)` — يعني نصه تحت حدود الأب. الرسم كان
            // بيبان (Clip.none) بس **الضغط** مش بيوصل له: `hitTest` بيرفض
            // أي نقطة بره مقاس الأب، فنص الأفاتار التحتاني (والشارة اللي
            // عليه) كانوا مش قابلين للضغط. الحل: الصندوق يبقى أطول بنص
            // الأفاتار و`bottom: 0` — نفس المكان بالبكسل بالظبط، بس كله
            // جوّه الحدود.
            SizedBox(
              height: cover + avatar / 2,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomCenter,
                children: <Widget>[
                  // الغلاف: نفس نقشة خلفية المحادثات، مش تدرّج.
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: cover,
                    child: const SettingsCoverBackdrop(),
                  ),
                  Positioned(
                    bottom: 0,
                    // الصورة ليها ضغطة لوحدها: الهيدر كله بيفتح «الحساب»
                    // (اسم/يوزرنيم/نبذة)، والصورة بتفتح البروفايل اللي
                    // فيه تغيير الصورة. قبل كده مكانش فيه أي مسار في
                    // التطبيق كله يوصل لتغيير الصورة: `ProfileScreen`
                    // كانت موجودة ومش بتتبني من أي مكان.
                    child: GestureDetector(
                      onTap: _openProfile,
                      behavior: HitTestBehavior.opaque,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: <Widget>[
                          Container(
                            width: avatar,
                            height: avatar,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: context.colors.surface,
                                width: SettingsHeaderMetrics.avatarBorder,
                              ),
                            ),
                            child: UserAvatar(
                              uid: widget.me.id,
                              name: _displayName,
                              path: _avatarPath,
                              radius: avatar / 2,
                            ),
                          ),
                          // شارة الكاميرا: بتقول إن الصورة قابلة للتغيير
                          // من غير ما تحتاج تجرب. ٢٤dp (افتراضي المكوّن)
                          // وفي ركن الصندوق — برّه الدايرة، مش فوق الصورة.
                          PositionedDirectional(
                            bottom: 0,
                            end: 0,
                            child: AvatarEditBadge(
                              onTap: _openProfile,
                              ringColor: context.colors.surface,
                              tooltip: 'تغيير الصورة',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: SettingsHeaderMetrics.nameGap),
            Text(
              _displayName,
              textAlign: TextAlign.center,
              style: context.typography.pageTitle.copyWith(
                color: context.colors.textPrimary,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: SettingsHeaderMetrics.usernameGap),
            Text(
              '@$_username',
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.center,
              style: context.typography.caption.copyWith(
                color: context.colors.textSecondary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (!tight && about != null && about.isNotEmpty) ...<Widget>[
              const SizedBox(height: SettingsHeaderMetrics.usernameGap),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: SettingsHeaderMetrics.aboutInset,
                ),
                child: Text(
                  about,
                  textAlign: TextAlign.center,
                  style: context.typography.subtitle.copyWith(
                    color: context.colors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            Icon(
              Icons.expand_more_rounded,
              size: SettingsHeaderMetrics.chevronSize,
              color: context.colors.textDisabled,
            ),
            const SizedBox(height: SettingsHeaderMetrics.bottomGap),
          ],
        ),
      ),
    );
  }



  /// بطاقة المطور: معتمدة من صاحب المشروع. خلفية وحد ذهبيين، ومحتوى
  /// ثابت (لقب ورقم) مش بيتغير مع الحساب.
  Widget _buildDeveloperCard(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: Space.u16,
        vertical: Space.u16,
      ),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: context.colors.accentGoldSubtle,
          borderRadius: BorderRadius.circular(Radii.r16),
          border: Border.all(
            color: context.colors.accentGoldBorder,
            width: Sizes.borderWidth,
          ),
        ),
        // زوايا L مرسومة بالكود (مفيش أصل صورة)، والرسّام ثابت فمفيش
        // إعادة رسم: RepaintBoundary + shouldRepaint => false.
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _CornerPainter(context.colors.accentGold),
            child: Padding(
              padding: const EdgeInsets.all(Space.u16),
              // Center صريح: المحتوى بيتوسّط أفقيًا في الكارت مهما كانت
              // قيود العرض اللي جاية من الأب (مش معتمد على tight width).
              child: Center(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      'حقوق التطوير والدعم',
                      style: context.typography.caption.copyWith(
                        color: context.colors.textSecondary,
                      ),
                    ),
                    SizedBox(height: context.spacing.xs),
                    // الأيقونات أيقونات Material مش حروف: الحروف ★/❄/✪ بتطلع
                    // مربع فاضي على أي خط مش فيه الرمز، والأيقونات موجودة في كل
                    // الأجهزة. Semantics بيدّي قارئ الشاشة اللقب بالرموز الأصلية.
                    Semantics(
                      label: '❄✪✦الإمبراطور✦✪❄',
                      excludeSemantics: true,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          // أيقونات Material مكتوبة صريحة (مش لستة IconData في
                          // وقت التشغيل) عشان tree-shaking بتاع الأيقونات في بناء
                          // الويب يشوفها ويضمّنها — غير كده بتطلع رموز غلط.
                          for (final IconData icon in _devIconsStart)
                            Padding(
                              padding:
                                  EdgeInsetsDirectional.only(end: Space.u2),
                              child: Icon(
                                icon,
                                size: Sizes.iconXs,
                                color: context.colors.accentGold,
                              ),
                            ),
                          Text(
                            'الإمبراطور',
                            style: context.typography.chatTitle.copyWith(
                              fontWeight: FontWeight.w700,
                              color: context.colors.accentGold,
                            ),
                          ),
                          for (final IconData icon in _devIconsEnd)
                            Padding(
                              padding:
                                  EdgeInsetsDirectional.only(start: Space.u2),
                              child: Icon(
                                icon,
                                size: Sizes.iconXs,
                                color: context.colors.accentGold,
                              ),
                            ),
                        ],
                      ),
                    ),
                    // الرقم بقى عنصر بيتلمس: ضغطة بتنسخه، وقارئ الشاشة
                    // بيعلن إنه زرار. قبل كده كان Text ميت من غير أي فعل.
                    // المسافة فوقه بتترسم معاه بس: من غير رقم مايفضلش فراغ.
                    if (_supportPhone.isNotEmpty) ...<Widget>[
                      SizedBox(height: context.spacing.xs),
                      Semantics(
                        button: true,
                        label: 'رقم الدعم — اضغط تنسخه',
                        excludeSemantics: true,
                        child: Material(
                          type: MaterialType.transparency,
                          child: InkWell(
                            onTap: _copySupportPhone,
                            borderRadius: BorderRadius.circular(Radii.r8),
                            child: Padding(
                              padding: EdgeInsetsDirectional.symmetric(
                                horizontal: Space.u8,
                                vertical: Space.u4,
                              ),
                              child: Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  _supportPhone,
                                  style: context.typography.subtitle.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: context.colors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }


  /// كل صفوف الإعدادات في مكان واحد: البحث بيفلترها، والبناء بيمشي عليها.
  /// الترتيب هو ترتيب الشاشة من فوق لتحت.
  /// صفوف الخروج: كانت مبنية في كارت برّه `_sections()`، فالبحث ماكانش
  /// شايفها خالص — المستخدم يكتب «تسجيل» أو «خروج» فيلاقي «مفيش إعداد
  /// بالاسم ده» والصفوف موجودة قدامه تحت.
  List<Widget> _signOutTiles() => <Widget>[
        SettingsTile(
            icon: Icons.logout_rounded,
            iconColor: context.colors.danger,
            titleColor: context.colors.danger,
            titleStyle:
                context.typography.button.copyWith(color: context.colors.danger),
            title: 'تسجيل الخروج',
            showChevron: false,
            onTap: _signingOut || widget.onSignOut == null ? null : _signOut),
        SettingsTile(
            icon: Icons.devices_other_outlined,
            title: 'اخرج من كل الأجهزة',
            subtitle: 'يقفل حسابك على الجهاز ده وعلى كل جهاز تاني',
            showChevron: false,
            onTap: _signingOut ? null : _signOutEverywhere),
      ];

  List<_SettingsSection> _sections() => <_SettingsSection>[
        _SettingsSection('الحساب والخصوصية', <Widget>[
          SettingsTile(
              icon: Icons.person_outline_rounded,
              title: 'الحساب',
              subtitle: 'الاسم والنبذة',
              onTap: _openAccount),
          SettingsTile(
              icon: Icons.lock_outline_rounded,
              title: 'الخصوصية',
              subtitle: 'الظهور وعلامات القراءة والمحظورون',
              onTap: () =>
                  _open(PrivacySettingsScreen(repository: widget.repository))),
        ]),
        // «الأمان» قسم مستقل زي واتساب أندرويد (ط-٥ في مرجع التصميم):
        // قفل التطبيق والأجهزة المرتبطة مش إعدادات حساب، دول حاجات بتحمي
        // الجهاز والدخول. التحقق بخطوتين مش هنا لأنه محتاج دعم على
        // السيرفر (PIN بيتفرض وقت الدخول) — مش مفتاح محلي.
        _SettingsSection('الأمان', <Widget>[
          SettingsTile(
              icon: Icons.fingerprint,
              title: 'قفل التطبيق',
              subtitle: 'رقم سري أو بصمة قبل ما يفتح',
              onTap: () =>
                  _open(const AppLockSettingsScreen())),
          SettingsTile(
              icon: Icons.devices_other_rounded,
              title: 'الأجهزة المرتبطة',
              subtitle: 'الأجهزة اللي حسابك مفتوح عليها',
              onTap: () => _open(LinkedDevicesScreen(
                  repository: widget.repository))),
        ]),
        _SettingsSection('الإشعارات والبيانات', <Widget>[
          SettingsTile(
              icon: Icons.notifications_none_rounded,
              title: 'الإشعارات',
              subtitle: 'النغمة والاهتزاز والمعاينة',
              onTap: () =>
                  _open(const NotificationsSettingsScreen())),
          SettingsTile(
              icon: Icons.call_outlined,
              title: 'المكالمات',
              subtitle: 'النغمة والاهتزاز والصلاحيات',
              onTap: () => _open(const CallSettingsScreen())),
          SettingsTile(
              icon: Icons.data_usage_rounded,
              title: 'البيانات والتخزين',
              subtitle: 'استهلاك الشبكة وحجم الكاش',
              onTap: () => _open(DataStorageScreen(
                  repository: widget.repository))),
        ]),
        _SettingsSection('الشكل والمحادثات', <Widget>[
          SettingsTile(
              icon: Icons.palette_outlined,
              title: 'المظهر',
              subtitle: ThemeModeService.label(
                  ThemeModeService.instance.mode.value),
              onTap: () => _open(const AppearanceScreen())),
          SettingsTile(
              icon: Icons.filter_list_rounded,
              title: 'القوائم',
              subtitle: 'شرائح قايمة المحادثات',
              onTap: () => _open(const ListsSettingsScreen())),
          SettingsTile(
              icon: Icons.chat_outlined,
              title: 'المحادثات',
              subtitle: 'السمة والخلفية وإعدادات الدردشة',
              onTap: () => _open(ChatsSettingsScreen(
                  repository: widget.repository))),
          SettingsTile(
              icon: Icons.keyboard_outlined,
              title: 'اختصارات لوحة المفاتيح',
              subtitle: 'الإجراءات السريعة',
              onTap: () => _open(const KeyboardShortcutsScreen())),
          SettingsTile(
              icon: Icons.tune_rounded,
              title: 'عناصر تحكم',
              subtitle: 'زرار الإرسال والاهتزاز وجودة الصوت',
              onTap: () => _open(const ControlsSettingsScreen())),
          SettingsTile(
              icon: Icons.accessibility_new_rounded,
              title: 'الوصول',
              subtitle: 'حجم النص وتقليل الحركة',
              onTap: () => _open(const AccessibilitySettingsScreen())),
        ]),
        _SettingsSection('المساعدة ومعلومات التطبيق', <Widget>[
          SettingsTile(
              icon: Icons.help_outline_rounded,
              title: 'المساعدة',
              subtitle: 'أسئلة شائعة والأذونات',
              onTap: () => _open(const HelpScreen())),
          // «اللغة» اتشالت من الإعدادات: التطبيق عربي بس، والصف كان
          // شكله إعداد (أيقونة + عنوان + شرح) من غير أي إجراء — الصف
          // الوحيد في الشاشة اللي مش بيعمل حاجة. صف إعداد مش إعداد
          // أسوأ من غيابه: المستخدم يدوس ومفيش رد.
          // صف البلاغات: بيظهر للمراجعين بس (الفحص جوه الصف نفسه).
          AdminReportsTile(chat: widget.repository),
          // لوحة تحكم المالك (v1) — نفس منطق صف البلاغات: بتظهر للإدارة بس.
          AdminConsoleTile(chat: widget.repository, me: widget.me),
          // الصف بيفتح «إعدادات تحديث التطبيق» زي واتساب، والفحص نفسه
          // بقى جوّاها — مش دوسة على الصف بتفحص من غير ما تقول.
          SettingsTile(
              icon: Icons.system_update_alt_rounded,
              title: 'تحديثات التطبيق',
              // LRI/PDI حوالين الرقم: من غيرهم الـbidi بيقلب
              // «0.3.139+166» لـ«166+0.3.139» في سياق عربي.
              subtitle:
                  'النسخة الحالية \u2066${_version ?? 'غير معروفة'}\u2069',
              onTap: () => _open(UpdateSettingsScreen(
                    version: _version,
                    onCheck: _checkUpdate,
                    checking: _checkingUpdate,
                  ))),
        ]),
        // الحساب التجاري (patch_173) في قسم مستقل في الآخر: من هنا صاحب
        // النشاط بيكتب بياناته، والكارت بيظهر لأي حد بيفتح محادثة معاه.
        // مش في أول القايمة عشان ما يزقّش صفوف «الأمان» (اختبارات الصفوف
        // بتوصلها بـensureVisible والترتيب بيفرق).
        _SettingsSection('الحساب التجاري', <Widget>[
          SettingsTile(
              icon: Icons.storefront_outlined,
              title: 'بيانات النشاط',
              subtitle: 'كارت النشاط في أول المحادثة',
              onTap: () => _open(BusinessProfileEditScreen(
                    repository: widget.repository,
                    userId: widget.me.id,
                    fallbackName: widget.me.displayName,
                  ))),
        ]),
        // قسم التشخيص **مش بيتضاف في release**: `kReleaseMode` ثابت وقت
        // الترجمة، والويدجت نفسه بيرجّع فاضي كحارس تاني. ترتيب الصفوف
        // القديمة ما اتغيّرش — القسم في الآخر.
        if (!kReleaseMode)
          _SettingsSection('تشخيص', <Widget>[const CacheDiagnosticsTile()]),
      ];

  /// الصفوف بعد فلترة البحث. القسم اللي مفيش فيه نتيجة بيتشال بعنوانه،
  /// ولو مفيش أي نتيجة بيظهر سطر «مفيش نتائج» بدل قايمة فاضية.
  List<Widget> _sectionWidgets(BuildContext context) {
    final query = _query.trim();
    final out = <Widget>[];
    for (final section in _sections()) {
      final rows = query.isEmpty
          ? section.rows
          : section.rows
              .where((Widget row) =>
                  row is SettingsTile &&
                  (ArText.matches(row.title, query) ||
                      ArText.matches(row.subtitle ?? '', query)))
              .toList();
      if (rows.isEmpty) continue;
      out.add(SettingsSectionLabel(section.label));
      out.add(SettingsCard(children: rows));
    }
    // صفوف الخروج جزء من البحث كمان (من غير عنوان قسم، عشان شكلها
    // مايتغيّرش عن الحالة العادية).
    if (query.isNotEmpty) {
      final signOut = filterSettingsRows(_signOutTiles(), query);
      if (signOut.isNotEmpty) out.add(SettingsCard(children: signOut));
    }
    if (out.isEmpty) out.add(_noResults(context, query));
    return out;
  }

  /// حالة «مفيش نتايج»: أيقونة + الكلمة اللي المستخدم كتبها + إيه يعمل.
  Widget _noResults(BuildContext context, String query) {
    return Padding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: Space.u24,
        vertical: Space.u40,
      ),
      child: Column(
        children: <Widget>[
          Icon(Icons.search_off_rounded,
              size: Sizes.iconXl, color: context.colors.textDisabled),
          SizedBox(height: Space.u12),
          Text(
            'مفيش إعداد بالاسم ده',
            textAlign: TextAlign.center,
            style: context.typography.listTitle
                .copyWith(color: context.colors.textPrimary),
          ),
          SizedBox(height: Space.u4),
          Text(
            'مفيش نتيجة لـ«$query». جرّب كلمة تانية أو اقفل البحث.',
            textAlign: TextAlign.center,
            style: context.typography.subtitle
                .copyWith(color: context.colors.textSecondary),
          ),
        ],
      ),
    );
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      _query = '';
      if (!_searching) _searchController.clear();
    });
  }

  /// البروفايل: تغيير الصورة (اختيار/كاميرا/قص/رفع) + الاسم واليوزرنيم
  /// والنبذة، كلهم في شاشة واحدة. الصورة بتتحدّث في الهيدر بعد الرجوع
  /// من غير ما تحتاج إعادة فتح الإعدادات.
  Future<void> _openProfile() async {
    await _open(ProfileScreen(
      repository: widget.repository,
      auth: widget.auth,
      me: widget.me,
    ));
    if (mounted) unawaited(_loadAvatar());
  }

  void _openAccount() => _open(AccountSettingsScreen(
        repository: widget.repository,
        auth: widget.auth,
        me: widget.me,
        initialName: _displayName,
      ));
}


/// مجموعة إعدادات: عنوان القسم + صفوفه. الفصل ده اللي بيخلّي البحث يفلتر
/// صفوف ويعرف يشيل القسم اللي مفيش فيه نتيجة.
class _SettingsSection {
  const _SettingsSection(this.label, this.rows);

  final String label;
  final List<Widget> rows;
}

// أفاتار الهيدر بقى `UserAvatar` زي البروفايل: صورة الحساب لو موجودة،
// ونفس أيقونة الشخص لو مفيش — مفيش حرف ولا دايرة مختلفة بين الشاشتين.

/// أيقونات لقب المطوّر. const عشان tree-shaking بتاع الأيقونات يشوفها.
const List<IconData> _devIconsStart = <IconData>[
  Icons.ac_unit_rounded,
  Icons.stars_rounded,
  Icons.auto_awesome,
];
const List<IconData> _devIconsEnd = <IconData>[
  Icons.auto_awesome,
  Icons.stars_rounded,
  Icons.ac_unit_rounded,
];

/// زوايا L على بطاقة المطور: ذراع 14، سمك 1.2، بلون accentGold.
///
/// مرسومة بالكود مش أصل صورة، والرسّام ثابت (`shouldRepaint` بيرجّع false)
/// فمفيش إعادة رسم مع كل فريم.
class _CornerPainter extends CustomPainter {
  const _CornerPainter(this.color);

  final Color color;

  /// طول ذراع الزاوية.
  static const double _arm = 14;

  /// سمك الخط.
  static const double _stroke =
      1.2; // design-lint: ok (سُمك زاوية L من مواصفة المطور)

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = _stroke
      ..style = PaintingStyle.stroke;
    // الزوايا بتترسم جوّه الكارت مش على حافته: الإزاحة أكبر من استدارة
    // r16 (قوس الاستدارة عند r16 يقرب من 4.7px من الحرف)، فـ12 بتخلّي
    // القوس جوّه الحد بوضوح.
    final d = _stroke / 2 + Space.u12;
    final w = size.width - Space.u12;
    final h = size.height - Space.u12;
    // أربع زوايا، كل واحدة ذراعين.
    canvas.drawLine(Offset(d, d), Offset(d + _arm, d), paint);
    canvas.drawLine(Offset(d, d), Offset(d, d + _arm), paint);
    canvas.drawLine(Offset(w - d, d), Offset(w - d - _arm, d), paint);
    canvas.drawLine(Offset(w - d, d), Offset(w - d, d + _arm), paint);
    canvas.drawLine(Offset(d, h - d), Offset(d + _arm, h - d), paint);
    canvas.drawLine(Offset(d, h - d), Offset(d, h - d - _arm), paint);
    canvas.drawLine(Offset(w - d, h - d), Offset(w - d - _arm, h - d), paint);
    canvas.drawLine(Offset(w - d, h - d), Offset(w - d, h - d - _arm), paint);
  }

  @override
  bool shouldRepaint(covariant _CornerPainter oldDelegate) => false;
}

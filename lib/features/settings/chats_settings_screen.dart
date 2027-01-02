import 'package:flutter/material.dart';

import '../../core/settings/app_settings_store.dart';
import '../../data/app_settings.dart';
import '../../data/chat_repository.dart';
import '../../data/chat_wallpaper_store.dart';
import '../../data/theme_mode_service.dart';
import '../../design/app_design.dart';
import '../../design/app_motion.dart';
import '../../domain/models/chat_wallpaper.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../chat/chat_wallpaper_layer.dart';
import 'appearance_screen.dart';
import 'media_settings_screens.dart';
import 'settings_widgets.dart';

/// إعدادات المحادثات — نفس شجرة واتساب (قسم «عرض» + قسم «إعدادات الدردشة»).
///
/// الشاشة دي **قائمة** بس: كل صف بيفتح صفحته. قبل كده كانت بتعرض شبكة
/// الخلفيات وحجم الخط جوّاها، فالصفوف اللي واتساب بيسميها «السمة
/// الافتراضية للدردشة» و«حجم الخط» مكانت موجودة أصلًا.
///
/// كل صف هنا له إعداد حقيقي بيتحفظ وبيتطبّق:
/// - السمة → `ThemeModeService` (نفس اللي شاشة «المظهر» بتكتب فيه).
/// - السمة الافتراضية للدردشة → `ChatWallpaperStore` (الخلفية الافتراضية).
/// - حجم الخط → `AppSettings.textScale` (نفس اللي المحادثة بتقراه).
/// - جودة تحميل الوسائط → `AppSettings.imageOriginalQuality` و
///   `videoOriginalQuality` (اللي شيت الإرسال بيقراهم).
/// - التنزيل التلقائي للوسائط → `AutoDownloadSettings` (بوّابة التنزيل).
/// - تدقيق إملائي → `AppSettingsStore.spellCheck` (حقل الكتابة).
/// - استبدال نص برمز تعبيري → `AppSettingsStore.emojiReplacement`.
/// - مفتاح الإدخال للإرسال → `AppSettingsStore.enterSends`.
///
/// **اللي مش موجود عن قصد:** صف «جودة التنزيل التلقائي». واتساب بيقدر
/// ينزّل نسخة أقل جودة من نفس الميديا لأن السيرفر عنده نسخ بأحجام؛
/// عندنا ملف واحد لكل ميديا، فالصف كان هيبقى مفتاح بيدوّر ومابيعملش حاجة.
class ChatsSettingsScreen extends StatelessWidget {
  const ChatsSettingsScreen({super.key, required this.repository});

  final ChatRepository repository;

  /// نص قيمة «السمة» بنفس لفظ واتساب («المظهر الداكن» مش «داكن»).
  static String themeLabel(ThemeMode mode) => mode == ThemeMode.system
      ? 'حسب النظام'
      : 'المظهر الداكن'; // design-lint: ok (نص واجهة مطابق للأسطورة)

  @override
  Widget build(BuildContext context) {
    final AppSettingsStore store = AppSettingsStore.instance;
    return BlockSemantics(
      child: Scaffold(
        appBar: const SettingsAppBar('المحادثات', divider: true),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
            child: ListView(
              padding: const EdgeInsetsDirectional.only(bottom: Space.u24),
              children: <Widget>[
                const SettingsSectionLabel('عرض'),
                SettingsCard(
                  children: <Widget>[
                    ValueListenableBuilder<ThemeMode>(
                      valueListenable: ThemeModeService.instance.mode,
                      builder: (context, mode, _) => SettingsTile(
                        icon: Icons.palette_outlined,
                        title: 'السمة',
                        value: themeLabel(mode),
                        onTap: () => _push(context, const AppearanceScreen()),
                      ),
                    ),
                    SettingsTile(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: 'السمة الافتراضية للدردشة',
                      onTap: () => _push(
                        context,
                        ChatThemeDefaultsScreen(repository: repository),
                      ),
                    ),
                    ValueListenableBuilder<double>(
                      valueListenable: AppSettings.instance.textScale,
                      builder: (context, scale, _) => SettingsTile(
                        icon: Icons.format_size_rounded,
                        title: 'حجم الخط',
                        value: AppSettings.textScaleLabel(scale),
                        onTap: () =>
                            _push(context, const ChatFontSizeScreen()),
                      ),
                    ),
                  ],
                ),
                const SettingsSectionLabel('إعدادات الدردشة'),
                SettingsCard(
                  children: <Widget>[
                    SettingsTile(
                      icon: Icons.high_quality_outlined,
                      title: 'جودة تحميل الوسائط',
                      onTap: () =>
                          _push(context, const MediaUploadQualityScreen()),
                    ),
                    SettingsTile(
                      icon: Icons.download_outlined,
                      title: 'التنزيل التلقائي للوسائط',
                      // السطر ده مش تزيين: عبدالله بيشتكي من استهلاك النت،
                      // وده الإعداد اللي بيتحكم فيه. من غيره الصف بيبان
                      // زي أي إعداد تاني ومحدش يعرف إنه بيوفر باقة.
                      // (الافتراضي: الحالات على «مفيش شبكات»، الصور على
                      // الواي فاي بس — auto_download_settings.dart:12-16.)
                      subtitle: 'تختار لكل نوع ميديا الشبكات المسموحة — بيوفر نت',
                      onTap: () => _push(
                        context,
                        MediaAutoDownloadScreen(repository: repository),
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: store.spellCheck,
                      builder: (context, value, _) => SettingsSwitchTile(
                        icon: Icons.spellcheck_rounded,
                        title: 'تدقيق إملائي',
                        subtitle: 'تدقيق إملائي أثناء الكتابة',
                        value: value,
                        onChanged: store.setSpellCheck,
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: store.emojiReplacement,
                      builder: (context, value, _) => SettingsSwitchTile(
                        icon: Icons.emoji_emotions_outlined,
                        title: 'استبدال نص برمز تعبيري',
                        subtitle:
                            'سيحل الرمز التعبيري محل النص المحدد في أثناء الكتابة',
                        value: value,
                        onChanged: store.setEmojiReplacement,
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: store.enterSends,
                      builder: (context, value, _) => SettingsSwitchTile(
                        icon: Icons.keyboard_return_rounded,
                        title: 'مفتاح "الإدخال" للإرسال',
                        subtitle: 'يؤدي الضغط على مفتاح Enter إلى إرسال رسالتك',
                        value: value,
                        onChanged: store.setEnterSends,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(AppPageRoute<void>(builder: (_) => screen));
  }
}

/// «السمة الافتراضية للدردشة»: الخلفية الافتراضية للمحادثات اللي ملهاش
/// خلفية خاصة، وحجم الخط مش هنا (ليه صفحته).
class ChatThemeDefaultsScreen extends StatefulWidget {
  const ChatThemeDefaultsScreen({super.key, required this.repository});

  final ChatRepository repository;

  @override
  State<ChatThemeDefaultsScreen> createState() =>
      _ChatThemeDefaultsScreenState();
}

class _ChatThemeDefaultsScreenState extends State<ChatThemeDefaultsScreen> {
  late final ChatWallpaperStore _store =
      ChatWallpaperStore(repository: widget.repository);

  bool _busy = false;

  /// الخلفية الافتراضية المختارة حاليًا — بتتعرض عليها علامة الصح.
  ChatWallpaper _selected = const ChatWallpaper.inherit();

  @override
  void initState() {
    super.initState();
    _loadDefault();
  }

  /// بنقرا الخلفية الافتراضية المحفوظة عشان الشاشة تفتح على المختار.
  ///
  /// `get` بترجّع خلفية الشات لو موجودة وإلا الافتراضية، فبنمرّر معرّف شات
  /// فاضي مستحيل يكون موجود — كده بنوصل للافتراضية من غير ما نزوّد API في
  /// طبقة البيانات.
  Future<void> _loadDefault() async {
    final current = await _store.get('');
    if (!mounted) return;
    setState(() => _selected = current);
  }

  /// الباليت بيتبع وضع التطبيق: مجموعة فاتحة ومجموعة غامقة. قبل كده كانت
  /// مجموعة واحدة غامقة، فالمستخدم في الوضع الفاتح كان بيشوف مربعات سودا.
  List<ChatWallpaper> get _presets =>
      Theme.of(context).brightness == Brightness.dark
          ? appWallpaperPresetsDark
          : appWallpaperPresetsLight;

  bool _same(ChatWallpaper a, ChatWallpaper b) =>
      a.kind == b.kind && a.colorA == b.colorA && a.colorB == b.colorB;

  Future<void> _setDefault(ChatWallpaper wallpaper) async {
    final previous = _selected;
    setState(() {
      _busy = true;
      // العلامة تتحرك فورًا؛ لو الحفظ فشل بترجع مكانها.
      _selected = wallpaper;
    });
    try {
      await _store.setDefault(wallpaper);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('الخلفية الافتراضية اتغيرت')));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _selected = previous);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('الخلفية متحفظتش. جرّب تاني.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openPreview() {
    showAppSheet<void>(
      context: context,
      backgroundColor: context.colors.card,
      builder: (_) => _ChatPreviewSheet(wallpaper: _selected),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
        appBar: const SettingsAppBar('السمة الافتراضية للدردشة', divider: true),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
            child: ListView(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: Space.u16,
                vertical: Space.u12,
              ),
              children: <Widget>[
                const SettingsSectionLabel('خلفية المحادثات'),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: context.spacing.lg),
                  // شبكة ٣×٣ ثابتة على أي عرض: العرض الأقصى = ٣ سواتش +
                  // فاصلين، فمستحيل صف رابع ياخد سواتش زيادة، ومستحيل
                  // سواتش يقع لوحده. الداتا فيها ٩ بريستات بالظبط.
                  child: Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: 3 * // design-lint: ok (٣ أعمدة × عرض السواتش)
                                _swatchWidth +
                            2 * context.spacing.sm,
                      ),
                      child: Wrap(
                        spacing: context.spacing.sm,
                        runSpacing: context.spacing.sm,
                        children: <Widget>[
                          for (final preset in _presets)
                            _WallpaperSwatch(
                              wallpaper: preset,
                              selected: _same(preset, _selected),
                              onTap: _busy ? null : () => _setDefault(preset),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    context.spacing.xl,
                    context.spacing.md,
                    context.spacing.xl,
                    0,
                  ),
                  child: Text(
                    'الخلفية دي على الجهاز ده، وكل محادثة ليها خلفية خاصة.',
                    style: context.texts.bodySmall,
                  ),
                ),
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    context.spacing.lg,
                    context.spacing.md,
                    context.spacing.lg,
                    0,
                  ),
                  // المعاينة زرار: بتفتح معاينة محادثة بالخلفية المختارة.
                  child: Semantics(
                    button: true,
                    label: 'معاينة المحادثة بالخلفية المختارة',
                    child: InkWell(
                      onTap: _openPreview,
                      borderRadius: BorderRadius.circular(context.radii.lg),
                      child: Container(
                        padding: EdgeInsets.all(context.spacing.lg),
                        decoration: BoxDecoration(
                          color: context.colors.card,
                          borderRadius:
                              BorderRadius.circular(context.radii.lg),
                          border: Border.all(color: context.colors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Icon(
                                  Icons.visibility_outlined,
                                  size: Sizes.iconSm,
                                  color: context.colors.primary,
                                ),
                                SizedBox(width: context.spacing.xs),
                                Text('معاينة', style: context.texts.titleSmall),
                                const Spacer(),
                                Icon(
                                  Icons.chevron_left,
                                  textDirection: TextDirection.ltr,
                                  size: Sizes.iconLg,
                                  color: context.colors.textSecondary,
                                ),
                              ],
                            ),
                            SizedBox(height: context.spacing.sm),
                            _WallpaperPreview(
                              wallpaper: _selected,
                              scale: AppSettings.instance.textScale.value,
                              height:
                                  96, // design-lint: ok (ارتفاع معاينة مصغّرة)
                              bubbles: const <_PreviewLine>[
                                _PreviewLine('إزيك، أخبار الشغل إيه؟', true),
                                _PreviewLine('تمام — بنخلص ونتكلم', false),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// «حجم الخط»: حجم نص الرسايل في المحادثة، مع معاينة حقيقية.
class ChatFontSizeScreen extends StatelessWidget {
  const ChatFontSizeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
        appBar: const SettingsAppBar('حجم الخط', divider: true),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
            child: ValueListenableBuilder<double>(
              valueListenable: AppSettings.instance.textScale,
              builder: (context, scale, _) => ListView(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: Space.u16,
                  vertical: Space.u12,
                ),
                children: <Widget>[
                  SettingsCard(
                    children: <Widget>[
                      for (final option in AppSettings.textScaleOptions)
                        SettingsRadioTile<double>(
                          value: option,
                          groupValue: scale,
                          title: AppSettings.textScaleLabel(option),
                          onSelected: (value) =>
                              AppSettings.instance.setTextScale(value),
                        ),
                    ],
                  ),
                  SizedBox(height: context.spacing.md),
                  Padding(
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: context.spacing.lg,
                    ),
                    child: _WallpaperPreview(
                      wallpaper: const ChatWallpaper.inherit(),
                      scale: scale,
                      height: 200, // design-lint: ok (ارتفاع معاينة الحجم)
                      bubbles: const <_PreviewLine>[
                        _PreviewLine('إزيك، أخبار الشغل إيه؟', true),
                        _PreviewLine('تمام — بنخلص ونتكلم', false),
                        _PreviewLine('خد وقتك، أنا موجود', true),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      context.spacing.xl,
                      context.spacing.md,
                      context.spacing.xl,
                      0,
                    ),
                    child: Text(
                      'الحجم بيخص المحادثات على الجهاز ده.',
                      style: context.texts.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// سطر في معاينة المحادثة.
class _PreviewLine {
  const _PreviewLine(this.text, this.incoming);

  final String text;
  final bool incoming;
}

/// معاينة محادثة فوق الخلفية المختارة وبحجم الخط المختار.
class _WallpaperPreview extends StatelessWidget {
  const _WallpaperPreview({
    required this.wallpaper,
    required this.scale,
    required this.height,
    required this.bubbles,
  });

  final ChatWallpaper wallpaper;
  final double scale;
  final double height;
  final List<_PreviewLine> bubbles;

  @override
  Widget build(BuildContext context) {
    final chat = AppChatColors.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(context.radii.md),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ChatWallpaperLayer(wallpaper: wallpaper),
            Padding(
              padding: EdgeInsets.all(context.spacing.sm),
              // سكرول مش بيتسكرول: بيدّي المحتوى ارتفاع غير محدود فمفيش
              // overflow لما حجم الخط يوصل لأكبر درجة، والزيادة بتتقص.
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final line in bubbles)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: context.spacing.xs,
                          left: line.incoming ? 0 : context.spacing.xxl,
                          right: line.incoming ? context.spacing.xxl : 0,
                        ),
                        child: Align(
                          alignment: line.incoming
                              ? AlignmentDirectional.centerStart
                              : AlignmentDirectional.centerEnd,
                          child: Container(
                            padding: EdgeInsetsDirectional.symmetric(
                              horizontal: context.spacing.sm,
                              vertical: context.spacing.xs,
                            ),
                            decoration: BoxDecoration(
                              color: line.incoming
                                  ? chat.incomingBubble
                                  : chat.outgoingBubble,
                              borderRadius: BorderRadius.circular(
                                context.radii.md,
                              ),
                            ),
                            child: Text(
                              line.text,
                              style: context.texts.bodyMedium?.copyWith(
                                color: line.incoming
                                    ? chat.incomingText
                                    : chat.outgoingText,
                                fontSize:
                                    (context.texts.bodyMedium?.fontSize ?? 14) *
                                        scale,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// شيت معاينة المحادثة: خلفية كاملة + محادثة قصيرة بحجم الخط المختار.
class _ChatPreviewSheet extends StatelessWidget {
  const _ChatPreviewSheet({required this.wallpaper});

  final ChatWallpaper wallpaper;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ValueListenableBuilder<double>(
        valueListenable: AppSettings.instance.textScale,
        builder: (context, scale, _) => Padding(
          padding: EdgeInsets.fromLTRB(
            context.spacing.lg,
            context.spacing.md,
            context.spacing.lg,
            context.spacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('معاينة المحادثة', style: context.texts.titleLarge),
              SizedBox(height: context.spacing.md),
              _WallpaperPreview(
                wallpaper: wallpaper,
                scale: scale,
                height: 260, // design-lint: ok (ارتفاع معاينة الشيت)
                bubbles: const <_PreviewLine>[
                  _PreviewLine('إزيك، أخبار الشغل إيه؟', true),
                  _PreviewLine('تمام — بنخلص الشغل ونتكلم', false),
                  _PreviewLine('خد وقتك، أنا موجود', true),
                ],
              ),
              SizedBox(height: context.spacing.md),
              Text(
                'المعاينة تقريبية — الشكل النهائي في المحادثة نفسها.',
                style: context.texts.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// مقاس السواتش الواحد. ٣ × العرض + الفواصل لازم يفضلوا أقل من عرض
/// الشاشة، فالـWrap بيلفّ بعد التالت على كل الأجهزة.
const double _swatchWidth = 64; // design-lint: ok (مقاس سواتش الخلفية)
const double _swatchHeight = 88; // design-lint: ok (مقاس سواتش الخلفية)

class _WallpaperSwatch extends StatelessWidget {
  const _WallpaperSwatch({
    required this.wallpaper,
    required this.selected,
    this.onTap,
  });

  final ChatWallpaper wallpaper;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(context.radii.md);
    return Semantics(
      button: true,
      selected: selected,
      label: wallpaperPresetLabel(wallpaper),
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Container(
          width: _swatchWidth,
          height: _swatchHeight,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: selected
                  ? context.colors.accentGoldBorder
                  : context.colors.border,
              width: selected ? Sizes.focusBorderWidth : Sizes.borderWidth,
            ),
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                // الخلفية الحقيقية زي ما بتظهر في المحادثة (بما فيها الرسم
                // والتدرّج)، مش مربع لون مسطح. من غير التعتيم: التعتيم ده
                // عشان قراية الفقاعات، وفي سواتش صغير بيحوّل كل الألوان رمادي.
                ChatWallpaperLayer(wallpaper: wallpaper.copyWith(dim: 0)),
                if (selected)
                  PositionedDirectional(
                    top: 0,
                    end: 0,
                    child: Container(
                      margin: EdgeInsets.all(Space.u4),
                      padding: EdgeInsets.all(Space.u2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: context.colors.accentGold,
                      ),
                      child: Icon(
                        Icons.check,
                        size: Sizes.iconXs,
                        color: context.colors.onAccentGold,
                        semanticLabel: 'مختارة',
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

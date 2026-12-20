import 'package:flutter/material.dart';

import '../../data/app_settings.dart';
import '../../data/chat_repository.dart';
import '../../data/chat_wallpaper_store.dart';
import '../../data/models/chat_wallpaper.dart';
import '../../theme/app_theme.dart';
import 'settings_widgets.dart';

/// Defaults for chats without a custom wallpaper, and chat text size.
class ChatsSettingsScreen extends StatefulWidget {
  const ChatsSettingsScreen({super.key, required this.repository});

  final ChatRepository repository;

  @override
  State<ChatsSettingsScreen> createState() => _ChatsSettingsScreenState();
}

class _ChatsSettingsScreenState extends State<ChatsSettingsScreen> {
  late final ChatWallpaperStore _store =
      ChatWallpaperStore(repository: widget.repository);

  bool _busy = false;

  /// ألوان جاهزة — نفس عيلة ألوان التطبيق.
  static const List<ChatWallpaper> _presets = <ChatWallpaper>[
    ChatWallpaper.inherit(),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#0B1012'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#123326'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#1D2732'),
    ChatWallpaper(
        kind: WallpaperKind.gradient, colorA: '#0B1012', colorB: '#164634'),
    ChatWallpaper(
        kind: WallpaperKind.gradient, colorA: '#101820', colorB: '#222D33'),
    ChatWallpaper(kind: WallpaperKind.doodle, colorA: '#0B0E11'),
    ChatWallpaper(kind: WallpaperKind.doodle, colorA: '#101820'),
  ];

  Future<void> _setDefault(ChatWallpaper wallpaper) async {
    setState(() => _busy = true);
    try {
      await _store.setDefault(wallpaper);
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('الخلفية الافتراضية اتغيرت')));
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('الخلفية متحفظتش. جرّب تاني.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SettingsAppBar('المحادثات'),
      body: ListView(
        padding: EdgeInsets.only(bottom: context.tokens.spacing.xxxl),
        children: <Widget>[
          const SettingsSectionLabel('خلفية المحادثات'),
          Padding(
            padding:
                EdgeInsets.symmetric(horizontal: context.tokens.spacing.lg),
            child: Wrap(
              spacing: context.tokens.spacing.sm,
              runSpacing: context.tokens.spacing.sm,
              children: <Widget>[
                for (final preset in _presets)
                  _WallpaperSwatch(
                    wallpaper: preset,
                    onTap: _busy ? null : () => _setDefault(preset),
                  ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              context.tokens.spacing.xl,
              context.tokens.spacing.md,
              context.tokens.spacing.xl,
              0,
            ),
            child: Text(
              'الخلفية دي على الجهاز ده، لكل شات ملُوش خلفية خاصة.',
              style: context.texts.bodySmall,
            ),
          ),
          const SettingsSectionLabel('حجم الخط'),
          ValueListenableBuilder<double>(
            valueListenable: AppSettings.instance.textScale,
            builder: (context, scale, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    context.tokens.spacing.lg,
                    context.tokens.spacing.md,
                    context.tokens.spacing.lg,
                    0,
                  ),
                  child: Container(
                    padding: EdgeInsets.all(context.tokens.spacing.lg),
                    decoration: BoxDecoration(
                      color: context.tokens.surfaceSubtle,
                      borderRadius:
                          BorderRadius.circular(context.tokens.radii.lg),
                      border: Border.all(color: context.tokens.border),
                    ),
                    child: Text(
                      'دي معاينة: إزيك، أخبار الشغل إيه؟',
                      style: context.texts.bodyLarge?.copyWith(
                        fontSize:
                            (context.texts.bodyLarge?.fontSize ?? 15) * scale,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SettingsSectionLabel('الوسائط'),
          ValueListenableBuilder<bool>(
            valueListenable: AppSettings.instance.videoOriginalQuality,
            builder: (context, original, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SettingsCard(
                  children: <Widget>[
                    SettingsSwitchTile(
                      icon: Icons.video_settings_outlined,
                      title: 'ابعت الفيديو بالجودة الأصلية',
                      subtitle: original
                          ? 'الفيديو بيترفع زي ما هو — استهلاك نت أكبر وتحميل أبطأ للطرف التاني.'
                          : 'الفيديو بيتضغط لـ720p قبل الرفع — نفس الوضوح على شاشة الموبايل بحجم أقل بكتير.',
                      value: original,
                      onChanged: (value) => AppSettings.instance
                          .setVideoOriginalQuality(value),
                    ),
                  ],
                ),
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    context.tokens.spacing.xl,
                    context.tokens.spacing.md,
                    context.tokens.spacing.xl,
                    0,
                  ),
                  child: Text(
                    'الضغط بيحصل على الجهاز قبل الرفع، وبشريط تقدم. لو الضغط فشل، الفيديو بيتبعت زي ما هو.',
                    style: context.texts.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// مربع لون خلفية.
class _WallpaperSwatch extends StatelessWidget {
  const _WallpaperSwatch({required this.wallpaper, this.onTap});

  final ChatWallpaper wallpaper;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorA = _parse(wallpaper.colorA) ?? context.tokens.surfaceSubtle;
    final colorB = _parse(wallpaper.colorB);
    final decoration = BoxDecoration(
      borderRadius: BorderRadius.circular(context.tokens.radii.md),
      border: Border.all(color: context.tokens.border),
      color: wallpaper.kind == WallpaperKind.gradient ? null : colorA,
      gradient: wallpaper.kind == WallpaperKind.gradient && colorB != null
          ? LinearGradient(colors: <Color>[colorA, colorB])
          : null,
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(context.tokens.radii.md),
      child: Container(
        width: 64,
        height: 88,
        decoration: decoration,
        child: Center(
          child: wallpaper.isInherit
              ? Icon(Icons.block, size: 20, color: context.tokens.textMuted)
              : wallpaper.kind == WallpaperKind.doodle
                  ? Icon(Icons.grain, size: 20, color: context.tokens.textMuted)
                  : null,
        ),
      ),
    );
  }

  static Color? _parse(String? value) {
    if (value == null || value.length != 7 || !value.startsWith('#'))
      return null;
    final parsed = int.tryParse(value.substring(1), radix: 16);
    if (parsed == null) return null;
    return Color(0xFF000000 | parsed);
  }
}

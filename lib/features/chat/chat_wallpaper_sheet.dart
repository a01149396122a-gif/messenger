import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/chat_wallpaper_store.dart';
import '../../data/models/chat_wallpaper.dart';
import '../../design/app_design.dart';
import '../../theme/app_theme.dart';

/// شيت اختيار خلفية المحادثة.
///
/// بترجّع الخلفية المختارة، أو null لو المستخدم قفل الشيت من غير تغيير.
class ChatWallpaperSheet extends StatefulWidget {
  const ChatWallpaperSheet({
    super.key,
    required this.initial,
    required this.store,
  });

  final ChatWallpaper initial;
  final ChatWallpaperStore store;

  @override
  State<ChatWallpaperSheet> createState() => _ChatWallpaperSheetState();
}

class _ChatWallpaperSheetState extends State<ChatWallpaperSheet> {
  late ChatWallpaper _value = widget.initial;
  bool _busy = false;

  /// ألوان الوضع الفاتح — اللوحة القديمة كانت كلها داكنة، فالمستخدم في
  /// الفاتح كان بيختار لون ويطلع خلفية سودا.
  static const List<ChatWallpaper> _lightPresets = <ChatWallpaper>[
    ChatWallpaper(kind: WallpaperKind.inherit),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#EFEAE2'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#E7F0EC'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#F3EDE4'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#EAF1F6'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#F6F1E7'),
    ChatWallpaper(kind: WallpaperKind.gradient, colorA: '#EFEAE2', colorB: '#DCE9E2'),
    ChatWallpaper(kind: WallpaperKind.gradient, colorA: '#EAF1F6', colorB: '#F6F1E7'),
    ChatWallpaper(kind: WallpaperKind.doodle, colorA: '#EFEAE2'),
    ChatWallpaper(kind: WallpaperKind.doodle, colorA: '#EAF1F6'),
  ];

  /// اللوحة اللي تظهر بتتبع وضع التطبيق: فاتحة في الفاتح، داكنة في الغامق.
  List<ChatWallpaper> get _activePresets =>
      Theme.of(context).brightness == Brightness.dark
          ? _presets
          : _lightPresets;

  static const List<ChatWallpaper> _presets = <ChatWallpaper>[
    ChatWallpaper(kind: WallpaperKind.inherit),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#0B0E11'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#101820'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#141018'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#0E1A14'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#1A1410'),
    ChatWallpaper(kind: WallpaperKind.gradient, colorA: '#0B0E11', colorB: '#072229'),
    ChatWallpaper(kind: WallpaperKind.gradient, colorA: '#101820', colorB: '#1A1410'),
    ChatWallpaper(kind: WallpaperKind.doodle, colorA: '#0B0E11'),
    ChatWallpaper(kind: WallpaperKind.doodle, colorA: '#101820'),
  ];

  Future<void> _pickImage() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: activeDesign.value.images.wallpaperMaxWidth.toDouble(),
        imageQuality: activeDesign.value.images.wallpaperQuality,
      );
      if (picked == null) return;
      final sha = await widget.store.saveCustomImage(File(picked.path));
      if (sha == null) {
        _toast('مش قادر أستخدم الصورة دي');
        return;
      }
      setState(() {
        _value = ChatWallpaper(
          kind: WallpaperKind.customLocal,
          sha256: sha,
          dim: _value.dim,
        );
      });
    } catch (_) {
      _toast('مش قادر أفتح المعرض');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          context.spacing.lg, context.spacing.md, context.spacing.lg, context.spacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('خلفية المحادثة', style: context.texts.titleLarge),
            SizedBox(height: context.spacing.md),
            SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _activePresets.length,
                separatorBuilder: (_, __) => SizedBox(width: context.spacing.md),
                itemBuilder: (context, index) {
                  final preset = _activePresets[index];
                  final selected = _same(preset, _value);
                  return GestureDetector(
                    onTap: () => setState(() => _value = preset.copyWith(dim: _value.dim)),
                    child: Container(
                      width: 68,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(context.radii.lg),
                        border: Border.all(
                          color: selected ? context.colors.primary : context.colors.border,
                          width: selected ? 2 : 1,
                        ),
                        color: context.colors.card,
                      ),
                      child: Center(
                        child: preset.kind == WallpaperKind.inherit
                            ? Icon(Icons.block, size: 20, color: context.colors.textSecondary)
                            : _PresetSwatch(preset: preset),
                      ),
                    ),
                  );
                },
              ),
            ),
            SizedBox(height: context.spacing.md),
            Row(
              children: <Widget>[
                Text('التعتيم', style: context.texts.labelMedium),
                Expanded(
                  child: Slider(
                    value: _value.dim.clamp(0.0, 0.85),
                    min: 0,
                    max: 0.85,
                    divisions: 17,
                    activeColor: context.colors.primary,
                    onChanged: (value) => setState(() => _value = _value.copyWith(dim: value)),
                  ),
                ),
              ],
            ),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _pickImage,
                    icon: const Icon(Icons.image_outlined, size: 18),
                    label: const Text('صورة من المعرض'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                      foregroundColor: context.colors.primary,
                    ),
                  ),
                ),
                SizedBox(width: context.spacing.md),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(_value),
                    child: const Text('تم'),
                  ),
                ),
              ],
            ),
            SizedBox(height: context.spacing.xs),
            Text(
              'الصورة بتفضل على جهازك ومش بتترفع. الاختيار بيتزامن مع حسابك.',
              style: context.texts.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  bool _same(ChatWallpaper a, ChatWallpaper b) {
    if (a.kind != b.kind) return false;
    if (a.kind == WallpaperKind.customLocal) return a.sha256 == b.sha256;
    return a.colorA == b.colorA && a.colorB == b.colorB;
  }
}

class _PresetSwatch extends StatelessWidget {
  const _PresetSwatch({required this.preset});

  final ChatWallpaper preset;

  @override
  Widget build(BuildContext context) {
    Color parse(String? hex, Color fallback) {
      if (hex == null) return fallback;
      final value = int.tryParse(hex.replaceAll('#', ''), radix: 16);
      if (value == null) return fallback;
      return Color(0xFF000000 | value); // design-lint: ok
    }

    final a = parse(preset.colorA, context.colors.surface);
    final b = parse(preset.colorB, context.colors.card);
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(context.radii.pill),
        gradient: preset.kind == WallpaperKind.gradient
            ? LinearGradient(colors: <Color>[a, b], begin: Alignment.topCenter, end: Alignment.bottomCenter)
            : null,
        color: preset.kind == WallpaperKind.gradient ? null : a,
      ),
      child: preset.kind == WallpaperKind.doodle
          ? Icon(Icons.grain, size: 16, color: context.colors.textDisabled)
          : null,
    );
  }
}

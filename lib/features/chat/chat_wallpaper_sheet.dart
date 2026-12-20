import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/chat_wallpaper_store.dart';
import '../../data/models/chat_wallpaper.dart';
import '../../theme/design_tokens.dart';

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
        maxWidth: 1600,
        imageQuality: 80,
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
        padding: const EdgeInsets.fromLTRB(
          Tokens.s16, Tokens.s12, Tokens.s16, Tokens.s16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('خلفية المحادثة', style: Tokens.screenTitle),
            const SizedBox(height: Tokens.s12),
            SizedBox(
              height: 92,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _presets.length,
                separatorBuilder: (_, __) => const SizedBox(width: Tokens.s10),
                itemBuilder: (context, index) {
                  final preset = _presets[index];
                  final selected = _same(preset, _value);
                  return GestureDetector(
                    onTap: () => setState(() => _value = preset.copyWith(dim: _value.dim)),
                    child: Container(
                      width: 68,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(Tokens.rCard),
                        border: Border.all(
                          color: selected ? Tokens.accentCyan : Tokens.borderSubtle,
                          width: selected ? 2 : 1,
                        ),
                        color: Tokens.surface2,
                      ),
                      child: Center(
                        child: preset.kind == WallpaperKind.inherit
                            ? const Icon(Icons.block, size: 20, color: Tokens.textSecondary)
                            : _PresetSwatch(preset: preset),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: Tokens.s12),
            Row(
              children: <Widget>[
                const Text('التعتيم', style: Tokens.label),
                Expanded(
                  child: Slider(
                    value: _value.dim.clamp(0.0, 0.85),
                    min: 0,
                    max: 0.85,
                    divisions: 17,
                    activeColor: Tokens.accentCyan,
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
                      foregroundColor: Tokens.accentCyan,
                    ),
                  ),
                ),
                const SizedBox(width: Tokens.s10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(_value),
                    child: const Text('تم'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Tokens.s4),
            const Text(
              'الصورة بتفضل على جهازك ومش بتترفع. الاختيار بيتزامن مع حسابك.',
              style: Tokens.caption,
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
      return Color(0xFF000000 | value);
    }

    final a = parse(preset.colorA, Tokens.canvas);
    final b = parse(preset.colorB, Tokens.surface1);
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Tokens.rPill),
        gradient: preset.kind == WallpaperKind.gradient
            ? LinearGradient(colors: <Color>[a, b], begin: Alignment.topCenter, end: Alignment.bottomCenter)
            : null,
        color: preset.kind == WallpaperKind.gradient ? null : a,
      ),
      child: preset.kind == WallpaperKind.doodle
          ? const Icon(Icons.grain, size: 16, color: Tokens.textMuted)
          : null,
    );
  }
}

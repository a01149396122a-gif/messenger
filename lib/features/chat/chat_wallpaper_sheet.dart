import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/chat_wallpaper_store.dart';
import '../../data/models/chat_wallpaper.dart';
import '../../design/app_design.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';

/// شيت اختيار خلفية المحادثة.
///
/// بترجّع الخلفية المختارة، أو null لو المستخدم قفل الشيت من غير تغيير.
///
/// الشكل: شيت كارت بحد ذهبي ومقبض، وشبكة ٣ أعمدة ببلاطة بارتفاع
/// [Sizes.wallpaperPreviewHeight]، والاختيار عليه إطار ذهبي وعلامة صح.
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

  /// نص خطأ بسيط تحت الشبكة بدل توست بيطير: المستخدم يشوف إيه اللي فشل
  /// وهو لسه واقف على نفس الشاشة.
  String? _error;

  /// اللوحة اللي تظهر بتتبع وضع التطبيق: فاتحة في الفاتح، داكنة في الغامق.
  List<ChatWallpaper> get _activePresets =>
      Theme.of(context).brightness == Brightness.dark
          ? appWallpaperPresetsDark
          : appWallpaperPresetsLight;

  Future<void> _pickImage() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: activeDesign.value.images.wallpaperMaxWidth.toDouble(),
        imageQuality: activeDesign.value.images.wallpaperQuality,
      );
      if (picked == null) return;
      final sha = await widget.store.saveCustomImage(File(picked.path));
      if (sha == null) {
        if (mounted) setState(() => _error = 'مش قادر أستخدم الصورة دي');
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
      if (mounted) setState(() => _error = 'مش قادر أفتح المعرض');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(Radii.r24),
        ),
        border: Border(
          top: BorderSide(
            color: colors.accentGoldBorder,
            width: context.sizes.borderWidth,
          ),
        ),
        boxShadow: context.shadows.floating,
      ),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Layout.maxWidthSheet),
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.only(
                start: Space.u20,
                end: Space.u20,
                top: Space.u16,
                bottom: Space.u16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const _SheetHandle(),
                  const SizedBox(height: Space.u12),
                  _title(context),
                  const SizedBox(height: Space.u12),
                  _grid(context),
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: Space.u8),
                    Text(
                      _error!,
                      style: context.typography.caption
                          .copyWith(color: colors.danger),
                    ),
                  ],
                  const SizedBox(height: Space.u12),
                  _dimRow(context),
                  const SizedBox(height: Space.u12),
                  _buttons(context),
                  const SizedBox(height: Space.u8),
                  Text(
                    'الصورة بتفضل على جهازك ومش بتترفع. الاختيار بيتزامن مع حسابك.',
                    style: context.typography.caption
                        .copyWith(color: colors.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _title(BuildContext context) {
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            'خلفية المحادثة',
            style: context.typography.dialogTitle
                .copyWith(color: context.colors.textPrimary),
          ),
        ),
        if (_busy)
          SizedBox(
            width: context.sizes.iconMd,
            height: context.sizes.iconMd,
            child: CircularProgressIndicator(
              strokeWidth: context.sizes.borderWidth,
              color: context.colors.accentGold,
            ),
          ),
      ],
    );
  }

  /// شبكة البلاطات: ٣ أعمدة، ارتفاع ثابت للبلاطة، والاختيار بإطار ذهبي
  /// وعلامة صح.
  Widget _grid(BuildContext context) {
    final presets = _activePresets;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: Space.u10,
        crossAxisSpacing: Space.u10,
        mainAxisExtent: Sizes.wallpaperPreviewHeight,
      ),
      itemCount: presets.length,
      itemBuilder: (context, index) {
        final preset = presets[index];
        return _WallpaperTile(
          preset: preset,
          selected: _same(preset, _value),
          onTap: () => setState(
            () => _value = preset.copyWith(dim: _value.dim),
          ),
        );
      },
    );
  }

  Widget _dimRow(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: <Widget>[
        Text(
          'التعتيم',
          style: context.typography.meta.copyWith(color: colors.textSecondary),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: colors.accentGold,
              inactiveTrackColor: colors.onMediaSoft,
              thumbColor: colors.accentGold,
              trackHeight: Sizes.progressBarHeight,
            ),
            child: Slider(
              value: _value.dim.clamp(0.0, 0.85),
              min: 0,
              max: 0.85,
              divisions: 17,
              onChanged: (value) =>
                  setState(() => _value = _value.copyWith(dim: value)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buttons(BuildContext context) {
    final colors = context.colors;
    final galleryButton = OutlinedButton.icon(
      onPressed: _busy ? null : _pickImage,
      icon: Icon(Icons.image_outlined, size: context.sizes.iconSm),
      label: const Text('صورة من المعرض'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(Space.u48),
        foregroundColor: colors.primary,
        side: BorderSide(
          color: colors.border,
          width: context.sizes.borderWidth,
        ),
      ),
    );
    final doneButton = FilledButton(
      onPressed: () => Navigator.of(context).pop(_value),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(Space.u48),
        backgroundColor: colors.accentGold,
        foregroundColor: colors.onAccentGold,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(context.radii.md),
        ),
      ),
      child: const Text('تم'),
    );
    // على شاشة ضيقة (١٦٦px مثلًا) الزرّين جنب بعض بيفيضوا: «صورة من
    // المعرض» لوحدها أوسع من نص العرض. تحت [Layout.maxWidthForm] بنكدّسهم.
    if (MediaQuery.sizeOf(context).width < Layout.maxWidthForm) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          galleryButton,
          const SizedBox(height: Space.u8),
          doneButton,
        ],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(child: galleryButton),
        const SizedBox(width: Space.u12),
        Expanded(child: doneButton),
      ],
    );
  }

  bool _same(ChatWallpaper a, ChatWallpaper b) {
    if (a.kind != b.kind) return false;
    if (a.kind == WallpaperKind.customLocal) return a.sha256 == b.sha256;
    return a.colorA == b.colorA && a.colorB == b.colorB;
  }
}

/// مقبض الشيت: ٤٠×٤ بلون الحدود.
class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: Sizes.sheetHandleWidth,
        height: Sizes.sheetHandleHeight,
        decoration: BoxDecoration(
          color: context.colors.border,
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
      ),
    );
  }
}

/// بلاطة خلفية واحدة: المعاينة جوه إطار، والاختيار عليه إطار ذهبي وعلامة.
class _WallpaperTile extends StatelessWidget {
  const _WallpaperTile({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final ChatWallpaper preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: wallpaperPresetLabel(preset),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(context.radii.md),
            border: Border.all(
              color: selected ? colors.accentGoldBorder : colors.border,
              width: selected
                  ? Sizes.focusBorderWidth
                  : context.sizes.borderWidth,
            ),
          ),
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.all(Space.u6),
                  child: Center(
                    child: preset.kind == WallpaperKind.inherit
                        ? Icon(
                            Icons.block,
                            size: context.sizes.iconMd,
                            color: colors.textSecondary,
                          )
                        : _PresetSwatch(preset: preset),
                  ),
                ),
              ),
              if (selected)
                PositionedDirectional(
                  top: Space.u6,
                  end: Space.u6,
                  child: Container(
                    width: Sizes.unreadBadgeMin,
                    height: Sizes.unreadBadgeMin,
                    decoration: BoxDecoration(
                      color: colors.accentGold,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: context.sizes.iconXs - Space.u2,
                      color: colors.onAccentGold,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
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
      return Color(0xFF000000 | value); // design-lint: ok (لون محسوب من قيمة المستخدم)
    }

    final a = parse(preset.colorA, context.colors.surface);
    final b = parse(preset.colorB, context.colors.card);
    return Container(
      width: Space.u40,
      height: Space.u40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(context.radii.pill),
        gradient: preset.kind == WallpaperKind.gradient
            ? LinearGradient(
                colors: <Color>[a, b],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              )
            : null,
        color: preset.kind == WallpaperKind.gradient ? null : a,
      ),
      child: preset.kind == WallpaperKind.doodle
          ? Icon(
              Icons.grain,
              size: context.sizes.iconXs,
              color: context.colors.textDisabled,
            )
          : null,
    );
  }
}

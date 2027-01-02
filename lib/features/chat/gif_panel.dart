import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/gif_service.dart';
import '../../theme/tokens.dart';
import '../../core/timeouts.dart';

/// تاب GIF جوه لوحة الإيموجي/الملصقات.
///
/// كل الشبكة بتتحمّل **أول ما التاب يتفتح** مش مع فتح اللوحة: اللوحة بتفتح
/// على الملصقات المحلية (صفر شبكة)، والـGIF طلب واحد بيبدأ بعد ما المستخدم
/// يختار التاب. ده شرط «متبطّأش فتح اللوحة».
///
/// النتيجة بترجع بالضغط على الـGIF نفسه: `Navigator.pop(GifItem)`، والشات
/// هو اللي بينزّل البايتات ويبعتها.
class GifPanel extends StatefulWidget {
  const GifPanel({super.key, this.service});

  /// للاختبارات: خدمة بمفتاح وعميل وهمي.
  final GifService? service;

  @override
  State<GifPanel> createState() => _GifPanelState();
}

class _GifPanelState extends State<GifPanel> {
  static const int _pageSize = 18;

  late final GifService _service = widget.service ?? GifService.instance;
  final TextEditingController _search = TextEditingController();
  final ScrollController _scroll = ScrollController();

  Timer? _debounce;
  String _query = '';
  List<GifItem> _items = const <GifItem>[];
  bool _loading = false;
  bool _firstLoad = true;
  bool _loadingMore = false;
  GifFailure? _failure;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    unawaited(_load(reset: true));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.removeListener(_maybeLoadMore);
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    // ٤٠٠ms: البحث بنداء شبكة لكل حرف كان بيبعت طلب لكل ضغطة ويرتّب
    // النتايج على كلمة ناقصة.
    _debounce = Timer(Timeouts.searchDebounce, () {
      if (!mounted) return;
      setState(() => _query = value);
      unawaited(_load(reset: true));
    });
  }

  void _maybeLoadMore() {
    if (!_scroll.hasClients || _loading || _loadingMore) return;
    if (_items.isEmpty) return;
    final position = _scroll.position;
    if (position.extentAfter > position.viewportDimension) return;
    if (!_service.hasMore(
      query: _query,
      offset: _items.length,
      limit: _pageSize,
    )) {
      return;
    }
    unawaited(_load(reset: false));
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _failure = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final List<GifItem> items = await _service.load(
        query: _query,
        offset: reset ? 0 : _items.length,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _items = reset ? items : <GifItem>[..._items, ...items];
        _loading = false;
        _loadingMore = false;
        _firstLoad = false;
        _failure = null;
      });
    } on GifException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _firstLoad = false;
        if (reset) {
          _items = const <GifItem>[];
          _failure = error.failure;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _firstLoad = false;
        if (reset) {
          _items = const <GifItem>[];
          _failure = GifFailure.server;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u12,
            Space.u4,
            Space.u12,
            Space.u8,
          ),
          child: TextField(
            key: const ValueKey<String>('gif_search_field'),
            controller: _search,
            onChanged: _onQueryChanged,
            textInputAction: TextInputAction.search,
            style: context.typography.meta.copyWith(
              color: context.colors.textPrimary,
            ),
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'ابحث في صور GIF',
              prefixIcon: Icon(Icons.search, size: Sizes.iconSm),
            ),
          ),
        ),
        Expanded(child: _body(context)),
      ],
    );
  }

  Widget _body(BuildContext context) {
    if (_firstLoad && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final GifFailure? failure = _failure;
    if (failure != null) return _failureView(context, failure);
    if (_items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Space.u16),
          child: Text(
            _query.trim().isEmpty
                ? 'مفيش GIF في الترندينج دلوقتي'
                : 'مفيش GIF بالاسم ده — جرّب كلمة تانية',
            textAlign: TextAlign.center,
            style: context.typography.meta.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ),
      );
    }
    return GridView.builder(
      key: const ValueKey<String>('gif_grid'),
      controller: _scroll,
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u12,
        0,
        Space.u12,
        Space.u12,
      ),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: Space.u6,
        crossAxisSpacing: Space.u6,
      ),
      itemCount: _items.length,
      itemBuilder: (BuildContext context, int index) {
        final GifItem gif = _items[index];
        return InkWell(
          key: ValueKey<String>('gif-tile-${gif.id}'),
          borderRadius: BorderRadius.circular(Radii.r8),
          onTap: () => Navigator.of(context).pop<GifItem>(gif),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.r8),
            child: Image.network(
              gif.previewUrl,
              fit: BoxFit.cover,
              // المصغّرة بتتحمّل على مراحل: بلاطة رمادية لحد ما توصل،
              // وفشل صورة واحدة ما بيكسرش الشبكة كلها.
              loadingBuilder: (
                BuildContext context,
                Widget child,
                ImageChunkEvent? progress,
              ) {
                if (progress == null) return child;
                return ColoredBox(color: context.colors.skeletonBase);
              },
              errorBuilder: (BuildContext context, Object error, StackTrace? _) =>
                  ColoredBox(
                color: context.colors.skeletonBase,
                child: Icon(
                  Icons.gif_box_outlined,
                  size: Sizes.iconSm,
                  color: context.colors.textDisabled,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _failureView(BuildContext context, GifFailure failure) {
    final (String title, String body) = switch (failure) {
      GifFailure.noKey => (
          'GIF مش مضبوط على السيرفر',
          'دالة gif-proxy محتاجة مفتاح Giphy في أسرار Supabase '
              '(GIPHY_API_KEY) وبعدها نشر للدالة.',
        ),
      GifFailure.offline => (
          'مفيش نت',
          'الـGIF محتاج إنترنت — اتأكد من الاتصال وجرّب تاني.',
        ),
      GifFailure.server => (
          'مش قادر أجيب الـGIF',
          'السيرفر رفض الطلب. جرّب تاني بعد شوية.',
        ),
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.u16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.gif_box_outlined,
                size: Sizes.iconXl, color: context.colors.textSecondary),
            const SizedBox(height: Space.u8),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.typography.meta.copyWith(
                color: context.colors.textPrimary,
              ),
            ),
            const SizedBox(height: Space.u4),
            Text(
              body,
              textAlign: TextAlign.center,
              style: context.typography.caption.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
            if (failure != GifFailure.noKey) ...<Widget>[
              const SizedBox(height: Space.u8),
              TextButton(
                onPressed: () => unawaited(_load(reset: true)),
                child: const Text('جرّب تاني'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

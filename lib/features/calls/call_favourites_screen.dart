import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors/app_failure.dart';

import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import '../settings/settings_widgets.dart';
import 'call_button.dart' show VoiceCall;
import 'favourites_store.dart';

/// المفضلة: قايمة جهات الاتصال اللي المستخدم نجّمها من سجل المكالمات.
///
/// المخزن محلي ([CallFavouritesStore]) — المستخدم هو اللي بيقرر مين مفضّل،
/// مش حساب تلقائي لأكتر رقم اتصلت بيه.
class CallFavouritesScreen extends StatefulWidget {
  const CallFavouritesScreen({super.key, this.store});

  final CallFavouritesStore? store;

  @override
  State<CallFavouritesScreen> createState() => _CallFavouritesScreenState();
}

class _CallFavouritesScreenState extends State<CallFavouritesScreen> {
  late final CallFavouritesStore _store =
      widget.store ?? CallFavouritesStore.instance;
  List<FavouriteCall>? _items;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  /// فشل تحميل المفضلة — قبل كده كان `_items` بيفضل null (سبينر للأبد)
  /// أو بيرجع فاضي فيبان «مفيش حد في المفضلة» وهو عنده ناس.
  AppFailure? _failure;

  Future<void> _load() async {
    final result = await guard(_store.load, stage: 'calls.favourites.load');
    if (!mounted) return;
    if (!result.ok) {
      setState(() => _failure = result.failure);
      return;
    }
    final list = result.value!;
    if (_failure != null) setState(() => _failure = null);
    // النجمة بقت صف-بصف (لكل مكالمة)، والقايمة دي لسه «جهات اتصال»:
    // بنعرض جهة واحدة لكل شخص بأحدث مكالمة منجّمة.
    final seen = <String>{};
    final unique = <FavouriteCall>[
      for (final favourite in list)
        if (seen.add(favourite.peerId)) favourite,
    ];
    setState(() => _items = unique);
  }

  Future<void> _remove(FavouriteCall favourite) async {
    await _store.removePeer(favourite.peerId);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: SettingsAppBar('المفضلة'),
      body: DesktopSettingsBody(
        child: _failure != null
            ? AppEmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'مش قادر أحمّل المفضلة',
                description: _failure!.message,
                actionLabel: AppFailure.retryLabel,
                onAction: () async {
                  setState(() => _failure = null);
                  unawaited(_load());
                },
                isError: true,
              )
            : items == null
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                    ? const AppEmptyState(
                    icon: Icons.star_outline_rounded,
                    title: 'مفيش حد في المفضلة',
                    description: 'نجّم أي مكالمة من سجل المكالمات وهتلاقيها هنا '
                        'عشان تتصل بيها بضغطة.',
                  )
                : ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (BuildContext context, int index) {
                      final favourite = items[index];
                      return ListTile(
                        leading: CircleAvatar(
                          radius: 20,
                          child: Text(
                            favourite.name.isEmpty
                                ? '?'
                                : favourite.name.characters.first,
                          ),
                        ),
                        title: Text(favourite.name),
                        trailing: IconButton(
                          tooltip: 'شيل من المفضلة',
                          icon: const Icon(Icons.star_rounded),
                          color: context.colors.accentGold,
                          onPressed: () => _remove(favourite),
                        ),
                        onTap: () => VoiceCall.launch(
                          context,
                          chatId: favourite.chatId,
                          peerId: favourite.peerId,
                          peerName: favourite.name,
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}

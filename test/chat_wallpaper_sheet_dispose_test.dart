import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_wallpaper_store.dart';
import 'package:messenger/domain/models/chat_wallpaper.dart';
import 'package:messenger/features/chat/chat_wallpaper_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

/// ستور بيوقف الحفظ على بوابة، عشان الاختبار يقفل الشيت وهو في النص.
class _GatedStore extends ChatWallpaperStore {
  final Completer<String?> gate = Completer<String?>();
  int saves = 0;

  @override
  Future<String?> saveCustomImage(File source) {
    saves++;
    return gate.future;
  }
}

void main() {
  testWidgets('قفل الشيت وانت بتحفظ ما بيرميش setState بعد ما اتعمل dispose',
      (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/image_picker'),
      (call) async => '/tmp/picked.jpg',
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/image_picker'),
        null,
      );
    });

    final store = _GatedStore();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: ChatWallpaperSheet(
          initial: const ChatWallpaper.inherit(),
          store: store,
        ),
      ),
    ));

    await tester.tap(find.text('صورة من المعرض'));
    for (var i = 0; i < 6 && store.saves == 0; i++) {
      await tester.pump();
    }
    expect(store.saves, 1, reason: 'الحفظ المفروض يكون بدأ');

    // المستخدم قفل الشيت والحفظ لسه شغال.
    await tester.pumpWidget(const SizedBox());
    store.gate.complete('sha-abc');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
  });
}

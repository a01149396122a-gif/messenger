import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_photo_avatar.dart';
import 'package:messenger/theme/app_theme.dart';

void main() {
  testWidgets('بدون صورة: أيقونة شخص على سطح الثيم (زي واتساب)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: Center(
            child: ChatPhotoAvatar(
              path: null,
              radius: 20,
              name: 'سارة',
              fallback: Icon(Icons.person),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    expect(avatar.backgroundColor, AppTokens.dark.surfaceSubtle);
    // مفيش حروف أولى ولا صورة — أيقونة شخص بس.
    expect(find.text('سا'), findsNothing);
    expect(find.byIcon(Icons.person), findsOneWidget);
    expect(avatar.backgroundImage, isNull);
  });

  testWidgets('صورة موجودة بتترسم بدل الأيقونة', (tester) async {
    final bytes = Uint8List.fromList(kTransparentImage);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Center(
            child: ChatPhotoAvatar(
              path: null,
              radius: 20,
              imageFile: null,
              fallback: const Icon(Icons.person),
            ),
          ),
        ),
      ),
    );
    ChatPhotoAvatar.debugImages = <String, ImageProvider<Object>>{
      '': MemoryImage(bytes),
    };
    addTearDown(() => ChatPhotoAvatar.debugImages = null);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: Center(
            child: ChatPhotoAvatar(
              path: null,
              radius: 20,
              fallback: Icon(Icons.person),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    expect(avatar.backgroundImage, isA<MemoryImage>());
  });
}

/// أصغر PNG شفاف صالح للفك.
const List<int> kTransparentImage = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

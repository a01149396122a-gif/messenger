import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status_reply.dart';
import 'package:messenger/features/chat/chat_text_bubble.dart';

/// العيب: `metadata.status_reply` كان بيتكتب ومحدش بيقراه — فالرد على حالة
/// كان بيوصل نص عريان من غير أي إشارة إنه رد على حالة.
void main() {
  group('قراءة metadata.status_reply', () {
    test('رسالة رد على حالة: بتتقري بالكامل', () {
      final reply = StatusReply.fromMetadata(<String, dynamic>{
        'status_reply': <String, dynamic>{
          'status_id': 'st-1',
          'author_id': 'u-2',
          'snippet': 'كنت في المعادي النهاردة',
          'kind': 'text',
        },
      });
      expect(reply, isNotNull);
      expect(reply!.statusId, 'st-1');
      expect(reply.authorId, 'u-2');
      expect(reply.label, 'كنت في المعادي النهاردة');
    });

    test('رسالة عادية: مفيش رد على حالة', () {
      expect(StatusReply.fromMetadata(<String, dynamic>{'x': 1}), isNull);
      expect(StatusReply.fromMetadata(null), isNull);
      expect(StatusReply.fromMetadata('not-a-map'), isNull);
    });

    test('ميتاداتا ناقصة: مفيش رد (مش استثناء)', () {
      expect(
        StatusReply.fromMetadata(<String, dynamic>{
          'status_reply': <String, dynamic>{'snippet': 'بدون معرّف'},
        }),
        isNull,
      );
    });

    test('حالة ميديا من غير نص: الكارت بيقول «حالة»', () {
      final reply = StatusReply.fromMetadata(<String, dynamic>{
        'status_reply': <String, dynamic>{
          'status_id': 'st-2',
          'author_id': 'u-3',
          'kind': 'image',
        },
      });
      expect(reply!.label, 'حالة');
    });
  });

  testWidgets('الفقاعة بترسم الكارت فوق النص', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ChatReplyQuote(
          name: 'رد على حالة',
          text: 'كنت في المعادي النهاردة',
          mine: false,
          onTap: () {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('رد على حالة'), findsOneWidget);
    expect(find.text('كنت في المعادي النهاردة'), findsOneWidget);
  });
}

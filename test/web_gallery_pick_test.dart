import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// العيب اللي الملف ده بيحرسه (206، الويب): «المعرض» و«ملفات وصوت» كانوا
/// بيفتحوا المنتقي قبل الـreload، وبعد الـreload الضغط ما بيعملش أي حاجة —
/// مفيش input=file بيتعمل ومفيش رسالة خطأ.
///
/// السبب: كل مسار مرفقات بيمر على askForPermission، وهي بتبدأ بـstatus()
/// على قناة messenger/permissions الأصلية. على الويب (وفي الاختبار) القناة
/// دي مش موجودة والرد ما بيجيش، وstatus() كانت بتستنى من غير مهلة — فالتدفق
/// كله يقف صامت قبل ما المنتقي يتفتح. الحالة اللي بعد الـreload هي بالظبط
/// «الإذن اتسأل قبل كده»، فالحوار ما بيظهرش ويفضل المستخدم قاعد على شاشة
/// ميّتة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('الدوس على «المعرض» بيوصل للمنتقي حتى لو قراءة الإذن ما ردّتش',
      (WidgetTester tester) async {
    // الحالة اللي بعد الـreload: الإذن اتسأل قبل كده.
    SharedPreferences.setMockInitialValues(<String, Object>{
      'perm_asked_v1_photos': 1,
    });
    bool galleryOpened = false;
    MediaService.debugGalleryPicker = () async {
      galleryOpened = true;
      return null;
    };
    addTearDown(() => MediaService.debugGalleryPicker = null);

    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً')],
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext c, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(
        repository: repo,
        me: repo.me,
        chat: directChat(),
        // نفس القناة الحقيقية، بس بمهلة قصيرة عشان التست يخلص بسرعة.
        permissionService: PermissionService(
          gateway: const PlatformPermissionGateway(
            statusTimeout: Duration(milliseconds: 50),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tester.tap(find.byIcon(Icons.attach_file_rounded));
    await tester.pump(const Duration(milliseconds: 300));
    // تصحيح finder مش تصحيح عيب: شيت المرفقات بقى شبكة أيقونات من غير نص،
    // فبندوس على أيقونة المعرض نفسها (نفس تصحيح تست GIF).
    await tester.tap(find.byIcon(Icons.photo_library_rounded).first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(galleryOpened, isTrue,
        reason: 'المنتقي مااتفتحش: التدفق واقف على قراءة الإذن');
  });
}

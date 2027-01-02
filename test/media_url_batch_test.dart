import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_storage.dart';
import 'package:messenger/data/wall_clock.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// حارس تجميع طلبات اللينك الموقّع (`B2MediaStorage.readUrl`).
///
/// فتح محادثة فيها ٦ ميديا كان بيعمل ٦ نداءات `media-read-url`، وكل واحد
/// جوّاه ٤ رحلات قاعدة متتالية. النداء الواحد بقى بياخد مسارات متعددة.
/// التستات دي بتحقن النداء المجمّع والمسار الفردي، فمفيش شبكة هنا خالص.
void main() {
  late B2MediaStorage storage;
  late List<List<String>> batches;
  late List<String> singles;

  MediaUrl urlFor(String seed) => MediaUrl.signed(
        url: 'https://cdn.example/$seed',
        provider: 'b2',
        clock: const SystemClock(),
        lifetime: const Duration(minutes: 15),
      );

  setUp(() {
    storage = B2MediaStorage(
      client: SupabaseClient('http://127.0.0.1:1', 'test-key'),
    );
    batches = <List<String>>[];
    singles = <String>[];
  });

  test('طلبات في نفس اللحظة بتتجمع في نداء واحد، والمسار المكرر مرة واحدة',
      () async {
    storage.debugInvokeReadUrls = (List<String> paths) async {
      batches.add(paths);
      return <String, MediaUrl>{
        for (final String path in paths) path: urlFor(path),
      };
    };

    final Future<MediaUrl?> a = storage.readUrl('chat/c/u/a.jpg');
    final Future<MediaUrl?> b = storage.readUrl('chat/c/u/a.jpg');
    final Future<MediaUrl?> c = storage.readUrl('chat/c/u/b.jpg');
    final List<MediaUrl?> results =
        await Future.wait(<Future<MediaUrl?>>[a, b, c]);

    expect(batches, hasLength(1), reason: 'نداء مجمّع واحد مش تلاتة');
    expect(batches.single, hasLength(2), reason: 'المسار المكرر اتشال');
    expect(results[0]!.url, 'https://cdn.example/chat/c/u/a.jpg');
    expect(results[1]!.url, 'https://cdn.example/chat/c/u/a.jpg');
    expect(results[2]!.url, 'https://cdn.example/chat/c/u/b.jpg');
    expect(singles, isEmpty);
  });

  test('مسار فاشل في الدفعة لوحده بيروح للمسار الفردي، والباقي بيكمّل',
      () async {
    storage.debugInvokeReadUrls = (List<String> paths) async {
      batches.add(paths);
      return <String, MediaUrl>{'chat/c/u/ok.jpg': urlFor('ok')};
    };
    storage.debugReadUrlSingle = (String path) async {
      singles.add(path);
      return urlFor('single');
    };

    final List<MediaUrl?> results = await Future.wait(<Future<MediaUrl?>>[
      storage.readUrl('chat/c/u/ok.jpg'),
      storage.readUrl('chat/c/u/bad.jpg'),
    ]);

    expect(results[0]!.url, 'https://cdn.example/ok');
    expect(singles, <String>['chat/c/u/bad.jpg'],
        reason: 'المسار الفاشل بس هو اللي رجع للفردي');
    expect(results[1]!.url, 'https://cdn.example/single');
  });

  test('نداء الدفعة رجع فاضي (دالة قديمة منشورة) → كل المسارات للفردي',
      () async {
    storage.debugInvokeReadUrls = (List<String> paths) async {
      batches.add(paths);
      return const <String, MediaUrl>{};
    };
    storage.debugReadUrlSingle = (String path) async {
      singles.add(path);
      return urlFor(path);
    };

    final List<MediaUrl?> results = await Future.wait(<Future<MediaUrl?>>[
      storage.readUrl('chat/c/u/x.jpg'),
      storage.readUrl('chat/c/u/y.jpg'),
    ]);

    expect(singles.toSet(), <String>{'chat/c/u/x.jpg', 'chat/c/u/y.jpg'});
    expect(results[0]!.url, 'https://cdn.example/chat/c/u/x.jpg');
    expect(results[1]!.url, 'https://cdn.example/chat/c/u/y.jpg');
  });

  test('استثناء في الدفعة مابيسيبش فقاعة معلّقة', () async {
    storage.debugInvokeReadUrls = (List<String> paths) async {
      throw StateError('boom');
    };
    storage.debugReadUrlSingle = (String path) async => urlFor(path);

    final MediaUrl? result = await storage.readUrl('chat/c/u/z.jpg')
        .timeout(const Duration(seconds: 2));

    expect(result, isNotNull);
    expect(result!.url, 'https://cdn.example/chat/c/u/z.jpg');
  });

  test('ست ميديا في فتحة محادثة واحدة = نداء دفعة واحد، مش ستة', () async {
    // ده الفحص اللي بيمنع الغلط الصامت: لو التجميع باظ، الشكل بيفضل صح
    // والنداءات تبقى ستة — يعني نفس الزمن القديم وإحنا فاكرينه اتصلّح.
    final List<String> sixPaths = <String>[
      for (int i = 1; i <= 6; i++) 'chat/c/u/img$i.jpg',
    ];

    storage.debugInvokeReadUrls = (List<String> paths) async {
      batches.add(paths);
      return <String, MediaUrl>{
        for (final String path in paths) path: urlFor(path),
      };
    };
    storage.debugReadUrlSingle = (String path) async {
      singles.add(path);
      return urlFor(path);
    };

    final List<MediaUrl?> results = await Future.wait(
      sixPaths.map((String path) => storage.readUrl(path)),
    );

    expect(batches, hasLength(1), reason: 'ستة نداءات معناها التجميع مش شغال');
    expect(batches.single.toSet(), sixPaths.toSet());
    expect(singles, isEmpty, reason: 'مفيش مسار راح للنداء الفردي');
    expect(
      results.map((MediaUrl? media) => media!.url).toSet(),
      sixPaths.map((String path) => 'https://cdn.example/$path').toSet(),
    );
  });

  test('طلب لنفس المسار والدفعة لسه في السكة = نفس النداء، مش دفعة تانية',
      () async {
    // دوسة «حاول تاني» واحدة كانت بتطلّع ٤ طلبات لنفس الملف: الفقاعة
    // بتتبني من جديد فتبدأ تحميل، والدفعة اللي فاتت لسه مستنية الرد —
    // فبتتفتح دفعة تانية لنفس المسار.
    final Completer<Map<String, MediaUrl>> gate =
        Completer<Map<String, MediaUrl>>();
    storage.debugInvokeReadUrls = (List<String> paths) {
      batches.add(paths);
      return gate.future;
    };
    storage.debugReadUrlSingle = (String path) async {
      singles.add(path);
      return urlFor(path);
    };

    final Future<MediaUrl?> first = storage.readUrl('chat/c/u/a.jpg');
    // نافذة التجميع ٢٥ مللي: بنستنى الدفعة تتبعت وتعلّق على `gate`.
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final Future<MediaUrl?> second = storage.readUrl('chat/c/u/a.jpg');
    gate.complete(<String, MediaUrl>{'chat/c/u/a.jpg': urlFor('a')});

    expect((await first)!.url, 'https://cdn.example/a');
    expect((await second)!.url, 'https://cdn.example/a');
    expect(batches, hasLength(1), reason: 'نداء واحد لنفس الملف، مش اتنين');
    expect(singles, isEmpty);
  });

  test('جلسة ميتة في النداء المجمّع: مفيش سقوط للمسار الفردي', () async {
    // ٤٠١ بعد محاولة تجديد = الجلسة ميتة، وكل مسار في الدفعة هيرجع نفس
    // الـ401. السقوط للمسار الفردي كان بيضاعف الطلبات الفاشلة بدل ما
    // يقول للمستخدم إن جلسته خلصت.
    storage.debugInvokeReadUrlChunk = (List<String> paths) async {
      batches.add(paths);
      throw const MediaReadFailure('read_url_401_not_signed_in');
    };
    storage.debugReadUrlSingle = (String path) async {
      singles.add(path);
      return urlFor(path);
    };

    final Future<MediaUrl?> a = storage.readUrl('chat/c/u/a.jpg');
    final Future<MediaUrl?> b = storage.readUrl('chat/c/u/b.jpg');

    await expectLater(a, throwsA(isA<MediaReadFailure>()));
    await expectLater(b, throwsA(isA<MediaReadFailure>()));
    expect(batches, hasLength(1));
    expect(singles, isEmpty, reason: 'مفيش طلب فردي زيادة بعد ٤٠١');
  });

  test('فشل مجموعة متتالي لنفس المسار: طلب واحد مش اتنين', () async {
    // الدوسة الواحدة بتعمل تحميلين متتاليين (زرار التحميل جوّا الفقاعة +
    // `retryToken` من برّه). التاني بيبدأ بعد ما الأول خلص، فالتجميع
    // المتزامن مش بيمسكه — والفشل هنا فشل مجموعة (جلسة)، فإعادته في نفس
    // الثانية مش هتنجح.
    storage.debugInvokeReadUrlChunk = (List<String> paths) async {
      batches.add(paths);
      throw const MediaReadFailure('read_url_401_not_signed_in');
    };
    storage.debugReadUrlSingle = (String path) async {
      singles.add(path);
      return urlFor(path);
    };

    await expectLater(
      storage.readUrl('chat/c/u/a.jpg'),
      throwsA(isA<MediaReadFailure>()),
    );
    await expectLater(
      storage.readUrl('chat/c/u/a.jpg'),
      throwsA(isA<MediaReadFailure>()),
    );

    expect(batches, hasLength(1), reason: 'نداء واحد للدوسة الواحدة');
    expect(singles, isEmpty);
  });
}

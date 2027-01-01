import 'package:supabase_flutter/supabase_flutter.dart';

/// ملصق واحد.
///
/// المصدر الغالب هو السيرفر ([path] مسار جوه بكت الملصقات). الحزم
/// المستوردة من تطبيقات الملصقات محفوظة على الجهاز، وساعتها [localFilePath]
/// هو مسار الملف المحلي و[path] بيبقى هو هو (عشان تاب «الأخيرة» اللي
/// بيحفظ المسار بس يفضل شغال).
class StickerItem {
  const StickerItem({
    required this.id,
    required this.path,
    this.emojis = '',
    this.localFilePath,
    this.localPackKey,
    this.localPackName,
    this.position,
  });

  final String id;
  final String path;
  final String emojis;

  /// مسار ملف على الجهاز (حزمة مستوردة). null = ملصق من السيرفر أو مدمج.
  final String? localFilePath;

  /// مفتاح الحزمة المحلية اللي الملصق جاي منها.
  final String? localPackKey;

  /// اسم الحزمة المحلية — بيتستخدم كاسم للحزمة على السيرفر أول إرسال.
  final String? localPackName;

  /// موضع صف الملصق على السيرفر. null للحزم المحلية/الأخيرة أو بيانات قديمة.
  final int? position;

  /// هل ده ملف محلي (مش مسار على التخزين)؟
  ///
  /// المسار المحلي دايمًا مطلق (`/data/user/0/...`)، ومسار التخزين نسبي
  /// (`<uid>/<pack>/<file>`)، فالبادئة كفاية للتفريق.
  bool get isLocalFile => (localFilePath ?? path).startsWith('/');
}

/// موضع آمن للإضافة بعد أعلى position موجود، مش طول القائمة.
/// حذف عنصر من النص يترك فجوة؛ استخدام `length` كان يعيد استعمال موضع موجود.
int nextStickerPosition(List<StickerItem> stickers) {
  var highest = -1;
  for (var i = 0; i < stickers.length; i++) {
    final int current = stickers[i].position ?? i;
    if (current > highest) highest = current;
  }
  return highest + 1;
}

/// باكت ملصقات.
class StickerPack {
  const StickerPack({
    required this.id,
    required this.name,
    this.trayPath,
    this.ownerId,
    this.stickers = const <StickerItem>[],
  });

  final String id;
  final String name;
  final String? trayPath;

  /// صاحب الحزمة (`sticker_packs.owner_id`).
  ///
  /// الحزم المدمجة (الأصول) مالهاش صاحب، والقايمة اللي جاية من سيرفر
  /// أقدم من patch_140 ممكن ترجع null. الشيت بيعتبر null «مش معروف»
  /// وبيسيب الحزمة تظهر، والسيرفر هو اللي بيرفض في الآخر.
  final String? ownerId;

  final List<StickerItem> stickers;
}

/// إمكانيات تحرير الملصقات على السيرفر (patch_140).
///
/// الشيت بيقراها قبل ما يرسم بنود «إضافة إلى حزمة الملصقات» و«تعديل».
/// أي واحدة مش موجودة = بندها ما بيظهرش خالص: مفيش بند بيفتح على الفاضي.
class StickerCapabilities {
  const StickerCapabilities({
    required this.addToPack,
    required this.editSticker,
    this.reorderStickers = false,
    this.editAllPacks = false,
    this.known = true,
  });

  /// هل عرفنا القدرات فعلًا؟ `false` معناها «مش قادر أتحقق» (نت، أو
  /// الدالة مش موجودة) — مش «مش مسموح».
  ///
  /// قبل كده الاتنين كانوا بيرجعوا `none`، فالواجهة كانت **بتخفي** أزرار
  /// «ضيف لحزمة» و«عدّل» لما التحقق يفشل، والمستخدم يفتكر الميزة اتشالت
  /// من التطبيق. نفس الغلطة اللي اتعملت صح في `permission_service` (هناك
  /// بترجع null = «مش عارفين»).
  final bool known;

  /// الدالة `add_sticker_to_pack` موجودة على السيرفر.
  final bool addToPack;

  /// صلاحية تعديل `emojis`/`position` وسياستها موجودين.
  final bool editSticker;

  /// دالة `reorder_pack_stickers` موجودة (patch_141).
  ///
  /// افتراضي false: عميل جديد مع سيرفر عليه patch_140 بس مش هيعرض ترتيب.
  final bool reorderStickers;

  /// دالة `set_sticker_emojis` موجودة (patch_148): التعديل بيمشي على كل
  /// صفوف نفس الملف في حزم المستخدم، مش على صف الحزمة دي بس.
  final bool editAllPacks;

  /// الباتش مش مطبَّق (أو مفيش اتصال): مفيش بنود.
  static const StickerCapabilities none = StickerCapabilities(
    addToPack: false,
    editSticker: false,
  );

  /// «مش قادر أتحقق» — الأزرار بتظهر (الميزة مش متشالة)، والسيرفر بيقول
  /// رأيه لما المستخدم يدوس.
  static const StickerCapabilities unknown = StickerCapabilities(
    addToPack: false,
    editSticker: false,
    known: false,
  );
}

/// قراءة الباكتات المثبتة والملصقات من الجداول اللي patch_023 عملها.
///
/// الملصق نفسه ملف webp في مجلد الباكت على التخزين، والمسار هو الهوية —
/// مش اللينك الموقّع.
class StickerStore {
  StickerStore({SupabaseClient? client}) : _client = client;

  /// مش بنلمس Supabase.instance في الباني: الاختبارات بتبني الشاشة من غير
  /// تهيئة، واللمس هنا كان بيوقعها قبل أي شاشة.
  final SupabaseClient? _client;

  SupabaseClient? get _db {
    final injected = _client;
    if (injected != null) return injected;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// المستخدم الحالي، أو null لو مفيش جلسة.
  String? get currentUserId {
    try {
      return _db?.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// الباكتات المثبتة للمستخدم الحالي، وكل واحد معاه ملصقاته.
  ///
  /// الترتيب: اختيار المستخدم (`sort_order` من patch_124) الأول، وبعده
  /// الأحدث تثبيتًا.
  ///
  /// الحزم المحذوفة (`deleted_at` مش null، من patch_123) مش بتظهر هنا.
  /// الفلتر على عمود `sticker_packs.deleted_at` في الاستعلام نفسه، مش في
  /// سياسة RLS على `sticker_packs`: شاشة تفاصيل ملصق قديم لازم تلاقي اسم
  /// الحزمة وناشرها حتى لو المالك حذفها.
  Future<List<StickerPack>> installedPacks() async {
    final db = _db;
    // مستخدم من غير تسجيل دخول ما عندوش حزم سيرفر، وده غير فشل قراءة
    // لحساب متسجل دخوله.
    if (db == null || db.auth.currentUser == null) return <StickerPack>[];
    try {
      // ١) اللي أنا مركّبه، بترتيبي أنا. استعلام عادي على عمودين، من غير
      //    فلتر جوّه العلاقة — عشان ما نعتمدش على شكل خاص لفلتر الموارد
      //    المدمجة.
      final installedRows = await db
          .from('user_sticker_packs')
          .select('pack_id, sort_order')
          .order('sort_order', ascending: true)
          .order('installed_at', ascending: false);
      final orderedIds = <String>[
        for (final row in installedRows as List)
          if (row is Map && row['pack_id'] is String) row['pack_id'] as String,
      ];
      if (orderedIds.isEmpty) return <StickerPack>[];

      // ٢) الحزم نفسها، من غير المحذوف.
      final packRows = await db
          .from('sticker_packs')
          .select('id, name, tray_path, owner_id, deleted_at')
          .inFilter('id', orderedIds)
          .isFilter('deleted_at', null);
      final byId = <String, StickerPack>{};
      for (final row in packRows as List) {
        if (row is! Map) continue;
        final id = row['id'];
        if (id is! String) continue;
        // حزام أمان تاني لو السيرفر رجّع صف محذوف (نسخة أقدم مثلاً):
        // الحزمة ما تدخلش القايمة بأي حال.
        if (row['deleted_at'] != null) continue;
        byId[id] = StickerPack(
          id: id,
          name: (row['name'] as String?) ?? 'حزمة',
          trayPath: row['tray_path'] as String?,
          ownerId: row['owner_id'] as String?,
        );
      }

      // الترتيب بيتحدد بقايمة التركيب (sort_order) مش بترتيب رد السيرفر،
      // فالحزمة اللي مش موجودة أو الممسوحة بتتشال والترتيب بيفضل صح.
      final packs = <StickerPack>[
        for (final id in orderedIds)
          if (byId[id] != null) byId[id]!,
      ];
      if (packs.isEmpty) return packs;

      final ids = packs.map((p) => p.id).toList();
      final stickerRows = await db
          .from('stickers')
          .select('id, pack_id, path, emojis, position')
          .inFilter('pack_id', ids)
          .order('position');
      final byPack = <String, List<StickerItem>>{};
      for (final row in stickerRows as List) {
        if (row is! Map) continue;
        final packId = row['pack_id'] as String?;
        if (packId == null) continue;
        (byPack[packId] ??= <StickerItem>[]).add(StickerItem(
          id: row['id'] as String,
          path: (row['path'] as String?) ?? '',
          emojis: (row['emojis'] as String?) ?? '',
          position: (row['position'] as num?)?.toInt(),
        ));
      }
      return <StickerPack>[
        for (final pack in packs)
          StickerPack(
            id: pack.id,
            name: pack.name,
            trayPath: pack.trayPath,
            ownerId: pack.ownerId,
            stickers: byPack[pack.id] ?? const <StickerItem>[],
          ),
      ];
    } catch (_) {
      // عطل القراءة لازم يفضل مميز عن «مفيش حزم» عشان المحرر ما يعملش
      // حزمة جديدة واللوحة ما تخبيش حزم المستخدم.
      rethrow;
    }
  }

  /// حذف حزمة من عندي أنا.
  ///
  /// السيرفر (patch_123) بيمسح صف التركيب بتاعي، وبعدين بيعمل soft-delete
  /// على الحزمة لو أنا مالكها ومفيش حد تاني لسه مركّبها. ملفات التخزين مش
  /// بتتلمس: الملصقات اللي اتبعتت في رسايل بتقرا الملف من مساره، فحذفه
  /// بيكسرها.
  ///
  /// بيرمي لو العملية فشلت — الشيت بيعرض الخطأ ويسيب الحزمة مكانها.
  Future<void> removePack(String packId) async {
    final db = _db;
    if (db == null) throw StateError('not signed in');
    await db.rpc(
      'remove_user_sticker_pack',
      params: <String, dynamic>{'p_pack': packId},
    );
  }

  /// حذف ملصق واحد من حزمة.
  ///
  /// بيتمسح الصف من `stickers` بس (RLS بتمنع حذف ملصقات مش من عندي)،
  /// وملف التخزين بيفضل مكانه: الملصقات اللي اتبعتت في رسايل بتقرا الملف
  /// من مساره، فحذفه بيكسر الرسايل القديمة.
  ///
  /// بيرمي لو العملية فشلت — الشيت بيعرض الخطأ ويسيب الملصق مكانه.
  Future<void> deleteSticker(String stickerId) async {
    final db = _db;
    if (db == null) throw StateError('not signed in');
    await db.from('stickers').delete().eq('id', stickerId);
  }

  /// IDs الملصقات المفضلة، الأحدث إضافةً الأول.
  ///
  /// مفيش فلتر user_id هنا عن قصد: RLS على sticker_favorites بيرجّع صفوف
  /// المستخدم الحالي بس، فأي فلتر زيادة تكرار للي السياسة بتضمنه.
  Future<List<String>> favoriteStickerIds() async {
    final db = _db;
    if (db == null) return const <String>[];
    final rows = await db.from('sticker_favorites').select('sticker_id').order(
          'created_at',
          ascending: false,
        );
    return <String>[
      for (final row in rows as List)
        if (row is Map && row['sticker_id'] is String)
          row['sticker_id'] as String,
    ];
  }

  /// إضافة أو إزالة ملصق من المفضلة. بيرجّع الحالة الجديدة: true = بقى في
  /// المفضلة.
  ///
  /// الملصقات المدمجة (assets) مالهاش صف في public.stickers، فمينفعش تتحفظ
  /// في الجدول ده — الشيت مش بيعرض ليها نجمة أصلاً.
  Future<bool> toggleFavorite(
    String stickerId, {
    required bool isFavorite,
  }) async {
    final db = _db;
    if (db == null) throw StateError('مفيش اتصال بالسيرفر');
    final uid = db.auth.currentUser?.id;
    if (uid == null) throw StateError('محتاج تسجيل دخول الأول');

    if (isFavorite) {
      await db
          .from('sticker_favorites')
          .delete()
          .eq('user_id', uid)
          .eq('sticker_id', stickerId);
      return false;
    }

    // ignoreDuplicates: جهازين ضغطوا النجمة في نفس اللحظة، والتاني مالوش
    // لازمة يفشل بـ duplicate key — النتيجة المطلوبة اتحققت خلاص.
    await db.from('sticker_favorites').upsert(
      <String, dynamic>{'user_id': uid, 'sticker_id': stickerId},
      onConflict: 'user_id,sticker_id',
      ignoreDuplicates: true,
    );
    return true;
  }

  /// إمكانيات التحرير زي ما السيرفر نفسه شايفها (patch_140).
  ///
  /// ليه دالة على السيرفر مش استنتاج من نص الخطأ: البند اللي بيظهر وبيفشل
  /// أسوأ من بند مش موجود، والسؤال بيتسأل مرة واحدة قبل الرسم. أي فشل
  /// (الباتش مش مطبَّق، مفيش نت، مفيش تسجيل دخول) معناه «مفيش إمكانيات».
  Future<StickerCapabilities> stickerCapabilities() async {
    final db = _db;
    // مفيش عميل: «مش عارفين»، مش «مفيش إمكانيات».
    if (db == null) return StickerCapabilities.unknown;
    try {
      final res = await db.rpc('sticker_edit_capabilities');
      if (res is! Map) return StickerCapabilities.unknown;
      return StickerCapabilities(
        addToPack: res['add_to_pack'] == true,
        editSticker: res['edit_sticker'] == true,
        reorderStickers: res['reorder'] == true,
        editAllPacks: res['edit_all_packs'] == true,
      );
    } catch (_) {
      // فشل التحقق (نت/سيرفر) ≠ رفض. الواجهة بتعرض الأزرار وبتحاول،
      // والسيرفر هو اللي بيرفض لو مش مسموح.
      return StickerCapabilities.unknown;
    }
  }

  /// إضافة ملصق موجود لحزمة تانية: صف جديد بنفس المسار، من غير نسخ للملف.
  ///
  /// بيرجّع id الصف في الحزمة الهدف — وهو نفسه id الملصق لو كان موجود فيها
  /// خلاص (السيرفر بيرجّع الموجود بدل ما يكرّره).
  ///
  /// بيرمي لو العملية فشلت — الشيت بيعرض السبب ويسيب كل حاجة مكانها.
  /// الحزمة الهدف لازم تكون بتاعة المستخدم (الدالة بتتحقق).
  Future<String> addStickerToPack({
    required String stickerId,
    required String packId,
  }) async {
    final db = _db;
    if (db == null) throw StateError('مفيش اتصال بالسيرفر');
    final res = await db.rpc(
      'add_sticker_to_pack',
      params: <String, dynamic>{'p_sticker': stickerId, 'p_pack': packId},
    );
    if (res is String && res.isNotEmpty) return res;
    throw StateError('السيرفر رجّع رد مش متوقع');
  }

  /// تعديل إيموجي/وسوم ملصق. الصورة والمسار ما بيتغيّروش (الصلاحية على
  /// العمودين دول بس).
  ///
  /// بيرمي لو السيرفر رفض — الشيت بيعرض الخطأ ويسيب النص القديم.
  Future<void> updateStickerEmojis({
    required String stickerId,
    required String emojis,
  }) async {
    final db = _db;
    if (db == null) throw StateError('مفيش اتصال بالسيرفر');
    await db.from('stickers').update(<String, dynamic>{
      'emojis': emojis,
    }).eq('id', stickerId);
  }

  /// تعديل الإيموجي/الوسوم على كل صفوف نفس الملف في حزم المستخدم.
  ///
  /// الإيموجي صفة الملف مش صفة الصف: نفس الملصق ممكن يكون في كذا حزمة
  /// بصفوف مختلفة ونفس المسار، فالتحديث الصف-بصف كان بيسيب نسخة الحزمة
  /// التانية بنص قديم. بيرمي لو السيرفر رفض.
  Future<void> setStickerEmojisEverywhere({
    required String stickerId,
    required String emojis,
  }) async {
    final db = _db;
    if (db == null) throw StateError('مفيش اتصال بالسيرفر');
    await db.rpc(
      'set_sticker_emojis',
      params: <String, dynamic>{
        'p_sticker': stickerId,
        'p_emojis': emojis,
      },
    );
  }

  /// ترتيب ملصقات حزمة واحدة. الحزمة لازم تكون بتاعتي (الدالة بتتحقق)،
  /// والقايمة لازم تكون كل ملصقات الحزمة بترتيبها الجديد — السيرفر بيرفض
  /// أي id مش في الحزمة بدل ما يكتب ترتيب ناقص.
  ///
  /// بيرمي لو العملية فشلت — الشاشة بترجع الترتيب القديم.
  Future<void> reorderPackStickers({
    required String packId,
    required List<String> orderedStickerIds,
  }) async {
    final db = _db;
    if (db == null || orderedStickerIds.isEmpty) return;
    await db.rpc(
      'reorder_pack_stickers',
      params: <String, dynamic>{
        'p_pack': packId,
        'p_stickers': orderedStickerIds,
      },
    );
  }

  /// ترتيب حزم المستخدم. السيرفر بيرفض أي id مش بتاعه (الدالة بتحدّث صفوف
  /// المستخدم الحالي بس)، فمفيش حاجة نتحقق منها هنا.
  Future<void> reorderInstalledPacks(List<String> orderedPackIds) async {
    final db = _db;
    if (db == null || orderedPackIds.isEmpty) return;
    await db.rpc(
      'reorder_user_sticker_packs',
      params: <String, dynamic>{'p_packs': orderedPackIds},
    );
  }
}

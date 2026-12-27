package com.abdullah.messenger.stickers

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import java.io.File

/// ملصق واحد محفوظ على الجهاز (ملف WebP جوه مساحة التطبيق).
data class StoredSticker(
    val fileName: String,
    val absolutePath: String,
    val emojis: List<String>,
    val isAnimated: Boolean,
    val sortOrder: Int,
)

/// حزمة ملصقات محفوظة محليًا.
///
/// [packKey] = sha256(authority|externalPackId) عشان حزمتين من تطبيقين
/// مختلفين بنفس المعرّف (١ مثلًا) ما يدوسوش على بعض.
data class StoredStickerPack(
    val packKey: String,
    val sourceAuthority: String,
    val externalPackId: String,
    val name: String,
    val publisher: String,
    val trayIconPath: String,
    val imageDataVersion: String,
    val isAnimated: Boolean,
    val dirPath: String,
    val stickerCount: Int,
    val installedAtMs: Long,
    val stickers: List<StoredSticker> = emptyList(),
)

/// قاعدة بيانات الحزم المستوردة من تطبيقات الملصقات.
///
/// ملفات الـWebP نفسها على القرص تحت `filesDir/stickers/<packKey>/`،
/// والجداول هنا بتحفظ الفهرسة بس. عشان كده الحزمة بتفضل شغالة بعد ما
/// المستخدم يمسح تطبيق الملصقات اللي جابت منه، وبدون نت.
class RasayelStickerDb(context: Context) :
    SQLiteOpenHelper(context.applicationContext, DB_NAME, null, DB_VERSION) {

    override fun onConfigure(db: SQLiteDatabase) {
        super.onConfigure(db)
        // ON DELETE CASCADE مش بيشتغل غير لما يكون المفتاح ده مفعّل،
        // وSQLite بيقفله افتراضيًا في كل اتصال.
        db.setForeignKeyConstraintsEnabled(true)
        // لو الـPRAGMA فشل لأي سبب، قاعدة البيانات تفضل شغالة: مهلة
        // الانتظار تحسين أداء مش شرط لفتح القاعدة.
        runCatching { db.execSQL("PRAGMA busy_timeout=3000") }
    }

    init {
        // WAL من بره onConfigure: enableWriteAheadLogging() جوه onConfigure
        // بيترمي لو الاتصال اتفتح في نص معاملة.
        setWriteAheadLoggingEnabled(true)
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE sticker_packs (
                pack_key TEXT PRIMARY KEY,
                source_authority TEXT NOT NULL,
                external_pack_id TEXT NOT NULL,
                name TEXT NOT NULL,
                publisher TEXT NOT NULL,
                tray_icon_path TEXT NOT NULL,
                image_data_version TEXT NOT NULL,
                is_animated INTEGER NOT NULL DEFAULT 0,
                dir_path TEXT NOT NULL,
                installed_at_ms INTEGER NOT NULL,
                UNIQUE(source_authority, external_pack_id)
            )
            """.trimIndent()
        )
        db.execSQL(
            """
            CREATE TABLE stickers (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                pack_key TEXT NOT NULL,
                file_name TEXT NOT NULL,
                absolute_path TEXT NOT NULL,
                emojis_csv TEXT NOT NULL DEFAULT '',
                is_animated INTEGER NOT NULL DEFAULT 0,
                sort_order INTEGER NOT NULL,
                FOREIGN KEY(pack_key) REFERENCES sticker_packs(pack_key) ON DELETE CASCADE
            )
            """.trimIndent()
        )
        db.execSQL("CREATE INDEX idx_stickers_pack ON stickers(pack_key, sort_order)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        // تعديلات إضافية فقط لاحقًا. الحزم المستوردة مش بيانات المستخدم
        // الأساسية: لو احتاجنا تغيير شكل، الأسهل إعادة استيرادها.
    }

    @Synchronized
    fun findPackSummary(packKey: String): StoredStickerPack? {
        readableDatabase.rawQuery(
            """
            SELECT p.pack_key, p.source_authority, p.external_pack_id, p.name, p.publisher,
                   p.tray_icon_path, p.image_data_version, p.is_animated, p.dir_path, p.installed_at_ms,
                   (SELECT COUNT(*) FROM stickers s WHERE s.pack_key = p.pack_key) AS cnt
            FROM sticker_packs p WHERE p.pack_key = ?
            """.trimIndent(),
            arrayOf(packKey),
        ).use { c ->
            if (!c.moveToFirst()) return null
            return StoredStickerPack(
                packKey = c.getString(0),
                sourceAuthority = c.getString(1),
                externalPackId = c.getString(2),
                name = c.getString(3),
                publisher = c.getString(4),
                trayIconPath = c.getString(5),
                imageDataVersion = c.getString(6),
                isAnimated = c.getInt(7) == 1,
                dirPath = c.getString(8),
                installedAtMs = c.getLong(9),
                stickerCount = c.getInt(10),
            )
        }
    }

    @Synchronized
    fun upsertPack(pack: StoredStickerPack) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val packValues = ContentValues().apply {
                put("pack_key", pack.packKey)
                put("source_authority", pack.sourceAuthority)
                put("external_pack_id", pack.externalPackId)
                put("name", pack.name)
                put("publisher", pack.publisher)
                put("tray_icon_path", pack.trayIconPath)
                put("image_data_version", pack.imageDataVersion)
                put("is_animated", if (pack.isAnimated) 1 else 0)
                put("dir_path", pack.dirPath)
                put("installed_at_ms", pack.installedAtMs)
            }
            db.insertWithOnConflict("sticker_packs", null, packValues, SQLiteDatabase.CONFLICT_REPLACE)
            db.delete("stickers", "pack_key = ?", arrayOf(pack.packKey))

            pack.stickers.forEachIndexed { idx, s ->
                val sv = ContentValues().apply {
                    put("pack_key", pack.packKey)
                    put("file_name", s.fileName)
                    put("absolute_path", s.absolutePath)
                    put("emojis_csv", s.emojis.joinToString(","))
                    put("is_animated", if (s.isAnimated) 1 else 0)
                    put("sort_order", idx)
                }
                db.insertOrThrow("stickers", null, sv)
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    @Synchronized
    fun getAllPacks(): List<StoredStickerPack> {
        val list = mutableListOf<StoredStickerPack>()
        readableDatabase.rawQuery(
            """
            SELECT p.pack_key, p.source_authority, p.external_pack_id, p.name, p.publisher,
                   p.tray_icon_path, p.image_data_version, p.is_animated, p.dir_path, p.installed_at_ms,
                   (SELECT COUNT(*) FROM stickers s WHERE s.pack_key = p.pack_key) AS cnt
            FROM sticker_packs p ORDER BY p.installed_at_ms DESC
            """.trimIndent(),
            null,
        ).use { c ->
            while (c.moveToNext()) {
                list += StoredStickerPack(
                    packKey = c.getString(0),
                    sourceAuthority = c.getString(1),
                    externalPackId = c.getString(2),
                    name = c.getString(3),
                    publisher = c.getString(4),
                    trayIconPath = c.getString(5),
                    imageDataVersion = c.getString(6),
                    isAnimated = c.getInt(7) == 1,
                    dirPath = c.getString(8),
                    installedAtMs = c.getLong(9),
                    stickerCount = c.getInt(10),
                )
            }
        }
        return list
    }

    @Synchronized
    fun getPackWithStickers(packKey: String): StoredStickerPack? {
        val summary = findPackSummary(packKey) ?: return null
        val items = mutableListOf<StoredSticker>()
        readableDatabase.rawQuery(
            """
            SELECT file_name, absolute_path, emojis_csv, is_animated, sort_order
            FROM stickers WHERE pack_key = ? ORDER BY sort_order ASC
            """.trimIndent(),
            arrayOf(packKey),
        ).use { c ->
            while (c.moveToNext()) {
                val csv = c.getString(2)
                items += StoredSticker(
                    fileName = c.getString(0),
                    absolutePath = c.getString(1),
                    emojis = if (csv.isBlank()) emptyList() else csv.split(",").filter { it.isNotBlank() },
                    isAnimated = c.getInt(3) == 1,
                    sortOrder = c.getInt(4),
                )
            }
        }
        return summary.copy(stickers = items)
    }

    @Synchronized
    fun deletePack(packKey: String): Boolean {
        val dirPath = findPackSummary(packKey)?.dirPath
        val deleted = writableDatabase.delete("sticker_packs", "pack_key = ?", arrayOf(packKey)) > 0
        if (deleted && dirPath != null) {
            runCatching { File(dirPath).deleteRecursively() }
        }
        return deleted
    }

    companion object {
        const val DB_NAME = "rasayel_stickers.db"
        const val DB_VERSION = 1

        @Volatile
        private var instance: RasayelStickerDb? = null

        fun get(context: Context): RasayelStickerDb {
            return instance ?: synchronized(this) {
                instance ?: RasayelStickerDb(context.applicationContext).also { instance = it }
            }
        }
    }
}

package com.abdullah.messenger.notifications

import android.app.NotificationManager
import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.os.Build
import org.json.JSONArray
import java.util.UUID

/// نتيجة محاولة حجز مفتاح إشعار في السجل.
sealed class ClaimResult {
    /// المفتاح بقى ملكنا: [claimToken] هو اللي بيثبت مين اللي حجزه.
    data class Acquired(val claimToken: String) : ClaimResult()

    /// الرسالة دي اتعرضت خلاص — مفيش إشعار تاني.
    data object AlreadyPosted : ClaimResult()

    /// حد تاني حاجزها دلوقتي (الواجهة أو الـisolate الخلفي) ولسه بيعرض.
    data object InFlight : ClaimResult()
}

/// فعل واحد مستني في طابور الأفعال.
data class PendingActionRow(
    val id: String,
    val type: String,
    val chatId: String,
    val messageId: String?,
    val text: String,
    val payloadJson: String?,
    val createdAtMs: Long,
)

/// سجل الإشعارات + طابور الأفعال، على SQLite.
///
/// ليه SQLite مش التخزين اللي كان موجود:
///  * `NotifiedLog` في الدارت عايش في ذاكرة isolate واحد، والواجهة والـisolate
///    الخلفي بتاع FCM مابيشوفوش بعض.
///  * `SharedPreferences` ماعندهاش «حجز شرطي»: قراءة-تعديل-كتابة على ملف XML
///    كامل، والاتنين بيكتبوا فوق بعض.
///  * SQLite بـ`beginTransaction()` (قفل كتابة) بيدي حجز ذرّي بين الخيوط
///    والـisolates وبعد إعادة تشغيل العملية كمان.
class RasayelNotifDb private constructor(private val appContext: Context) :
    SQLiteOpenHelper(appContext, DB_NAME, null, DB_VERSION) {

    override fun onConfigure(db: SQLiteDatabase) {
        super.onConfigure(db)
        db.enableWriteAheadLogging()
        db.execSQL("PRAGMA busy_timeout=3000")
    }

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE notification_ledger (
                dedupe_key TEXT PRIMARY KEY,
                chat_id TEXT NOT NULL,
                message_id TEXT,
                backend TEXT NOT NULL,
                state TEXT NOT NULL,
                claim_token TEXT NOT NULL,
                claimed_at_ms INTEGER NOT NULL,
                posted_at_ms INTEGER,
                lease_expires_at_ms INTEGER NOT NULL
            )
            """.trimIndent(),
        )
        db.execSQL("CREATE INDEX idx_ledger_claimed_at ON notification_ledger(claimed_at_ms)")

        db.execSQL(
            """
            CREATE TABLE pending_actions (
                id TEXT PRIMARY KEY,
                type TEXT NOT NULL,
                chat_id TEXT NOT NULL,
                message_id TEXT,
                text TEXT NOT NULL DEFAULT '',
                payload_json TEXT,
                created_at_ms INTEGER NOT NULL
            )
            """.trimIndent(),
        )
        db.execSQL("CREATE INDEX idx_pending_created_at ON pending_actions(created_at_ms)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        // ترقيات إضافية بس: عمود جديد = ALTER TABLE ADD COLUMN، من غير
        // ما نمسح السجل (مسحه معناه إشعارات مكررة بعد التحديث).
    }

    override fun onOpen(db: SQLiteDatabase) {
        super.onOpen(db)
        migrateLegacyQueue(db)
    }

    /// بينقل طابور الأفعال القديم (اللي كان في SharedPreferences) لجدول
    /// SQLite مرة واحدة.
    ///
    /// من غير النقل ده، أي رد اتكتب من الإشعار قبل التحديث ولسه ما اتبعتش
    /// كان هيضيع مع أول إقلاع بعد التحديث.
    private fun migrateLegacyQueue(db: SQLiteDatabase) {
        val prefs = appContext.getSharedPreferences(LEGACY_QUEUE_PREFS, Context.MODE_PRIVATE)
        if (prefs.getBoolean(KEY_QUEUE_MIGRATED, false)) return
        val raw = prefs.getString(KEY_LEGACY_QUEUE, null)
        if (!raw.isNullOrEmpty()) {
            try {
                val list = JSONArray(raw)
                for (index in 0 until list.length()) {
                    val item = list.optJSONObject(index) ?: continue
                    val id = item.optString("actionId")
                    val type = item.optString("type")
                    val chatId = item.optString("chatId")
                    if (id.isEmpty() || type.isEmpty() || chatId.isEmpty()) continue
                    val values = ContentValues().apply {
                        put("id", id)
                        put("type", type)
                        put("chat_id", chatId)
                        put("message_id", null as String?)
                        put("text", item.optString("text"))
                        put("payload_json", null as String?)
                        put("created_at_ms", item.optLong("createdAtMs", System.currentTimeMillis()))
                    }
                    db.insertWithOnConflict(
                        "pending_actions",
                        null,
                        values,
                        SQLiteDatabase.CONFLICT_IGNORE,
                    )
                }
            } catch (_: Exception) {
                // طابور بايظ: مفيش حاجة نعملها، والقديم بيتشال تحت
            }
        }
        prefs.edit()
            .putBoolean(KEY_QUEUE_MIGRATED, true)
            .remove(KEY_LEGACY_QUEUE)
            .commit()
    }

    // ================= سجل الإشعارات =================

    @Synchronized
    fun claimNotification(
        dedupeKey: String,
        chatId: String,
        messageId: String?,
        backend: String,
        leaseMs: Long = DEFAULT_LEASE_MS,
    ): ClaimResult {
        val now = System.currentTimeMillis()
        val db = writableDatabase
        db.beginTransaction()
        try {
            db.rawQuery(
                "SELECT state, lease_expires_at_ms FROM notification_ledger WHERE dedupe_key = ?",
                arrayOf(dedupeKey),
            ).use { cur ->
                if (cur.moveToFirst()) {
                    val state = cur.getString(0)
                    val leaseEnd = cur.getLong(1)
                    if (state == STATE_POSTED) {
                        db.setTransactionSuccessful()
                        return ClaimResult.AlreadyPosted
                    }
                    if (state == STATE_CLAIMED && leaseEnd > now) {
                        db.setTransactionSuccessful()
                        return ClaimResult.InFlight
                    }
                    // حجز منتهي: العملية اتقتلت وهو في النص. بنبص على الدرج
                    // **قبل** ما نحجز تاني — لو الإشعار ظاهر خلاص، إعادة
                    // العرض معناها كارت مكرر.
                    if (isAlreadyVisibleInShade(chatId, messageId)) {
                        val promote = ContentValues().apply {
                            put("state", STATE_POSTED)
                            put("posted_at_ms", now)
                        }
                        db.update("notification_ledger", promote, "dedupe_key = ?", arrayOf(dedupeKey))
                        db.setTransactionSuccessful()
                        return ClaimResult.AlreadyPosted
                    }
                    val token = UUID.randomUUID().toString()
                    val reclaim = ContentValues().apply {
                        put("backend", backend)
                        put("state", STATE_CLAIMED)
                        put("claim_token", token)
                        put("claimed_at_ms", now)
                        put("lease_expires_at_ms", now + leaseMs)
                    }
                    db.update("notification_ledger", reclaim, "dedupe_key = ?", arrayOf(dedupeKey))
                    db.setTransactionSuccessful()
                    return ClaimResult.Acquired(token)
                }
            }

            // مفتاح جديد: بنبص على الدرج برضه، لأن المسار القديم (أو نسخة
            // أقدم من التطبيق) ممكن تكون عرضت الرسالة قبل ما السجل يتعمل.
            val token = UUID.randomUUID().toString()
            if (isAlreadyVisibleInShade(chatId, messageId)) {
                val values = ContentValues().apply {
                    put("dedupe_key", dedupeKey)
                    put("chat_id", chatId)
                    put("message_id", messageId)
                    put("backend", backend)
                    put("state", STATE_POSTED)
                    put("claim_token", token)
                    put("claimed_at_ms", now)
                    put("posted_at_ms", now)
                    put("lease_expires_at_ms", now)
                }
                db.insertWithOnConflict(
                    "notification_ledger",
                    null,
                    values,
                    SQLiteDatabase.CONFLICT_REPLACE,
                )
                db.setTransactionSuccessful()
                return ClaimResult.AlreadyPosted
            }

            val values = ContentValues().apply {
                put("dedupe_key", dedupeKey)
                put("chat_id", chatId)
                put("message_id", messageId)
                put("backend", backend)
                put("state", STATE_CLAIMED)
                put("claim_token", token)
                put("claimed_at_ms", now)
                put("lease_expires_at_ms", now + leaseMs)
            }
            db.insertOrThrow("notification_ledger", null, values)

            // تنظيف فرصة-فرصة (نسبة ١ من ٦٤): السجل مايكبرش للأبد.
            if ((now and 63L) == 0L) {
                db.delete(
                    "notification_ledger",
                    "claimed_at_ms < ?",
                    arrayOf((now - RETENTION_MS).toString()),
                )
            }
            db.setTransactionSuccessful()
            return ClaimResult.Acquired(token)
        } finally {
            db.endTransaction()
        }
    }

    @Synchronized
    fun markPosted(dedupeKey: String, claimToken: String): Boolean {
        val values = ContentValues().apply {
            put("state", STATE_POSTED)
            put("posted_at_ms", System.currentTimeMillis())
        }
        return writableDatabase.update(
            "notification_ledger",
            values,
            "dedupe_key = ? AND claim_token = ?",
            arrayOf(dedupeKey, claimToken),
        ) > 0
    }

    @Synchronized
    fun releaseClaim(dedupeKey: String, claimToken: String): Boolean {
        return writableDatabase.delete(
            "notification_ledger",
            "dedupe_key = ? AND claim_token = ? AND state = ?",
            arrayOf(dedupeKey, claimToken, STATE_CLAIMED),
        ) > 0
    }

    @Synchronized
    fun getState(dedupeKey: String): String? {
        readableDatabase.rawQuery(
            "SELECT state FROM notification_ledger WHERE dedupe_key = ?",
            arrayOf(dedupeKey),
        ).use { cur ->
            return if (cur.moveToFirst()) cur.getString(0) else null
        }
    }

    // ================= طابور الأفعال =================

    @Synchronized
    fun insertAction(
        id: String,
        type: String,
        chatId: String,
        messageId: String? = null,
        text: String = "",
        payloadJson: String? = null,
        createdAtMs: Long = System.currentTimeMillis(),
    ): String {
        val values = ContentValues().apply {
            put("id", id)
            put("type", type)
            put("chat_id", chatId)
            put("message_id", messageId)
            put("text", text)
            put("payload_json", payloadJson)
            put("created_at_ms", createdAtMs)
        }
        writableDatabase.insertWithOnConflict(
            "pending_actions",
            null,
            values,
            SQLiteDatabase.CONFLICT_IGNORE,
        )
        return id
    }

    @Synchronized
    fun enqueueAction(
        type: String,
        chatId: String,
        messageId: String? = null,
        text: String = "",
        payloadJson: String? = null,
        id: String = UUID.randomUUID().toString(),
    ): String = insertAction(id, type, chatId, messageId, text, payloadJson)

    @Synchronized
    fun peekActions(limit: Int = MAX_PENDING_ACTIONS): List<PendingActionRow> {
        val out = mutableListOf<PendingActionRow>()
        readableDatabase.rawQuery(
            "SELECT id, type, chat_id, message_id, text, payload_json, created_at_ms " +
                "FROM pending_actions ORDER BY created_at_ms ASC LIMIT ?",
            arrayOf(limit.toString()),
        ).use { cur ->
            while (cur.moveToNext()) {
                out += PendingActionRow(
                    id = cur.getString(0),
                    type = cur.getString(1),
                    chatId = cur.getString(2),
                    messageId = if (cur.isNull(3)) null else cur.getString(3),
                    text = if (cur.isNull(4)) "" else cur.getString(4),
                    payloadJson = if (cur.isNull(5)) null else cur.getString(5),
                    createdAtMs = cur.getLong(6),
                )
            }
        }
        return out
    }

    @Synchronized
    fun ackAction(id: String): Boolean {
        return writableDatabase.delete("pending_actions", "id = ?", arrayOf(id)) > 0
    }

    /// فيه إشعار بالرسالة دي ظاهر في الدرج دلوقتي؟
    ///
    /// `activeNotifications` بيرجّع اللي المستخدم شايفه فعلًا (ومش متاح قبل
    /// أندرويد ٦)، وهو أصدق مصدر لـ«اتعرضت ولا لأ» بعد ما العملية تتقتل في
    /// نص العرض.
    private fun isAlreadyVisibleInShade(chatId: String, messageId: String?): Boolean {
        if (messageId.isNullOrEmpty() || Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        val manager =
            appContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return try {
            manager.activeNotifications.any { sbn ->
                val extras = sbn.notification.extras
                extras.getString(EXTRA_CHAT_ID) == chatId &&
                    extras.getString(EXTRA_MESSAGE_ID) == messageId
            }
        } catch (_: Exception) {
            false
        }
    }

    companion object {
        const val DB_NAME = "rasayel_notif.db"
        const val DB_VERSION = 1
        const val STATE_CLAIMED = "CLAIMED"
        const val STATE_POSTED = "POSTED"
        const val DEFAULT_LEASE_MS = 15_000L
        const val RETENTION_MS = 14L * 24 * 60 * 60 * 1000

        /// مفتاح المحادثة في extras الإشعار — اللي بيتبص عليه في الدرج.
        const val EXTRA_CHAT_ID = "rasayel_chat_id"
        const val EXTRA_MESSAGE_ID = "rasayel_message_id"

        /// سقف الطابور: أفعال زيادة عن كده معناها حاجة عالقة، مش استخدام
        /// عادي. القديم بيتنفّذ الأول.
        const val MAX_PENDING_ACTIONS = 50

        /// نفس ملف التخزين اللي الطابور القديم كان بيتكتب فيه
        /// (`PREF_PENDING` في الجسر).
        private const val LEGACY_QUEUE_PREFS = "rasayel_pending_actions"
        private const val KEY_QUEUE_MIGRATED = "queue_migrated_v1"
        private const val KEY_LEGACY_QUEUE = "pending_list"

        @Volatile
        private var instance: RasayelNotifDb? = null

        fun get(context: Context): RasayelNotifDb {
            return instance ?: synchronized(this) {
                instance ?: RasayelNotifDb(context.applicationContext).also { instance = it }
            }
        }
    }
}

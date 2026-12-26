package com.abdullah.messenger.notifications

import android.content.Context

/// مكان واحد لراية «أنهي باك-إند بيعرض الإشعارات» + لقطة ترحيل القناة.
///
/// ليه في `SharedPreferences` الأصلية مش `shared_preferences` بتاعة الدارت:
/// الدارت بيخزّن قيمته في ذاكرة كل isolate، والواجهة والـisolate الخلفي بتاع
/// FCM عندهم ذاكرتين مختلفتين — قيمة واحدة بتتغيّر في واحدة منهم مش بتوصل
/// للتانية غير بإعادة تحميل. القراءة من هنا (عن طريق القناة) بتدّي نفس
/// القيمة الحيّة للاتنين، ومن غير ما نعيد بناء أي حاجة.
class NotificationFlagStore(context: Context) {

    private val prefs = context.applicationContext
        .getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    @Volatile
    private var cachedBackend: String? = null

    fun getBackend(): String {
        return cachedBackend ?: synchronized(this) {
            cachedBackend ?: (prefs.getString(KEY_BACKEND, BACKEND_LEGACY) ?: BACKEND_LEGACY)
                .also { cachedBackend = it }
        }
    }

    /// هل حد كتب الراية قبل كده؟ (اختيار مستخدم، أو رجوع تلقائي للمكتبة)
    ///
    /// الفرق بينها وبين `getBackend() == legacy` مهم: «لسه محدش اختار» مش
    /// نفس «اختار القديم». التحويل الأولي بيحصل في الحالة الأولى بس، وإلا
    /// كل فتحة للتطبيق كانت هترجّع جهاز اترجع للمكتبة للأصلي تاني.
    fun hasBackendChoice(): Boolean = prefs.contains(KEY_BACKEND)

    /// بيتنادى من تبديل الراية (إعدادات/رسالة تحكّم صامتة/شاشة تجريب).
    fun setBackend(backend: String): Boolean {
        val normalized = if (backend == BACKEND_NATIVE) BACKEND_NATIVE else BACKEND_LEGACY
        // commit مش apply: القيمة لازم تكون على القرص قبل ما نرد، عشان
        // الـisolate التاني (اللي بيقرا من القرص) يشوفها في نفس اللحظة.
        val ok = prefs.edit()
            .putString(KEY_BACKEND, normalized)
            .putLong(KEY_UPDATED_AT_MS, System.currentTimeMillis())
            .commit()
        if (ok) cachedBackend = normalized
        return ok
    }

    fun getMigratedDefaultChannel(): String? = prefs.getString(KEY_MIGRATED_CHANNEL, null)

    fun getMigratedMaxImportance(): Int = prefs.getInt(KEY_MIGRATED_MAX_IMP, Int.MAX_VALUE)

    fun isOsMutedFromMigration(): Boolean = prefs.getBoolean(KEY_OS_MUTED, false)

    fun isMigrationV2Done(): Boolean = prefs.getBoolean(KEY_MIGRATION_V2_DONE, false)

    fun isLegacyChannelV2Deleted(): Boolean = prefs.getBoolean(KEY_LEGACY_V2_DELETED, false)

    fun saveMigrationSnapshot(
        targetChannelId: String,
        maxImportance: Int,
        osMuted: Boolean,
        legacySoundUri: String?,
        legacyVibrate: Boolean,
    ): Boolean {
        return prefs.edit()
            .putString(KEY_MIGRATED_CHANNEL, targetChannelId)
            .putInt(KEY_MIGRATED_MAX_IMP, maxImportance)
            .putBoolean(KEY_OS_MUTED, osMuted)
            .putString(KEY_LEGACY_SOUND_URI, legacySoundUri)
            .putBoolean(KEY_LEGACY_VIBRATE, legacyVibrate)
            .putBoolean(KEY_MIGRATION_V2_DONE, true)
            .commit()
    }

    fun markLegacyChannelV2Deleted(): Boolean =
        prefs.edit().putBoolean(KEY_LEGACY_V2_DELETED, true).commit()

    companion object {
        const val PREFS_NAME = "rasayel_notif_flags"
        const val BACKEND_LEGACY = "legacy"
        const val BACKEND_NATIVE = "native"
        private const val KEY_BACKEND = "notif_backend"
        private const val KEY_UPDATED_AT_MS = "notif_backend_updated_at_ms"
        private const val KEY_MIGRATION_V2_DONE = "channel_migration_v2_done"
        private const val KEY_MIGRATED_CHANNEL = "migrated_default_channel"
        private const val KEY_MIGRATED_MAX_IMP = "migrated_max_importance"
        private const val KEY_OS_MUTED = "migrated_os_muted"
        private const val KEY_LEGACY_SOUND_URI = "legacy_v2_sound_uri"
        private const val KEY_LEGACY_VIBRATE = "legacy_v2_vibrate"
        private const val KEY_LEGACY_V2_DELETED = "legacy_v2_deleted"
    }
}

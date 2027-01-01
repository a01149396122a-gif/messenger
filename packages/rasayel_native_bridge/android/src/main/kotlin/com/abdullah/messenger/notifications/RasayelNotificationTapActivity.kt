package com.abdullah.messenger.notifications

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/** Private entry point for immutable notification content intents. */
class RasayelNotificationTapActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val key = RasayelNotificationBridge.EXTRA_CHAT_ID
        val chatId = intent.getStringExtra(key)
        val ownerKey = RasayelNotificationBridge.EXTRA_OWNER_ID
        val ownerId = intent.getStringExtra(ownerKey)
        intent.removeExtra(key)
        intent.removeExtra(ownerKey)
        try {
            if (savedInstanceState == null && !chatId.isNullOrEmpty() &&
                !ownerId.isNullOrEmpty()) {
                RasayelNotificationBridge.enqueuePendingAction(this, "open_chat", chatId, ownerId = ownerId)
                packageManager.getLaunchIntentForPackage(packageName)?.let { launch ->
                    launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                    startActivity(launch)
                }
            }
        } finally {
            finish()
        }
    }
}

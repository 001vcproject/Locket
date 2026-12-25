package ir.locket.locket

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.provider.Telephony
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.app.Notification
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import java.util.Calendar
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Background bank-SMS capture (step 5.2, R-028/R-043/R-047).
 *
 * The encrypted database key is unavailable while the app is locked
 * or killed, so the receiver encrypts each raw message with a
 * dedicated Android Keystore AES-256-GCM key (not auth-bound, so
 * background delivery works; separate from the PIN/biometric slots)
 * into an on-device inbox directory. Raw SMS text is never stored
 * in plaintext and never leaves the phone. After the next unlock
 * Dart drains the inbox through the method channel, parses, and
 * queues pending-review items; sender approval is step 5.3.
 */
object SmsInboxStore {
    private const val KEY_ALIAS = "locket_sms_inbox"
    private const val PREFS = "locket_sms"
    const val PREF_TRACKING = "tracking_enabled"
    const val PREF_SILENT = "silent_notifications"

    // Approved sender IDs Dart mirrors here (phase-5 audit): the
    // silent notification may only announce these senders, so a
    // personal SMS never poses as a bank message. Per-card
    // notification mutes are already folded into this list.
    const val PREF_NOTIFY_SENDERS = "notify_sender_ids"

    fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getEntry(KEY_ALIAS, null) as? KeyStore.SecretKeyEntry)?.let {
            return it.secretKey
        }
        val generator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore",
        )
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return generator.generateKey()
    }

    private fun dir(context: Context): File =
        File(context.filesDir, "sms_inbox").apply { mkdirs() }

    /** Encrypts one assembled message; envelope is iv.ciphertext. */
    fun store(context: Context, sender: String, body: String, receivedAt: Long) {
        val payload = JSONObject()
            .put("sender", sender)
            .put("body", body)
            .put("receivedAt", receivedAt)
            .toString()
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val sealed = cipher.doFinal(payload.toByteArray(Charsets.UTF_8))
        val envelope = Base64.encodeToString(cipher.iv, Base64.NO_WRAP) +
            "." + Base64.encodeToString(sealed, Base64.NO_WRAP)
        File(dir(context), "${UUID.randomUUID()}.enc").writeText(envelope)
    }

    /** Decrypts and deletes every inbox entry (oldest first). */
    fun drain(context: Context): List<Map<String, Any>> {
        val files = dir(context).listFiles()
            ?.filter { it.name.endsWith(".enc") }
            ?.sortedBy { it.lastModified() }
            ?: return emptyList()
        val result = mutableListOf<Map<String, Any>>()
        for (file in files) {
            try {
                val parts = file.readText().split(".")
                val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                cipher.init(
                    Cipher.DECRYPT_MODE, key(),
                    GCMParameterSpec(128, Base64.decode(parts[0], Base64.NO_WRAP)),
                )
                val clear = cipher.doFinal(Base64.decode(parts[1], Base64.NO_WRAP))
                val json = JSONObject(String(clear, Charsets.UTF_8))
                result.add(
                    mapOf(
                        "sender" to json.optString("sender"),
                        "body" to json.optString("body"),
                        "receivedAt" to json.optLong("receivedAt"),
                    ),
                )
                file.delete()
            } catch (_: Exception) {
                // Corrupt/foreign entry: drop it rather than retry
                // forever; catch-up scan (5.4) is the safety net.
                file.delete()
            }
        }
        return result
    }

    /**
     * One page of the device SMS inbox at/after [sinceMs], oldest
     * first, for the 3-month import (step 5.4, R-026). Needs
     * READ_SMS (requested only from the explanation page); without
     * it the query returns empty. Bodies are handed to Dart memory
     * for parsing and never stored here (R-047).
     */
    fun queryInbox(
        context: Context,
        sinceMs: Long,
        offset: Int,
        limit: Int,
    ): List<Map<String, Any>> {
        val uri = Telephony.Sms.Inbox.CONTENT_URI
        val projection = arrayOf(
            Telephony.Sms.ADDRESS,
            Telephony.Sms.BODY,
            Telephony.Sms.DATE,
        )
        val selection = "${Telephony.Sms.DATE} >= ?"
        val selectionArgs = arrayOf(sinceMs.toString())
        // R-083: the SMS provider (seen on MIUI) ignores the
        // Bundle QUERY_ARG_LIMIT/OFFSET paging arguments and
        // returns the whole window for every page, which made
        // the import recount the same messages (99,528 shown).
        // The classic sort-order LIMIT clause is honored by the
        // telephony provider, so page with that on every version.
        val safeLimit = limit.coerceIn(1, 500)
        val safeOffset = offset.coerceAtLeast(0)
        val cursor = try {
            context.contentResolver.query(
                uri, projection, selection, selectionArgs,
                "${Telephony.Sms.DATE} ASC, ${Telephony.Sms._ID} ASC " +
                    "LIMIT $safeLimit OFFSET $safeOffset",
            )
        } catch (_: SecurityException) {
            return emptyList()
        } ?: return emptyList()
        val result = mutableListOf<Map<String, Any>>()
        cursor.use {
            val addressAt = it.getColumnIndex(Telephony.Sms.ADDRESS)
            val bodyAt = it.getColumnIndex(Telephony.Sms.BODY)
            val dateAt = it.getColumnIndex(Telephony.Sms.DATE)
            while (it.moveToNext()) {
                val sender = if (addressAt >= 0) it.getString(addressAt) else null
                val body = if (bodyAt >= 0) it.getString(bodyAt) else null
                if (sender.isNullOrEmpty() || body.isNullOrEmpty()) continue
                result.add(
                    mapOf(
                        "sender" to sender,
                        "body" to body,
                        "receivedAt" to if (dateAt >= 0) it.getLong(dateAt) else 0L,
                    ),
                )
            }
        }
        return result
    }

    /** Count of inbox messages at/after [sinceMs] (R-083 progress). */
    fun countInbox(context: Context, sinceMs: Long): Int? {
        val cursor = try {
            context.contentResolver.query(
                Telephony.Sms.Inbox.CONTENT_URI,
                arrayOf(Telephony.Sms._ID),
                "${Telephony.Sms.DATE} >= ?",
                arrayOf(sinceMs.toString()),
                null,
            )
        } catch (_: SecurityException) {
            return null
        } ?: return null
        return cursor.use { it.count }
    }
}

class SmsReceiver : BroadcastReceiver() {
    // R-086: passive listener ONLY. Never abort the broadcast, never
    // result manipulation, no manifest priority, no default-SMS role: the
    // system messaging app must always receive every SMS. All work
    // runs off the broadcast thread via goAsync so a slow Keystore
    // or file write can never stall the ordered SMS broadcast.
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val pending = goAsync()
        val appContext = context.applicationContext
        Thread {
            try {
                handle(appContext, intent)
            } catch (_: Exception) {
                // Never crash or interfere with SMS delivery;
                // the catch-up inbox scan covers any gap.
            } finally {
                pending.finish()
            }
        }.start()
    }

    private fun handle(context: Context, intent: Intent) {
        val prefs = SmsInboxStore.prefs(context)
        if (!prefs.getBoolean(SmsInboxStore.PREF_TRACKING, false)) return

        // Assemble multipart segments per sender, in arrival order.
        val messages = Telephony.Sms.Intents.getMessagesFromIntent(intent)
            ?: return
        val bySender = LinkedHashMap<String, StringBuilder>()
        val stamps = HashMap<String, Long>()
        for (message in messages) {
            val sender = message.originatingAddress ?: continue
            val part = message.messageBody ?: continue
            bySender.getOrPut(sender) { StringBuilder() }.append(part)
            stamps.putIfAbsent(sender, message.timestampMillis)
        }
        for ((sender, body) in bySender) {
            if (body.isEmpty()) continue
            try {
                SmsInboxStore.store(
                    context, sender, body.toString(),
                    stamps[sender] ?: System.currentTimeMillis(),
                )
            } catch (_: Exception) {
                // Never crash the broadcast; catch-up scan covers gaps.
                continue
            }
            maybeNotify(context, prefs, sender)
        }
    }

    /** Silent, amount-free notification (R-028): parsing happens
     * after unlock, so no amount/balance can leak here. Respects
     * the silent-notification setting and quiet hours 23:00-07:00. */
    private fun maybeNotify(
        context: Context,
        prefs: SharedPreferences,
        sender: String,
    ) {
        if (!prefs.getBoolean(SmsInboxStore.PREF_SILENT, true)) return
        val notifySenders =
            prefs.getStringSet(SmsInboxStore.PREF_NOTIFY_SENDERS, emptySet())
                ?: emptySet()
        if (sender !in notifySenders) return
        val hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY)
        if (hour >= 23 || hour < 7) return

        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE)
                as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID, "تراکنش‌ها", NotificationManager.IMPORTANCE_LOW,
            ).apply {
                setSound(null, null)
                enableVibration(false)
            }
            manager.createNotificationChannel(channel)
        }
        val open = PendingIntent.getActivity(
            context, 0,
            Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION") Notification.Builder(context)
        }
        val notification = builder
            .setSmallIcon(android.R.drawable.ic_dialog_email)
            .setContentTitle("پیامک بانکی تازه")
            .setContentText("برای بررسی، لاکت را باز کنید")
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        try {
            manager.notify(NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // POST_NOTIFICATIONS not granted; inbox still recorded.
        }
    }

    companion object {
        private const val CHANNEL_ID = "locket_transactions"
        private const val NOTIFICATION_ID = 5201
    }
}

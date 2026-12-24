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
}

class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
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
            maybeNotify(context, prefs)
        }
    }

    /** Silent, amount-free notification (R-028): parsing happens
     * after unlock, so no amount/balance can leak here. Respects
     * the silent-notification setting and quiet hours 23:00-07:00. */
    private fun maybeNotify(context: Context, prefs: SharedPreferences) {
        if (!prefs.getBoolean(SmsInboxStore.PREF_SILENT, true)) return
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

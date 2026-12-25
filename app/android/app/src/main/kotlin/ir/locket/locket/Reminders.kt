package ir.locket.locket

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Reminder notification scheduling (step 6.2, R-034, D-017).
 *
 * Dart computes the next fire instants (Jalali recurrence lives
 * there) and mirrors them here. The encrypted database key is
 * unavailable while the app is locked or killed, so titles and
 * bodies are stored encrypted with a dedicated Android Keystore
 * AES-256-GCM key, never in plaintext preferences. Alarms are
 * exact when the owner grants exact-alarm access, inexact
 * (allow-while-idle) otherwise; the in-app list stays the honest
 * source of truth either way. A boot receiver reschedules after
 * restart or app update.
 */
object ReminderStore {
    private const val KEY_ALIAS = "locket_reminders"
    private const val PREFS = "locket_reminders"
    private const val PREF_ITEMS = "items"
    const val CHANNEL_ID = "locket_reminders"

    data class Item(
        val id: String,
        val fireAtMs: Long,
        val title: String,
        val body: String,
    )

    private fun prefs(context: Context) =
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

    private fun encrypt(text: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val sealed = cipher.doFinal(text.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(cipher.iv, Base64.NO_WRAP) + "." +
            Base64.encodeToString(sealed, Base64.NO_WRAP)
    }

    private fun decrypt(envelope: String): String {
        val parts = envelope.split(".")
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(
            Cipher.DECRYPT_MODE, key(),
            GCMParameterSpec(128, Base64.decode(parts[0], Base64.NO_WRAP)),
        )
        return String(
            cipher.doFinal(Base64.decode(parts[1], Base64.NO_WRAP)),
            Charsets.UTF_8,
        )
    }

    private fun load(context: Context): MutableList<Item> {
        val raw = prefs(context).getString(PREF_ITEMS, null) ?: return mutableListOf()
        val items = mutableListOf<Item>()
        try {
            val array = JSONArray(raw)
            for (i in 0 until array.length()) {
                val obj = array.getJSONObject(i)
                items.add(
                    Item(
                        id = obj.getString("id"),
                        fireAtMs = obj.getLong("fireAtMs"),
                        title = decrypt(obj.getString("title")),
                        body = decrypt(obj.getString("body")),
                    ),
                )
            }
        } catch (_: Exception) {
            // Corrupt/foreign store: drop it; Dart re-mirrors the
            // schedule on next unlock.
            return mutableListOf()
        }
        return items
    }

    private fun save(context: Context, items: List<Item>) {
        val array = JSONArray()
        for (item in items) {
            array.put(
                JSONObject()
                    .put("id", item.id)
                    .put("fireAtMs", item.fireAtMs)
                    .put("title", encrypt(item.title))
                    .put("body", encrypt(item.body)),
            )
        }
        prefs(context).edit().putString(PREF_ITEMS, array.toString()).apply()
    }

    private fun pendingIntent(context: Context, id: String): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            data = Uri.parse("locket://reminder/" + Uri.encode(id))
            putExtra("id", id)
        }
        return PendingIntent.getBroadcast(
            context,
            id.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /** Replaces the whole schedule with the Dart-mirrored list. */
    fun sync(context: Context, items: List<Item>) {
        val alarmManager =
            context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (old in load(context)) {
            alarmManager.cancel(pendingIntent(context, old.id))
        }
        val future = items.filter { it.fireAtMs > System.currentTimeMillis() }
        save(context, future)
        schedule(context)
    }

    /** (Re)schedules every stored future item. Boot-safe. */
    fun schedule(context: Context) {
        val alarmManager =
            context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val exact = Build.VERSION.SDK_INT < 31 ||
            alarmManager.canScheduleExactAlarms()
        val now = System.currentTimeMillis()
        for (item in load(context)) {
            if (item.fireAtMs <= now) continue
            val pending = pendingIntent(context, item.id)
            if (exact) {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP, item.fireAtMs, pending,
                )
            } else {
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP, item.fireAtMs, pending,
                )
            }
        }
    }

    /** Removes and returns one item (when its alarm fires). */
    fun take(context: Context, id: String): Item? {
        val items = load(context)
        val item = items.firstOrNull { it.id == id } ?: return null
        save(context, items.filter { it.id != id })
        return item
    }

    fun notify(context: Context, item: Item) {
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE)
                as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "یادآوری‌ها",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ),
            )
        }
        val openIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val contentIntent = PendingIntent.getActivity(
            context,
            item.id.hashCode(),
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        // Step 8.6: reminder titles/bodies are private user text
        // (names, amounts, debts). On the lock screen only the
        // generic public version shows; the real text appears
        // after the device is unlocked, like the SMS notification.
        val publicBuilder = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        val publicVersion = publicBuilder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("یادآوری لاکت")
            .setContentText("برای دیدن، لاکت را باز کنید")
            .build()
        val notification = builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(item.title)
            .setContentText(item.body)
            .setStyle(Notification.BigTextStyle().bigText(item.body))
            .setContentIntent(contentIntent)
            .setAutoCancel(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(publicVersion)
            .build()
        manager.notify(item.id.hashCode(), notification)
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra("id") ?: return
        val item = ReminderStore.take(context, id) ?: return
        ReminderStore.notify(context, item)
    }
}

/** Alarms do not survive reboot or app update; reschedule. */
class ReminderBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED ||
            intent.action == Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            ReminderStore.schedule(context)
        }
    }
}

package shortcode.fintraqr.com

import android.Manifest
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.os.Handler
import android.os.Looper
import android.provider.Telephony.Sms
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** The sideloaded preview only. Never read a message before checking its sender. */
class PreviewActivity : MainActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val allowed get() = checkSelfPermission(Manifest.permission.READ_SMS) ==
        PackageManager.PERMISSION_GRANTED
    private var pending: MethodChannel.Result? = null
    private var observing = false
    private lateinit var inbox: MethodChannel
    private val observer = object : ContentObserver(main) {
        override fun onChange(selfChange: Boolean) {
            if (observing) inbox.invokeMethod("changed", null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        inbox = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "shortcode/preview-inbox")
        inbox.setMethodCallHandler { call, result ->
            when (call.method) {
                "permission" -> {
                    if (!allowed && call.arguments == true && pending == null) {
                        pending = result
                        requestPermissions(arrayOf(Manifest.permission.READ_SMS), REQUEST)
                    } else {
                        result.success(allowed)
                    }
                }
                "listen" -> {
                    try {
                        watch(call.arguments == true && allowed)
                        result.success(null)
                    } catch (_: SecurityException) {
                        result.error("DENIED", null, null)
                    }
                }
                "next" -> {
                    val since = call.argument<Number>("since")?.toLong() ?: 0L
                    val after = call.argument<Number>("after")?.toLong() ?: -1L
                    if (!allowed || !observing || since <= 0 || after < 0) {
                        result.error("DENIED", null, null)
                    } else {
                        worker.execute {
                            try {
                                val rows = messages(since, after)
                                main.post {
                                    if (observing && allowed) result.success(rows)
                                    else result.error("DENIED", null, null)
                                }
                            } catch (_: Exception) {
                                // Never include message content or provider diagnostics.
                                main.post { result.error("INBOX", null, null) }
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST) return
        pending?.success(allowed)
        pending = null
    }

    private fun watch(on: Boolean) {
        if (on == observing) return
        if (on) contentResolver.registerContentObserver(Sms.CONTENT_URI, true, observer)
        else contentResolver.unregisterContentObserver(observer)
        observing = on
    }

    private fun messages(since: Long, after: Long): List<List<Any>> {
        val rows = mutableListOf<List<Any>>()
        val cursor = contentResolver.query(
            Sms.Inbox.CONTENT_URI,
            arrayOf(Sms._ID, Sms.DATE, Sms.ADDRESS, Sms.BODY),
            "address = ? AND date >= ? AND _id > ?",
            arrayOf(SENDER, since.toString(), after.toString()),
            "_id ASC",
        ) ?: error("INBOX")
        cursor.use {
            while (rows.size < 32 && it.moveToNext()) {
                val id = it.getLong(0)
                val date = it.getLong(1)
                if (it.getString(2) != SENDER || date < since || id <= after) continue
                val body = it.getString(3).orEmpty()
                rows.add(listOf(id, date, SENDER, if (body.length <= 1000) body else ""))
            }
        }
        return rows
    }

    override fun onDestroy() {
        watch(false)
        worker.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val REQUEST = 1540
        const val SENDER = "+263164USD"
    }
}

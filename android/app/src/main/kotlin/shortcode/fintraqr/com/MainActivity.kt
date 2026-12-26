package shortcode.fintraqr.com

import android.app.Activity
import android.app.KeyguardManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.net.URLEncoder
import java.util.concurrent.Executors

open class MainActivity : FlutterActivity() {
    private val channelName = "shortcode.fintraqr.com/phone"
    private val storeChannelName = "shortcode.fintraqr.com/store"
    private val pickContactRequestCode = 1530
    private val callPermissionRequestCode = 1531
    private val saveImageRequestCode = 1532
    private val deviceLockRequestCode = 1533
    private var pendingContactResult: MethodChannel.Result? = null
    private var pendingCall: Pair<MethodCall, MethodChannel.Result>? = null
    private var pendingImage: Pair<ByteArray, MethodChannel.Result>? = null
    private var pendingLockResult: MethodChannel.Result? = null

    /** Text shared from another app, until the Flutter side collects it. */
    private var sharedText: String? = null
    private var phoneChannel: MethodChannel? = null

    private val dialer by lazy { DirectDialer(this) }
    private val images by lazy { ImageExporter(this) }
    private val storage = Executors.newSingleThreadExecutor()
    private val smsInbox = SmsInbox(this)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Balances should not show in the app switcher.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        }
        if (savedInstanceState == null) {
            images.clear()
            takeSharedText(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (takeSharedText(intent)) {
            phoneChannel?.invokeMethod("sharedTextReady", null)
        }
    }

    override fun onDestroy() {
        smsInbox.close()
        storage.shutdown()
        super.onDestroy()
    }

    private fun takeSharedText(intent: Intent?): Boolean {
        val reopened = intent != null &&
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (intent?.action != Intent.ACTION_SEND || reopened) return false
        val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() ?: return false
        // The import screen refuses anything longer than one message anyway.
        sharedText = text.take(MAX_SHARED_TEXT)
        intent.removeExtra(Intent.EXTRA_TEXT)
        return true
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        smsInbox.configure(flutterEngine)

        phoneChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        phoneChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "dialStatus" -> result.success(dialStatus())
                "placeCall" -> handlePlaceCall(call, result)
                "dial" -> handleDial(call, result)
                "openAppSettings" -> handleOpenAppSettings(result)
                "pickContactPhone" -> handlePickContact(result)
                "shareText" -> handleShareText(call, result)
                "shareImage" -> handleShareImage(call, result)
                "saveImage" -> handleSaveImage(call, result)
                "takeSharedText" -> {
                    result.success(sharedText)
                    sharedText = null
                }
                "unlock" -> handleUnlock(result)
                "openUrl" -> handleOpenUrl(call, result)
                else -> result.notImplemented()
            }
        }

        val documents = SecureDocuments(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, storeChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "readAll" -> inBackground(result) { documents.readAll() }
                    "write" -> inBackground(result) {
                        documents.write(call.argument("name")!!, call.argument("value"))
                        null
                    }
                    "deleteAll" -> inBackground(result) {
                        documents.deleteAll()
                        null
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        val main = Handler(Looper.getMainLooper())
        storage.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (error: Exception) {
                // The class name only. A message could carry stored content.
                main.post { result.error("STORAGE", error.javaClass.simpleName, null) }
            }
        }
    }

    private fun dialStatus() = mapOf(
        "hasPhoneLine" to dialer.hasPhoneLine(),
        "canCall" to dialer.canCall,
        "sims" to dialer.sims()?.map { it.toMap() },
    )

    private fun handlePlaceCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.argument<String>("code").isNullOrBlank()) {
            result.error("INVALID_CODE", "No code to dial.", null)
            return
        }
        if (!dialer.hasPhoneLine()) {
            result.error("NO_PHONE_LINE", "This device has no SIM for calls.", null)
            return
        }
        if (pendingCall != null) {
            result.error("CALL_IN_PROGRESS", "Already dialling.", null)
            return
        }
        if (dialer.canCall) {
            placeCall(call, result)
            return
        }
        pendingCall = call to result
        requestPermissions(dialer.permissions, callPermissionRequestCode)
    }

    private fun placeCall(call: MethodCall, result: MethodChannel.Result) {
        val simId = call.argument<String>("simId")
        val sims = dialer.sims().orEmpty()
        val sim = sims.find { it.id == simId } ?: sims.singleOrNull().takeIf { simId == null }
        if (sim == null && sims.isNotEmpty()) {
            result.error("CHOOSE_SIM", "Choose the EcoCash SIM.", sims.map { it.toMap() })
            return
        }
        try {
            dialer.call(call.argument("code")!!, sim)
            result.success(null)
        } catch (_: SecurityException) {
            result.error("PERMISSION_DENIED", "Phone permission is off.", null)
        } catch (_: ActivityNotFoundException) {
            result.error("CALL_FAILED", "This phone could not run the code.", null)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        smsInbox.onPermissionResult(requestCode)
        if (requestCode != callPermissionRequestCode) return
        val (call, result) = pendingCall ?: return
        pendingCall = null
        if (dialer.canCall) {
            placeCall(call, result)
        } else {
            result.error("PERMISSION_DENIED", "Phone permission is off.", null)
        }
    }

    private fun handleOpenAppSettings(result: MethodChannel.Result) {
        startActivity(
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", packageName, null),
            ),
        )
        result.success(null)
    }

    private fun handleShareImage(call: MethodCall, result: MethodChannel.Result) {
        try {
            images.share(
                call.argument("bytes")!!,
                call.argument("name")!!,
                call.argument("title")!!,
            )
            result.success(null)
        } catch (_: Exception) {
            result.error("SHARE_FAILED", "Could not share the image.", null)
        }
    }

    private fun handleSaveImage(call: MethodCall, result: MethodChannel.Result) {
        if (pendingImage != null) {
            result.error("SAVE_IN_PROGRESS", "Already saving an image.", null)
            return
        }
        pendingImage = call.argument<ByteArray>("bytes")!! to result
        try {
            startActivityForResult(
                images.createDocumentIntent(call.argument("name")!!),
                saveImageRequestCode,
            )
        } catch (_: ActivityNotFoundException) {
            pendingImage = null
            result.error("SAVE_FAILED", "No place to save files was found.", null)
        }
    }

    private fun finishSaveImage(resultCode: Int, uri: Uri?) {
        val (bytes, result) = pendingImage ?: return
        pendingImage = null
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(false)
            return
        }
        try {
            images.writeTo(uri, bytes)
            result.success(true)
        } catch (_: Exception) {
            result.error("SAVE_FAILED", "Could not save the image.", null)
        }
    }

    /** Asks for the phone's own lock: fingerprint, face, PIN or pattern. */
    private fun handleUnlock(result: MethodChannel.Result) {
        val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        @Suppress("DEPRECATION")
        val intent = keyguard.createConfirmDeviceCredentialIntent(
            "Shortcode",
            "Unlock your records",
        )
        if (intent == null) {
            result.error("NO_DEVICE_LOCK", "Set a screen lock on this phone.", null)
            return
        }
        if (pendingLockResult != null) {
            result.success(false)
            return
        }
        pendingLockResult = result
        startActivityForResult(intent, deviceLockRequestCode)
    }

    private fun handleDial(call: MethodCall, result: MethodChannel.Result) {
        val code = call.argument<String>("code")
        if (code.isNullOrBlank()) {
            result.error("INVALID_CODE", "Enter a shortcode before dialing.", null)
            return
        }

        val encoded = URLEncoder.encode(code, "UTF-8")
        val intent = Intent(Intent.ACTION_DIAL, Uri.parse("tel:$encoded"))
        if (intent.resolveActivity(packageManager) == null) {
            result.error("NO_DIALER", "This device has no phone dialer.", null)
            return
        }

        startActivity(intent)
        result.success(null)
    }

    private fun handlePickContact(result: MethodChannel.Result) {
        if (pendingContactResult != null) {
            result.error("PICK_IN_PROGRESS", "Contacts are already open.", null)
            return
        }

        val intent = Intent(
            Intent.ACTION_PICK,
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
        )

        if (intent.resolveActivity(packageManager) == null) {
            result.error("NO_CONTACTS", "This device has no contacts app.", null)
            return
        }

        pendingContactResult = result
        startActivityForResult(intent, pickContactRequestCode)
    }

    private fun handleShareText(call: MethodCall, result: MethodChannel.Result) {
        val text = call.argument<String>("text")
        if (text.isNullOrBlank()) {
            result.error("INVALID_SHARE_TEXT", "Nothing to share yet.", null)
            return
        }

        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
        }

        // Shortcode accepts shared text, but not its own.
        val chooser = Intent.createChooser(intent, "Share Shortcode")
            .putExtra(Intent.EXTRA_EXCLUDE_COMPONENTS, arrayOf(componentName))
        startActivity(chooser)
        result.success(null)
    }

    private fun handleOpenUrl(call: MethodCall, result: MethodChannel.Result) {
        val url = call.argument<String>("url")
        if (url.isNullOrBlank()) {
            result.error("INVALID_URL", "No link was provided.", null)
            return
        }

        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
        result.success(null)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)

        when (requestCode) {
            saveImageRequestCode -> return finishSaveImage(resultCode, data?.data)
            deviceLockRequestCode -> {
                pendingLockResult?.success(resultCode == Activity.RESULT_OK)
                pendingLockResult = null
                return
            }
        }
        if (requestCode != pickContactRequestCode) return

        val result = pendingContactResult ?: return
        pendingContactResult = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            result.success(null)
            return
        }

        result.success(readPhoneNumber(data.data!!))
    }

    private fun readPhoneNumber(uri: Uri): String? {
        val projection = arrayOf(ContactsContract.CommonDataKinds.Phone.NUMBER)
        val cursor: Cursor? = contentResolver.query(uri, projection, null, null, null)
        cursor.use {
            if (it == null || !it.moveToFirst()) return null
            val index = it.getColumnIndex(ContactsContract.CommonDataKinds.Phone.NUMBER)
            if (index < 0) return null
            return it.getString(index)
        }
    }

    private companion object {
        const val MAX_SHARED_TEXT = 1001
    }
}

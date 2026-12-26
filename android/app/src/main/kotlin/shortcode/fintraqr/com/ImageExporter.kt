package shortcode.fintraqr.com

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import java.io.File
import java.util.UUID

/** Hands one generated PNG to the share sheet or to a place the user picks. */
class ImageExporter(private val activity: Activity) {
    private val folder = File(activity.cacheDir, "share")

    /** Removes images from earlier shares. */
    fun clear() {
        folder.deleteRecursively()
    }

    fun share(bytes: ByteArray, name: String, title: String) {
        clear()
        // A previous read grant must never refer to a later image.
        val share = File(folder, UUID.randomUUID().toString())
        share.mkdirs()
        val file = File(share, safeName(name))
        file.writeBytes(bytes)
        val uri = FileProvider.getUriForFile(
            activity,
            "${activity.packageName}.share",
            file,
        )
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "image/png"
            putExtra(Intent.EXTRA_STREAM, uri)
            clipData = ClipData.newRawUri(null, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        activity.startActivity(Intent.createChooser(intent, title))
    }

    fun createDocumentIntent(name: String) = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
        addCategory(Intent.CATEGORY_OPENABLE)
        type = "image/png"
        putExtra(Intent.EXTRA_TITLE, safeName(name))
    }

    fun writeTo(uri: Uri, bytes: ByteArray) {
        val stream = activity.contentResolver.openOutputStream(uri, "wt")
            ?: throw IllegalStateException("No output stream")
        stream.use { it.write(bytes) }
    }

    private fun safeName(name: String) =
        name.replace(Regex("[^A-Za-z0-9._-]"), "-").take(80)
}

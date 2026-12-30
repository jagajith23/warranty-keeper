package com.warrantykeeper.warranty_keeper

import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.LoadParams
import android.graphics.pdf.PdfRenderer
import android.media.AudioAttributes
import android.media.SoundPool
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

// A FragmentActivity, because the fingerprint prompt needs one.
class MainActivity : FlutterFragmentActivity() {
    // The dial's click. A SoundPool holds it in memory, so it keeps up with a fast turn.
    private var sounds: SoundPool? = null

    // Pages are drawn one at a time, away from the screen's thread.
    private val pages = Executors.newSingleThreadExecutor()

    // Who is waiting for the phone's "save as" or file chooser to close.
    private var saving: MethodChannel.Result? = null
    private var picking: MethodChannel.Result? = null

    // The file being saved. Kept if Android rebuilds the app while the chooser is open.
    private var toSave: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        toSave = savedInstanceState?.getString(TO_SAVE)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString(TO_SAVE, toSave)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val pool = SoundPool.Builder()
            .setMaxStreams(4)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    // a system sound: quiet when the phone is on silent or vibrate
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            .build()
        val tick = pool.load(this, R.raw.tick, 1)
        sounds?.release()
        sounds = pool
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "warranty_keeper/tick")
            .setMethodCallHandler { call, result ->
                if (call.method == "play") {
                    sounds?.play(tick, 1f, 1f, 1, 0, 1f)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "warranty_keeper/phone")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "dial" -> dial(call.arguments as String, result)
                    "pdfPageCount" -> offMain(result) { openPdf(call) { it.pageCount } }
                    "pdfPage" -> offMain(result) { openPdf(call) { draw(it, call.argument("page")!!, call.argument("width")!!) } }
                    "saveFile" -> saveAs(call.argument("path")!!, call.argument("name")!!, result)
                    "pickFile" -> pickFile(result)
                    "hideFromRecents" -> {
                        if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(call.arguments != true)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // Fills in the number and leaves the calling to the person, so no permission is needed.
    private fun dial(number: String, result: MethodChannel.Result) {
        try {
            startActivity(Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", number, null)))
            result.success(null)
        } catch (e: ActivityNotFoundException) {
            result.error("no_dialler", "No app on this phone can make calls", null)
        }
    }

    // The phone's own "save as": its folders, or a drive app. No storage permission needed.
    private fun saveAs(path: String, name: String, result: MethodChannel.Result) {
        if (saving != null) return result.error("busy", "Already saving", null)
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("application/octet-stream")
            .putExtra(Intent.EXTRA_TITLE, name)
        try {
            startActivityForResult(intent, SAVE)
            saving = result
            toSave = path
        } catch (e: ActivityNotFoundException) {
            result.error("no_files", "This phone has no app for saving files", null)
        }
    }

    private fun pickFile(result: MethodChannel.Result) {
        if (picking != null) return result.error("busy", "Already choosing", null)
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
        try {
            startActivityForResult(intent, PICK)
            picking = result
        } catch (e: ActivityNotFoundException) {
            result.error("no_files", "This phone has no app for choosing files", null)
        }
    }

    @Deprecated("The older way, which still suits a plain method channel")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val chosen = if (resultCode == RESULT_OK) data?.data else null
        when (requestCode) {
            SAVE -> {
                val waiting = saving
                val path = toSave
                saving = null
                toSave = null
                if (chosen == null || path == null) {
                    waiting?.success(false)
                } else {
                    copy(waiting, "not_saved", { write(File(path), chosen); true }) {
                        // don't leave half a file behind to be mistaken for a backup
                        DocumentsContract.deleteDocument(contentResolver, chosen)
                    }
                }
            }
            PICK -> {
                val waiting = picking ?: return
                picking = null
                if (chosen == null) return waiting.success(null)
                copy(waiting, "unreadable", {
                    val to = File(cacheDir, "chosen.wkbackup")
                    contentResolver.openInputStream(chosen)!!.use { from -> to.outputStream().use { from.copyTo(it) } }
                    to.path
                })
            }
        }
    }

    private fun write(from: File, to: Uri) {
        // "wt" empties a file that was chosen to be replaced; not every provider knows it
        val out = try {
            contentResolver.openOutputStream(to, "wt")
        } catch (e: Exception) {
            contentResolver.openOutputStream(to)
        }
        out!!.use { sink -> from.inputStream().use { it.copyTo(sink) } }
    }

    // A file in a drive app can be slow to come or go, so it is moved away from the screen's thread.
    private fun copy(waiting: MethodChannel.Result?, code: String, work: () -> Any, undo: () -> Unit = {}) {
        pages.execute {
            try {
                val value = work()
                runOnUiThread { waiting?.success(value) }
            } catch (e: Exception) {
                runCatching(undo)
                runOnUiThread { waiting?.error(code, e.message, null) }
            }
        }
    }

    private fun offMain(result: MethodChannel.Result, work: () -> Any) {
        pages.execute {
            try {
                val value = work()
                runOnUiThread { result.success(value) }
            } catch (e: SecurityException) {
                runOnUiThread { result.error("locked", e.message, null) }
            } catch (e: Exception) {
                runOnUiThread { result.error("unreadable", e.message, null) }
            } catch (e: OutOfMemoryError) {
                runOnUiThread { result.error("unreadable", "The page is too large", null) }
            }
        }
    }

    private fun <T> openPdf(call: MethodCall, use: (PdfRenderer) -> T): T {
        val password = call.argument<String>("password")
        ParcelFileDescriptor.open(File(call.argument<String>("path")!!), ParcelFileDescriptor.MODE_READ_ONLY).use { file ->
            // opening with a password needs Android 15
            val renderer = if (password != null && Build.VERSION.SDK_INT >= 35) {
                PdfRenderer(file, LoadParams.Builder().setPassword(password).build())
            } else {
                PdfRenderer(file)
            }
            return renderer.use(use)
        }
    }

    private fun draw(renderer: PdfRenderer, index: Int, width: Int): ByteArray {
        renderer.openPage(index).use { page ->
            val height = (width.toLong() * page.height / page.width).toInt().coerceIn(1, width * 4)
            val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            // a page with no background of its own is white paper
            bitmap.eraseColor(Color.WHITE)
            page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
            val out = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.JPEG, 92, out)
            bitmap.recycle()
            return out.toByteArray()
        }
    }

    override fun onDestroy() {
        sounds?.release()
        sounds = null
        pages.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val SAVE = 7301
        const val PICK = 7302
        const val TO_SAVE = "to_save"
    }
}

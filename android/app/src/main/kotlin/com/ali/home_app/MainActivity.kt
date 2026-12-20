package com.ali.home_app

import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterFragmentActivity() {
    private var pendingPick: MethodChannel.Result? = null
    private var pickTarget: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // A short tap on the phone's vibration motor. Flutter's own
        // HapticFeedback obeys the system "touch feedback" setting, which many
        // phones ship switched off; the app has its own switch in More, so it
        // talks to the vibrator directly.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "home/haptics")
            .setMethodCallHandler { call, result ->
                if (call.method == "tick") {
                    tick()
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }

        // Hands a downloaded update to Android's installer. Android always asks
        // the user to confirm; this only opens that screen.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "home/updater")
            .setMethodCallHandler { call, result ->
                if (call.method == "install") {
                    result.success(installApk(call.argument<String>("path")!!))
                } else {
                    result.notImplemented()
                }
            }

        // Opens the share sheet for a PDF (the shopping list).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "home/share")
            .setMethodCallHandler { call, result ->
                if (call.method == "sharePdf") {
                    sharePdf(call.argument<String>("path")!!)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }

        // Backups of the database: kept in Downloads/HomeBackups, which (unlike
        // the app's private storage) survives removing and reinstalling the app.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "home/backup")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "save" -> {
                            saveBackup(call.argument<String>("path")!!, call.argument<String>("name")!!)
                            result.success(null)
                        }
                        "list" -> result.success(listBackups())
                        "delete" -> {
                            deleteBackup(call.argument<String>("uri")!!)
                            result.success(null)
                        }
                        "copyOut" -> result.success(
                            copyOut(call.argument<String>("uri")!!, call.argument<String>("to")!!),
                        )
                        "pick" -> pickBackup(call.argument<String>("to")!!, result)
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("backup", e.message ?: e.toString(), null)
                }
            }
    }

    private val relDir = "Download/HomeBackups"

    private fun saveBackup(path: String, name: String) {
        val src = File(path)
        if (Build.VERSION.SDK_INT >= 29) {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, "application/octet-stream")
                put(MediaStore.MediaColumns.RELATIVE_PATH, relDir)
            }
            val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IllegalStateException("Could not create the backup in Downloads")
            contentResolver.openOutputStream(uri)!!.use { out ->
                src.inputStream().use { it.copyTo(out) }
            }
        } else {
            val dir = File(getExternalFilesDir(null), "HomeBackups").apply { mkdirs() }
            src.copyTo(File(dir, name), overwrite = true)
        }
    }

    private fun listBackups(): List<Map<String, Any>> {
        val out = mutableListOf<Map<String, Any>>()
        if (Build.VERSION.SDK_INT >= 29) {
            val proj = arrayOf(
                MediaStore.MediaColumns._ID,
                MediaStore.MediaColumns.DISPLAY_NAME,
                MediaStore.MediaColumns.SIZE,
                MediaStore.MediaColumns.DATE_MODIFIED,
            )
            contentResolver.query(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                proj,
                "${MediaStore.MediaColumns.RELATIVE_PATH} LIKE ? AND ${MediaStore.MediaColumns.DISPLAY_NAME} LIKE ?",
                arrayOf("$relDir%", "home-%"),
                null,
            )?.use { c ->
                while (c.moveToNext()) {
                    val uri = ContentUris.withAppendedId(MediaStore.Downloads.EXTERNAL_CONTENT_URI, c.getLong(0))
                    out.add(
                        mapOf(
                            "name" to c.getString(1),
                            "size" to c.getLong(2),
                            "modified" to c.getLong(3) * 1000,
                            "uri" to uri.toString(),
                        ),
                    )
                }
            }
        } else {
            File(getExternalFilesDir(null), "HomeBackups").listFiles()?.forEach {
                if (it.name.startsWith("home-")) {
                    out.add(
                        mapOf(
                            "name" to it.name,
                            "size" to it.length(),
                            "modified" to it.lastModified(),
                            "uri" to it.absolutePath,
                        ),
                    )
                }
            }
        }
        return out
    }

    private fun deleteBackup(ref: String) {
        if (ref.startsWith("content:")) contentResolver.delete(Uri.parse(ref), null, null)
        else File(ref).delete()
    }

    private fun copyOut(ref: String, to: String): String {
        val dest = File(to).apply { parentFile?.mkdirs() }
        val input = if (ref.startsWith("content:")) contentResolver.openInputStream(Uri.parse(ref))!!
        else File(ref).inputStream()
        input.use { i -> dest.outputStream().use { o -> i.copyTo(o) } }
        return dest.absolutePath
    }

    // The system file picker, so a backup can be chosen from anywhere (also
    // right after reinstalling the app, when it no longer owns its old files).
    private fun pickBackup(to: String, result: MethodChannel.Result) {
        pendingPick?.success(null)
        pendingPick = result
        pickTarget = to
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
        }
        @Suppress("DEPRECATION")
        startActivityForResult(intent, 4711)
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 4711) return
        val result = pendingPick ?: return
        pendingPick = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            result.success(copyOut(uri.toString(), pickTarget!!))
        } catch (e: Exception) {
            result.error("backup", e.message ?: e.toString(), null)
        }
    }

    // Opens Android's share sheet for a PDF the app wrote to its cache.
    private fun sharePdf(path: String) {
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", File(path))
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "application/pdf"
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(Intent.createChooser(send, "Shopping list"))
    }

    private fun installApk(path: String): String {
        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
            // First time: Android wants the user to allow installs from this app.
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName"),
                ),
            )
            return "needs_permission"
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", File(path))
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
        return "started"
    }

    @Suppress("DEPRECATION")
    private fun tick() {
        val vibrator: Vibrator = if (Build.VERSION.SDK_INT >= 31) {
            (getSystemService(VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(VIBRATOR_SERVICE) as Vibrator
        }
        if (!vibrator.hasVibrator()) return
        // Android files every short buzz under "touch" feedback and drops it when
        // the phone-wide touch-vibration setting is off (seen in
        // dumpsys vibrator_manager). Ali wants this app to buzz anyway, with its
        // own switch in More, so the buzz is labelled as media haptics, which
        // has its own setting.
        if (Build.VERSION.SDK_INT >= 26) {
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            vibrator.vibrate(
                VibrationEffect.createOneShot(22, VibrationEffect.DEFAULT_AMPLITUDE),
                attrs,
            )
        } else {
            vibrator.vibrate(22)
        }
    }
}

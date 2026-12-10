package ru.vrmp.sdvig

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.TimeZone

class MainActivity : FlutterActivity() {
    private var saveResult: MethodChannel.Result? = null
    private var csv: ByteArray? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ru.vrmp.sdvig/files")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "deviceZone" -> result.success(TimeZone.getDefault().id)
                    "saveCsv" -> saveCsv(call.argument("name"), call.argument("bytes"), result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun saveCsv(name: String?, bytes: ByteArray?, result: MethodChannel.Result) {
        if (name == null || bytes == null) {
            result.error("INVALID_FILE", null, null)
            return
        }
        if (saveResult != null) {
            result.error("SAVE_IN_PROGRESS", null, null)
            return
        }
        saveResult = result
        csv = bytes
        try {
            startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "text/csv"
                putExtra(Intent.EXTRA_TITLE, name)
            }, SAVE_CSV)
        } catch (_: ActivityNotFoundException) {
            saveResult = null
            csv = null
            result.error("PICKER_UNAVAILABLE", null, null)
        }
    }

    @Deprecated("The Flutter activity exposes results through this callback.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != SAVE_CSV) return
        val result = saveResult ?: return
        val contents = csv
        saveResult = null
        csv = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || contents == null) {
            result.success(false)
            return
        }
        try {
            val output = contentResolver.openOutputStream(uri, "wt")
                ?: throw IOException("The document provider did not open the file")
            output.use { it.write(contents) }
            result.success(true)
        } catch (_: IOException) {
            result.error("SAVE_FAILED", null, null)
        } catch (_: SecurityException) {
            result.error("SAVE_FAILED", null, null)
        }
    }

    companion object {
        private const val SAVE_CSV = 712
    }
}

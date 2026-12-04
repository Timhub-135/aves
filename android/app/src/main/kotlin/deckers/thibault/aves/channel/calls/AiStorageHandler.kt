package deckers.thibault.aves.channel.calls

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Minimal bridge for the personal AI feature: broad-storage permission and the
 * real external storage root. Model files are used in place (no copies).
 */
class AiStorageHandler(private val activity: Activity) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "deckers.thibault/aves/ai_storage"
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isExternalStorageManager" -> {
                val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    Environment.isExternalStorageManager()
                } else {
                    true
                }
                result.success(granted)
            }

            "externalStorageDirectory" -> {
                result.success(Environment.getExternalStorageDirectory()?.absolutePath)
            }

            "requestExternalStorageManager" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    try {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                            Uri.parse("package:${activity.packageName}")
                        )
                        activity.startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ai-permission", e.message, null)
                    }
                } else {
                    result.success(true)
                }
            }

            else -> result.notImplemented()
        }
    }
}

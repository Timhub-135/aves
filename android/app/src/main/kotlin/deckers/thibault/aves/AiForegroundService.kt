package deckers.thibault.aves

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

/**
 * Keeps the process alive while an AI analysis job runs, so a long job keeps
 * going when the app is in the background. The Dart side drives progress.
 */
class AiForegroundService : Service() {
    companion object {
        private const val CHANNEL_ID = "ai_analysis"
        private const val NOTIFICATION_ID = 0xA1
        const val EXTRA_TEXT = "text"
        const val EXTRA_PROGRESS = "progress"

        fun start(context: Context, text: String, progress: Int) {
            val intent = Intent(context, AiForegroundService::class.java).apply {
                putExtra(EXTRA_TEXT, text)
                putExtra(EXTRA_PROGRESS, progress)
            }
            ContextCompat.startForegroundService(context, intent)
        }

        fun update(context: Context, text: String, progress: Int) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(NOTIFICATION_ID, buildNotification(context, text, progress))
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, AiForegroundService::class.java))
        }

        private fun buildNotification(context: Context, text: String, progress: Int): Notification {
            val builder = NotificationCompat.Builder(context, CHANNEL_ID)
                .setContentTitle("AI 标签分析")
                .setContentText(text)
                .setSmallIcon(android.R.drawable.stat_sys_download)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
            if (progress >= 0) {
                builder.setProgress(100, progress.coerceIn(0, 100), false)
            }
            return builder.build()
        }
    }

    override fun onCreate() {
        super.onCreate()
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "AI 标签分析",
                NotificationManager.IMPORTANCE_LOW
            )
            manager.createNotificationChannel(channel)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val text = intent?.getStringExtra(EXTRA_TEXT) ?: "正在分析照片"
        val progress = intent?.getIntExtra(EXTRA_PROGRESS, -1) ?: -1
        startForeground(NOTIFICATION_ID, buildNotification(this, text, progress))
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null
}

class AiServiceHandler(private val context: Context) : io.flutter.plugin.common.MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "deckers.thibault/aves/ai_service"
    }

    override fun onMethodCall(call: io.flutter.plugin.common.MethodCall, result: io.flutter.plugin.common.MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                val text = call.argument<String>("text") ?: "正在分析照片"
                val progress = call.argument<Int>("progress") ?: -1
                AiForegroundService.start(context, text, progress)
                result.success(true)
            }

            "update" -> {
                val text = call.argument<String>("text") ?: "正在分析照片"
                val progress = call.argument<Int>("progress") ?: -1
                AiForegroundService.update(context, text, progress)
                result.success(true)
            }

            "stop" -> {
                AiForegroundService.stop(context)
                result.success(true)
            }

            else -> result.notImplemented()
        }
    }
}

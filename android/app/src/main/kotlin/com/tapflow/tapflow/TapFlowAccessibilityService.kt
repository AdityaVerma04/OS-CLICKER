package com.tapflow.tapflow

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.graphics.Path
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.accessibility.AccessibilityEvent
import androidx.core.app.NotificationCompat
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

class TapFlowAccessibilityService : AccessibilityService() {

    companion object {
        const val ACTION_EMERGENCY_STOP = "com.tapflow.tapflow.EMERGENCY_STOP"
        private const val CHANNEL_ID = "tapflow_control"
        private const val NOTIFICATION_ID = 4401

        @Volatile
        var instance: TapFlowAccessibilityService? = null
            private set

        @Volatile
        var onEmergencyStopListener: (() -> Unit)? = null

        @Volatile
        var onServiceStateChanged: (() -> Unit)? = null

        fun isServiceEnabled(): Boolean = instance != null
    }

    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        ensureNotificationChannel()
        onServiceStateChanged?.invoke()
    }

    override fun onUnbind(intent: Intent?): Boolean {
        instance = null
        cancelRunningNotification()
        onServiceStateChanged?.invoke()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        instance = null
        cancelRunningNotification()
        onServiceStateChanged?.invoke()
        super.onDestroy()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // TapFlow does not inspect or collect accessibility events or screen content.
    }

    override fun onInterrupt() {
        onEmergencyStopListener?.invoke()
    }

    fun performTap(x: Int, y: Int): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            return false
        }
        val path = Path().apply {
            moveTo(x.toFloat().coerceAtLeast(0f), y.toFloat().coerceAtLeast(0f))
        }
        val stroke = GestureDescription.StrokeDescription(path, 0L, 40L)
        val gesture = GestureDescription.Builder().addStroke(stroke).build()

        val latch = CountDownLatch(1)
        val success = AtomicBoolean(false)

        mainHandler.post {
            val dispatched = dispatchGesture(
                gesture,
                object : GestureResultCallback() {
                    override fun onCompleted(gestureDescription: GestureDescription?) {
                        success.set(true)
                        latch.countDown()
                    }

                    override fun onCancelled(gestureDescription: GestureDescription?) {
                        success.set(false)
                        latch.countDown()
                    }
                },
                null
            )
            if (!dispatched) {
                latch.countDown()
            }
        }

        latch.await(1500, TimeUnit.MILLISECONDS)
        return success.get()
    }

    fun showRunningNotification(running: Boolean) {
        val manager = getSystemService(NOTIFICATION_SERVICE) as? NotificationManager ?: return
        if (!running) {
            manager.cancel(NOTIFICATION_ID)
            return
        }
        ensureNotificationChannel()

        val stopIntent = Intent(ACTION_EMERGENCY_STOP).setPackage(packageName)
        val stopPendingIntent = PendingIntent.getBroadcast(
            this,
            0,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val openAppIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_NEW_TASK
        }
        val openPendingIntent = PendingIntent.getActivity(
            this,
            1,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle("TapFlow is running")
            .setContentText("Tap Stop Sequence at any time to halt clicking.")
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setContentIntent(openPendingIntent)
            .addAction(android.R.drawable.ic_media_pause, "Stop Sequence", stopPendingIntent)
            .build()

        manager.notify(NOTIFICATION_ID, notification)
    }

    private fun cancelRunningNotification() {
        val manager = getSystemService(NOTIFICATION_SERVICE) as? NotificationManager
        manager?.cancel(NOTIFICATION_ID)
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NOTIFICATION_SERVICE) as? NotificationManager ?: return
            val channel = NotificationChannel(
                CHANNEL_ID,
                "TapFlow Sequence Controls",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Quick stop control while a TapFlow sequence is running"
            }
            manager.createNotificationChannel(channel)
        }
    }
}

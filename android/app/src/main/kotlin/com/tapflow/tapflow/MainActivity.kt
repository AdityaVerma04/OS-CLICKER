package com.tapflow.tapflow

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val methodChannelName = "com.tapflow/native"
    private val eventChannelName = "com.tapflow/events"
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null

    private val stopReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == TapFlowAccessibilityService.ACTION_EMERGENCY_STOP) {
                emitEvent("emergencyStop")
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val filter = IntentFilter(TapFlowAccessibilityService.ACTION_EMERGENCY_STOP)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(stopReceiver, filter, RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(stopReceiver, filter)
        }

        TapFlowAccessibilityService.onEmergencyStopListener = {
            emitEvent("emergencyStop")
        }
        TapFlowAccessibilityService.onServiceStateChanged = {
            emitEvent("permissionChanged")
        }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCapabilities" -> {
                        val enabled = TapFlowAccessibilityService.isServiceEnabled()
                        result.success(
                            mapOf(
                                "platform" to "android",
                                "canClick" to true,
                                "canCaptureScreenCoordinates" to false,
                                "canGlobalEmergencyShortcut" to false,
                                "requiresExplicitPermission" to true,
                                "hasPermission" to enabled,
                                "isLimitedMode" to !enabled,
                                "statusHeadline" to if (enabled) {
                                    "Android • Accessibility Service Enabled"
                                } else {
                                    "Android • Accessibility Service Disabled"
                                },
                                "permissionExplanation" to if (enabled) {
                                    "TapFlow Accessibility Service is active. Use the in-app Stop button or notification action to stop at any time."
                                } else {
                                    "Enable TapFlow in Android Accessibility Settings to allow screen taps. TapFlow only dispatches gestures at your chosen coordinates and never reads screen content."
                                },
                                "limitationNotice" to "Android does not allow background coordinate capture or desktop keyboard shortcuts. Enter coordinates manually and use the Stop button or notification control.",
                                "canOpenPermissionSettings" to true,
                                "isWayland" to false
                            )
                        )
                    }

                    "performClick" -> {
                        val service = TapFlowAccessibilityService.instance
                        if (service == null) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val x = (call.argument<Number>("x"))?.toInt() ?: 0
                        val y = (call.argument<Number>("y"))?.toInt() ?: 0
                        executor.execute {
                            val ok = service.performTap(x, y)
                            mainHandler.post { result.success(ok) }
                        }
                    }

                    "openPermissionSettings" -> {
                        val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                            flags = Intent.FLAG_ACTIVITY_NEW_TASK
                        }
                        startActivity(intent)
                        result.success(true)
                    }

                    "setOverlayRunning" -> {
                        val running = call.argument<Boolean>("running") ?: false
                        TapFlowAccessibilityService.instance?.showRunningNotification(running)
                        result.success(null)
                    }

                    "getAppDataDir" -> {
                        val dir = File(filesDir, "TapFlow")
                        result.success(dir.absolutePath)
                    }

                    "captureNextCoordinate" -> result.success(null)

                    "registerEmergencyShortcut" -> {
                        result.success(
                            mapOf(
                                "ok" to false,
                                "error" to "Global keyboard shortcuts are only supported on desktop platforms."
                            )
                        )
                    }

                    "unregisterEmergencyShortcut" -> result.success(null)

                    else -> result.notImplemented()
                }
            }
    }

    override fun onResume() {
        super.onResume()
        emitEvent("permissionChanged")
    }

    override fun onDestroy() {
        try {
            unregisterReceiver(stopReceiver)
        } catch (_: Exception) {
        }
        TapFlowAccessibilityService.onEmergencyStopListener = null
        TapFlowAccessibilityService.onServiceStateChanged = null
        executor.shutdown()
        super.onDestroy()
    }

    private fun emitEvent(type: String) {
        mainHandler.post {
            eventSink?.success(mapOf("type" to type))
        }
    }
}

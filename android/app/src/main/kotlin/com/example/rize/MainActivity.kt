package com.example.rize

import android.Manifest
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var permissionResult: MethodChannel.Result? = null
    private var lastReminderPermissions: Map<String, Boolean>? = null
    private val reminderActions = ArrayDeque<Map<String, String>>()
    private var reminderChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        if (savedInstanceState == null) captureReminderAction(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        captureReminderAction(intent)
    }

    private fun captureReminderAction(intent: Intent) {
        val action = HabitReminderReceiver.readNotificationAction(this, intent) ?: return
        reminderActions.addLast(action)
        reminderChannel?.invokeMethod("reminderActionAvailable", null)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rize/habit_notifications")
        reminderChannel = channel
        ReminderCheckInReceiver.onSaved = { channel.invokeMethod("reminderCheckInSaved", null) }
        channel
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeReminderAction" -> result.success(reminderActions.removeFirstOrNull())
                    "dismissReminder" -> {
                        val habitId = call.argument<String>("habitId")
                        val trigger = call.argument<String>("trigger")?.toLongOrNull()
                        val notifications = getSystemService(NotificationManager::class.java)
                        if (notifications.activeNotifications.any {
                            it.tag == habitId && it.id == 0 && it.notification.`when` == trigger
                        }) {
                            notifications.cancel(habitId, 0)
                        }
                        result.success(null)
                    }
                    "sync" -> {
                        try {
                            HabitReminderReceiver.sync(this, call.arguments as String)
                            result.success(null)
                        } catch (error: Exception) {
                            result.error("alarm_sync_failed", error.message, null)
                        }
                    }
                    "permissions" -> result.success(reminderPermissions())
                    "setDailyReminder" -> {
                        try {
                            HabitReminderReceiver.setDailyReminder(
                                this,
                                call.argument<Boolean>("enabled") == true,
                                call.argument<Int>("minute") ?: 1080,
                                call.argument<Int>("weekdays") ?: 31,
                                call.argument<String>("title") ?: "Daily check-in reminder",
                                call.argument<String>("body") ?: "You still have habits to complete today."
                            )
                            result.success(null)
                        } catch (error: Exception) {
                            result.error("daily_reminder_failed", error.message, null)
                        }
                    }
                    "requestNotificationPermission" -> requestNotificationPermission(result)
                    "openNotificationSettings" -> openSettings(
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        } else {
                            appSettingsIntent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                        },
                        result
                    )
                    "openExactAlarmSettings" -> openSettings(
                        appSettingsIntent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM), result
                    )
                    else -> result.notImplemented()
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        ReminderCheckInReceiver.onSaved = null
        reminderChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onResume() {
        super.onResume()
        refreshRemindersIfPermissionsChanged()
    }

    private fun reminderPermissions() = mapOf(
        "notifications" to getSystemService(NotificationManager::class.java).areNotificationsEnabled(),
        "exactAlarms" to HabitReminderReceiver.hasExactAlarmAccess(this)
    )

    private fun refreshRemindersIfPermissionsChanged() {
        val permissions = reminderPermissions()
        if (permissions == lastReminderPermissions) return
        HabitReminderReceiver.refresh(this)
        lastReminderPermissions = permissions
    }

    private fun appSettingsIntent(action: String) =
        Intent(action, Uri.fromParts("package", packageName, null))

    private fun openSettings(intent: Intent, result: MethodChannel.Result) {
        try {
            startActivity(intent)
            result.success(true)
        } catch (_: ActivityNotFoundException) {
            result.success(false)
        }
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED &&
            permissionResult == null
        ) {
            permissionResult = result
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 100)
        } else {
            result.success(getSystemService(NotificationManager::class.java).areNotificationsEnabled())
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 100) {
            refreshRemindersIfPermissionsChanged()
            permissionResult?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            permissionResult = null
        }
    }
}

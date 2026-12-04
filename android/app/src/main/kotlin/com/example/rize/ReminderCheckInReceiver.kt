package com.example.rize

import android.app.Notification
import android.app.NotificationManager
import android.app.RemoteInput
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

class ReminderCheckInReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = HabitReminderReceiver.readNotificationAction(context, intent) ?: return
        if (action["action"] !in draftActions &&
            action["action"] !in setOf("log", "complete", "amount", "increment", "decrement", "saveCounter")) return
        val amount = RemoteInput.getResultsFromIntent(intent)
            ?.getCharSequence(HabitReminderReceiver.AMOUNT_INPUT)?.toString()
        pending.addLast(CheckIn(context.applicationContext, action + ("amount" to amount), goAsync()))
        runNext()
    }

    private class CheckIn(
        val context: Context,
        val data: Map<String, String?>,
        val broadcast: PendingResult
    ) {
        val habitId: String get() = data.getValue("habitId")!!
        val trigger: Long get() = data.getValue("trigger")!!.toLong()
        val action: String get() = data.getValue("action")!!
    }

    companion object {
        var onSaved: (() -> Unit)? = null
        private val draftActions = setOf("editCounter", "increaseCounter", "decreaseCounter", "typeCounter")
        private val pending = ArrayDeque<CheckIn>()
        private val handler = Handler(Looper.getMainLooper())
        private var running = false

        private fun runNext() {
            if (running) return
            val checkIn = pending.removeFirstOrNull() ?: return
            val notificationManager = checkIn.context.getSystemService(NotificationManager::class.java)
            fun activeNotification() = notificationManager.activeNotifications.firstOrNull {
                it.tag == checkIn.habitId && it.id == 0 && it.notification.`when` == checkIn.trigger
            }?.notification
            val notification = activeNotification()
            if (notification == null) {
                checkIn.broadcast.finish()
                runNext()
                return
            }
            if (checkIn.action in draftActions) {
                try {
                    HabitReminderReceiver.editCounter(checkIn.context, notification, checkIn.data)?.let {
                        notificationManager.notify(checkIn.habitId, 0, it)
                    }
                } catch (error: Exception) {
                    Log.e("RizeReminder", "Could not update notification counter", error)
                } finally {
                    checkIn.broadcast.finish()
                    runNext()
                }
                return
            }
            val saveData = if (checkIn.action == "saveCounter") {
                val draft = HabitReminderReceiver.counterDraft(checkIn.habitId, notification)
                if (draft == null) {
                    checkIn.broadcast.finish()
                    runNext()
                    return
                }
                checkIn.data + mapOf("action" to "amount", "amount" to draft.toPlainString())
            } else {
                checkIn.data
            }

            running = true
            var engine: FlutterEngine? = null
            var finished = false
            lateinit var timeout: Runnable

            fun finishCheckIn(result: Map<*, *>?) {
                if (finished) return
                finished = true
                handler.removeCallbacks(timeout)
                try {
                    val status = result?.get("status") as? String ?: "error"
                    var progress: String? = null
                    if (status == "saved") {
                        progress = HabitReminderReceiver.updateAfterCheckIn(
                            checkIn.context, checkIn.habitId,
                            checkIn.data.getValue("day")!!,
                            (result?.get("count") as? Number)?.toDouble(),
                            result?.get("skipDate") as? String ?: "",
                            result?.get("amountDate") as? String ?: ""
                        )
                        onSaved?.invoke()
                    }
                    val active = activeNotification()
                    if (active != null) {
                        val keepsCounterOpen = checkIn.action != "complete" && checkIn.action != "saveCounter" &&
                            active.extras.getBoolean(HabitReminderReceiver.COUNTER_NOTIFICATION)
                        val message = if (status == "saved") progress?.takeIf { keepsCounterOpen }
                            else HabitReminderReceiver.checkInMessage(checkIn.context, status)
                        if (message != null) {
                            val updated = if (checkIn.action == "saveCounter") {
                                HabitReminderReceiver.editCounter(checkIn.context, active, checkIn.data, message)
                            } else {
                                Notification.Builder.recoverBuilder(checkIn.context, active)
                                    .setContentText(message).setOnlyAlertOnce(true).build()
                            }
                            if (updated != null) notificationManager.notify(checkIn.habitId, 0, updated)
                        } else if (status == "saved") {
                            HabitReminderReceiver.forgetCounterDraft(checkIn.habitId)
                            notificationManager.cancel(checkIn.habitId, 0)
                        }
                    }
                } catch (error: Exception) {
                    Log.e("RizeReminder", "Could not finish notification check-in", error)
                } finally {
                    engine?.destroy()
                    checkIn.broadcast.finish()
                    running = false
                    runNext()
                }
            }

            timeout = Runnable { finishCheckIn(null) }
            try {
                val backgroundEngine = FlutterEngine(checkIn.context)
                engine = backgroundEngine
                val channel = MethodChannel(backgroundEngine.dartExecutor.binaryMessenger, "rize/reminder_check_in")
                channel.setMethodCallHandler { call, result ->
                    if (call.method != "ready") {
                        result.notImplemented()
                    } else {
                        result.success(null)
                        channel.invokeMethod("save", saveData, object : MethodChannel.Result {
                            override fun success(result: Any?) = finishCheckIn(result as? Map<*, *>)
                            override fun error(code: String, message: String?, details: Any?) {
                                Log.w("RizeReminder", "Background check-in failed: $code $message")
                                finishCheckIn(null)
                            }
                            override fun notImplemented() = finishCheckIn(null)
                        })
                    }
                }
                handler.postDelayed(timeout, 8_000)
                val bundle = FlutterInjector.instance().flutterLoader().findAppBundlePath()
                backgroundEngine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(bundle, "reminderCheckInMain"))
            } catch (error: Exception) {
                Log.e("RizeReminder", "Could not start notification check-in", error)
                finishCheckIn(null)
            }
        }
    }
}

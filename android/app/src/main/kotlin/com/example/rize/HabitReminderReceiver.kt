package com.example.rize

import android.annotation.TargetApi
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.RemoteInput
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.math.BigDecimal
import java.text.SimpleDateFormat
import java.text.NumberFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.UUID

class HabitReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val preferences = preferences(context)
        val schedule = JSONObject(preferences.getString(SCHEDULE, "{}") ?: "{}")
        val now = System.currentTimeMillis()
        if (intent.action == ALARM_ACTION) {
            val trigger = intent.getLongExtra(TRIGGER, 0)
            if (trigger == 0L || trigger != preferences.getLong(TRIGGER, 0)) return

            if (hasExactAlarmAccess(context) && dateKey(trigger) == dateKey(now)) {
                notifyDueHabits(context, schedule, trigger, now)
                notifyDailyReminder(context, schedule, trigger, now)
            }
        }
        scheduleNextAlarm(context, schedule, now)
    }

    companion object {
        private const val CHANNEL = "habit_reminders"
        private const val BANNER_CHANNEL = "habit_reminders_unified_sound_v2"
        private const val SCHEDULE = "schedule"
        private const val DAILY_REMINDER = "daily_reminder"
        private const val TRIGGER = "trigger"
        private const val ALARM_ACTION = "com.example.rize.HABIT_REMINDER"
        private const val ACTION_TOKEN = "notification_action_token"
        const val AMOUNT_INPUT = "reminder_amount"
        const val COUNTER_NOTIFICATION = "rize_counter"
        private const val COUNTER_DRAFT = "rize_counter_draft"
        private val maximumAmount = BigDecimal("999999")
        private val amountPattern = Regex("""\d+(?:[.,]\d+)?""")
        private val counterDrafts = mutableMapOf<String, Pair<Long, BigDecimal>>()

        private fun preferences(context: Context) =
            context.getSharedPreferences(CHANNEL, Context.MODE_PRIVATE)

        fun readNotificationAction(context: Context, intent: Intent): Map<String, String>? {
            val token = preferences(context).getString(ACTION_TOKEN, null) ?: return null
            if (intent.getStringExtra(ACTION_TOKEN) != token) return null
            val action = intent.getStringExtra("reminder_action") ?: return null
            val habitId = intent.getStringExtra("habit_id") ?: return null
            val day = intent.getStringExtra("reminder_day") ?: return null
            val trigger = intent.getLongExtra(TRIGGER, 0).takeIf { it > 0 } ?: return null
            return mapOf("action" to action, "habitId" to habitId, "day" to day, "trigger" to trigger.toString())
        }

        private fun notificationAction(
            context: Context, action: String, habitId: String, day: String, token: String, trigger: Long
        ): PendingIntent {
            val opensApp = action == "open"
            val intent = Intent(context, if (opensApp) MainActivity::class.java else ReminderCheckInReceiver::class.java)
                .setAction("${context.packageName}.reminder.$action.$habitId.$trigger")
                .putExtra(ACTION_TOKEN, token)
                .putExtra("reminder_action", action)
                .putExtra("habit_id", habitId)
                .putExtra("reminder_day", day)
                .putExtra(TRIGGER, trigger)
            if (opensApp) return PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_IMMUTABLE)
            // Android fills in the inline amount on this explicit, private broadcast intent.
            val flags = when {
                action != "amount" && action != "typeCounter" -> PendingIntent.FLAG_IMMUTABLE
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> PendingIntent.FLAG_MUTABLE
                else -> 0
            }
            return PendingIntent.getBroadcast(context, 0, intent, flags)
        }

        fun updateAfterCheckIn(
            context: Context, habitId: String, day: String, count: Double?, skipDate: String, amountDate: String
        ): String? {
            val stored = preferences(context).getString(SCHEDULE, null) ?: return null
            val schedule = JSONObject(stored)
            val habit = habits(schedule).firstOrNull { it.optString("id") == habitId } ?: return null
            habit.put("skipDate", skipDate)
            val counter = habit.optJSONObject("counter")
            if (counter != null && count != null) {
                counter.put("date", day).put("count", count)
            } else if (habit.has("amountDate")) {
                habit.put("amountDate", amountDate)
            }
            sync(context, schedule.toString())
            return counter?.let { counterText(schedule, it, day) }
        }

        fun counterDraft(habitId: String, notification: Notification): BigDecimal? =
            counterDrafts[habitId]?.takeIf { it.first == notification.`when` }?.second
                ?: notification.extras.getString(COUNTER_DRAFT)?.toBigDecimalOrNull()

        fun forgetCounterDraft(habitId: String) {
            counterDrafts.remove(habitId)
        }

        fun editCounter(
            context: Context, active: Notification, action: Map<String, String?>,
            error: String? = null,
        ): Notification? {
            val habitId = action.getValue("habitId")!!
            val day = action.getValue("day")!!
            val token = preferences(context).getString(ACTION_TOKEN, null) ?: return null
            val stored = preferences(context).getString(SCHEDULE, null) ?: return null
            val schedule = JSONObject(stored)
            val habit = habits(schedule).firstOrNull { it.optString("id") == habitId } ?: return null
            val counter = habit.optJSONObject("counter") ?: return null
            val draft = counterDraft(habitId, active)
            if (action["action"] != "editCounter" && draft == null) return null
            val current = draft ?: BigDecimal.valueOf(countOn(counter, day))
            val entered = action["amount"]?.trim()
            val amount = when (action["action"]) {
                "increaseCounter" -> if (current < maximumAmount) (current + BigDecimal.ONE).min(maximumAmount) else current
                "decreaseCounter" -> (current - BigDecimal.ONE).max(BigDecimal.ZERO)
                "typeCounter" -> entered?.takeIf(amountPattern::matches)?.replace(',', '.')?.toBigDecimalOrNull()
                    ?.takeIf { it <= maximumAmount && (!counter.optBoolean("wholeNumbers") || it.stripTrailingZeros().scale() <= 0) }
                else -> current
            }
            val updated = amount ?: current
            val message = error ?: schedule.optString("invalidAmount").takeIf { amount == null }
            counterDrafts[habitId] = active.`when` to updated
            val progress = counterText(schedule, counter, day, updated)
            val icon = Icon.createWithResource(context, R.drawable.ic_habit_reminder)
            fun intent(name: String) = notificationAction(context, name, habitId, day, token, active.`when`)
            val views = RemoteViews(context.packageName, R.layout.reminder_counter).apply {
                setTextViewText(R.id.reminder_counter_title, habit.getString("name"))
                setTextViewText(R.id.reminder_counter_progress, progress)
                setContentDescription(R.id.reminder_counter_decrease, schedule.optString("decreaseAmount", "Decrease amount"))
                setContentDescription(R.id.reminder_counter_increase, schedule.optString("increaseAmount", "Increase amount"))
                setOnClickPendingIntent(R.id.reminder_counter_decrease, intent("decreaseCounter"))
                setOnClickPendingIntent(R.id.reminder_counter_increase, intent("increaseCounter"))
                if (message != null) {
                    setTextViewText(R.id.reminder_counter_error, message)
                    setViewVisibility(R.id.reminder_counter_error, View.VISIBLE)
                }
            }
            val amountLabel = schedule.getString("amountHint")
            val enterTotal = Notification.Action.Builder(icon, amountLabel, intent("typeCounter"))
                .addRemoteInput(RemoteInput.Builder(AMOUNT_INPUT).setLabel(amountLabel).build())
                .setAllowGeneratedReplies(false)
                .build()
            val done = Notification.Action.Builder(icon, schedule.optString("doneAction", "Done"), intent("saveCounter")).build()
            return Notification.Builder.recoverBuilder(context, active).apply {
                extras.putString(COUNTER_DRAFT, updated.toPlainString())
                setContentText(progress)
                setStyle(Notification.DecoratedCustomViewStyle())
                setCustomBigContentView(views)
                setActions(enterTotal, done)
                setOnlyAlertOnce(true)
            }.build()
        }

        private fun countOn(counter: JSONObject, day: String): Double =
            if (counter.optString("date") == day) counter.getDouble("count") else 0.0

        private fun counterText(
            schedule: JSONObject, counter: JSONObject, day: String, draft: BigDecimal? = null
        ): String {
            val format = NumberFormat.getNumberInstance(Locale.forLanguageTag(schedule.optString("locale")))
                .apply { maximumFractionDigits = 12 }
            val count = draft ?: BigDecimal.valueOf(countOn(counter, day))
            val goal = counter.getDouble("goal")
            val progress = "${format.format(count)} / ${format.format(goal)}"
            val unit = counter.optString("unit")
            return if (unit.isEmpty()) progress else "$progress $unit"
        }

        fun checkInMessage(context: Context, status: String): String? {
            val stored = preferences(context).getString(SCHEDULE, null) ?: return null
            val key = when (status) {
                "invalidAmount" -> "invalidAmount"
                "review" -> "reviewCheckIn"
                else -> "checkInError"
            }
            return JSONObject(stored).optString(key).takeIf { it.isNotEmpty() }
        }

        fun hasExactAlarmAccess(context: Context): Boolean =
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                context.getSystemService(AlarmManager::class.java).canScheduleExactAlarms()

        fun refresh(context: Context) {
            val payload = preferences(context).getString(SCHEDULE, null) ?: return
            scheduleNextAlarm(context, JSONObject(payload), System.currentTimeMillis())
        }

        fun sync(context: Context, payload: String) {
            val preferences = preferences(context)
            if (payload == preferences.getString(SCHEDULE, null)) return
            val schedule = JSONObject(payload)
            scheduleNextAlarm(context, schedule, System.currentTimeMillis())
            preferences.edit().putString(SCHEDULE, payload).apply()
        }

        fun setDailyReminder(context: Context, enabled: Boolean, minute: Int, weekdays: Int, title: String, body: String) {
            val settings = JSONObject()
                .put("enabled", enabled)
                .put("minute", minute.coerceIn(0, 1439))
                .put("weekdays", weekdays and 0x7f)
                .put("title", title)
                .put("body", body)
            preferences(context).edit().putString(DAILY_REMINDER, settings.toString()).apply()
            val schedule = JSONObject(preferences(context).getString(SCHEDULE, "{}") ?: "{}")
            scheduleNextAlarm(context, schedule, System.currentTimeMillis())
        }

        private fun scheduleNextAlarm(context: Context, schedule: JSONObject, now: Long) {
            val notifications = context.getSystemService(NotificationManager::class.java)
            val next = if (notifications.areNotificationsEnabled() && hasExactAlarmAccess(context)) {
                val daily = nextDailyOccurrence(context, schedule, now)
                (habits(schedule).mapNotNull { nextOccurrence(it, now) } + listOfNotNull(daily)).minOrNull()
            } else {
                null
            }
            val alarm = context.getSystemService(AlarmManager::class.java)
            val intent = Intent(context, HabitReminderReceiver::class.java).setAction(ALARM_ACTION)
            val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            val pending = PendingIntent.getBroadcast(context, 0, intent.putExtra(TRIGGER, next ?: 0L), flags)
            if (next == null) {
                alarm.cancel(pending)
            } else {
                try {
                    alarm.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, pending)
                } catch (error: SecurityException) {
                    if (hasExactAlarmAccess(context)) throw error
                    alarm.cancel(pending)
                    preferences(context).edit().remove(TRIGGER).apply()
                    return
                }
            }
            preferences(context).edit().putLong(TRIGGER, next ?: 0L).apply()
        }

        private fun nextDailyOccurrence(context: Context, schedule: JSONObject, after: Long): Long? {
            val settings = preferences(context).getString(DAILY_REMINDER, null)?.let(::JSONObject) ?: return null
            if (!settings.optBoolean("enabled")) return null
            val days = schedule.optJSONArray("incompleteReminderDays") ?: return null
            val minute = settings.optInt("minute", 1080)
            for (offset in 0..365) {
                val day = Calendar.getInstance().apply {
                    timeInMillis = after
                    set(Calendar.HOUR_OF_DAY, 0)
                    set(Calendar.MINUTE, 0)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                    add(Calendar.DAY_OF_MONTH, offset)
                }
                if ((0 until days.length()).none { days.optString(it) == dateKey(day.timeInMillis) }) continue
                val dayBit = 1 shl ((day.get(Calendar.DAY_OF_WEEK) + 5) % 7)
                if (settings.optInt("weekdays", 31) and dayBit == 0) continue
                val occurrence = (day.clone() as Calendar).apply {
                    set(Calendar.HOUR_OF_DAY, minute / 60)
                    set(Calendar.MINUTE, minute % 60)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }.timeInMillis
                if (occurrence > after) return occurrence
            }
            return null
        }

        private fun notifyDailyReminder(context: Context, schedule: JSONObject, trigger: Long, now: Long) {
            val settings = preferences(context).getString(DAILY_REMINDER, null)?.let(::JSONObject) ?: return
            if (!settings.optBoolean("enabled") ||
                nextDailyOccurrence(context, schedule, trigger - 1)?.let { it <= now } != true
            ) return
            val manager = context.getSystemService(NotificationManager::class.java)
            if (!manager.areNotificationsEnabled()) return
            val soundName = context.resources.getResourceEntryName(R.raw.rize_reminder)
            val sound = Uri.parse("android.resource://${context.packageName}/raw/$soundName")
            val audioAttributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val channel = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                reminderChannel(
                    manager,
                    schedule.optString("channelName", "Habit reminders"),
                    sound,
                    audioAttributes
                )
            } else {
                null
            }
            @Suppress("DEPRECATION")
            val builder = if (channel != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, channel)
            } else {
                Notification.Builder(context)
                    .setPriority(Notification.PRIORITY_HIGH)
                    .setSound(sound, audioAttributes)
            }
            val openApp = PendingIntent.getActivity(
                context, 1,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            manager.notify(
                "daily_habit_reminder", 1,
                builder.setSmallIcon(R.drawable.ic_habit_reminder)
                    .setCategory(Notification.CATEGORY_REMINDER)
                    .setContentTitle(settings.optString("title"))
                    .setContentText(settings.optString("body"))
                    .setContentIntent(openApp)
                    .setAutoCancel(true)
                    .build()
            )
        }

        private fun nextOccurrence(habit: JSONObject, after: Long): Long? {
            val skipDate = habit.optString("skipDate")
            val reminders = objects(habit.getJSONArray("reminders"))
            for (offset in 0..7) {
                val day = Calendar.getInstance().apply {
                    timeInMillis = after
                    set(Calendar.HOUR_OF_DAY, 0)
                    set(Calendar.MINUTE, 0)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                    add(Calendar.DAY_OF_MONTH, offset)
                }
                if (dateKey(day.timeInMillis) == skipDate) continue
                val dayBit = 1 shl ((day.get(Calendar.DAY_OF_WEEK) + 5) % 7)
                val next = reminders.mapNotNull { reminder ->
                    if (reminder.getInt("days") and dayBit == 0) return@mapNotNull null
                    val minute = reminder.getInt("minute")
                    val occurrence = (day.clone() as Calendar).apply {
                        set(Calendar.HOUR_OF_DAY, minute / 60)
                        set(Calendar.MINUTE, minute % 60)
                        set(Calendar.SECOND, 0)
                        set(Calendar.MILLISECOND, 0)
                    }.timeInMillis
                    occurrence.takeIf { it > after }
                }.minOrNull()
                if (next != null) return next
            }
            return null
        }

        private fun notifyDueHabits(context: Context, schedule: JSONObject, trigger: Long, now: Long) {
            val manager = context.getSystemService(NotificationManager::class.java)
            if (!manager.areNotificationsEnabled()) return
            val dueHabits = habits(schedule).filter { habit ->
                nextOccurrence(habit, trigger - 1)?.let { it <= now } == true
            }
            if (dueHabits.isEmpty()) return

            val soundName = context.resources.getResourceEntryName(R.raw.rize_reminder)
            val sound = Uri.parse("android.resource://${context.packageName}/raw/$soundName")
            val audioAttributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val channel = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                reminderChannel(manager, schedule.getString("channelName"), sound, audioAttributes)
            } else {
                null
            }
            // MainActivity is also the exported launcher. Only accept check-ins from our intents.
            val preferences = preferences(context)
            val token = preferences.getString(ACTION_TOKEN, null) ?: UUID.randomUUID().toString().also {
                preferences.edit().putString(ACTION_TOKEN, it).apply()
            }
            val day = dateKey(trigger)
            val icon = Icon.createWithResource(context, R.drawable.ic_habit_reminder)
            for (habit in dueHabits) {
                val habitId = habit.getString("id")
                val counter = habit.optJSONObject("counter")
                @Suppress("DEPRECATION")
                val builder = if (channel != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    Notification.Builder(context, channel)
                } else {
                    Notification.Builder(context)
                        .setPriority(Notification.PRIORITY_HIGH)
                        .setSound(sound, audioAttributes)
                }
                val notification = builder
                    .setSmallIcon(R.drawable.ic_habit_reminder)
                    .setCategory(Notification.CATEGORY_REMINDER)
                    .setContentTitle(habit.getString("name"))
                    .setContentText(schedule.getString("body"))
                    .setWhen(trigger)
                    .setContentIntent(notificationAction(context, "open", habitId, day, token, trigger))
                    .setAutoCancel(true)
                if (counter != null) {
                    forgetCounterDraft(habitId)
                    notification.extras.putBoolean(COUNTER_NOTIFICATION, true)
                    fun action(name: String, label: String) = Notification.Action.Builder(
                        icon, label, notificationAction(context, name, habitId, day, token, trigger)
                    )
                    notification.addAction(action("editCounter", schedule.getString("logAction")).build())
                    notification.addAction(action("complete", schedule.getString("completeAction")).build())
                } else if (schedule.has("logAction") && schedule.has("completeAction")) {
                    val enterAmount = habit.optBoolean("enterAmount") || habit.optString("amountDate") == day
                    val logAction = Notification.Action.Builder(
                        icon, schedule.getString("logAction"),
                        notificationAction(context, if (enterAmount) "amount" else "log", habitId, day, token, trigger)
                    )
                    if (enterAmount) {
                        logAction.addRemoteInput(RemoteInput.Builder(AMOUNT_INPUT)
                            .setLabel(schedule.optString("amountHint", schedule.getString("logAction")))
                            .build())
                        logAction.setAllowGeneratedReplies(false)
                    }
                    notification.addAction(logAction.build())
                    notification.addAction(Notification.Action.Builder(
                        icon, schedule.getString("completeAction"),
                        notificationAction(context, "complete", habitId, day, token, trigger)
                    ).build())
                }
                manager.notify(habitId, 0, notification.build())
            }
        }

        @TargetApi(Build.VERSION_CODES.O)
        private fun reminderChannel(
            manager: NotificationManager,
            name: String,
            sound: Uri,
            audioAttributes: AudioAttributes
        ): String {
            if (manager.getNotificationChannel(BANNER_CHANNEL) == null) {
                manager.createNotificationChannel(
                    NotificationChannel(BANNER_CHANNEL, "Rize · $name", NotificationManager.IMPORTANCE_HIGH)
                        .apply { setSound(sound, audioAttributes) }
                )
            }
            return BANNER_CHANNEL
        }

        private fun habits(schedule: JSONObject) =
            objects(schedule.optJSONArray("habits") ?: JSONArray())

        private fun objects(array: JSONArray) = List(array.length()) { array.getJSONObject(it) }

        private fun dateKey(time: Long) = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(time))
    }
}

package com.wannabespace.finalapp

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import com.wannabespace.finalapp.kit.Chat
import com.wannabespace.finalapp.kit.Project
import com.wannabespace.finalapp.kit.asksNow
import com.wannabespace.finalapp.kit.folderName
import com.wannabespace.finalapp.kit.kidWaiting
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/** Being away: a turn that ended rings, and a check now and then for what ended while the app was not
 *  running. */
internal object Notify {
    private const val CHANNEL = "turns"
    private const val RUNG_MOST = 400

    fun start(context: Context) {
        context.getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel(CHANNEL, "Finished turns", NotificationManager.IMPORTANCE_HIGH))
        // As often as Android gives a check, which is every fifteen minutes at most.
        val jobs = context.getSystemService(JobScheduler::class.java)
        if (jobs.getPendingJob(1) == null) jobs.schedule(
            JobInfo.Builder(1, ComponentName(context, CatchUp::class.java)).setPeriodic(15 * 60_000L).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).build(),
        )
    }

    fun allowed(context: Context): Boolean = context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()

    /** Whether to ask for leave to notify: as the first message goes, once. */
    fun asks(context: Context): Boolean {
        val prefs = context.getSharedPreferences("final", Context.MODE_PRIVATE)
        if (allowed(context) || prefs.getBoolean("notify.asked", false)) return false
        prefs.edit().putBoolean("notify.asked", true).apply()
        return true
    }

    /** The banner for a turn that ended in [chat]: by the folder it started in, and once for that turn
     *  whichever link heard of it (the folder's, the machine's every-chat one, or a background check), so
     *  none rings twice. A chat that ends asking says its question. */
    fun ring(context: Context, chat: Chat, p: Project) {
        // As on the Mac: none for a chat another chat started, or one whose own chats still work,
        // unless one of them asks and its agent left it to the person.
        if (chat.parent.isNotEmpty() || p.kidWaiting(chat) == null && p.kids(chat.id).any { it.busy }) return
        val place = p.machine.remote.at(chat.home)
        val id = "$place#${chat.id}#${chat.meter.turns}"
        val prefs = context.getSharedPreferences("final", Context.MODE_PRIVATE)
        val rung = (prefs.getString("rung", "") ?: "").split('\n')
        if (id in rung || !allowed(context)) return
        prefs.edit().putString("rung", (rung + id).takeLast(RUNG_MOST).joinToString("\n")).apply()
        val tap = Intent(context, MainActivity::class.java).setAction("chat#$id").putExtra("project", place).putExtra("chat", chat.id)
        val asks = p.asksNow(chat)
        val body = asks.ifEmpty { chat.ended }
        context.getSystemService(NotificationManager::class.java).notify(
            "$place#${chat.id}", 1,
            Notification.Builder(context, CHANNEL).setSmallIcon(R.drawable.notice).setContentTitle(chat.title).setContentText(body)
                .setSubText((if (asks.isEmpty()) "" else "Needs you · ") + folderName(chat.home))
                .setStyle(Notification.BigTextStyle().bigText(body)).setAutoCancel(true)
                .setContentIntent(PendingIntent.getActivity(context, 0, tap, PendingIntent.FLAG_IMMUTABLE)).build(),
        )
    }
}

/** The background check: each machine kept is linked again and what ended unseen rings. */
class CatchUp : JobService() {
    private val scope = MainScope()

    override fun onStartJob(params: JobParameters): Boolean {
        scope.launch {
            AppModel.catchUp()
            jobFinished(params, false)
        }
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean {
        scope.cancel()
        return false
    }
}

package com.wannabespace.finalapp

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Modifier

class MainActivity : ComponentActivity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        enableEdgeToEdge()
        AppModel.beginUsage(intent)
        if (state == null) take(intent)
        setContent { FinalTheme { Root() } }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        take(intent)
    }

    override fun onStart() {
        super.onStart()
        AppModel.resume()
    }

    override fun onStop() {
        super.onStop()
        AppModel.away()
    }

    /** A notification's tap goes to its chat, a final:// link to what it names. */
    private fun take(intent: Intent) {
        val place = intent.getStringExtra("project")
        if (place != null) AppModel.open(place, intent.getStringExtra("chat")) else intent.data?.let(AppModel::link)
    }
}

/** The stack of screens: the one on top, which slides in as it is opened and away with Back. */
@Composable
private fun Root() {
    val path = AppModel.path
    val still = LocalStill.current
    val kept = rememberSaveableStateHolder()
    BackHandler(path.isNotEmpty()) { AppModel.back() }
    Box(Modifier.fillMaxSize().background(Ink.surface)) {
        AnimatedContent(
            path.lastOrNull() to path.size,
            transitionSpec = {
                val way = if (targetState.second >= initialState.second) 1 else -1
                if (still) fadeIn(snap()) togetherWith fadeOut(snap())
                else (slideInHorizontally(tween(Beat.roomMs.toInt())) { way * it / 8 } + fadeIn(tween(Beat.roomMs.toInt()))) togetherWith fadeOut(tween(90))
            },
            label = "screen",
        ) { (route, _) ->
            kept.SaveableStateProvider(route.toString()) {
                when (route) {
                    null -> MachinesScreen()
                    is Route.OnMachine -> MachineScreen(remember(route) { AppModel.machine(route.address) })
                    is Route.OnProject -> ChatsScreen(remember(route) { AppModel.project(route.address) })
                    is Route.OnChat -> ChatScreen(remember(route) { AppModel.project(route.address) }, route.id)
                    Route.Everywhere -> EverywhereScreen()
                }
            }
        }
        if (AppModel.hello) Hello(AppModel::seenHello)
    }
    AppModel.pairing?.let { PairSheet(it) { AppModel.pairing = null } }
    if (AppModel.asksToShare) ShareUsage()
}

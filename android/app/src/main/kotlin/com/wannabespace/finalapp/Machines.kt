package com.wannabespace.finalapp

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.wannabespace.finalapp.kit.Kept
import com.wannabespace.finalapp.kit.KeyStore
import com.wannabespace.finalapp.kit.LinkState
import com.wannabespace.finalapp.kit.Machine
import com.wannabespace.finalapp.kit.Provider
import com.wannabespace.finalapp.kit.Remote
import com.wannabespace.finalapp.kit.fingerprint
import com.wannabespace.finalapp.kit.overShort
import com.wannabespace.finalapp.kit.typed

/** The first level: the machines used before, then the providers a new one is reached through. */
@Composable
internal fun MachinesScreen() {
    var adding by remember { mutableStateOf<Provider?>(null) }
    var key by remember { mutableStateOf(false) }
    var find by rememberSaveable { mutableStateOf("") }
    val kept = AppModel.kept
    LaunchedEffect(kept.size) { for (m in kept.take(8)) if (m.remote.via != "boat") AppModel.measure(AppModel.machine(m.address)) }
    Page({ Title("Machines") }, null, actions = { IconButton("key", "This phone's key") { key = true } }) {
        LazyColumn(Modifier.fillMaxSize().imePadding().padding(horizontal = Space.inset), contentPadding = foot()) {
            if (kept.isEmpty()) item { Welcome { adding = Provider.Ssh } } else {
                if (kept.size > 1) item { Search(find, { find = it }, "Find a machine", Modifier.padding(bottom = 8.dp)) }
                item {
                    val links = AppModel.everywhere.values
                    ListRow("All Chats", Modifier.tap { AppModel.path.add(Route.Everywhere) }, "tray.full", if (kept.size == 1) "" else "${minOf(kept.size, 8)} machines") {
                        NewsMark(AppModel.news(links.flatMap { it.chats }))
                        Mark("chevron.right")
                    }
                }
                item { SectionLabel("Used before", Modifier.padding(horizontal = Space.inset)) }
                items(kept.filter { it.address.contains(find.trim(), ignoreCase = true) || it.name.contains(find.trim(), ignoreCase = true) }, { it.address }) { MachineRow(it) }
            }
            item { SectionLabel("Providers", Modifier.padding(horizontal = Space.inset).padding(top = 16.dp)) }
            items(Provider.entries) { p ->
                ListRow(p.title, Modifier.tap(label = "Add a machine reached through ${p.title}") { adding = p }, p.symbol, p.about) { Mark("chevron.right") }
            }
            item {
                Text(
                    "OrbStack and Boat machines live on a Mac: connect this phone to that Mac, and add it on the machine's page in Final there.",
                    Modifier.padding(horizontal = Space.inset, vertical = 12.dp), Ink.muted, style = Face.secondary,
                )
            }
            item { Privacy() }
        }
    }
    adding?.let { AddMachine(it) { adding = null } }
    if (key) KeySheet { key = false }
}

/** The list's foot: whether usage is shared, where this build can send it, and the policy. */
@Composable
private fun Privacy() {
    val context = LocalContext.current
    SectionLabel("Privacy", Modifier.padding(horizontal = Space.inset).padding(top = 16.dp))
    if (AppModel.canShare) Row(
        Modifier.fillMaxWidth().toggleable(AppModel.sharing == true, role = Role.Switch, onValueChange = AppModel::share).heightIn(min = Space.row).padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text("Share usage", Modifier.weight(1f), Ink.fg, style = Face.row)
        Switch(AppModel.sharing == true, null)
    }
    ListRow("Privacy Policy", Modifier.tap(label = "Open in the browser") {
        // A phone with no browser has nowhere to show it.
        runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://final.marrowkit.com/privacy"))) }
    }) { Mark("chevron.right") }
}

/** Asked once: whether to share how the person uses Final. Both answers look and weigh the same; closed
 *  without one, it is no. */
@Composable
internal fun ShareUsage() {
    ModalBottomSheet({ AppModel.share(false) }, shape = RectangleShape, containerColor = Ink.body, dragHandle = null) {
        Column(Modifier.fillMaxWidth().padding(Space.column), Arrangement.spacedBy(14.dp)) {
            Text("Share how you use Final?", Modifier.semantics { heading() }, Ink.fg, style = Face.text(20, FontWeight.SemiBold))
            Text("Final sends which features you use and how much each turn used, never what you write, names or paths.", color = Ink.muted, style = Face.line)
            Row(Modifier.fillMaxWidth(), Arrangement.spacedBy(8.dp)) {
                Box(Modifier.weight(1f), propagateMinConstraints = true) { FinalButton("Don't Share") { AppModel.share(false) } }
                Box(Modifier.weight(1f), propagateMinConstraints = true) { FinalButton("Share") { AppModel.share(true) } }
            }
        }
    }
}

/** How many chats work or ended unseen, and the mark of it. */
@Composable
internal fun NewsMark(news: News) {
    if (news.count > 0) Text("${news.count}", color = Ink.muted, style = Face.secondary.digits)
    when (news.state) {
        0 -> Spinner()
        1 -> DoneDot()
        2 -> FailedMark()
    }
}

@Composable
private fun MachineRow(kept: Kept.Machine) {
    val machine = AppModel.machine(kept.address)
    // What Final keeps there, once asked: a disk nearly full or something too large is the row's line,
    // by the Mac's rule (Disk.overs).
    val over = AppModel.disks[kept.address]?.overs?.firstOrNull()
    val failed = machine.state as? LinkState.Failed
    val n = kept.projects.size
    val detail = listOfNotNull(if (kept.remote.via == "boat") "Boat" else kept.provider.title, givenWords(kept).ifEmpty { null }, if (n == 0) null else if (n == 1) "1 project" else "$n projects", failed?.why).joinToString(" · ")
    var menu by remember { mutableStateOf(false) }
    Box {
        ListRow(kept.name, Modifier.tap(hold = { menu = true }) { AppModel.path.add(Route.OnMachine(kept.address)) }, "server.rack", if (over == null) detail else overShort(over), warn = over != null, under = kept.by.isNotEmpty()) {
            if (failed != null) FailedMark() else {
                if (over != null) Mark("externaldrive", Ink.destructive)
                Mark("chevron.right")
            }
        }
        Menu(menu, { menu = false }, listOf(Choice("Forget ${kept.name}", "trash") { AppModel.forget(kept.address) }))
    }
}

/** Who gave the phone a machine, or through whom it is reached; "" for one added here. */
internal fun givenWords(kept: Kept.Machine): String = when {
    kept.by.isEmpty() -> ""
    kept.through.isEmpty() -> "Added by ${Kept.name(kept.by)}"
    else -> "Through ${Kept.name(kept.by)}, while it is awake"
}

/** The very first screen: the sunrise and what Final is for. */
@Composable
private fun Welcome(add: () -> Unit) {
    Column(Modifier.fillMaxWidth().padding(vertical = 32.dp), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) {
        Sunrise(Modifier.size(240.dp, 84.dp))
        Text("Let's build", color = Ink.fg, style = Face.pixelTitle)
        Text(
            "Your agents work on your own machines, so connect one that runs Final.",
            Modifier.padding(horizontal = 24.dp), Ink.muted, textAlign = TextAlign.Center, style = Face.line,
        )
        FinalButton("Add a Machine", ButtonKind.Primary, onClick = add)
    }
}

/** Adds a machine reached through a provider: typed as ssh takes it. */
@Composable
private fun AddMachine(provider: Provider, done: () -> Unit) {
    var text by rememberSaveable { mutableStateOf("") }
    val focus = remember { FocusRequester() }
    val said = typed(text)
    fun take() {
        val key = AppModel.add(text, provider) ?: return
        done()
        AppModel.go(Route.OnMachine(key))
    }
    LaunchedEffect(Unit) { focus.requestFocus() }
    Sheet("Add ${provider.title} Machine", done) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(Space.column), Arrangement.spacedBy(14.dp)) {
            Card(Modifier.fillMaxWidth()) {
                Row(Modifier.heightIn(min = Tall.control).padding(horizontal = 12.dp), Arrangement.spacedBy(8.dp), Alignment.CenterVertically) {
                    Mark(provider.symbol, side = 20.dp)
                    Field(
                        text, { text = it }, if (provider == Provider.Ssh) "user@host, host:port or an ssh command" else "user@device or user@device.tailnet.ts.net",
                        Modifier.focusRequester(focus), keyboard = plainKeys(ImeAction.Go), done = ::take,
                    )
                }
            }
            if (said.hint.isNotEmpty()) AlertCard(said.hint, info = true)
            Remote.of(said.place)?.let { r ->
                Text("Connects to ${r.bare} port ${r.port} as ${r.user.ifEmpty { "root" }}${if (r.path.isEmpty()) "" else ", in ${r.path}"}.", color = Ink.muted, style = Face.secondary)
            }
            FinalButton("Add", ButtonKind.Primary, enabled = said.place.isNotEmpty(), onClick = ::take)
            Text(
                if (provider == Provider.Tailscale) "With the Tailscale app on, this phone reaches your devices by name. Final signs in with this phone's own key: add it on the machine first."
                else "Final signs in with this phone's own key, never a password: add it to the machine's ~/.ssh/authorized_keys first.",
                color = Ink.muted, style = Face.secondary,
            )
            KeyLine()
        }
    }
}

/** This phone's public key, to copy onto a machine. */
@Composable
private fun KeyLine() {
    val line = remember { KeyStore.publicLine }
    val context = LocalContext.current
    Card(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(12.dp), Arrangement.spacedBy(8.dp)) {
            SectionLabel("This phone's key", rule = false) {
                Spacer(Modifier.weight(1f))
                CopyButton(line, "Copy the key")
                IconButton("square.and.arrow.up", "Share the key", side = Tall.small, scale = 1f) { context.share(line) }
            }
            SelectionContainer { Text(line, color = Ink.fg, style = Face.command) }
            Text(fingerprint(line), color = Ink.muted, style = Face.secondary)
        }
    }
}

@Composable
private fun KeySheet(done: () -> Unit) {
    Sheet("This Phone's Key", done) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(Space.column), Arrangement.spacedBy(14.dp)) {
            Text(
                "Final made this key on this phone and keeps it sealed by the Android Keystore; it never leaves the device. A machine lets this phone in once its public half is a line of ~/.ssh/authorized_keys there.",
                color = Ink.muted, style = Face.line,
            )
            KeyLine()
            Text("On the machine:", color = Ink.muted, style = Face.line)
            SelectionContainer { Text("echo '<the key>' >> ~/.ssh/authorized_keys", color = Ink.fg, style = Face.command) }
        }
    }
}

/** How a link stands, where the person reads it: connecting, why it failed and what helps, or a
 *  machine's key to trust the first time. */
@Composable
internal fun LinkNote(state: LinkState, machine: Machine, modifier: Modifier = Modifier, retry: () -> Unit) {
    val context = LocalContext.current
    Box(modifier.fillMaxWidth()) {
        when (state) {
            is LinkState.Connecting -> Busy(state.words, Modifier.padding(horizontal = Space.inset, vertical = 8.dp))
            is LinkState.Failed -> AlertCard(state.why) {
                FinalButton("Try Again", small = true, onClick = retry)
                if (state.lasting && "refused" in state.why) FinalButton("Share This Phone's Key", small = true) { context.share(KeyStore.publicLine) }
            }
            is LinkState.NewHost -> AlertCard(
                "${state.name} is new to this phone: trust it once.", "Its key is ${state.fingerprint}. Check it on the machine with:",
                "ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub", info = true,
            ) {
                FinalButton("Trust ${state.name}", small = true) {
                    machine.trust()
                    retry()
                }
            }
            LinkState.Idle, LinkState.Joined -> {}
        }
    }
}

package com.wannabespace.finalapp

import android.os.Build
import android.provider.Settings
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.wannabespace.finalapp.kit.DeviceStore
import com.wannabespace.finalapp.kit.KeyStore
import com.wannabespace.finalapp.kit.PairLink
import com.wannabespace.finalapp.kit.PairOutcome
import com.wannabespace.finalapp.kit.SSHDoor
import com.wannabespace.finalapp.kit.pair
import com.wannabespace.finalapp.kit.pairDigits
import kotlinx.coroutines.launch

/** A Mac's pairing code, scanned with the camera: asks first, then knocks on the machine the code names
 *  (trusting only its key), shows the six digits the Mac shows, and keeps what the Mac gave. */
@Composable
internal fun PairSheet(link: PairLink, done: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var knocking by remember { mutableStateOf(false) }
    var out by remember { mutableStateOf<PairOutcome?>(null) }
    val ended = out
    fun knock() {
        knocking = true
        val name = Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME) ?: Build.MODEL
        scope.launch {
            out = pair(link, name, KeyStore.publicLine, SSHDoor(link), DeviceStore)
            AppModel.paired()
        }
    }
    Sheet("Pair", done) {
        Column(Modifier.fillMaxWidth().padding(Space.column), Arrangement.spacedBy(Space.item)) {
            if (ended != null) {
                Text(ended.words, color = Ink.fg, style = Face.row)
            } else if (knocking) {
                Text("Check this code on the Mac", color = Ink.muted, style = Face.secondary)
                // Of this phone's own key: the Mac shows the same for the knock it sees.
                Text(pairDigits(KeyStore.publicLine.split(' ')[1], link.id), color = Ink.fg, style = Face.pixelTitle)
                Text("Reaching ${link.host}… The Mac adds this phone once you see the same digits there.", color = Ink.muted, style = Face.secondary)
            } else {
                Text("Pair with ${link.mac.ifEmpty { "your Mac" }}?", color = Ink.fg, style = Face.row)
                Text("It will add the machines that Mac picks, and trust their keys. Through: ${link.host}", color = Ink.muted, style = Face.secondary)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FinalButton("Cancel", ButtonKind.Ghost, onClick = done)
                    FinalButton("Pair", ButtonKind.Primary, onClick = ::knock)
                }
            }
        }
    }
}

package com.nuvio.app.core.diagnostics

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.zIndex
import com.nuvio.app.core.ui.NuvioSurfaceCard
import com.nuvio.app.core.ui.NuvioTokens

/**
 * What the previous launch left behind: the stage it reached and, when the runtime saw one, the
 * exception that ended it.
 *
 * It is on the first screen rather than in settings on purpose — a launch that ends before the app is
 * usable never reaches settings, and this text is the only thing that says why. It is read once when
 * the screen appears; dismissing it clears the record so it does not come back.
 */
@Composable
internal fun LaunchDiagnosticsBanner(modifier: Modifier = Modifier) {
    var report by remember { mutableStateOf(LaunchDiagnostics.report()) }
    val text = report ?: return

    Box(
        modifier = modifier
            .fillMaxSize()
            .padding(12.dp)
            .zIndex(NuvioTokens.Z.dialog),
        contentAlignment = Alignment.BottomCenter,
    ) {
        NuvioSurfaceCard(modifier = Modifier.fillMaxWidth()) {
            Column(modifier = Modifier.padding(12.dp)) {
                Text(
                    text = "تقرير آخر تشغيل",
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.primary,
                )
                Spacer(modifier = Modifier.height(6.dp))
                Text(
                    text = text,
                    style = MaterialTheme.typography.bodySmall,
                    fontFamily = FontFamily.Monospace,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 14,
                )
                Spacer(modifier = Modifier.height(4.dp))
                TextButton(
                    onClick = {
                        LaunchDiagnostics.clear()
                        report = null
                    },
                    modifier = Modifier.align(Alignment.Start),
                ) {
                    Text(text = "إخفاء")
                }
            }
        }
    }
}

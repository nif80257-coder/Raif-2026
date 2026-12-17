package com.nuvio.app.core.diagnostics

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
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
import com.nuvio.app.core.ui.nuvio
import com.nuvio.app.core.ui.rememberClipboardCopier

/**
 * What the previous launch left behind: the stage it reached and, when the runtime saw one, the
 * exception that ended it.
 *
 * It is on the first screen rather than in settings on purpose — a launch that ends before the app is
 * usable never reaches settings, and this text is the only thing that says why. It is shown whole
 * rather than as a line at the bottom, because the reason is a stage name or a stack trace and that
 * is read by scrolling; it can be selected and copied, so the text can leave the phone without a
 * cable. Dismissing it clears the record so it does not come back.
 */
@Composable
internal fun LaunchDiagnosticsBanner(modifier: Modifier = Modifier) {
    var report by remember { mutableStateOf(LaunchDiagnostics.report()) }
    var copied by remember { mutableStateOf(false) }
    val text = report ?: return
    val clipboardCopier = rememberClipboardCopier()

    Box(
        modifier = modifier
            .fillMaxSize()
            .zIndex(NuvioTokens.Z.dialog),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(MaterialTheme.nuvio.colors.background.copy(alpha = 0.92f)),
        )
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(12.dp),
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
                    SelectionContainer {
                        Text(
                            text = text,
                            style = MaterialTheme.typography.bodySmall,
                            fontFamily = FontFamily.Monospace,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(max = 340.dp)
                                .verticalScroll(rememberScrollState()),
                        )
                    }
                    Spacer(modifier = Modifier.height(8.dp))
                    Text(
                        text = "انسخ النص وأرسله في المحادثة: آخر سطر فيه يقول أي خطوة أوقفت التشغيل.",
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(modifier = Modifier.height(4.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        TextButton(
                            onClick = {
                                clipboardCopier.copy(text) { written -> copied = written }
                            },
                        ) {
                            Text(text = if (copied) "تم النسخ" else "نسخ التقرير")
                        }
                        TextButton(
                            onClick = {
                                LaunchDiagnostics.clear()
                                report = null
                            },
                        ) {
                            Text(text = "إخفاء")
                        }
                    }
                }
            }
        }
    }
}

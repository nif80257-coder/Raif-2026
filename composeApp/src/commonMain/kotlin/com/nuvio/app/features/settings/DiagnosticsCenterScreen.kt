package com.nuvio.app.features.settings

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.nuvio.app.core.build.AppVersionConfig
import com.nuvio.app.core.diagnostics.LaunchDiagnostics
import com.nuvio.app.core.ui.NuvioScreen
import com.nuvio.app.core.ui.NuvioScreenHeader
import com.nuvio.app.core.ui.NuvioSectionLabel
import com.nuvio.app.core.ui.NuvioSurfaceCard
import com.nuvio.app.core.ui.NuvioTokens
import com.nuvio.app.core.ui.nuvio
import com.nuvio.app.features.addons.addonPinnedTransportEnabled
import com.nuvio.app.features.player.PlayerStageOverlay
import com.nuvio.app.features.player.PlayerStageState

/**
 * One screen that answers what this build is and what the last launch did.
 *
 * It exists because the app cannot be run or profiled from a build machine: the launch report is
 * written on the phone, so the phone is where it has to be read. The player design is reached from
 * here as well, so the surface can be reviewed on a real device with the real type and the real
 * accent before the runtime is rewired to it.
 *
 * Nothing here opens a socket or reads a title: it states the build, the previous launch, whether the
 * pinned transport is carrying add-on requests, and one way into the player design.
 */
@Composable
internal fun DiagnosticsCenterDialog(onDismiss: () -> Unit) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        DiagnosticsCenterContent(onBack = onDismiss)
    }
}

@Composable
internal fun DiagnosticsCenterContent(onBack: () -> Unit) {
    var report by remember { mutableStateOf(LaunchDiagnostics.report()) }
    var previewPlayer by remember { mutableStateOf(false) }

    if (previewPlayer) {
        // The design on its own, at full size: the same surface the player screen will host.
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(MaterialTheme.nuvio.colors.background),
        ) {
            PlayerStageOverlay(
                modifier = Modifier.fillMaxSize(),
                state = PlayerStageState.sample(),
                onClose = { previewPlayer = false },
            )
        }
        return
    }

    NuvioScreen(modifier = Modifier.fillMaxSize()) {
        stickyHeader {
            NuvioScreenHeader(
                title = "مركز التشخيص",
                onBack = onBack,
                usesOwnHeaderBar = true,
            )
        }

        item {
            DiagnosticsCard(title = "هذه النسخة") {
                DiagnosticsLine("الإصدار", AppVersionConfig.VERSION_NAME)
                DiagnosticsLine("رقم البناء", AppVersionConfig.VERSION_CODE.toString())
                DiagnosticsLine(
                    "نفق التثبيت",
                    if (addonPinnedTransportEnabled) "مُفعّل" else "مطفأ",
                )
            }
        }

        item {
            DiagnosticsCard(title = "آخر تشغيل") {
                val text = report
                if (text.isNullOrBlank()) {
                    Text(
                        text = "لم يُسجَّل شيء عن التشغيل السابق.",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                } else {
                    Text(
                        text = text,
                        style = MaterialTheme.typography.bodySmall,
                        fontFamily = FontFamily.Monospace,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(modifier = Modifier.height(4.dp))
                    TextButton(
                        onClick = {
                            LaunchDiagnostics.clear()
                            report = null
                        },
                    ) {
                        Text(text = "مسح التقرير")
                    }
                }
            }
        }

        item {
            DiagnosticsCard(title = "تدقيق التطبيق") {
                Text(
                    text = "فحص المشروع كاملًا: نوعان من `Motion` أُعلنا في `Tokens.kt` فمنعا البناء، وقد جُمعا في " +
                        "إعلان واحد؛ وكل كود Kotlin وكل مصدر اختبار يُترجم ويُربط. ما لم يُشغَّل على جهاز " +
                        "مذكور في التدقيق بأنه لم يُشغَّل.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Spacer(modifier = Modifier.height(6.dp))
                Text(
                    text = "docs/Raif-Full-Audit.md",
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.primary,
                )
            }
        }

        item {
            DiagnosticsCard(title = "تصميم المشغّل") {
                Text(
                    text = "سطح مشغّل جديد: فيلم ظاهر تحت حجاب واحد، شريط نقل واحد، خط زمني بعلامات الفصول، " +
                        "وصف واحد في الأسفل. افتحه لتراه بالحجم الكامل.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Spacer(modifier = Modifier.height(6.dp))
                TextButton(onClick = { previewPlayer = true }) {
                    Text(text = "معاينة التصميم")
                }
            }
        }

        item { Spacer(modifier = Modifier.height(24.dp)) }
    }
}

@Composable
private fun DiagnosticsCard(
    title: String,
    content: @Composable () -> Unit,
) {
    NuvioSectionLabel(text = title)
    NuvioSurfaceCard(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 4.dp, vertical = 4.dp),
    ) {
        Column(modifier = Modifier.padding(14.dp)) {
            content()
        }
    }
}

@Composable
private fun DiagnosticsLine(label: String, value: String) {
    Column(modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
        Text(
            text = label,
            style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Text(
            text = value,
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurface,
        )
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 6.dp)
                .height(NuvioTokens.Border.hairline)
                .background(Color.White.copy(alpha = 0.06f)),
        )
    }
}

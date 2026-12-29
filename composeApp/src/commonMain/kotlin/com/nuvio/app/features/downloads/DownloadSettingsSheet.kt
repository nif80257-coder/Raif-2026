package com.nuvio.app.features.downloads

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SheetValue
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.rememberBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.nuvio.app.core.ui.NuvioModalBottomSheet
import com.nuvio.app.core.ui.NuvioPrimaryButton
import com.nuvio.app.core.ui.dismissNuvioBottomSheet
import com.nuvio.app.core.ui.nuvio
import kotlinx.coroutines.launch
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.action_done
import nuvio.composeapp.generated.resources.downloads_notify_on_complete_description
import nuvio.composeapp.generated.resources.downloads_notify_on_complete_title
import nuvio.composeapp.generated.resources.downloads_settings_title
import nuvio.composeapp.generated.resources.downloads_wifi_only_description
import nuvio.composeapp.generated.resources.downloads_wifi_only_title
import org.jetbrains.compose.resources.stringResource

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun DownloadSettingsSheet(
    wifiOnlyEnabled: Boolean,
    onWifiOnlyChanged: (Boolean) -> Unit,
    notifyOnCompleteEnabled: Boolean,
    notifyOnCompleteError: String?,
    onNotifyOnCompleteChanged: (Boolean) -> Unit,
    onDismiss: () -> Unit,
) {
    val sheetState = rememberBottomSheetState(initialValue = SheetValue.Hidden)
    val scope = rememberCoroutineScope()
    val dismiss: () -> Unit = {
        scope.launch { dismissNuvioBottomSheet(sheetState, onDismiss) }
    }
    NuvioModalBottomSheet(onDismissRequest = dismiss, sheetState = sheetState) {
        Text(
            text = stringResource(Res.string.downloads_settings_title),
            style = MaterialTheme.typography.titleLarge,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 12.dp),
        )
        DownloadSettingSwitchRow(
            title = stringResource(Res.string.downloads_wifi_only_title),
            description = stringResource(Res.string.downloads_wifi_only_description),
            checked = wifiOnlyEnabled,
            onCheckedChange = onWifiOnlyChanged,
        )
        DownloadSettingSwitchRow(
            title = stringResource(Res.string.downloads_notify_on_complete_title),
            description = stringResource(Res.string.downloads_notify_on_complete_description),
            checked = notifyOnCompleteEnabled,
            onCheckedChange = onNotifyOnCompleteChanged,
            errorMessage = notifyOnCompleteError,
        )
        NuvioPrimaryButton(
            text = stringResource(Res.string.action_done),
            modifier = Modifier.padding(horizontal = 20.dp, vertical = 16.dp),
            onClick = dismiss,
        )
    }
}

@Composable
private fun DownloadSettingSwitchRow(
    title: String,
    description: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    errorMessage: String? = null,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = title,
                style = MaterialTheme.typography.titleSmall,
                color = MaterialTheme.nuvio.colors.textPrimary,
                fontWeight = FontWeight.SemiBold,
            )
            Spacer(Modifier.height(4.dp))
            Text(
                text = description,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.nuvio.colors.textSecondary,
            )
            if (!errorMessage.isNullOrBlank()) {
                Spacer(Modifier.height(4.dp))
                Text(
                    text = errorMessage,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.error,
                )
            }
        }
        Spacer(Modifier.width(12.dp))
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange,
        )
    }
}

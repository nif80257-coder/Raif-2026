package com.nuvio.app.features.library

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Notifications
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.nuvio.app.core.ui.nuvio
import com.nuvio.app.features.notifications.UpcomingEpisodesRepository
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.upcoming_episodes_new_badge
import nuvio.composeapp.generated.resources.upcoming_episodes_title
import org.jetbrains.compose.resources.stringResource

@Composable
internal fun LibraryUpcomingButton(onClick: () -> Unit) {
    val newEpisodes by UpcomingEpisodesRepository.newEpisodesCount.collectAsStateWithLifecycle()
    val contentDescription = if (newEpisodes > 0) {
        stringResource(Res.string.upcoming_episodes_new_badge, newEpisodes)
    } else {
        stringResource(Res.string.upcoming_episodes_title)
    }

    IconButton(onClick = onClick) {
        Box(contentAlignment = Alignment.TopEnd) {
            Icon(
                imageVector = Icons.Rounded.Notifications,
                contentDescription = contentDescription,
                tint = MaterialTheme.nuvio.colors.textSecondary,
            )
            if (newEpisodes > 0) {
                Box(
                    modifier = Modifier
                        .offset(x = 6.dp, y = (-4).dp)
                        .heightIn(min = 16.dp)
                        .widthIn(min = 16.dp)
                        .clip(CircleShape)
                        .background(MaterialTheme.nuvio.colors.accent)
                        .padding(horizontal = 4.dp, vertical = 1.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = newEpisodes.toString(),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.nuvio.colors.onAccent,
                        fontWeight = FontWeight.Bold,
                    )
                }
            }
        }
    }
}

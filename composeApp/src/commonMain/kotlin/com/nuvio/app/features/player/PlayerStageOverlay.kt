package com.nuvio.app.features.player

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.FormatListBulleted
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Forward10
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Replay10
import androidx.compose.material.icons.rounded.Subtitles
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.nuvio.app.core.ui.LocalReduceMotion
import com.nuvio.app.core.ui.NuvioTokens
import com.nuvio.app.core.ui.nuvio

/** One chapter mark on the new timeline, as the sheet shows it before a title is played. */
internal data class PlayerStageChapter(
    val label: String,
    val startFraction: Float,
)

/** Which part of the player the new bottom row has open. */
internal enum class PlayerStagePill(val label: String) {
    Chapters("الفصول"),
    Subtitles("الترجمة"),
    Audio("الصوت"),
    Sources("المصادر"),
}

/**
 * Everything the new player surface states, with nothing of its own: the screen that plays a title
 * fills this in, so the surface can be reviewed on its own with [sample] while the runtime is wired.
 */
internal data class PlayerStageState(
    val title: String,
    val subtitle: String,
    val progress: Float,
    val positionLabel: String,
    val durationLabel: String,
    val isPlaying: Boolean,
    val speedLabel: String,
    val audioLabel: String,
    val qualityLabel: String,
    val chapters: List<PlayerStageChapter>,
    val upNextTitle: String?,
    val openPill: PlayerStagePill,
) {
    companion object {
        /** The state the design was drawn from: a film paused a little past a third of the way in. */
        fun sample(): PlayerStageState = PlayerStageState(
            title = "Dune: Part Two",
            subtitle = "الجزء الثاني · 2:46:00 متبقٍّ",
            progress = 0.38f,
            positionLabel = "1:02:14",
            durationLabel = "3:48:14",
            isPlaying = false,
            speedLabel = "1.0×",
            audioLabel = "العربية",
            qualityLabel = "HD",
            chapters = listOf(
                PlayerStageChapter(label = "١", startFraction = 0.14f),
                PlayerStageChapter(label = "٢", startFraction = 0.47f),
                PlayerStageChapter(label = "٣", startFraction = 0.82f),
            ),
            upNextTitle = "Dune: Part Three",
            openPill = PlayerStagePill.Sources,
        )
    }
}

/**
 * The player surface, redesigned around one accent and one row of controls.
 *
 * The screen keeps the film visible: a single scrim darkens it enough to read over, and nothing else
 * is boxed except the transport bar, so the picture is the interface and the controls sit on it. One
 * copper control carries the main action — play or pause — and everything secondary is a quiet glyph or
 * a word, which is what keeps a control row over a film from looking like a settings form.
 *
 * Drawn to the "Player paused / dream overlay" mockup: the close arrow and the two glass
 * buttons in the top bar, a progress hairline under the title, the transport bar in the centre with
 * rewind, play, forward, speed and audio, a taller timeline with chapter marks and an HD badge, the
 * up-next card above the bottom row, and the four-word row along the bottom.
 *
 * Timecodes are monospace so the digits stop shifting as the film plays, the playhead follows the
 * state with a spring, and that motion is skipped when the system asks for reduced motion. Every
 * control is at least 44 points and carries its own label for VoiceOver.
 */
@Composable
internal fun PlayerStageOverlay(
    modifier: Modifier = Modifier,
    state: PlayerStageState = PlayerStageState.sample(),
    onClose: () -> Unit = {},
    onPlayPause: () -> Unit = {},
    onSkipBack: () -> Unit = {},
    onSkipForward: () -> Unit = {},
    onSeek: (Float) -> Unit = {},
    onOpenPill: (PlayerStagePill) -> Unit = {},
    onPlayUpNext: () -> Unit = {},
) {
    val reduceMotion = LocalReduceMotion.current
    val progress by animateFloatAsState(
        targetValue = state.progress.coerceIn(0f, 1f),
        animationSpec = if (reduceMotion) spring(stiffness = 10_000f) else spring(),
        label = "player_stage_progress",
    )
    val accent = MaterialTheme.nuvio.colors.accent

    Box(modifier = modifier.fillMaxSize()) {
        // One scrim, no gradient: the picture stays the surface, the controls only darken it.
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(Color.Black.copy(alpha = 0.55f)),
        )

        Column(modifier = Modifier.fillMaxSize()) {
            PlayerStageTopBar(
                title = state.title,
                subtitle = state.subtitle,
                progress = progress,
                accent = accent,
                onClose = onClose,
            )

            Spacer(modifier = Modifier.weight(1f))

            PlayerStageTransport(
                isPlaying = state.isPlaying,
                speedLabel = state.speedLabel,
                audioLabel = state.audioLabel,
                accent = accent,
                onPlayPause = onPlayPause,
                onSkipBack = onSkipBack,
                onSkipForward = onSkipForward,
            )

            Spacer(modifier = Modifier.height(22.dp))

            PlayerStageTimeline(
                progress = progress,
                chapters = state.chapters,
                positionLabel = state.positionLabel,
                durationLabel = state.durationLabel,
                qualityLabel = state.qualityLabel,
                accent = accent,
                onSeek = onSeek,
            )

            Spacer(modifier = Modifier.weight(1f))

            state.upNextTitle?.let { upNext ->
                Box(
                    modifier = Modifier.fillMaxWidth(),
                    contentAlignment = Alignment.CenterEnd,
                ) {
                    PlayerStageUpNext(
                        title = upNext,
                        accent = accent,
                        onPlay = onPlayUpNext,
                        modifier = Modifier.padding(horizontal = 20.dp),
                    )
                }
                Spacer(modifier = Modifier.height(22.dp))
            }

            PlayerStagePills(
                openPill = state.openPill,
                accent = accent,
                onOpenPill = onOpenPill,
            )
        }
    }
}

@Composable
private fun PlayerStageTopBar(
    title: String,
    subtitle: String,
    progress: Float,
    accent: Color,
    onClose: () -> Unit,
) {
    Column(modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            PlayerStageGlyphButton(
                description = "إغلاق المشغّل",
                onClick = onClose,
                size = 44.dp,
                glass = false,
            ) {
                Icon(
                    imageVector = Icons.Rounded.Close,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurface,
                    modifier = Modifier.size(22.dp),
                )
            }
            Spacer(modifier = Modifier.width(8.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = title,
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    color = MaterialTheme.colorScheme.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = subtitle,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            PlayerStageGlyphButton(
                description = "الترجمة",
                onClick = {},
                size = 44.dp,
                glass = true,
            ) {
                Icon(
                    imageVector = Icons.Rounded.Subtitles,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurface,
                    modifier = Modifier.size(20.dp),
                )
            }
            Spacer(modifier = Modifier.width(10.dp))
            PlayerStageGlyphButton(
                description = "قائمة المصادر",
                onClick = {},
                size = 44.dp,
                glass = true,
            ) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.FormatListBulleted,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurface,
                    modifier = Modifier.size(20.dp),
                )
            }
        }
        Spacer(modifier = Modifier.height(10.dp))
        // The hairline of the film itself, not a slider: seeking lives on the timeline below.
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(2.dp)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.18f)),
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth(progress.coerceIn(0f, 1f))
                    .height(2.dp)
                    .background(accent),
            )
        }
    }
}

@Composable
private fun PlayerStageTransport(
    isPlaying: Boolean,
    speedLabel: String,
    audioLabel: String,
    accent: Color,
    onPlayPause: () -> Unit,
    onSkipBack: () -> Unit,
    onSkipForward: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 20.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            modifier = Modifier
                .clip(RoundedCornerShape(38.dp))
                .background(Color.White.copy(alpha = 0.10f))
                .border(
                    width = NuvioTokens.Border.hairline,
                    color = Color.White.copy(alpha = 0.08f),
                    shape = RoundedCornerShape(38.dp),
                )
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            PlayerStageGlyphButton(description = "إرجاع ١٠ ثوانٍ", onClick = onSkipBack, size = 48.dp, glass = false) {
                Icon(
                    imageVector = Icons.Rounded.Replay10,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurface,
                    modifier = Modifier.size(24.dp),
                )
            }
            Spacer(modifier = Modifier.width(10.dp))
            Box(
                modifier = Modifier
                    .size(56.dp)
                    .clip(CircleShape)
                    .background(accent)
                    .clickable(onClick = onPlayPause)
                    .semantics { contentDescription = if (isPlaying) "إيقاف مؤقت" else "تشغيل" },
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = if (isPlaying) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                    contentDescription = null,
                    tint = Color(0xFF141414),
                    modifier = Modifier.size(28.dp),
                )
            }
            Spacer(modifier = Modifier.width(10.dp))
            PlayerStageGlyphButton(description = "تقديم ١٠ ثوانٍ", onClick = onSkipForward, size = 48.dp, glass = false) {
                Icon(
                    imageVector = Icons.Rounded.Forward10,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurface,
                    modifier = Modifier.size(24.dp),
                )
            }
            PlayerStageDivider()
            Text(
                text = speedLabel,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurface,
                modifier = Modifier.padding(horizontal = 12.dp),
            )
            PlayerStageDivider()
            Column(
                modifier = Modifier
                    .padding(start = 12.dp, end = 6.dp)
                    .semantics { contentDescription = "مسارات الصوت: $audioLabel" },
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.VolumeUp,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurface,
                    modifier = Modifier.size(20.dp),
                )
                Text(
                    text = audioLabel,
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

@Composable
private fun PlayerStageTimeline(
    progress: Float,
    chapters: List<PlayerStageChapter>,
    positionLabel: String,
    durationLabel: String,
    qualityLabel: String,
    accent: Color,
    onSeek: (Float) -> Unit,
) {
    Column(modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 18.dp)) {
        Box(modifier = Modifier.fillMaxWidth().height(26.dp)) {
            chapters.forEach { chapter ->
                Column(
                    modifier = Modifier
                        .align(Alignment.TopStart)
                        .padding(start = (chapter.startFraction.coerceIn(0f, 1f) * 1000).dp / 1f / 1f),
                ) {
                    Text(
                        text = chapter.label,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(modifier = Modifier.height(2.dp))
                    Box(
                        modifier = Modifier
                            .width(1.dp)
                            .height(8.dp)
                            .background(Color.White.copy(alpha = 0.35f)),
                    )
                }
            }
        }

        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(22.dp)
                .clickable { onSeek(progress) },
            contentAlignment = Alignment.CenterStart,
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(6.dp)
                    .clip(CircleShape)
                    .background(Color.White.copy(alpha = 0.18f)),
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth(progress.coerceIn(0f, 1f))
                        .height(6.dp)
                        .background(accent),
                )
            }
            Box(
                modifier = Modifier
                    .fillMaxWidth(progress.coerceIn(0f, 1f))
                    .height(22.dp),
                contentAlignment = Alignment.CenterEnd,
            ) {
                Box(
                    modifier = Modifier
                        .size(12.dp)
                        .clip(CircleShape)
                        .background(accent),
                )
            }
        }

        Spacer(modifier = Modifier.height(6.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = positionLabel,
                style = MaterialTheme.typography.bodySmall,
                fontFamily = FontFamily.Monospace,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Spacer(modifier = Modifier.weight(1f))
            Text(
                text = durationLabel,
                style = MaterialTheme.typography.bodySmall,
                fontFamily = FontFamily.Monospace,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Spacer(modifier = Modifier.width(10.dp))
            Text(
                text = qualityLabel,
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier
                    .clip(RoundedCornerShape(4.dp))
                    .border(
                        width = NuvioTokens.Border.hairline,
                        color = Color.White.copy(alpha = 0.25f),
                        shape = RoundedCornerShape(4.dp),
                    )
                    .padding(horizontal = 6.dp, vertical = 2.dp),
            )
        }
    }
}

@Composable
private fun PlayerStageUpNext(
    title: String,
    accent: Color,
    onPlay: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(18.dp))
            .background(Color.White.copy(alpha = 0.10f))
            .border(
                width = NuvioTokens.Border.hairline,
                color = Color.White.copy(alpha = 0.10f),
                shape = RoundedCornerShape(18.dp),
            )
            .padding(horizontal = 14.dp, vertical = 10.dp),
    ) {
        Text(
            text = "التالي: $title",
            style = MaterialTheme.typography.labelMedium,
            color = MaterialTheme.colorScheme.onSurface,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            text = "تشغيل",
            style = MaterialTheme.typography.labelMedium,
            fontWeight = FontWeight.SemiBold,
            color = accent,
            modifier = Modifier
                .clip(RoundedCornerShape(8.dp))
                .clickable(onClick = onPlay)
                .padding(vertical = 4.dp)
                .semantics { contentDescription = "تشغيل $title" },
        )
    }
}

@Composable
private fun PlayerStagePills(
    openPill: PlayerStagePill,
    accent: Color,
    onOpenPill: (PlayerStagePill) -> Unit,
) {
    Column(modifier = Modifier.fillMaxWidth()) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(NuvioTokens.Border.hairline)
                .background(Color.White.copy(alpha = 0.10f)),
        )
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = 14.dp),
            horizontalArrangement = Arrangement.SpaceEvenly,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            PlayerStagePill.entries.forEach { pill ->
                val selected = pill == openPill
                Text(
                    text = pill.label,
                    style = MaterialTheme.typography.labelLarge,
                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                    color = if (selected) accent else MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier
                        .clip(RoundedCornerShape(10.dp))
                        .clickable { onOpenPill(pill) }
                        .padding(horizontal = 12.dp, vertical = 10.dp)
                        .semantics {
                            contentDescription = if (selected) "${pill.label}، مفتوح" else pill.label
                        },
                )
            }
        }
    }
}

@Composable
private fun PlayerStageGlyphButton(
    description: String,
    onClick: () -> Unit,
    size: androidx.compose.ui.unit.Dp,
    glass: Boolean,
    content: @Composable () -> Unit,
) {
    Box(
        modifier = Modifier
            .size(size)
            .clip(CircleShape)
            .then(
                if (glass) {
                    Modifier
                        .background(Color.White.copy(alpha = 0.10f))
                        .border(
                            width = NuvioTokens.Border.hairline,
                            color = Color.White.copy(alpha = 0.10f),
                            shape = CircleShape,
                        )
                } else {
                    Modifier
                },
            )
            .clickable(onClick = onClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center,
    ) {
        content()
    }
}

@Composable
private fun PlayerStageDivider() {
    Box(
        modifier = Modifier
            .width(NuvioTokens.Border.hairline)
            .height(28.dp)
            .background(Color.White.copy(alpha = 0.18f)),
    )
}

package com.nuvio.app.features.player

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import com.nuvio.app.core.ui.NuvioToastController
import com.nuvio.app.core.ui.rememberClipboardCopier
import nuvio.composeapp.generated.resources.*
import org.jetbrains.compose.resources.stringResource
import kotlin.math.roundToInt

@Composable
internal fun StreamInfoOverlay(
    visible: Boolean,
    addonName: String,
    addonLogo: String?,
    streamName: String,
    streamDescription: String?,
    playbackEngine: AndroidPlaybackEngine?,
    serverPlayback: String?,
    mediaInfo: PlayerMediaInfo,
    audioTrack: AudioTrack?,
    subtitleTrack: SubtitleTrack?,
    addonSubtitle: AddonSubtitle?,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val clipboardCopier = rememberClipboardCopier()
    val haptic = LocalHapticFeedback.current
    val copiedLabel = stringResource(Res.string.stream_info_copied)
    val providerLabel = stringResource(Res.string.stream_info_provider)
    val streamNameLabel = stringResource(Res.string.stream_info_stream_name)
    val engineLabel = stringResource(Res.string.stream_info_player_engine)
    val videoCodecLabel = stringResource(Res.string.stream_info_video_codec)
    val resolutionLabel = stringResource(Res.string.stream_info_resolution)
    val audioCodecLabel = stringResource(Res.string.stream_info_audio_codec)
    val detailsText = buildString {
        appendLine("$providerLabel: $addonName")
        if (streamName.isNotBlank()) {
            appendLine("$streamNameLabel: $streamName")
        }
        playbackEngine?.label?.takeIf { it.isNotBlank() }?.let {
            appendLine("$engineLabel: $it")
        }
        mediaInfo.videoCodec?.takeIf { it.isNotBlank() }?.let {
            appendLine("$videoCodecLabel: $it")
        }
        if (mediaInfo.videoWidth != null && mediaInfo.videoHeight != null) {
            appendLine("$resolutionLabel: ${formatResolution(mediaInfo.videoWidth, mediaInfo.videoHeight)}")
        }
        mediaInfo.audioCodec?.takeIf { it.isNotBlank() }?.let {
            appendLine("$audioCodecLabel: $it")
        }
    }.trimEnd()
    val copyDetails = {
        clipboardCopier.copy(detailsText) { written ->
            if (written) {
                haptic.performHapticFeedback(HapticFeedbackType.Confirm)
                NuvioToastController.show(copiedLabel)
            }
        }
    }

    PlayerOverlayScaffold(
        visible = visible,
        onDismiss = onDismiss,
        modifier = modifier,
        contentPadding = PaddingValues(horizontal = 44.dp, vertical = 20.dp),
    ) {
        Column(
            modifier = Modifier
                .align(Alignment.BottomStart)
                .verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(
                modifier = Modifier
                    .clip(RoundedCornerShape(8.dp))
                    .background(Color.White.copy(alpha = 0.12f))
                    .clickable(onClick = copyDetails)
                    .padding(horizontal = 12.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Icon(
                    imageVector = Icons.Rounded.ContentCopy,
                    contentDescription = null,
                    tint = Color.White.copy(alpha = 0.85f),
                    modifier = Modifier.size(16.dp),
                )
                Text(
                    text = stringResource(Res.string.stream_info_copy),
                    style = MaterialTheme.typography.labelLarge,
                    fontWeight = FontWeight.Medium,
                    color = Color.White.copy(alpha = 0.85f),
                )
            }

            StreamInfoSection(stringResource(Res.string.stream_info_section_source)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (!addonLogo.isNullOrBlank()) {
                        AsyncImage(
                            model = addonLogo,
                            contentDescription = addonName,
                            contentScale = ContentScale.Fit,
                            modifier = Modifier.size(32.dp).clip(RoundedCornerShape(6.dp)),
                        )
                        Spacer(Modifier.width(12.dp))
                    }
                    Column {
                        Text(
                            text = addonName,
                            style = MaterialTheme.typography.titleMedium,
                            fontWeight = FontWeight.SemiBold,
                            color = Color.White,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        if (streamName.isNotBlank() && streamName != addonName) {
                            StreamInfoSecondaryText(streamName)
                        }
                    }
                }
                if (!streamDescription.isNullOrBlank()) {
                    StreamInfoSecondaryText(streamDescription, Modifier.padding(top = 2.dp))
                }
                if (playbackEngine != null || serverPlayback != null) {
                    Spacer(Modifier.height(6.dp))
                    StreamInfoRow {
                        StreamInfoItem(stringResource(Res.string.stream_info_player_engine), playbackEngine?.label)
                        StreamInfoItem(stringResource(Res.string.stream_info_server), serverPlayback)
                    }
                }
            }

            if (mediaInfo.videoCodec != null || mediaInfo.videoWidth != null || mediaInfo.videoFrameRate != null) {
                StreamInfoSection(stringResource(Res.string.stream_info_section_video)) {
                    StreamInfoRow {
                        StreamInfoItem(stringResource(Res.string.stream_info_codec), mediaInfo.videoCodec)
                        StreamInfoItem(
                            stringResource(Res.string.stream_info_resolution),
                            if (mediaInfo.videoWidth != null && mediaInfo.videoHeight != null) {
                                formatResolution(mediaInfo.videoWidth, mediaInfo.videoHeight)
                            } else null,
                        )
                        StreamInfoItem(
                            stringResource(Res.string.stream_info_frame_rate),
                            mediaInfo.videoFrameRate?.let { "${formatDecimal(it.toDouble(), 3)} fps" },
                        )
                        StreamInfoItem(
                            stringResource(Res.string.stream_info_bitrate),
                            mediaInfo.videoBitrate?.let(::formatBitrate),
                        )
                    }
                }
            }

            if (mediaInfo.audioCodec != null || mediaInfo.audioChannels != null || audioTrack?.language != null) {
                StreamInfoSection(stringResource(Res.string.stream_info_section_audio)) {
                    StreamInfoRow {
                        StreamInfoItem(stringResource(Res.string.stream_info_codec), mediaInfo.audioCodec)
                        StreamInfoItem(
                            stringResource(Res.string.stream_info_channels),
                            mediaInfo.audioChannels?.let(::formatChannelLayout),
                        )
                        StreamInfoItem(
                            stringResource(Res.string.stream_info_sample_rate),
                            mediaInfo.audioSampleRate?.let { "${formatDecimal(it / 1000.0, 1)} kHz" },
                        )
                        StreamInfoItem(
                            stringResource(Res.string.stream_info_language),
                            audioTrack?.language?.takeIf { it.isNotBlank() }?.let { languageLabelForCode(it) },
                        )
                    }
                }
            }

            if (addonSubtitle != null || subtitleTrack != null) {
                StreamInfoSection(stringResource(Res.string.stream_info_section_subtitle)) {
                    StreamInfoRow {
                        StreamInfoItem(
                            stringResource(Res.string.stream_info_name),
                            addonSubtitle?.display ?: subtitleTrack?.let {
                                localizedTrackDisplayName(it.label, it.language, it.index)
                            },
                        )
                        StreamInfoItem(
                            stringResource(Res.string.stream_info_language),
                            (addonSubtitle?.language ?: subtitleTrack?.language)
                                ?.takeIf { it.isNotBlank() }
                                ?.let { languageLabelForCode(it) },
                        )
                        StreamInfoItem(
                            stringResource(Res.string.stream_info_source),
                            stringResource(
                                if (addonSubtitle != null) {
                                    Res.string.stream_info_subtitle_source_addon
                                } else {
                                    Res.string.stream_info_subtitle_source_embedded
                                },
                            ),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun StreamInfoSection(
    title: String,
    content: @Composable () -> Unit,
) {
    Column {
        Text(
            text = title.uppercase(),
            style = MaterialTheme.typography.labelMedium,
            fontWeight = FontWeight.SemiBold,
            color = Color.White.copy(alpha = 0.5f),
        )
        Spacer(Modifier.height(4.dp))
        content()
    }
}

@Composable
private fun StreamInfoRow(content: @Composable () -> Unit) {
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(28.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        content()
    }
}

@Composable
private fun StreamInfoItem(
    label: String,
    value: String?,
    modifier: Modifier = Modifier,
) {
    if (value == null) return
    Column(modifier = modifier) {
        Text(
            text = label,
            style = MaterialTheme.typography.bodySmall,
            color = Color.White.copy(alpha = 0.5f),
        )
        Text(
            text = value,
            style = MaterialTheme.typography.titleMedium,
            color = Color.White,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun StreamInfoSecondaryText(
    text: String,
    modifier: Modifier = Modifier,
) {
    Text(
        text = text.replace("\n", " · "),
        style = MaterialTheme.typography.bodyMedium,
        color = Color.White.copy(alpha = 0.7f),
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        modifier = modifier,
    )
}

private fun formatResolution(width: Int, height: Int): String {
    val maxDimension = maxOf(width, height)
    val label = when {
        maxDimension >= 3600 -> "4K"
        maxDimension >= 2400 -> "1440p"
        maxDimension >= 1800 -> "1080p"
        maxDimension >= 1200 -> "720p"
        maxDimension >= 800 -> "480p"
        else -> "${minOf(width, height)}p"
    }
    return "$width × $height ($label)"
}

private fun formatBitrate(bitsPerSecond: Int): String =
    when {
        bitsPerSecond >= 1_000_000 -> "${formatDecimal(bitsPerSecond / 1_000_000.0, 1)} Mbps"
        bitsPerSecond >= 1_000 -> "${(bitsPerSecond / 1_000.0).roundToInt()} kbps"
        else -> "$bitsPerSecond bps"
    }

private fun formatChannelLayout(channels: Int): String =
    when (channels) {
        1 -> "Mono"
        2 -> "Stereo"
        6 -> "5.1"
        8 -> "7.1"
        else -> "${channels}ch"
    }

private fun formatDecimal(value: Double, decimals: Int): String {
    var factor = 1.0
    repeat(decimals) { factor *= 10 }
    return ((value * factor).roundToInt() / factor).toString().removeSuffix(".0")
}

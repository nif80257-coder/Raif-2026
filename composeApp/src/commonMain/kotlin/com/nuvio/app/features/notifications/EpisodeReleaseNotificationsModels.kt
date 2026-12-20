package com.nuvio.app.features.notifications

import com.nuvio.app.core.i18n.localizedSeasonEpisodeCode
import com.nuvio.app.core.i18n.localizedUiText
import com.nuvio.app.core.time.parseEpisodeReleaseLocalDate
import kotlinx.serialization.Serializable
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.notifications_episode_release_body_code
import nuvio.composeapp.generated.resources.notifications_episode_release_body_code_title
import nuvio.composeapp.generated.resources.notifications_episode_release_body_generic
import nuvio.composeapp.generated.resources.notifications_episode_release_body_title
import org.jetbrains.compose.resources.getString
import kotlin.math.abs

data class EpisodeReleaseNotificationsUiState(
    val isEnabled: Boolean = false,
    val isLoading: Boolean = false,
    val permissionGranted: Boolean = false,
    val scheduledCount: Int = 0,
    val testTargetTitle: String? = null,
    val isSendingTest: Boolean = false,
    val statusMessage: String? = null,
    val errorMessage: String? = null,
)

@Serializable
internal data class StoredEpisodeReleaseNotificationsPayload(
    val enabled: Boolean = false,
    val followedShows: List<TrackedFollowedShow> = emptyList(),
)

@Serializable
internal data class TrackedFollowedShow(
    val contentId: String,
    val contentType: String,
    val followedOnIsoDate: String,
    val notificationsEnabled: Boolean = true,
)

internal data class EpisodeReleaseNotificationRequest(
    val requestId: String,
    val notificationTitle: String,
    val notificationBody: String,
    val releaseDateIso: String,
    val deepLinkUrl: String,
    val backdropUrl: String? = null,
)

internal const val EpisodeReleaseNotificationHour = 9
internal const val EpisodeReleaseNotificationMinute = 0
internal const val MinReasonableSavedAtEpochMs = 946684800000L

internal fun buildTrackedShowKey(
    type: String,
    id: String,
): String = "${normalizeSeriesType(type)}:${id.trim()}"

internal fun normalizeSeriesType(type: String): String = when (type.trim().lowercase()) {
    "tv", "show", "series", "tvshow" -> "series"
    else -> type.trim().lowercase()
}

internal fun isSeriesLibraryType(type: String): Boolean = normalizeSeriesType(type) == "series"

internal fun releaseDateIso(rawValue: String?): String? {
    return parseEpisodeReleaseLocalDate(rawValue)
}

internal fun buildEpisodeReleaseNotificationId(
    profileId: Int,
    contentType: String,
    contentId: String,
    episodeId: String,
    releaseDateIso: String,
): String {
    val contentHash = abs(buildTrackedShowKey(contentType, contentId).hashCode())
    val episodeHash = abs(episodeId.trim().ifBlank { releaseDateIso }.hashCode())
    return "episode-release-$profileId-$contentHash-$episodeHash-$releaseDateIso"
}

internal fun buildEpisodeReleaseNotificationBody(
    seasonNumber: Int?,
    episodeNumber: Int?,
    episodeTitle: String?,
): String {
    val code = localizedSeasonEpisodeCode(
        seasonNumber = seasonNumber,
        episodeNumber = episodeNumber,
    ).orEmpty()
    val title = episodeTitle?.trim().takeUnless { it.isNullOrBlank() }

    return when {
        code.isNotBlank() && title != null ->
            localizedUiText("$code • $title is out now") {
                getString(Res.string.notifications_episode_release_body_code_title, code, title)
            }
        code.isNotBlank() ->
            localizedUiText("$code is out now") {
                getString(Res.string.notifications_episode_release_body_code, code)
            }
        title != null ->
            localizedUiText("$title is out now") {
                getString(Res.string.notifications_episode_release_body_title, title)
            }
        else ->
            localizedUiText("A new episode is out now") {
                getString(Res.string.notifications_episode_release_body_generic)
            }
    }
}

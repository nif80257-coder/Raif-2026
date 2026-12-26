package com.nuvio.app.features.profiles

import co.touchlab.kermit.Logger
import com.nuvio.app.core.concurrent.runCatchingCancellable
import com.nuvio.app.core.auth.AuthRepository
import com.nuvio.app.core.auth.AuthState
import com.nuvio.app.core.auth.isAnonymous
import com.nuvio.app.core.diagnostics.LaunchDiagnostics
import com.nuvio.app.core.network.ServerConfigurationRepository
import com.nuvio.app.core.network.SupabaseProvider
import com.nuvio.app.core.poster.CustomPosterUrlRepository
import com.nuvio.app.core.sync.ProfileSettingsSync
import com.nuvio.app.core.sync.putSyncOriginClientId
import com.nuvio.app.core.tracking.ensureTrackingProvidersRegistered
import com.nuvio.app.features.addons.AddonCatalogExtraValues
import com.nuvio.app.features.addons.AddonCustomNames
import com.nuvio.app.features.addons.AddonSilentSourceMemory
import com.nuvio.app.features.streams.AddonSpeedMemory
import com.nuvio.app.features.addons.AddonPauseExceptions
import com.nuvio.app.features.addons.AddonRepository
import com.nuvio.app.features.collection.CollectionMobileSettingsRepository
import com.nuvio.app.features.collection.CollectionRepository
import com.nuvio.app.features.downloads.DownloadsRepository
import com.nuvio.app.features.details.MetaScreenSettingsRepository
import com.nuvio.app.features.player.SubtitleListCache
import com.nuvio.app.features.home.HomeCatalogSettingsRepository
import com.nuvio.app.features.home.HomeRepository
import com.nuvio.app.core.ui.CardDepthStyleRepository
import com.nuvio.app.core.ui.PosterCardStyleRepository
import com.nuvio.app.features.library.LibraryRepository
import com.nuvio.app.features.library.LibraryDisplaySettingsRepository
import com.nuvio.app.features.mdblist.MdbListSettingsRepository
import com.nuvio.app.features.notifications.EpisodeReleaseNotificationsRepository
import com.nuvio.app.features.p2p.P2pSettingsRepository
import com.nuvio.app.features.player.PlayerSettingsRepository
import com.nuvio.app.features.plugins.PluginRepository
import com.nuvio.app.features.search.SearchHistoryRepository
import com.nuvio.app.features.search.SearchRepository
import com.nuvio.app.features.servers.ServerRepository
import com.nuvio.app.features.settings.ThemeSettingsRepository
import com.nuvio.app.features.streams.StreamBadgeSettingsRepository
import com.nuvio.app.features.tracking.TrackingProviderRegistry
import com.nuvio.app.features.tracking.TrackingSettingsRepository
import com.nuvio.app.features.tmdb.TmdbSettingsRepository
import com.nuvio.app.features.watched.WatchedRepository
import com.nuvio.app.features.watchprogress.ContinueWatchingPreferencesRepository
import com.nuvio.app.features.watchprogress.WatchProgressRepository
import io.github.jan.supabase.postgrest.postgrest
import io.github.jan.supabase.postgrest.rpc
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.yield
import com.nuvio.app.core.i18n.localizedUiText
import kotlinx.serialization.Serializable
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.encodeToJsonElement
import kotlinx.serialization.json.put
import nuvio.composeapp.generated.resources.*
import org.jetbrains.compose.resources.StringResource
import org.jetbrains.compose.resources.getString

@Serializable
private data class StoredProfilePayload(
    val userId: String,
    val activeProfileIndex: Int = 1,
    val hasEverSelectedProfile: Boolean = false,
    val rememberLastProfileEnabled: Boolean = false,
    val profiles: List<NuvioProfile> = emptyList(),
)

object ProfileRepository {
    private val scope = com.nuvio.app.core.concurrent.appScope(Dispatchers.Default)
    private val log = Logger.withTag("ProfileRepository")
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    /** The first pause of a safe start, so the gate draws before the first store is read. */
    private const val SafeStartInitialDelayMs = 600L

    /** The pause between two stores in a safe start: long enough for the gate to draw a frame. */
    private const val SafeStartStepDelayMs = 120L

    /**
     * How long the profile's stores wait after the profile is entered.
     *
     * They belong to the screens behind the gate, not to the gate: starting them in the same pass as
     * the access code was the heaviest thing a launch did before its first frame, and it was the only
     * thing between "the code was accepted" and "the app closed". After this pause the main screen is
     * already on, so a store that ends the process cannot end the entry with it.
     */
    private const val ProfileSwitchSettleDelayMs = 1_200L
    private fun localizedString(resource: StringResource, fallback: String): String =
        localizedUiText(fallback) { getString(resource) }

    private val _state = MutableStateFlow(ProfileState())
    val state: StateFlow<ProfileState> = _state.asStateFlow()

    private var activeProfileIndex: Int = 1
    private var loadedCacheForUserId: String? = null

    val activeProfileId: Int get() = activeProfileIndex

    fun setRememberLastProfileEnabled(enabled: Boolean) {
        if (_state.value.rememberLastProfileEnabled == enabled) return

        _state.value = _state.value.copy(rememberLastProfileEnabled = enabled)
        persist()
    }

    internal fun storedAccountUserId(): String? =
        decodeStoredPayload()?.userId?.takeIf(String::isNotBlank)

    fun loadCachedProfiles(): Boolean {
        val stored = decodeStoredPayload() ?: return false
        loadedCacheForUserId = stored.userId
        applyStoredPayload(stored)
        ThemeSettingsRepository.onProfileChanged()
        return _state.value.profiles.isNotEmpty()
    }

    fun ensureLoaded(userId: String) {
        if (loadedCacheForUserId == userId && _state.value.isLoaded) return

        val stored = decodeStoredPayload()
        loadedCacheForUserId = userId
        if (stored == null) {
            _state.value = ProfileState()
            activeProfileIndex = 1
            return
        }

        if (stored.userId != userId) {
            _state.value = ProfileState()
            activeProfileIndex = 1
            return
        }

        applyStoredPayload(stored)
    }

    fun clearInMemory() {
        loadedCacheForUserId = null
        activeProfileIndex = 1
        _state.value = ProfileState()
    }

    suspend fun pullProfiles() {
        val authState = AuthRepository.state.value as? AuthState.Authenticated ?: return
        if (authState.isAnonymous || !ServerConfigurationRepository.active.value.isCustom) {
            ensureLoaded(authState.userId)
            if (!_state.value.isLoaded) {
                _state.value = _state.value.copy(isLoaded = true)
            }
            return
        }
        try {
            val result = SupabaseProvider.client.postgrest.rpc("sync_pull_profiles")
            val profiles = result.decodeList<NuvioProfile>()
            _state.value = _state.value.copy(
                profiles = profiles.sortedBy { it.profileIndex },
                isLoaded = true,
                activeProfile = profiles.find { it.profileIndex == activeProfileIndex }
                    ?: profiles.firstOrNull(),
            )
            val active = _state.value.activeProfile
            if (active != null) {
                activeProfileIndex = active.profileIndex
            }
            persist()
        } catch (e: Throwable) {
            if (AuthRepository.signOutIfSessionInvalid(e, "Profile pull")) return
            log.e(e) { "Failed to pull profiles" }
            if (!_state.value.isLoaded) {
                _state.value = _state.value.copy(isLoaded = true)
            }
        }
    }

    /**
     * Selects [profileIndex] and restarts every repository that belongs to a profile.
     *
     * The active profile is published here, on the caller's thread, so the screen that asked for it
     * can draw at once. The thirty restarts below are not: each one reads its own store and parses
     * its own JSON, and doing that on the thread that draws the gate is what froze the profile
     * screen the moment the access code was accepted — long enough for the system to close the app
     * with no exception at all, which is why guarding alone did not stop it.
     *
     * So they now start in the repository's own scope after the main screen is drawn, one recorded
     * step at a time: a store that cannot be read leaves its screen at its defaults and named in the
     * launch trail, and a store that ends the process can no longer end the launch's entry.
     */
    fun selectProfile(profileIndex: Int) {
        // The gate writes this before the stores start: if the process is taken down while one of
        // them runs, the trail names the profile switch rather than the screen that asked for it.
        LaunchDiagnostics.recordStage("profile:$profileIndex")
        activeProfileIndex = profileIndex
        val selectedProfile = _state.value.profiles.find { it.profileIndex == profileIndex }
        _state.value = _state.value.copy(
            activeProfile = selectedProfile,
            hasEverSelectedProfile = selectedProfile != null || _state.value.hasEverSelectedProfile,
        )
        switchProfileStep("persist") { persist() }
        // Not in the pass the access code finishes in: the gate is told the profile is active at once,
        // and the thirty stores start after the main screen is drawn. Whatever one of them does, it can
        // no longer happen before the first frame of the screen the code unlocks.
        LaunchDiagnostics.recordStage("profile switch deferred")
        scope.launch {
            delay(ProfileSwitchSettleDelayMs)
            // The stores keep the queue they were written for; only the moment they start is moved,
            // so nothing they touch is reached from a thread it was not written for.
            withContext(Dispatchers.Main) { startProfileScopedRepositories(profileIndex) }
        }
    }

    /**
     * The thirty stores that belong to a profile, each one restarted on a pass of its own.
     *
     * In a safe start — two launches in a row that ended before the home screen — the pass waits
     * first so the gate draws, and every store waits long enough for a frame between them. A store
     * that ends the process is then named by the stage written before it, instead of taking the launch
     * down before anything at all is drawn. The price is a switch that takes a few seconds longer, and
     * it is paid only while the app is recovering.
     */
    private suspend fun startProfileScopedRepositories(profileIndex: Int) {
        val paced = LaunchDiagnostics.consecutiveFailedLaunches() >= 2
        if (paced) delay(SafeStartInitialDelayMs)
        switchProfileStep("poster urls") { CustomPosterUrlRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("watched") { WatchedRepository.onProfileChanged(profileIndex) }
        profileSwitchPause(paced)
        switchProfileStep("tracking settings") { TrackingSettingsRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("tracking providers") { ensureTrackingProvidersRegistered() }
        profileSwitchPause(paced)
        switchProfileStep("tracking registry") { TrackingProviderRegistry.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("library") { LibraryRepository.onProfileChanged(profileIndex) }
        profileSwitchPause(paced)
        switchProfileStep("library display") { LibraryDisplaySettingsRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("watch progress") { WatchProgressRepository.onProfileChanged(profileIndex) }
        profileSwitchPause(paced)
        switchProfileStep("addons") { AddonRepository.onProfileChanged(profileIndex) }
        profileSwitchPause(paced)
        if (com.nuvio.app.core.build.AppFeaturePolicy.pluginsEnabled) {
            switchProfileStep("plugins") { PluginRepository.onProfileChanged(profileIndex) }
            profileSwitchPause(paced)
        }
        switchProfileStep("theme") { ThemeSettingsRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("poster cards") { PosterCardStyleRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("card depth") { CardDepthStyleRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("player settings") { PlayerSettingsRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("stream badges") { StreamBadgeSettingsRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("p2p settings") { P2pSettingsRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("home catalogs") { HomeCatalogSettingsRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("home") { HomeRepository.clear() }
        profileSwitchPause(paced)
        switchProfileStep("meta screen") { MetaScreenSettingsRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("episode shuffle") {
            com.nuvio.app.features.shuffle.EpisodeShuffleRepository.onProfileChanged()
        }
        profileSwitchPause(paced)
        switchProfileStep("continue watching preferences") {
            ContinueWatchingPreferencesRepository.onProfileChanged()
        }
        profileSwitchPause(paced)
        switchProfileStep("continue watching cache") {
            com.nuvio.app.features.watchprogress.ContinueWatchingEnrichmentCache.onProfileChanged()
        }
        profileSwitchPause(paced)
        switchProfileStep("release notifications") { EpisodeReleaseNotificationsRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("upcoming episodes") {
            com.nuvio.app.features.notifications.UpcomingEpisodesRepository.onProfileChanged()
        }
        profileSwitchPause(paced)
        switchProfileStep("tmdb") { TmdbSettingsRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("mdblist") { MdbListSettingsRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("search history") { SearchHistoryRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("search") { SearchRepository.reset() }
        profileSwitchPause(paced)
        switchProfileStep("collections") { CollectionRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("collection settings") { CollectionMobileSettingsRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("downloads") { DownloadsRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("servers") { ServerRepository.onProfileChanged() }
        profileSwitchPause(paced)
        switchProfileStep("profile settings sync") { ProfileSettingsSync.onProfileChanged() }
    }

    /** Ends one pass of a profile switch: a frame in an ordinary launch, a longer pause in a safe start. */
    private suspend fun profileSwitchPause(paced: Boolean) {
        if (paced) delay(SafeStartStepDelayMs) else yield()
    }

    suspend fun pushProfiles(profiles: List<ProfilePushPayload>) {
        val authState = AuthRepository.state.value as? AuthState.Authenticated ?: return
        if (authState.isAnonymous || !ServerConfigurationRepository.active.value.isCustom) {
            applyPayloadsLocally(profiles)
            return
        }
        try {
            val params = buildJsonObject {
                put("p_client_max_profiles", MAX_PROFILES)
                put("p_profiles", json.encodeToJsonElement(profiles))
                putSyncOriginClientId()
            }
            SupabaseProvider.client.postgrest.rpc("sync_push_profiles", params)
            pullProfiles()
        } catch (e: Throwable) {
            if (AuthRepository.signOutIfSessionInvalid(e, "Profile push")) return
            log.e(e) { "Failed to push profiles" }
        }
    }

    suspend fun createProfile(
        name: String,
        avatarColorHex: String,
        avatarId: String? = null,
        avatarUrl: String? = null,
        usesPrimaryAddons: Boolean = false,
    ) {
        val existing = _state.value.profiles
        val nextIndex = ((1..MAX_PROFILES).toSet() - existing.map { it.profileIndex }.toSet()).minOrNull() ?: return

        val allPayloads = existing.map { profile ->
            ProfilePushPayload(
                profileIndex = profile.profileIndex,
                name = profile.name,
                avatarColorHex = profile.avatarColorHex,
                usesPrimaryAddons = profile.usesPrimaryAddons,
                usesPrimaryPlugins = profile.usesPrimaryPlugins,
                avatarId = profile.avatarId,
                avatarUrl = profile.avatarUrl,
                profileBackgroundId = profile.profileBackgroundId,
                profileBackgroundUrl = profile.profileBackgroundUrl,
            )
        } + ProfilePushPayload(
            profileIndex = nextIndex,
            name = name,
            avatarColorHex = avatarColorHex,
            usesPrimaryAddons = usesPrimaryAddons,
            avatarId = avatarId,
            avatarUrl = avatarUrl,
        )

        pushProfiles(allPayloads)
    }

    suspend fun updateProfile(
        profileIndex: Int,
        name: String,
        avatarColorHex: String,
        avatarId: String? = null,
        avatarUrl: String? = null,
        profileBackgroundId: String? = null,
        profileBackgroundUrl: String? = null,
        usesPrimaryAddons: Boolean = false,
    ) {
        val allPayloads = _state.value.profiles.map { profile ->
            if (profile.profileIndex == profileIndex) {
                ProfilePushPayload(
                    profileIndex = profileIndex,
                    name = name,
                    avatarColorHex = avatarColorHex,
                    usesPrimaryAddons = usesPrimaryAddons,
                    avatarId = avatarId,
                    avatarUrl = avatarUrl,
                    profileBackgroundId = profileBackgroundId,
                    profileBackgroundUrl = profileBackgroundUrl,
                )
            } else {
                ProfilePushPayload(
                    profileIndex = profile.profileIndex,
                    name = profile.name,
                    avatarColorHex = profile.avatarColorHex,
                    usesPrimaryAddons = profile.usesPrimaryAddons,
                    usesPrimaryPlugins = profile.usesPrimaryPlugins,
                    avatarId = profile.avatarId,
                    avatarUrl = profile.avatarUrl,
                    profileBackgroundId = profile.profileBackgroundId,
                    profileBackgroundUrl = profile.profileBackgroundUrl,
                )
            }
        }

        pushProfiles(allPayloads)
    }

    suspend fun deleteProfile(profileIndex: Int) {
        // The exceptions belong to the profile's own add-on list; a profile that comes back with
        // the same index must not inherit pauses it never asked for.
        AddonPauseExceptions.clear(profileIndex)
        // The names the viewer gave the sources belong to the profile's own add-on list.
        AddonCustomNames.clear(profileIndex)
        // So do the catalog values chosen on those sources.
        AddonCatalogExtraValues.clearProfile(profileIndex)
        // The measured source speeds belong to the profile's own add-on list as well.
        AddonSpeedMemory.clear(profileIndex)
        // So do the counts of sources that answered with nothing.
        AddonSilentSourceMemory.clear(profileIndex)
        // And the subtitle lists kept for the profile's episodes.
        SubtitleListCache.clear(profileIndex)
        if (AuthRepository.state.value.isAnonymous || !ServerConfigurationRepository.active.value.isCustom) {
            val remaining = _state.value.profiles.filter { it.profileIndex != profileIndex }
            ProfilePinCacheStorage.removePayload(profileIndex)
            ServerRepository.removeProfile(profileIndex)
            _state.value = _state.value.copy(
                profiles = remaining,
                activeProfile = if (_state.value.activeProfile?.profileIndex == profileIndex) remaining.firstOrNull() else _state.value.activeProfile,
            )
            val active = _state.value.activeProfile
            if (active != null) {
                activeProfileIndex = active.profileIndex
            }
            persist()
            return
        }
        try {
            val params = buildJsonObject {
                put("p_profile_id", profileIndex)
                putSyncOriginClientId()
            }
            SupabaseProvider.client.postgrest.rpc("sync_delete_profile_data", params)
            ServerRepository.removeProfile(profileIndex)
            pullProfiles()
        } catch (e: Throwable) {
            if (AuthRepository.signOutIfSessionInvalid(e, "Profile delete")) return
            log.e(e) { "Failed to delete profile $profileIndex" }
        }
    }

    suspend fun verifyPin(profileIndex: Int, pin: String): PinVerifyResult {
        if (AuthRepository.state.value !is AuthState.Authenticated || !ServerConfigurationRepository.active.value.isCustom) {
            return verifyPinLocally(profileIndex, pin)
        }

        return runCatchingCancellable {
            val params = buildJsonObject {
                put("p_profile_id", profileIndex)
                put("p_pin", pin)
            }
            val result = SupabaseProvider.client.postgrest.rpc("verify_profile_pin", params)
            result.decodeSingle<PinVerifyResult>().also { verifyResult ->
                if (verifyResult.unlocked) {
                    pullProfiles()
                    rememberVerifiedPin(profileIndex = profileIndex, pin = pin)
                }
            }
        }.getOrElse { e ->
            log.e(e) { "Failed to verify pin" }
            verifyPinLocally(profileIndex, pin)
        }
    }

    suspend fun setPin(profileIndex: Int, pin: String, currentPin: String? = null): PinVerifyResult {
        if (!ServerConfigurationRepository.active.value.isCustom) {
            return setPinLocally(profileIndex, pin, currentPin)
        }
        if (AuthRepository.state.value !is AuthState.Authenticated) {
            return PinVerifyResult(unlocked = false, message = getString(Res.string.profile_pin_set_requires_internet))
        }

        return runCatchingCancellable {
            val params = buildJsonObject {
                put("p_profile_id", profileIndex)
                put("p_pin", pin)
                currentPin?.let { put("p_current_pin", it) }
            }
            SupabaseProvider.client.postgrest.rpc("set_profile_pin", params)
            pullProfiles()
            rememberVerifiedPin(profileIndex = profileIndex, pin = pin)
            PinVerifyResult(unlocked = true)
        }.onFailure { e ->
            log.e(e) { "Failed to set pin" }
        }.getOrElse {
            PinVerifyResult(unlocked = false, message = getString(Res.string.profile_pin_set_failed))
        }
    }

    suspend fun clearPin(profileIndex: Int, currentPin: String? = null): PinVerifyResult {
        if (!ServerConfigurationRepository.active.value.isCustom) {
            return clearPinLocally(profileIndex, currentPin)
        }
        if (AuthRepository.state.value !is AuthState.Authenticated) {
            return PinVerifyResult(unlocked = false, message = getString(Res.string.profile_pin_clear_requires_internet))
        }

        return runCatchingCancellable {
            val params = buildJsonObject {
                put("p_profile_id", profileIndex)
                currentPin?.let { put("p_current_pin", it) }
            }
            SupabaseProvider.client.postgrest.rpc("clear_profile_pin", params)
            pullProfiles()
            ProfilePinCacheStorage.removePayload(profileIndex)
            PinVerifyResult(unlocked = true)
        }.onFailure { e ->
            log.e(e) { "Failed to clear pin" }
        }.getOrElse {
            PinVerifyResult(unlocked = false, message = getString(Res.string.profile_pin_clear_failed))
        }
    }

    suspend fun clearPinWithPassword(profileIndex: Int, accountPassword: String) {
        runCatchingCancellable {
            val params = buildJsonObject {
                put("p_account_password", accountPassword)
                put("p_profile_id", profileIndex)
            }
            SupabaseProvider.client.postgrest.rpc("clear_profile_pin_with_account_password", params)
            pullProfiles()
            ProfilePinCacheStorage.removePayload(profileIndex)
        }.onFailure { e ->
            log.e(e) { "Failed to clear pin with password" }
        }
    }

    suspend fun pullProfileLocks(): List<ProfileLockState> {
        if (!ServerConfigurationRepository.active.value.isCustom) {
            return _state.value.profiles.map { profile ->
                ProfileLockState(profileIndex = profile.profileIndex, pinEnabled = profile.pinEnabled)
            }
        }
        return runCatchingCancellable {
            val result = SupabaseProvider.client.postgrest.rpc("sync_pull_profile_locks")
            result.decodeList<ProfileLockState>()
        }.getOrElse { e ->
            log.e(e) { "Failed to pull profile locks" }
            emptyList()
        }
    }

    private fun setPinLocally(profileIndex: Int, pin: String, currentPin: String?): PinVerifyResult {
        val profile = _state.value.profiles.firstOrNull { it.profileIndex == profileIndex }
            ?: return PinVerifyResult(unlocked = false, message = localizedString(Res.string.profile_pin_set_failed, "Couldn't set PIN. Try again."))
        if (profile.pinEnabled) {
            val verified = currentPin?.let { verifyPinLocally(profileIndex, it) }
                ?: return PinVerifyResult(unlocked = false, message = localizedString(Res.string.profile_pin_set_failed, "Couldn't set PIN. Try again."))
            if (!verified.unlocked) return verified
        }
        rememberVerifiedPin(profileIndex, pin)
        updateLocalPinState(profileIndex, enabled = true)
        return PinVerifyResult(unlocked = true)
    }

    private fun clearPinLocally(profileIndex: Int, currentPin: String?): PinVerifyResult {
        val profile = _state.value.profiles.firstOrNull { it.profileIndex == profileIndex }
            ?: return PinVerifyResult(unlocked = false, message = localizedString(Res.string.profile_pin_clear_failed, "Couldn't remove PIN lock. Try again."))
        if (profile.pinEnabled) {
            val verified = currentPin?.let { verifyPinLocally(profileIndex, it) }
                ?: return PinVerifyResult(unlocked = false, message = localizedString(Res.string.profile_pin_clear_failed, "Couldn't remove PIN lock. Try again."))
            if (!verified.unlocked) return verified
        }
        ProfilePinCacheStorage.removePayload(profileIndex)
        updateLocalPinState(profileIndex, enabled = false)
        return PinVerifyResult(unlocked = true)
    }

    private fun updateLocalPinState(profileIndex: Int, enabled: Boolean) {
        val profiles = _state.value.profiles.map { profile ->
            if (profile.profileIndex == profileIndex) profile.copy(pinEnabled = enabled) else profile
        }
        _state.value = _state.value.copy(
            profiles = profiles,
            activeProfile = profiles.find { it.profileIndex == activeProfileIndex },
        )
        persist()
    }

    private fun applyPayloadsLocally(payloads: List<ProfilePushPayload>) {
        val authState = AuthRepository.state.value as? AuthState.Authenticated ?: return
        val existingByIndex = _state.value.profiles.associateBy(NuvioProfile::profileIndex)
        val profiles = payloads.map { p ->
            val existing = existingByIndex[p.profileIndex]
            NuvioProfile(
                id = existing?.id.orEmpty(),
                userId = authState.userId,
                profileIndex = p.profileIndex,
                name = p.name,
                avatarColorHex = p.avatarColorHex,
                avatarId = p.avatarId,
                avatarUrl = p.avatarUrl,
                profileBackgroundId = p.profileBackgroundId,
                profileBackgroundUrl = p.profileBackgroundUrl,
                usesPrimaryAddons = p.usesPrimaryAddons,
                usesPrimaryPlugins = p.usesPrimaryPlugins,
                pinEnabled = existing?.pinEnabled ?: false,
                createdAt = existing?.createdAt.orEmpty(),
                updatedAt = existing?.updatedAt.orEmpty(),
            )
        }.sortedBy { it.profileIndex }
        _state.value = _state.value.copy(
            profiles = profiles,
            isLoaded = true,
            activeProfile = profiles.find { it.profileIndex == activeProfileIndex } ?: profiles.firstOrNull(),
        )
        val active = _state.value.activeProfile
        if (active != null) {
            activeProfileIndex = active.profileIndex
        }
        syncPinCache(profiles)
        persist()
    }

    private fun decodeStoredPayload(): StoredProfilePayload? {
        val payload = ProfileStorage.loadPayload().orEmpty().trim()
        if (payload.isEmpty()) return null

        return runCatchingCancellable {
            json.decodeFromString<StoredProfilePayload>(payload)
        }.getOrNull()
    }

    private fun applyStoredPayload(stored: StoredProfilePayload) {
        val profiles = stored.profiles.sortedBy { it.profileIndex }
        activeProfileIndex = stored.activeProfileIndex
        _state.value = ProfileState(
            profiles = profiles,
            activeProfile = profiles.find { it.profileIndex == activeProfileIndex } ?: profiles.firstOrNull(),
            isLoaded = profiles.isNotEmpty(),
            hasEverSelectedProfile = stored.hasEverSelectedProfile,
            rememberLastProfileEnabled = stored.rememberLastProfileEnabled,
        )
        _state.value.activeProfile?.let { activeProfileIndex = it.profileIndex }
        syncPinCache(profiles)
    }

    private fun rememberVerifiedPin(profileIndex: Int, pin: String) {
        val profile = _state.value.profiles.find { it.profileIndex == profileIndex }
        val salt = generateProfilePinSalt()
        val payload = CachedProfilePinPayload(
            salt = salt,
            digest = hashProfilePin(profileIndex = profileIndex, salt = salt, pin = pin),
            profileUpdatedAt = profile?.updatedAt.orEmpty(),
        )
        ProfilePinCacheStorage.savePayload(profileIndex, json.encodeToString(payload))
    }

    private fun verifyPinLocally(profileIndex: Int, pin: String): PinVerifyResult {
        val profile = _state.value.profiles.find { it.profileIndex == profileIndex }
        if (profile?.pinEnabled != true) {
            return PinVerifyResult(unlocked = true)
        }

        val payload = ProfilePinCacheStorage.loadPayload(profileIndex).orEmpty().trim()
        if (payload.isEmpty()) {
            return PinVerifyResult(
                unlocked = false,
                message = localizedString(
                    Res.string.profile_pin_offline_verification_requires_online,
                    "This PIN can't be verified offline on this device yet. Connect once and unlock it online first.",
                ),
            )
        }

        val cached = runCatchingCancellable {
            json.decodeFromString<CachedProfilePinPayload>(payload)
        }.getOrNull() ?: return PinVerifyResult(
            unlocked = false,
            message = localizedString(
                    Res.string.profile_pin_offline_verification_requires_online,
                    "This PIN can't be verified offline on this device yet. Connect once and unlock it online first.",
                ),
        )

        if (
            cached.profileUpdatedAt.isNotBlank() &&
            profile.updatedAt.isNotBlank() &&
            cached.profileUpdatedAt != profile.updatedAt
        ) {
            ProfilePinCacheStorage.removePayload(profileIndex)
            return PinVerifyResult(
                unlocked = false,
                message = localizedString(
                    Res.string.profile_pin_changed_requires_refresh,
                    "This profile PIN changed. Connect once to refresh the lock on this device.",
                ),
            )
        }

        val digest = hashProfilePin(profileIndex = profileIndex, salt = cached.salt, pin = pin)
        return if (digest == cached.digest) {
            PinVerifyResult(unlocked = true)
        } else {
            PinVerifyResult(unlocked = false, message = localizedString(Res.string.pin_incorrect, "Incorrect PIN"))
        }
    }

    private fun syncPinCache(profiles: List<NuvioProfile>) {
        val profilesByIndex = profiles.associateBy { it.profileIndex }
        for (profileIndex in 1..MAX_PROFILES) {
            val profile = profilesByIndex[profileIndex]
            if (profile == null || !profile.pinEnabled) {
                ProfilePinCacheStorage.removePayload(profileIndex)
                continue
            }

            val raw = ProfilePinCacheStorage.loadPayload(profileIndex).orEmpty().trim()
            if (raw.isEmpty()) continue

            val cached = runCatchingCancellable {
                json.decodeFromString<CachedProfilePinPayload>(raw)
            }.getOrNull() ?: run {
                ProfilePinCacheStorage.removePayload(profileIndex)
                continue
            }

            if (
                cached.profileUpdatedAt.isNotBlank() &&
                profile.updatedAt.isNotBlank() &&
                cached.profileUpdatedAt != profile.updatedAt
            ) {
                ProfilePinCacheStorage.removePayload(profileIndex)
            }
        }
    }

    private fun persist() {
        val authState = AuthRepository.state.value as? AuthState.Authenticated ?: return
        val state = _state.value
        ProfileStorage.savePayload(
            json.encodeToString(
                StoredProfilePayload(
                    userId = authState.userId,
                    activeProfileIndex = activeProfileIndex,
                    hasEverSelectedProfile = state.hasEverSelectedProfile,
                    rememberLastProfileEnabled = state.rememberLastProfileEnabled,
                    profiles = state.profiles,
                ),
            ),
        )
    }
}

@kotlinx.serialization.Serializable
data class ProfileLockState(
    @kotlinx.serialization.SerialName("profile_index") val profileIndex: Int,
    @kotlinx.serialization.SerialName("pin_enabled") val pinEnabled: Boolean = false,
    @kotlinx.serialization.SerialName("pin_locked_until") val pinLockedUntil: String? = null,
)


/**
 * Runs one repository's part of a profile switch, recording a failure instead of ending the process.
 *
 * The switch runs from the gate the moment a profile is entered, so a throw here is not a screen
 * that renders wrong — it is the app closing while the viewer waits for their library. Every step is
 * an optional store: one that cannot be read leaves its screen at its defaults, and the launch trail
 * names the step so the cause can be fixed rather than guessed at.
 */
private fun switchProfileStep(step: String, block: () -> Unit) {
    // Written before the store runs, not only when it fails: a process stopped without an
    // exception — a memory kill, a watchdog stop, a fault below the runtime — leaves no stack, and
    // the stage is then the only thing that says which store was running when it ended.
    LaunchDiagnostics.recordStage("switch:$step")
    val failure = runCatching(block).exceptionOrNull() ?: return
    LaunchDiagnostics.recordCrashText(
        "profile switch '$step' failed: ${failure::class.simpleName}: ${failure.message}",
    )
}

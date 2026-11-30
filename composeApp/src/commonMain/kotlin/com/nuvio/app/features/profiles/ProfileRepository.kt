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
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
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
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val log = Logger.withTag("ProfileRepository")
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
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
     * So they now run on the repository's own background scope, one recorded step at a time: a store
     * that cannot be read leaves its screen at its defaults and named in the launch trail, and the
     * gate keeps drawing while they load.
     */
    fun selectProfile(profileIndex: Int) {
        activeProfileIndex = profileIndex
        val selectedProfile = _state.value.profiles.find { it.profileIndex == profileIndex }
        _state.value = _state.value.copy(
            activeProfile = selectedProfile,
            hasEverSelectedProfile = selectedProfile != null || _state.value.hasEverSelectedProfile,
        )
        switchProfileStep("persist") { persist() }
        // On the main queue, where these stores already belong, but one step per pass with a yield
        // between them: the gate draws its next frame between two stores instead of after thirty.
        scope.launch(Dispatchers.Main) { startProfileScopedRepositories(profileIndex) }
    }

    /** The thirty stores that belong to a profile, each one restarted on a pass of its own. */
    private suspend fun startProfileScopedRepositories(profileIndex: Int) {
        switchProfileStep("poster urls") { CustomPosterUrlRepository.onProfileChanged() }
        yield()
        switchProfileStep("watched") { WatchedRepository.onProfileChanged(profileIndex) }
        yield()
        switchProfileStep("tracking settings") { TrackingSettingsRepository.onProfileChanged() }
        yield()
        switchProfileStep("tracking providers") { ensureTrackingProvidersRegistered() }
        yield()
        switchProfileStep("tracking registry") { TrackingProviderRegistry.onProfileChanged() }
        yield()
        switchProfileStep("library") { LibraryRepository.onProfileChanged(profileIndex) }
        yield()
        switchProfileStep("library display") { LibraryDisplaySettingsRepository.onProfileChanged() }
        yield()
        switchProfileStep("watch progress") { WatchProgressRepository.onProfileChanged(profileIndex) }
        yield()
        switchProfileStep("addons") { AddonRepository.onProfileChanged(profileIndex) }
        yield()
        if (com.nuvio.app.core.build.AppFeaturePolicy.pluginsEnabled) {
            switchProfileStep("plugins") { PluginRepository.onProfileChanged(profileIndex) }
            yield()
        }
        switchProfileStep("theme") { ThemeSettingsRepository.onProfileChanged() }
        yield()
        switchProfileStep("poster cards") { PosterCardStyleRepository.onProfileChanged() }
        yield()
        switchProfileStep("card depth") { CardDepthStyleRepository.onProfileChanged() }
        yield()
        switchProfileStep("player settings") { PlayerSettingsRepository.onProfileChanged() }
        yield()
        switchProfileStep("stream badges") { StreamBadgeSettingsRepository.onProfileChanged() }
        yield()
        switchProfileStep("p2p settings") { P2pSettingsRepository.onProfileChanged() }
        yield()
        switchProfileStep("home catalogs") { HomeCatalogSettingsRepository.onProfileChanged() }
        yield()
        switchProfileStep("home") { HomeRepository.clear() }
        yield()
        switchProfileStep("meta screen") { MetaScreenSettingsRepository.onProfileChanged() }
        yield()
        switchProfileStep("episode shuffle") {
            com.nuvio.app.features.shuffle.EpisodeShuffleRepository.onProfileChanged()
        }
        yield()
        switchProfileStep("continue watching preferences") {
            ContinueWatchingPreferencesRepository.onProfileChanged()
        }
        yield()
        switchProfileStep("continue watching cache") {
            com.nuvio.app.features.watchprogress.ContinueWatchingEnrichmentCache.onProfileChanged()
        }
        yield()
        switchProfileStep("release notifications") { EpisodeReleaseNotificationsRepository.onProfileChanged() }
        yield()
        switchProfileStep("tmdb") { TmdbSettingsRepository.onProfileChanged() }
        yield()
        switchProfileStep("mdblist") { MdbListSettingsRepository.onProfileChanged() }
        yield()
        switchProfileStep("search history") { SearchHistoryRepository.onProfileChanged() }
        yield()
        switchProfileStep("search") { SearchRepository.reset() }
        yield()
        switchProfileStep("collections") { CollectionRepository.onProfileChanged() }
        yield()
        switchProfileStep("collection settings") { CollectionMobileSettingsRepository.onProfileChanged() }
        yield()
        switchProfileStep("downloads") { DownloadsRepository.onProfileChanged() }
        yield()
        switchProfileStep("servers") { ServerRepository.onProfileChanged() }
        yield()
        switchProfileStep("profile settings sync") { ProfileSettingsSync.onProfileChanged() }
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
    val failure = runCatching(block).exceptionOrNull() ?: return
    LaunchDiagnostics.recordCrashText(
        "profile switch '$step' failed: ${failure::class.simpleName}: ${failure.message}",
    )
}

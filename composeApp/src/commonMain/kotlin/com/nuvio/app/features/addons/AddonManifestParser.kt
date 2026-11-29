package com.nuvio.app.features.addons

import com.nuvio.app.core.i18n.localizedUiText
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.addons_manifest_missing_field
import com.nuvio.app.core.i18n.localizedUiText
import org.jetbrains.compose.resources.getString

internal object AddonManifestParser {
    private val json = Json {
        ignoreUnknownKeys = true
    }

    fun parse(
        manifestUrl: String,
        payload: String,
    ): AddonManifest {
        val root = json.parseToJsonElement(payload).jsonObject
        val defaultTypes = root.stringList("types")
        val defaultPrefixes = root.stringList("idPrefixes")

        return AddonManifest(
            id = root.requiredString("id"),
            name = root.requiredString("name"),
            description = root.optionalString("description").orEmpty(),
            version = root.requiredString("version"),
            logoUrl = root.optionalString("logo")?.resolveAgainstManifest(manifestUrl),
            backgroundUrl = root.optionalString("background")?.resolveAgainstManifest(manifestUrl),
            resources = root.resources(defaultTypes, defaultPrefixes),
            types = defaultTypes,
            idPrefixes = defaultPrefixes,
            catalogs = root.catalogs(),
            behaviorHints = root.behaviorHints(),
            transportUrl = manifestUrl,
            addonCatalogs = root.addonCatalogs(),
            configFields = root.configFields(),
        )
    }

    /**
     * The `addonCatalogs` array: `{type, id, name}` entries the source serves a directory for.
     *
     * A source repeats the same directory once per type it covers — Cinemeta lists "official" and
     * "community" eleven times between them — which read as eleven identical entries. The `all`
     * entry, when there is one, covers every type, so the repeats fold into one entry per `id`.
     */
    private fun JsonObject.addonCatalogs(): List<AddonCatalogRef> {
        val catalogs = array("addonCatalogs").mapNotNull { element ->
            val entry = element as? JsonObject ?: return@mapNotNull null
            val id = entry.optionalString("id")?.takeIf(String::isNotBlank) ?: return@mapNotNull null
            AddonCatalogRef(
                type = entry.optionalString("type")?.takeIf(String::isNotBlank) ?: "all",
                id = id,
                name = entry.optionalString("name")?.takeIf(String::isNotBlank) ?: id,
            )
        }
        val allTypes = catalogs.filter { catalog -> catalog.type.equals("all", ignoreCase = true) }
        val perType = catalogs.filterNot { catalog -> catalog.type.equals("all", ignoreCase = true) }
        return (allTypes + perType).distinctBy { catalog -> catalog.id.lowercase() }
    }

    /** The optional `config` array used by manifests that describe their own settings form. */
    private fun JsonObject.configFields(): List<AddonConfigField> =
        array("config").mapNotNull { element ->
            val field = element as? JsonObject ?: return@mapNotNull null
            val key = field.optionalString("key")?.takeIf(String::isNotBlank) ?: return@mapNotNull null
            AddonConfigField(
                key = key,
                type = field.optionalString("type")?.takeIf(String::isNotBlank),
                title = field.optionalString("title")?.takeIf(String::isNotBlank),
                description = field.optionalString("description")?.takeIf(String::isNotBlank),
                default = field.optionalString("default"),
                options = field.stringList("options"),
                required = field.boolean("required"),
            )
        }

    /**
     * The resources a source declares, in the two shapes manifests use: a plain name, or an object
     * with the types and id prefixes it covers.
     *
     * An entry written as anything else — an array, a number, `null` — is skipped rather than thrown
     * on: one unreadable entry used to fail the whole manifest, so a source that answers normally
     * could not be installed because of a line it wrote beside its `stream` resource.
     */
    private fun JsonObject.resources(
        defaultTypes: List<String>,
        defaultPrefixes: List<String>,
    ): List<AddonResource> =
        array("resources").mapNotNull { resource ->
            when (resource) {
                is JsonPrimitive -> AddonResource(
                    name = if (resource.isString) resource.content else "",
                    types = defaultTypes,
                    idPrefixes = defaultPrefixes,
                )

                is JsonObject -> AddonResource(
                    name = resource.optionalString("name").orEmpty(),
                    types = resource.stringList("types").ifEmpty { defaultTypes },
                    idPrefixes = resource.stringList("idPrefixes").ifEmpty { defaultPrefixes },
                )

                else -> null
            }
        }.filter { it.name.isNotBlank() }

    private fun JsonObject.catalogs(): List<AddonCatalog> =
        array("catalogs").mapNotNull { catalogElement ->
            val catalog = catalogElement as? JsonObject ?: return@mapNotNull null
            val type = catalog.optionalString("type")?.takeIf(String::isNotBlank) ?: return@mapNotNull null
            val id = catalog.optionalString("id")?.takeIf(String::isNotBlank) ?: return@mapNotNull null
            AddonCatalog(
                type = type,
                id = id,
                name = catalog.optionalString("name")?.takeIf(String::isNotBlank) ?: id,
                extra = catalog.extraProperties(),
            )
        }

    /**
     * What a catalog accepts, in the three shapes manifests use: `extra` as objects (the current
     * schema), `extra` as plain names (older manifests), or `extraSupported`/`extraRequired` with no
     * `extra` at all (older still).
     *
     * Only the first shape was read, so every catalog written in either of the other two looked
     * like a catalog that takes nothing extra — no `search` among them — and was left out of the
     * search screen entirely, which is why a search only reached the few newest sources.
     */
    private fun JsonObject.extraProperties(): List<AddonExtraProperty> {
        val listed = array("extra").mapNotNull { element ->
            when (element) {
                is JsonObject -> element.optionalString("name")?.takeIf(String::isNotBlank)?.let { name ->
                    AddonExtraProperty(
                        name = name,
                        isRequired = element.boolean("isRequired"),
                        options = element.stringList("options"),
                        optionsLimit = element.int("optionsLimit"),
                    )
                }

                else -> element.jsonPrimitive.contentOrNull?.takeIf(String::isNotBlank)?.let { name ->
                    AddonExtraProperty(name = name)
                }
            }
        }
        if (listed.isNotEmpty()) return listed

        val required = stringList("extraRequired").map { it.lowercase() }.toSet()
        return (stringList("extraSupported") + stringList("extraRequired"))
            .map { it.lowercase() }
            .distinct()
            .map { name -> AddonExtraProperty(name = name, isRequired = name in required) }
    }

    private fun JsonObject.behaviorHints(): AddonBehaviorHints {
        val hints = this["behaviorHints"]?.jsonObject ?: return AddonBehaviorHints()
        return AddonBehaviorHints(
            configurable = hints.boolean("configurable"),
            configurationRequired = hints.boolean("configurationRequired"),
            adult = hints.boolean("adult"),
            p2p = hints.boolean("p2p"),
        )
    }

    private fun JsonObject.requiredString(name: String): String =
        optionalString(name)?.takeIf { it.isNotBlank() }
            ?: throw IllegalArgumentException(
                localizedUiText("Manifest missing \"$name\"") {
                    getString(Res.string.addons_manifest_missing_field, name)
                },
            )

    private fun JsonObject.optionalString(name: String): String? =
        this[name]?.jsonPrimitive?.contentOrNull

    private fun JsonObject.stringList(name: String): List<String> =
        array(name).mapNotNull { element ->
            element.jsonPrimitive.contentOrNull?.takeIf { it.isNotBlank() }
        }

    private fun JsonObject.array(name: String): JsonArray =
        (this[name] as? JsonArray) ?: JsonArray(emptyList())

    private fun JsonObject.boolean(name: String): Boolean =
        this[name]?.jsonPrimitive?.booleanOrNull == true

    private fun JsonObject.int(name: String): Int? =
        this[name]?.jsonPrimitive?.contentOrNull?.toIntOrNull()
}

/**
 * An image path a manifest writes, read against the address that manifest came from.
 *
 * `/logo.png` is the host's own path, not a path beside the manifest: cutting the address at its
 * first slash stopped on the one inside `https://`, so every root path was read as a sibling of
 * `manifest.json` and pointed at an address the host does not serve. A path without a leading slash
 * stays beside the manifest, which is what a relative path means.
 */
private fun String.resolveAgainstManifest(manifestUrl: String): String {
    when {
        startsWith("http://") || startsWith("https://") || startsWith("data:") -> return this
        startsWith("//") -> return "https:$this"
    }
    val address = manifestUrl.substringBefore('?').substringBefore('#')
    val scheme = address.substringBefore("://", missingDelimiterValue = address)
    if (scheme == address) return this
    val authority = address.substringAfter("://").substringBefore('/')
    if (startsWith('/')) return "$scheme://$authority$this"
    val directory = address.substringBeforeLast('/', "")
    return "$directory/$this"
}

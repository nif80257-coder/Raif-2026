package com.nuvio.app.features.settings

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.nuvio.app.core.ui.NuvioScreen
import com.nuvio.app.core.ui.NuvioScreenHeader
import com.nuvio.app.core.ui.NuvioSectionLabel
import com.nuvio.app.core.ui.NuvioSurfaceCard
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.engineering_references_addon_protocol_body
import nuvio.composeapp.generated.resources.engineering_references_addon_protocol_title
import nuvio.composeapp.generated.resources.engineering_references_audit_body
import nuvio.composeapp.generated.resources.engineering_references_audit_title
import nuvio.composeapp.generated.resources.engineering_references_doc_note
import nuvio.composeapp.generated.resources.engineering_references_intro
import nuvio.composeapp.generated.resources.engineering_references_network_body
import nuvio.composeapp.generated.resources.engineering_references_network_title
import nuvio.composeapp.generated.resources.engineering_references_player_body
import nuvio.composeapp.generated.resources.engineering_references_player_title
import nuvio.composeapp.generated.resources.engineering_references_protocol_body
import nuvio.composeapp.generated.resources.engineering_references_protocol_title
import nuvio.composeapp.generated.resources.engineering_references_review_body
import nuvio.composeapp.generated.resources.engineering_references_review_title
import nuvio.composeapp.generated.resources.engineering_references_sources_body
import nuvio.composeapp.generated.resources.engineering_references_sources_title
import nuvio.composeapp.generated.resources.engineering_references_title
import org.jetbrains.compose.resources.stringResource

/** One document of the engineering review, as the app states it. */
private data class EngineeringReference(
    val document: String,
    val titleRes: org.jetbrains.compose.resources.StringResource,
    val bodyRes: org.jetbrains.compose.resources.StringResource,
)

/**
 * The seven documents this project wrote while reviewing its own sources, transport, player and
 * references.
 *
 * The full text of each lives in `docs/` — except the add-on protocol rules, which live as the
 * project's own skill so the next change is held to them — and the app states the conclusions and
 * names the file, the way the add-on ecosystem review does, so a reader can find the long version.
 * The last of them is the whole-project inspection: it names what was checked with which command,
 * what it found and repaired, and what was not run on a device.
 */
private val EngineeringReferences = listOf(
    EngineeringReference(
        document = "docs/Raif-Stremio-Protocol-Conformance.md",
        titleRes = Res.string.engineering_references_protocol_title,
        bodyRes = Res.string.engineering_references_protocol_body,
    ),
    EngineeringReference(
        document = "docs/Raif-Source-Layer-Notes.md",
        titleRes = Res.string.engineering_references_sources_title,
        bodyRes = Res.string.engineering_references_sources_body,
    ),
    EngineeringReference(
        document = ".claude/skills/raif-addon-protocol/SKILL.md",
        titleRes = Res.string.engineering_references_addon_protocol_title,
        bodyRes = Res.string.engineering_references_addon_protocol_body,
    ),
    EngineeringReference(
        document = "docs/Raif-Network-Layer-Audit.md",
        titleRes = Res.string.engineering_references_network_title,
        bodyRes = Res.string.engineering_references_network_body,
    ),
    EngineeringReference(
        document = "docs/Raif-Player-Notes.md",
        titleRes = Res.string.engineering_references_player_title,
        bodyRes = Res.string.engineering_references_player_body,
    ),
    EngineeringReference(
        document = "docs/Raif-Reference-Review.md",
        titleRes = Res.string.engineering_references_review_title,
        bodyRes = Res.string.engineering_references_review_body,
    ),
    EngineeringReference(
        document = "docs/Raif-Full-Audit.md",
        titleRes = Res.string.engineering_references_audit_title,
        bodyRes = Res.string.engineering_references_audit_body,
    ),
)

@Composable
internal fun EngineeringReferencesDialog(
    onDismiss: () -> Unit,
) {
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        EngineeringReferencesContent(onBack = onDismiss)
    }
}

@Composable
internal fun EngineeringReferencesContent(
    onBack: () -> Unit,
) {
    NuvioScreen(modifier = Modifier.fillMaxSize()) {
        stickyHeader {
            NuvioScreenHeader(
                title = stringResource(Res.string.engineering_references_title),
                onBack = onBack,
                usesOwnHeaderBar = true,
            )
        }

        item {
            Text(
                text = stringResource(Res.string.engineering_references_intro),
                modifier = Modifier.padding(horizontal = 4.dp, vertical = 4.dp),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }

        items(
            items = EngineeringReferences,
            key = { reference -> reference.document },
        ) { reference ->
            EngineeringReferenceCard(reference = reference)
        }

        item {
            Text(
                text = stringResource(Res.string.engineering_references_doc_note),
                modifier = Modifier.padding(vertical = 12.dp),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }

        item { Spacer(modifier = Modifier.height(24.dp)) }
    }
}

@Composable
private fun EngineeringReferenceCard(reference: EngineeringReference) {
    NuvioSurfaceCard(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 4.dp),
    ) {
        Column(modifier = Modifier.padding(14.dp)) {
            Text(
                text = stringResource(reference.titleRes),
                style = MaterialTheme.typography.titleSmall,
                fontWeight = FontWeight.Bold,
                color = MaterialTheme.colorScheme.onSurface,
            )
            Spacer(modifier = Modifier.height(6.dp))
            Text(
                text = stringResource(reference.bodyRes),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Spacer(modifier = Modifier.height(8.dp))
            Text(
                text = reference.document,
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.primary,
            )
        }
    }
}

package com.nuvio.app.features.streams

import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/**
 * What one title's cache will keep, and what it refuses.
 *
 * The cache is a head start, not a source of truth, so a payload that does not fit is not kept —
 * and the warm-up is told so, because a title it did not cache is not a title where nothing was found.
 */
class StreamPayloadBudgetTest {

    @Test
    fun `a payload fits an empty title`() {
        assertTrue(
            StreamResponseCache.payloadFitsTitleBudget(
                addonAlreadyStored = false,
                storedAddonCount = 0,
                storedCharsWithoutThisAddon = 0,
                payloadLength = 1_000,
            ),
        )
    }

    @Test
    fun `a payload bigger than the per-answer cap is refused`() {
        assertFalse(
            StreamResponseCache.payloadFitsTitleBudget(
                addonAlreadyStored = false,
                storedAddonCount = 0,
                storedCharsWithoutThisAddon = 0,
                payloadLength = StreamResponseCache.MaxAddonPayloadChars + 1,
            ),
        )
        assertTrue(
            StreamResponseCache.payloadFitsTitleBudget(
                addonAlreadyStored = false,
                storedAddonCount = 0,
                storedCharsWithoutThisAddon = 0,
                payloadLength = StreamResponseCache.MaxAddonPayloadChars,
            ),
        )
    }

    @Test
    fun `a title at its add-on count refuses a new add-on`() {
        assertTrue(
            StreamResponseCache.payloadFitsTitleBudget(
                addonAlreadyStored = false,
                storedAddonCount = StreamResponseCache.MaxAddonsPerContent - 1,
                storedCharsWithoutThisAddon = 0,
                payloadLength = 100,
            ),
        )
        assertFalse(
            StreamResponseCache.payloadFitsTitleBudget(
                addonAlreadyStored = false,
                storedAddonCount = StreamResponseCache.MaxAddonsPerContent,
                storedCharsWithoutThisAddon = 0,
                payloadLength = 100,
            ),
        )
    }

    @Test
    fun `a title at its character cap refuses a new add-on`() {
        assertTrue(
            StreamResponseCache.payloadFitsTitleBudget(
                addonAlreadyStored = false,
                storedAddonCount = 1,
                storedCharsWithoutThisAddon = StreamResponseCache.MaxContentChars - 200,
                payloadLength = 200,
            ),
        )
        assertFalse(
            StreamResponseCache.payloadFitsTitleBudget(
                addonAlreadyStored = false,
                storedAddonCount = 1,
                storedCharsWithoutThisAddon = StreamResponseCache.MaxContentChars - 199,
                payloadLength = 200,
            ),
        )
    }

    @Test
    fun `an answer that was kept may be replaced after the title filled up`() {
        // It takes its own space back, so the budget would otherwise freeze a title at its first
        // answers forever: the same add-on could never refresh what it sent yesterday.
        assertTrue(
            StreamResponseCache.payloadFitsTitleBudget(
                addonAlreadyStored = true,
                storedAddonCount = StreamResponseCache.MaxAddonsPerContent,
                storedCharsWithoutThisAddon = StreamResponseCache.MaxContentChars,
                payloadLength = 100,
            ),
        )
    }

    @Test
    fun `an empty answer is never kept`() {
        assertFalse(
            StreamResponseCache.payloadFitsTitleBudget(
                addonAlreadyStored = false,
                storedAddonCount = 0,
                storedCharsWithoutThisAddon = 0,
                payloadLength = 0,
            ),
        )
    }
}

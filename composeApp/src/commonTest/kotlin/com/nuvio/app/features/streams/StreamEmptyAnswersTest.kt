package com.nuvio.app.features.streams

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class StreamEmptyAnswersTest {

    private fun group(
        name: String,
        streams: List<StreamItem> = emptyList(),
        isLoading: Boolean = false,
        error: String? = null,
        unaskedProviders: Int = 0,
        answeredProviders: Int = 0,
    ) = AddonStreamGroup(
        addonName = name,
        addonId = "id-$name",
        streams = streams,
        isLoading = isLoading,
        error = error,
        unaskedProviders = unaskedProviders,
        answeredProviders = answeredProviders,
    )

    @Test
    fun `a source that answered with nothing is reported by name`() {
        val answers = listOf(group(name = "Quiet"), group(name = "Loud", streams = listOf(stream()))).emptyAnswerSources()

        assertEquals(listOf("Quiet"), answers.map { answer -> answer.addonName })
        assertEquals(listOf("id-Quiet"), answers.map { answer -> answer.addonId })
    }

    @Test
    fun `a source still loading has not answered yet`() {
        val answers = listOf(group(name = "Slow", isLoading = true)).emptyAnswerSources()

        assertTrue(answers.isEmpty())
    }

    @Test
    fun `a source that failed already says why and is not counted as empty`() {
        val answers = listOf(group(name = "Dead", error = "timeout")).emptyAnswerSources()

        assertTrue(answers.isEmpty())
    }

    @Test
    fun `the state exposes the empty answers in the list's own order`() {
        val state = StreamsUiState(
            groups = listOf(
                group(name = "First"),
                group(name = "Second", streams = listOf(stream())),
                group(name = "Third"),
            ),
        )

        assertEquals(listOf("First", "Third"), state.emptyAnswerSources.map { answer -> answer.addonName })
        assertTrue(state.hasAnyStreams)
    }

    @Test
    fun `no groups means nothing to explain`() {
        assertTrue(StreamsUiState().emptyAnswerSources.isEmpty())
    }

    @Test
    fun `a provider that was not asked is not reported as empty`() {
        val answers = listOf(
            group(name = "Resting", unaskedProviders = 1, answeredProviders = 0),
        ).emptyAnswerSources()

        assertTrue(answers.isEmpty())
    }

    @Test
    fun `a provider that was asked beside an unasked one still explains its empty answer`() {
        val answers = listOf(
            group(name = "Half", unaskedProviders = 1, answeredProviders = 2),
        ).emptyAnswerSources()

        assertEquals(listOf("Half"), answers.map { answer -> answer.addonName })
    }

    private fun stream() = StreamItem(
        addonName = "Test source",
        addonId = "test",
        title = "1080p",
        url = "https://example.com/video.mkv",
    )
}

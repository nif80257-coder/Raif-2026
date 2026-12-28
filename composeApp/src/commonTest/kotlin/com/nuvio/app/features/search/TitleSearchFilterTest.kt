package com.nuvio.app.features.search

import kotlin.test.Test
import kotlin.test.assertEquals

class TitleSearchFilterTest {
    @Test
    fun emptyQueryReturnsEveryItem() {
        val items = listOf("Alpha", "Beta")
        assertEquals(items, filterItemsByTitleMatch(items, "  ") { it })
    }

    @Test
    fun matchingUsesNormalisedArabicLetters() {
        val items = listOf("أنا", "فيلم آخر", "Beta")

        assertEquals(listOf("أنا"), filterItemsByTitleMatch(items, "انا") { it })
        assertEquals(listOf("أنا"), filterItemsByTitleMatch(items, "أَنَا") { it })
    }

    @Test
    fun multiWordQueriesRequireEveryWord() {
        val items = listOf("Spider Man", "Spider Home", "Batman")

        assertEquals(
            listOf("Spider Man"),
            filterItemsByTitleMatch(items, "spider man") { it },
        )
    }

    @Test
    fun noMatchesReturnsAnEmptyList() {
        val items = listOf("Alpha", "Beta")
        assertEquals(emptyList(), filterItemsByTitleMatch(items, "Gamma") { it })
    }
}

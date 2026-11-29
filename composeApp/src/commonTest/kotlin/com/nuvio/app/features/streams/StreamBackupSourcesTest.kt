package com.nuvio.app.features.streams

import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/**
 * When a source is a backup, and when the backups are worth asking.
 *
 * Every source is a request per title, and the slower ones are what a backup is for. These two
 * rules are the whole decision, so they are held here rather than inside a fetch.
 */
class StreamBackupSourcesTest {

    @Test
    fun `a title the main sources cover leaves the backups alone`() {
        assertFalse(StreamListEngine.backupSourcesAreNeeded(StreamListEngine.BACKUP_SOURCE_MINIMUM_LINKS))
        assertFalse(StreamListEngine.backupSourcesAreNeeded(24))
    }

    @Test
    fun `a sheet too short to pick from asks the backups`() {
        assertTrue(StreamListEngine.backupSourcesAreNeeded(0))
        assertTrue(StreamListEngine.backupSourcesAreNeeded(StreamListEngine.BACKUP_SOURCE_MINIMUM_LINKS - 1))
    }

    @Test
    fun `a source measured at or above eight seconds is a backup`() {
        assertTrue(StreamListEngine.isBackupSourceSpeed(StreamListEngine.BACKUP_SOURCE_SLOW_MS))
        assertTrue(StreamListEngine.isBackupSourceSpeed(30_000L))
    }

    @Test
    fun `a fast source and an unmeasured source stay in the main list`() {
        assertFalse(StreamListEngine.isBackupSourceSpeed(1_200L))
        assertFalse(StreamListEngine.isBackupSourceSpeed(null))
    }
}

package com.nuvio.app.features.notifications

import kotlinx.cinterop.ExperimentalForeignApi
import kotlinx.coroutines.suspendCancellableCoroutine
import platform.EventKit.EKAuthorizationStatusAuthorized
import platform.EventKit.EKAuthorizationStatusFullAccess
import platform.EventKit.EKAuthorizationStatusNotDetermined
import platform.EventKit.EKEntityTypeEvent
import platform.EventKit.EKEvent
import platform.EventKit.EKEventStore
import platform.EventKit.EKSpanThisEvent
import platform.Foundation.NSCalendar
import platform.Foundation.NSDate
import platform.Foundation.NSDateComponents
import platform.Foundation.NSError
import platform.UIKit.UIDevice
import kotlin.coroutines.resume

@OptIn(ExperimentalForeignApi::class)
internal actual object UpcomingEpisodeCalendarPlatform {
    actual suspend fun addEpisodeToCalendar(
        title: String,
        releaseDateIso: String,
    ): CalendarEventAddResult {
        val startDate = allDayStartDate(releaseDateIso) ?: return CalendarEventAddResult.Failed
        val store = EKEventStore()
        if (!ensureCalendarAccess(store)) return CalendarEventAddResult.PermissionDenied
        return runCatching {
            val event = EKEvent.eventWithEventStore(store) ?: return@runCatching CalendarEventAddResult.Failed
            event.title = title
            event.calendar = store.defaultCalendarForNewEvents
            event.startDate = startDate
            event.endDate = NSDate.dateWithTimeIntervalSinceReferenceDate(
                startDate.timeIntervalSinceReferenceDate + SecondsPerDay,
            )
            event.allDay = true
            val saved = store.saveEvent(
                event,
                EKSpanThisEvent,
                true,
                null,
            )
            if (saved) CalendarEventAddResult.Added else CalendarEventAddResult.Failed
        }.getOrDefault(CalendarEventAddResult.Failed)
    }

    private suspend fun ensureCalendarAccess(store: EKEventStore): Boolean {
        val status = EKEventStore.authorizationStatusForEntityType(EKEntityTypeEvent)
        if (status == EKAuthorizationStatusAuthorized || status == EKAuthorizationStatusFullAccess) {
            return true
        }
        if (status != EKAuthorizationStatusNotDetermined) return false
        return suspendCancellableCoroutine { continuation ->
            val completion: (Boolean, NSError?) -> Unit = { granted, _ ->
                if (continuation.isActive) continuation.resume(granted)
            }
            val majorVersion = UIDevice.currentDevice.systemVersion.substringBefore('.').toIntOrNull() ?: 0
            if (majorVersion >= 17) {
                store.requestFullAccessToEventsWithCompletion(completion)
            } else {
                store.requestAccessToEntityType(EKEntityTypeEvent, completion)
            }
        }
    }

    private fun allDayStartDate(releaseDateIso: String): NSDate? {
        val parts = releaseDateIso.split('-')
        if (parts.size != 3) return null
        val year = parts[0].toLongOrNull() ?: return null
        val month = parts[1].toLongOrNull() ?: return null
        val day = parts[2].toLongOrNull() ?: return null
        val components = NSDateComponents().apply {
            this.year = year
            this.month = month
            this.day = day
            this.hour = 0
            this.minute = 0
            this.second = 0
            this.calendar = NSCalendar.currentCalendar
            setTimeZone(NSCalendar.currentCalendar.timeZone)
        }
        return NSCalendar.currentCalendar.dateFromComponents(components)
    }

    private const val SecondsPerDay = 24.0 * 60.0 * 60.0
}

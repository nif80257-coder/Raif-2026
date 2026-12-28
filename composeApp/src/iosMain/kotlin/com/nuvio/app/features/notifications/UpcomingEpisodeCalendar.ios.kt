package com.nuvio.app.features.notifications

import kotlinx.cinterop.ExperimentalForeignApi
import kotlinx.coroutines.suspendCancellableCoroutine
import platform.EventKit.EKAuthorizationStatusAuthorized
import platform.EventKit.EKAuthorizationStatusFullAccess
import platform.EventKit.EKAuthorizationStatusNotDetermined
import platform.EventKit.EKEntityType
import platform.EventKit.EKEvent
import platform.EventKit.EKEventStore
import platform.EventKit.EKSpan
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
        val (startDate, endDate) = allDayDates(releaseDateIso) ?: return CalendarEventAddResult.Failed
        val store = EKEventStore()
        if (!ensureCalendarAccess(store)) return CalendarEventAddResult.PermissionDenied
        return runCatching {
            val event = EKEvent.eventWithEventStore(store)
            event.title = title
            event.calendar = store.defaultCalendarForNewEvents
            event.startDate = startDate
            event.endDate = endDate
            event.allDay = true
            val saved = store.saveEvent(
                event,
                EKSpan.EKSpanThisEvent,
                true,
                null,
            )
            if (saved) CalendarEventAddResult.Added else CalendarEventAddResult.Failed
        }.getOrDefault(CalendarEventAddResult.Failed)
    }

    private suspend fun ensureCalendarAccess(store: EKEventStore): Boolean {
        val status = EKEventStore.authorizationStatusForEntityType(EKEntityType.EKEntityTypeEvent)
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
                store.requestAccessToEntityType(EKEntityType.EKEntityTypeEvent, completion)
            }
        }
    }

    private fun allDayDates(releaseDateIso: String): Pair<NSDate, NSDate>? {
        val parts = releaseDateIso.split('-')
        if (parts.size != 3) return null
        val year = parts[0].toLongOrNull() ?: return null
        val month = parts[1].toLongOrNull() ?: return null
        val day = parts[2].toLongOrNull() ?: return null
        val calendar = NSCalendar.currentCalendar
        val start = midnight(calendar, year, month, day) ?: return null
        val end = midnight(calendar, year, month, day + 1) ?: return null
        return start to end
    }

    private fun midnight(calendar: NSCalendar, year: Long, month: Long, day: Long): NSDate? {
        val components = NSDateComponents().apply {
            this.year = year
            this.month = month
            this.day = day
            hour = 0
            minute = 0
            second = 0
            this.calendar = calendar
            setTimeZone(calendar.timeZone)
        }
        return calendar.dateFromComponents(components)
    }
}

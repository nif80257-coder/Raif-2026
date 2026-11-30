package com.cinemax.app.core

import kotlinx.cinterop.ExperimentalForeignApi
import kotlinx.cinterop.alloc
import kotlinx.cinterop.get
import kotlinx.cinterop.memScoped
import kotlinx.cinterop.ptr
import kotlinx.cinterop.refTo
import kotlinx.cinterop.reinterpret
import kotlinx.cinterop.value
import platform.CoreFoundation.*
import platform.Security.*

/**
 * The Keychain, one generic-password item per name.
 *
 * `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` is the right class for a key
 * the app reads while it plays: it survives a reboot without being unlocked, it is
 * not restored onto another device from a backup, and it never leaves this phone.
 * Every failure is turned into a null read or a false write rather than a crash.
 */
@OptIn(ExperimentalForeignApi::class)
actual object SecretStore {
    actual fun read(name: String): String? = query(name) { query ->
        CFDictionarySetValue(query, kSecReturnData, kCFBooleanTrue)
        CFDictionarySetValue(query, kSecMatchLimit, kSecMatchLimitOne)
        memScoped {
            val result = alloc<CFTypeRefVar>()
            val status = SecItemCopyMatching(query, result.ptr)
            if (status == errSecItemNotFound) return@memScoped null
            if (status != errSecSuccess) return@memScoped null
            val data: CFDataRef = result.value?.reinterpret() ?: return@memScoped null
            try {
                val bytes = CFDataGetBytePtr(data) ?: return@memScoped null
                ByteArray(CFDataGetLength(data).toInt()) { bytes[it].toByte() }.decodeToString()
            } finally {
                CFRelease(data)
            }
        }
    }

    actual fun write(name: String, value: String?): Boolean = query(name) { query ->
        if (value == null) {
            val status = SecItemDelete(query)
            return@query status == errSecSuccess || status == errSecItemNotFound
        }
        val bytes = value.encodeToByteArray().toUByteArray()
        if (bytes.isEmpty()) return@query false
        val data = CFDataCreate(null, bytes.refTo(0), bytes.size.toLong()) ?: return@query false
        val attributes = dictionary()
        try {
            CFDictionarySetValue(attributes, kSecValueData, data)
            when (val update = SecItemUpdate(query, attributes)) {
                errSecSuccess -> true
                errSecItemNotFound -> {
                    val addQuery = CFDictionaryCreateMutableCopy(null, 0, query)
                    if (addQuery == null) {
                        false
                    } else {
                        try {
                            CFDictionarySetValue(addQuery, kSecValueData, data)
                            CFDictionarySetValue(
                                addQuery,
                                kSecAttrAccessible,
                                kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                            )
                            when (val added = SecItemAdd(addQuery, null)) {
                                errSecSuccess -> true
                                errSecDuplicateItem -> SecItemUpdate(query, attributes) == errSecSuccess
                                else -> false
                            }
                        } finally {
                            CFRelease(addQuery)
                        }
                    }
                }
                else -> false
            }
        } finally {
            CFRelease(attributes)
            CFRelease(data)
        }
    }

    private fun dictionary(): CFMutableDictionaryRef =
        CFDictionaryCreateMutable(null, 0L, kCFTypeDictionaryKeyCallBacks.ptr, kCFTypeDictionaryValueCallBacks.ptr)
            ?: error("Unable to create a Keychain query")

    private inline fun <T> query(name: String, block: (CFMutableDictionaryRef) -> T): T {
        require(name.isNotEmpty() && '\u0000' !in name) { "Invalid Keychain account name" }
        val service = CFStringCreateWithCString(null, SERVICE, kCFStringEncodingUTF8)
            ?: error("Unable to encode the Keychain service")
        try {
            val account = CFStringCreateWithCString(null, name, kCFStringEncodingUTF8)
                ?: error("Unable to encode the Keychain account")
            try {
                val query = dictionary()
                try {
                    CFDictionarySetValue(query, kSecClass, kSecClassGenericPassword)
                    CFDictionarySetValue(query, kSecAttrService, service)
                    CFDictionarySetValue(query, kSecAttrAccount, account)
                    return block(query)
                } finally {
                    CFRelease(query)
                }
            } finally {
                CFRelease(account)
            }
        } finally {
            CFRelease(service)
        }
    }

    private const val SERVICE = "com.cinemax.app.secrets"
}

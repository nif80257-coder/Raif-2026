package com.nuvio.app.core.network

import io.ktor.client.HttpClient
import io.ktor.client.engine.darwin.Darwin
import io.ktor.client.plugins.HttpTimeout

internal actual fun createApiHttpClient(): HttpClient = HttpClient(Darwin) {
    followRedirects = false
    expectSuccess = false
    engine {
        configureSession {
            // The NSURLSession default of six connections per host queues every further
            // request to the same host (a Jellyfin/Emby server or MDBList) behind work
            // that could already be in flight. Eight matches the add-on client above.
            HTTPMaximumConnectionsPerHost = 8
            waitsForConnectivity = false
        }
    }
    install(HttpTimeout) {
        requestTimeoutMillis = 30_000
        connectTimeoutMillis = 15_000
        socketTimeoutMillis = 30_000
    }
}

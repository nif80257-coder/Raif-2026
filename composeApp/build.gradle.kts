import java.io.File
import java.net.URI
import java.security.MessageDigest
import java.util.zip.ZipFile

plugins {
    alias(libs.plugins.kotlinMultiplatform)
    alias(libs.plugins.composeMultiplatform)
    alias(libs.plugins.composeCompiler)
    kotlin("plugin.serialization") version "2.2.20"
}

/**
 * The torrent engine the app turns a magnet into a played file with: a prebuilt
 * static library published by the Nuvio project, under the same GPL terms as the
 * rest of the player stack.
 *
 * A clean build machine has no copy of it, so the build fetches the archive once
 * and checks it against its SHA-256 before a single byte of it is linked: a
 * truncated or swapped download cannot reach the app. It lives inside the build
 * folder, so a checkout never carries the binary and a later build re-fetches it.
 */
val p2pEngineVersion = "0.1.6"
val p2pEngineChecksum = "f556718ec0fd122a61bc5408307b19fcd54397595954c46c6ff8db1e5a179421"
val p2pEngineArchiveUrl =
    "https://github.com/NuvioMedia/nuvio-engine/releases/download/v$p2pEngineVersion/" +
        "nuvio-engine-apple-$p2pEngineVersion.zip"

fun p2pEngineFramework(): File = File(projectDir, "build/p2p-engine/NuvioEngine.xcframework")

fun ensureP2pEngine(framework: File) {
    if (framework.resolve("ios-arm64/libCNuvioEngine.a").isFile) return
    logger.lifecycle("Downloading the torrent engine for Apple $p2pEngineVersion")
    val temporary = createTempDir("cinemax-p2p-engine-")
    try {
        val archive = File(temporary, "nuvio-engine-apple-$p2pEngineVersion.zip")
        URI(p2pEngineArchiveUrl).toURL().openConnection().apply {
            connectTimeout = 30_000
            readTimeout = 600_000
        }.getInputStream().use { input ->
            archive.outputStream().use { output -> input.copyTo(output) }
        }

        val checksum = MessageDigest.getInstance("SHA-256")
            .digest(archive.readBytes())
            .joinToString("") { byte -> "%02x".format(byte.toInt() and 0xff) }
        check(checksum == p2pEngineChecksum) {
            "The torrent engine archive does not match its checksum: expected $p2pEngineChecksum, got $checksum"
        }

        val extracted = File(temporary, "extracted").apply { mkdirs() }
        val root = extracted.canonicalFile
        ZipFile(archive).use { zip ->
            for (entry in zip.entries()) {
                if (entry.isDirectory) continue
                val destination = File(root, entry.name)
                // An entry that points outside the extraction folder is skipped,
                // so a crafted archive cannot write over the checkout.
                if (!destination.canonicalPath.startsWith(root.canonicalPath + File.separator)) continue
                destination.parentFile?.mkdirs()
                zip.getInputStream(entry).use { input ->
                    destination.outputStream().use { output -> input.copyTo(output) }
                }
            }
        }

        val found = extracted.walkTopDown()
            .firstOrNull { it.isDirectory && it.name == "NuvioEngine.xcframework" }
            ?: error("The torrent engine archive carries no NuvioEngine.xcframework")
        check(found.resolve("ios-arm64/libCNuvioEngine.a").isFile) {
            "The torrent engine archive carries no iOS arm64 library"
        }
        framework.parentFile?.mkdirs()
        found.copyRecursively(framework, overwrite = true)
    } finally {
        temporary.deleteRecursively()
    }
}

kotlin {
    listOf(iosArm64(), iosSimulatorArm64()).forEach { iosTarget ->
        // A static framework links straight into the app: one binary, no nested
        // code to embed or sign, which is the most install-friendly setup for a
        // development-signed build.
        iosTarget.binaries.framework {
            baseName = "CinemaxKit"
            isStatic = true
            // What the torrent engine's own library asks of the system.
            linkerOpts(
                "-lc++",
                "-framework", "Security",
                "-framework", "SystemConfiguration",
                "-framework", "CoreFoundation"
            )
        }

        // One archive, two architectures: the device slice and the simulator
        // one, and each target links only its own.
        val engine = p2pEngineFramework()
        ensureP2pEngine(engine)
        val slice = engine.resolve(
            if (iosTarget.name == "iosArm64") "ios-arm64" else "ios-arm64_x86_64-simulator"
        )
        check(slice.resolve("libCNuvioEngine.a").isFile) {
            "The torrent engine has no slice for ${iosTarget.name}"
        }
        iosTarget.compilations.getByName("main") {
            cinterops {
                create("nuvioengine") {
                    defFile(project.file("src/nativeInterop/cinterop/nuvioengine.def"))
                    compilerOpts("-I${slice.resolve("Headers").absolutePath}")
                    extraOpts("-libraryPath", slice.absolutePath)
                }
            }
        }
    }
    sourceSets {
        commonMain.dependencies {
            implementation(compose.runtime)
            implementation(compose.foundation)
            implementation(compose.material3)
            implementation(compose.ui)
            implementation(libs.kotlinx.serialization.json)
            implementation("org.jetbrains.kotlinx:kotlinx-datetime:0.6.2")
            implementation(libs.ktor.client.core)
            implementation(libs.ktor.client.content.negotiation)
            implementation(libs.ktor.serialization.kotlinx.json)
            implementation("com.russhwolf:multiplatform-settings-no-arg:1.3.0")
            implementation("io.coil-kt.coil3:coil-compose:3.3.0")
            implementation("io.coil-kt.coil3:coil-network-ktor3:3.3.0")
        }
        commonTest.dependencies {
            implementation(kotlin("test"))
            implementation("com.russhwolf:multiplatform-settings-test:1.3.0")
        }
        iosMain.dependencies {
            implementation("io.ktor:ktor-client-darwin:3.3.0")
        }
    }
}

# Third-party notices

## AndroidX Media3

The project uses AndroidX Media3 ExoPlayer and UI (`androidx.media3:media3-exoplayer:1.11.1` and `androidx.media3:media3-ui:1.11.1`), licensed Apache-2.0. License: https://www.apache.org/licenses/LICENSE-2.0

## srtdroid

The project uses `io.github.thibaultbee.srtdroid:srtdroid-core:1.10.1` (Apache-2.0), which wraps the SRT library for Android. Its published 1.10.1 release lists SRT 1.5.7 and OpenSSL 3.5.1 as native dependencies; the AAR contains `libsrtdroid.so` for ARM64 and other ABIs. SRT is MPL-2.0 (https://github.com/Haivision/srt/blob/master/LICENSE); OpenSSL 3.5.1 is Apache-2.0 (https://github.com/openssl/openssl/blob/openssl-3.5.1/LICENSE.txt). The APK includes the native library supplied by this AAR, so these notices must remain with distributed builds. Sources: https://github.com/ThibaultBee/srtdroid/releases/tag/1.10.1 and https://github.com/ThibaultBee/srtdroid.

## StreamPack

The project uses `io.github.thibaultbee.streampack:streampack-core:3.2.1` and `io.github.thibaultbee.streampack:streampack-srt:3.2.1` (Apache-2.0) for the provisional Android video encoder and SRT output. License: https://www.apache.org/licenses/LICENSE-2.0

## Kotlin coroutines

The project uses `org.jetbrains.kotlinx:kotlinx-coroutines-android:1.11.0` (Apache-2.0). License: https://www.apache.org/licenses/LICENSE-2.0

## LiteRT debug runtime

Debug builds use `com.google.ai.edge.litert:litert:1.4.2`, `litert-gpu:1.4.2`, and `litert-gpu-api:1.4.2` (Apache-2.0) for a local synthetic model-runtime probe. These dependencies and the face-model assets are debug-only; they are not included in release builds. LiteRT project: https://github.com/google-ai-edge/LiteRT. License: https://www.apache.org/licenses/LICENSE-2.0

The three pinned face-model files are bundled only in the debug APK during runtime and preprocessing validation. Their hashes, provenance, notices, and Apache-2.0 license are recorded in `models/face_landmarker_float16_1/`.

## AndroidSrtPlayer SRT DataSource

`app/src/main/java/com/codingbr/snapdragonweblab/transport/SrtDataSource.kt` adapts the SRT DataSource pattern from ThibaultBee's AndroidSrtPlayer, licensed Apache-2.0. The source retains attribution and the license notice. The implementation is isolated as a provisional input backend and is not yet validated for production use.

## Local test tools (not redistributed)

FFmpeg and OBS Studio are used as external programs for local development and validation; neither binary is included in the repository or APK. The current PC test installation uses the Gyan FFmpeg 9.1 full build (GPL-3.0 build with `libx264`) and OBS Studio 33.0.3. The synthetic source script requires FFmpeg with SRT, `drawtext`, and either `libopenh264` or `libx264`. If either program is later bundled or redistributed, review its license and required notices as a separate release task.

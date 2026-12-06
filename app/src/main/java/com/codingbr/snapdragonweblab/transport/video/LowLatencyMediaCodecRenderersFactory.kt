package com.codingbr.snapdragonweblab.transport.video

import android.content.Context
import android.media.MediaCodecInfo as AndroidMediaCodecInfo
import android.media.MediaFormat
import android.os.Build
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.mediacodec.MediaCodecAdapter

/** Enables Android's documented low-latency mode only for video decoders that advertise support. */
@UnstableApi
internal class LowLatencyMediaCodecRenderersFactory(
    context: Context,
    private val onCodecConfigured: (String) -> Unit,
) : DefaultRenderersFactory(context) {
    private val defaultAdapterFactory = MediaCodecAdapter.Factory.getDefault(context)

    init {
        // Live frames have no future timeline to join; avoid the default 5 s startup grace period.
        setAllowedVideoJoiningTimeMs(0)
    }

    override fun getCodecAdapterFactory(): MediaCodecAdapter.Factory =
        object : MediaCodecAdapter.Factory {
            override fun createAdapter(configuration: MediaCodecAdapter.Configuration): MediaCodecAdapter {
                val mediaFormat = configuration.mediaFormat
                val mimeType = mediaFormat.getString(MediaFormat.KEY_MIME).orEmpty()
                val isVideoDecoder = configuration.surface != null && mimeType.startsWith("video/")
                val capabilities = configuration.codecInfo.capabilities
                val lowLatencySupported = isVideoDecoder && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
                    capabilities?.isFeatureSupported(AndroidMediaCodecInfo.CodecCapabilities.FEATURE_LowLatency) == true
                if (lowLatencySupported) {
                    mediaFormat.setInteger(MediaFormat.KEY_LOW_LATENCY, 1)
                }

                if (isVideoDecoder) {
                    onCodecConfigured(
                        "video_decoder_codec=${configuration.codecInfo.name} " +
                            "hardware=${configuration.codecInfo.hardwareAccelerated} " +
                            "low_latency_supported=$lowLatencySupported low_latency_enabled=$lowLatencySupported mime=$mimeType",
                    )
                }
                return defaultAdapterFactory.createAdapter(configuration)
            }
        }
}

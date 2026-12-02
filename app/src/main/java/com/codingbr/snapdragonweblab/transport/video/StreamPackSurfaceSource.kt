package com.codingbr.snapdragonweblab.transport.video

import android.content.Context
import android.view.Surface
import io.github.thibaultbee.streampack.core.elements.processing.video.source.DefaultSourceInfoProvider
import io.github.thibaultbee.streampack.core.elements.processing.video.source.ISourceInfoProvider
import io.github.thibaultbee.streampack.core.elements.sources.video.ISurfaceSourceInternal
import io.github.thibaultbee.streampack.core.elements.sources.video.IVideoSource
import io.github.thibaultbee.streampack.core.elements.sources.video.IVideoSourceInternal
import io.github.thibaultbee.streampack.core.elements.sources.video.VideoSourceConfig
import io.github.thibaultbee.streampack.core.elements.utils.time.Timebase
import io.github.thibaultbee.streampack.core.pipelines.IVideoDispatcherProvider
import io.github.thibaultbee.streampack.core.utils.InternalStreamPackApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

@OptIn(InternalStreamPackApi::class)
class StreamPackSurfaceSource(private val bridge: EglFrameBridge) : IVideoSourceInternal, ISurfaceSourceInternal {
    private val streaming = MutableStateFlow(false)
    private var outputSurface: Surface? = null

    override val infoProviderFlow: StateFlow<ISourceInfoProvider> = MutableStateFlow(DefaultSourceInfoProvider())
    override val isStreamingFlow: StateFlow<Boolean> = streaming.asStateFlow()
    override val timebase: Timebase = Timebase.REALTIME

    override suspend fun configure(config: VideoSourceConfig) {
        bridge.configure(config.resolution.width, config.resolution.height)
    }

    override suspend fun startStream() {
        streaming.value = true
    }

    override suspend fun stopStream() {
        streaming.value = false
    }

    override suspend fun release() {
        resetOutput()
        streaming.value = false
    }

    override suspend fun getOutput(): Surface? = outputSurface

    override suspend fun setOutput(surface: Surface) {
        bridge.setEncoderSurface(surface)
        outputSurface = surface
    }

    override suspend fun resetOutput() {
        bridge.setEncoderSurface(null)
        outputSurface = null
    }

    @OptIn(InternalStreamPackApi::class)
    class Factory(private val bridge: EglFrameBridge) : IVideoSource.Factory {
        override suspend fun create(
            context: Context,
            dispatcherProvider: IVideoDispatcherProvider,
        ): IVideoSourceInternal = StreamPackSurfaceSource(bridge)

        override fun isSourceEquals(source: IVideoSourceInternal?): Boolean =
            source is StreamPackSurfaceSource
    }
}

package dev.vishnupriyan.travel_timeline

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val encoder = AndroidReelEncoder()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.vishnupriyan.travel_timeline/reel_encoder"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val path = call.argument<String>("path")
                    val width = call.argument<Int>("width")
                    val height = call.argument<Int>("height")
                    val fps = call.argument<Int>("fps") ?: 24
                    if (path == null || width == null || height == null) {
                        result.error("BAD_ARGS", "Missing encoder arguments", null)
                    } else {
                        encoder.start(path, width, height, fps, result)
                    }
                }
                "appendFrame" -> {
                    val rgba = call.argument<ByteArray>("rgba")
                    if (rgba == null) {
                        result.error("BAD_ARGS", "Missing RGBA bytes", null)
                    } else {
                        encoder.appendFrame(rgba, result)
                    }
                }
                "finish" -> encoder.finish(result)
                "cancel" -> {
                    encoder.cancel()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}

/**
 * Hardware-accelerated H.264 MP4 encoder using Android MediaCodec + MediaMuxer.
 */
private class AndroidReelEncoder {
    private val executor = Executors.newSingleThreadExecutor()
    private var codec: MediaCodec? = null
    private var muxer: MediaMuxer? = null
    private var trackIndex = -1
    private var muxerStarted = false
    private var outputPath: String? = null
    private var width = 0
    private var height = 0
    private var fps = 24
    private var frameIndex = 0L
    private var useSemiPlanar = true

    fun start(path: String, w: Int, h: Int, fpsVal: Int, result: MethodChannel.Result) {
        executor.execute {
            try {
                releaseInternal()
                width = (w - (w % 2)).coerceAtLeast(16)
                height = (h - (h % 2)).coerceAtLeast(16)
                fps = fpsVal.coerceAtLeast(1)
                frameIndex = 0L
                outputPath = path
                File(path).delete()

                val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height)
                format.setInteger(MediaFormat.KEY_BIT_RATE, 5_000_000)
                format.setInteger(MediaFormat.KEY_FRAME_RATE, fps)
                format.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
                format.setInteger(
                    MediaFormat.KEY_COLOR_FORMAT,
                    MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible
                )

                val c = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
                c.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
                c.start()

                codec = c
                muxer = MediaMuxer(path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
                trackIndex = -1
                muxerStarted = false
                useSemiPlanar = true
                result.success(true)
            } catch (e: Exception) {
                releaseInternal()
                result.error("ENCODER_START", e.message, null)
            }
        }
    }

    fun appendFrame(rgba: ByteArray, result: MethodChannel.Result) {
        executor.execute {
            try {
                val c = codec ?: run {
                    result.error("NOT_WRITING", "Encoder not started", null)
                    return@execute
                }
                val inIdx = c.dequeueInputBuffer(20_000)
                if (inIdx >= 0) {
                    val buf: ByteBuffer? = c.getInputBuffer(inIdx)
                    if (buf != null) {
                        buf.clear()
                        val yuv = rgbaToNv12(rgba, width, height)
                        buf.put(yuv, 0, minOf(yuv.size, buf.remaining()))
                        val ptsUs = (frameIndex * 1_000_000L) / fps
                        c.queueInputBuffer(inIdx, 0, minOf(yuv.size, buf.capacity()), ptsUs, 0)
                        frameIndex++
                    }
                }
                drainEncoder(c, endOfStream = false)
                result.success(true)
            } catch (e: Exception) {
                result.error("APPEND_FAILED", e.message, null)
            }
        }
    }

    fun finish(result: MethodChannel.Result) {
        executor.execute {
            try {
                val c = codec
                if (c != null) {
                    val inIdx = c.dequeueInputBuffer(20_000)
                    if (inIdx >= 0) {
                        val ptsUs = (frameIndex * 1_000_000L) / fps
                        c.queueInputBuffer(inIdx, 0, 0, ptsUs, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                    }
                    drainEncoder(c, endOfStream = true)
                }
                val path = outputPath
                releaseInternal()
                result.success(path)
            } catch (e: Exception) {
                releaseInternal()
                result.error("FINISH_FAILED", e.message, null)
            }
        }
    }

    fun cancel() {
        executor.execute {
            val path = outputPath
            releaseInternal()
            if (path != null) File(path).delete()
        }
    }

    private fun drainEncoder(c: MediaCodec, endOfStream: Boolean) {
        val info = MediaCodec.BufferInfo()
        while (true) {
            val outIdx = c.dequeueOutputBuffer(info, if (endOfStream) 20_000 else 0)
            when {
                outIdx == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                    if (!endOfStream) break
                }
                outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                    val m = muxer ?: continue
                    trackIndex = m.addTrack(c.outputFormat)
                    m.start()
                    muxerStarted = true
                }
                outIdx >= 0 -> {
                    val outBuf = c.getOutputBuffer(outIdx)
                    if (outBuf != null && info.size > 0 && muxerStarted) {
                        outBuf.position(info.offset)
                        outBuf.limit(info.offset + info.size)
                        muxer?.writeSampleData(trackIndex, outBuf, info)
                    }
                    c.releaseOutputBuffer(outIdx, false)
                    if ((info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) break
                }
            }
        }
    }

    private fun rgbaToNv12(rgba: ByteArray, w: Int, h: Int): ByteArray {
        val frameSize = w * h
        val yuv = ByteArray(frameSize * 3 / 2)
        var yIdx = 0
        var uvIdx = frameSize
        for (j in 0 until h) {
            for (i in 0 until w) {
                val p = (j * w + i) * 4
                if (p + 2 >= rgba.size) continue
                val r = rgba[p].toInt() and 0xFF
                val g = rgba[p + 1].toInt() and 0xFF
                val b = rgba[p + 2].toInt() and 0xFF

                val y = ((66 * r + 129 * g + 25 * b + 128) shr 8) + 16
                yuv[yIdx++] = y.coerceIn(0, 255).toByte()

                if ((j and 1) == 0 && (i and 1) == 0 && uvIdx + 1 < yuv.size) {
                    val u = ((-38 * r - 74 * g + 112 * b + 128) shr 8) + 128
                    val v = ((112 * r - 94 * g - 18 * b + 128) shr 8) + 128
                    yuv[uvIdx++] = u.coerceIn(0, 255).toByte()
                    yuv[uvIdx++] = v.coerceIn(0, 255).toByte()
                }
            }
        }
        return yuv
    }

    private fun releaseInternal() {
        try {
            codec?.stop()
        } catch (_: Exception) {}
        try {
            codec?.release()
        } catch (_: Exception) {}
        try {
            if (muxerStarted) muxer?.stop()
        } catch (_: Exception) {}
        try {
            muxer?.release()
        } catch (_: Exception) {}
        codec = null
        muxer = null
        trackIndex = -1
        muxerStarted = false
    }
}

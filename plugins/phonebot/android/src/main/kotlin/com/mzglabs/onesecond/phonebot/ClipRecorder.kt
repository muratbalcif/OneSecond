package com.mzglabs.onesecond.phonebot

import android.annotation.SuppressLint
import android.hardware.display.VirtualDisplay
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.media.projection.MediaProjection
import android.os.Build
import android.os.Process
import java.io.File
import java.nio.ByteBuffer

/** One mp4: the screen plus the game's own sound. MediaRecorder cannot record app sound, hence the codecs. */
class ClipRecorder(
    private val projection: MediaProjection,
    private val display: VirtualDisplay,
    private val file: File,
    private val width: Int,
    private val height: Int,
    private val withSound: Boolean,
    private val done: (error: String?) -> Unit,
) {
    private class Packet(val audio: Boolean, val data: ByteBuffer, val info: MediaCodec.BufferInfo)

    @Volatile private var stopping = false
    private val worker = Thread({ run() }, "phonebot-clip")

    fun start() = worker.start()

    fun stop() { stopping = true }

    private fun run() {
        var video: MediaCodec? = null
        var audio: MediaCodec? = null
        var sound: AudioRecord? = null
        var muxer: MediaMuxer? = null
        var error: String? = null
        try {
            video = videoEncoder()
            display.surface = video.createInputSurface()
            video.start()
            if (withSound) runCatching {
                sound = openSound()
                audio = audioEncoder()
                audio!!.start()
                sound!!.startRecording()
            }.onFailure { sound = null; audio = null }
            muxer = MediaMuxer(file.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            encode(video, audio, sound, muxer)
        } catch (failure: Exception) {
            error = "recording: ${failure.message ?: failure.javaClass.simpleName}"
        }
        runCatching { display.surface = null }
        runCatching { sound?.stop() }
        sound?.release()
        for (codec in listOf(video, audio)) {
            runCatching { codec?.stop() }
            codec?.release()
        }
        runCatching { muxer?.stop() }.onFailure { error = error ?: "recording: empty clip" }
        runCatching { muxer?.release() }
        done(error)
    }

    private fun encode(video: MediaCodec, audio: MediaCodec?, sound: AudioRecord?, muxer: MediaMuxer) {
        val start = System.nanoTime() / 1000
        val waiting = ArrayList<Packet>()
        val tracks = intArrayOf(-1, -1)
        val last = longArrayOf(-1, -1)
        var muxing = false
        var samples = 0L
        var stopAt = 0L
        var videoEnded = false
        var audioEnded = audio == null

        fun write(packet: Packet) {
            val index = if (packet.audio) 1 else 0
            if (tracks[index] < 0) return
            // The muxer refuses a clip whose timestamps go backwards.
            packet.info.presentationTimeUs = maxOf(packet.info.presentationTimeUs, last[index] + 1)
            last[index] = packet.info.presentationTimeUs
            muxer.writeSampleData(tracks[index], packet.data, packet.info)
        }

        fun drain(codec: MediaCodec, isAudio: Boolean): Boolean {
            val info = MediaCodec.BufferInfo()
            while (true) {
                val index = codec.dequeueOutputBuffer(info, 0)
                if (index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    if (!muxing) tracks[if (isAudio) 1 else 0] = muxer.addTrack(codec.outputFormat)
                    continue
                }
                if (index < 0) return false
                if (info.size > 0 && info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0) {
                    val copy = ByteBuffer.allocate(info.size)
                    codec.getOutputBuffer(index)!!.apply { position(info.offset); limit(info.offset + info.size); copy.put(this) }
                    copy.flip()
                    val time = if (isAudio) info.presentationTimeUs else maxOf(0, info.presentationTimeUs - start)
                    val packet = Packet(isAudio, copy, MediaCodec.BufferInfo().apply { set(0, copy.limit(), time, info.flags) })
                    if (muxing) write(packet) else waiting.add(packet)
                }
                codec.releaseOutputBuffer(index, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return true
            }
        }

        while (!(videoEnded && audioEnded)) {
            val now = System.nanoTime() / 1000
            if (stopping && stopAt == 0L) {
                stopAt = now
                video.signalEndOfInputStream()
            }
            if (stopAt != 0L && now - stopAt > 3_000_000) break
            if (audio != null && sound != null && !audioEnded) {
                val index = audio.dequeueInputBuffer(0)
                if (index >= 0) {
                    val buffer = audio.getInputBuffer(index)!!
                    val read = maxOf(0, sound.read(buffer, buffer.capacity(), AudioRecord.READ_NON_BLOCKING))
                    val flags = if (stopAt != 0L) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0
                    audio.queueInputBuffer(index, 0, read, samples * 1_000_000 / RATE, flags)
                    samples += read / (2 * CHANNELS)
                }
                audioEnded = drain(audio, true)
            }
            if (!videoEnded) videoEnded = drain(video, false)
            // A phone that never delivers sound still gets its video after two seconds.
            if (!muxing && tracks[0] >= 0 && (audio == null || tracks[1] >= 0 || now - start > 2_000_000)) {
                muxer.start()
                muxing = true
                waiting.forEach(::write)
                waiting.clear()
            }
            Thread.sleep(4)
        }
        check(muxing) { "no picture" }
    }

    private fun videoEncoder(): MediaCodec {
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
            setInteger(MediaFormat.KEY_BIT_RATE, 12_000_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, 60)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 2)
            setLong(MediaFormat.KEY_REPEAT_PREVIOUS_FRAME_AFTER, 100_000)
            if (Build.VERSION.SDK_INT >= 29) setFloat(MediaFormat.KEY_MAX_FPS_TO_ENCODER, 60f)
        }
        return MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC).apply {
            configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        }
    }

    private fun audioEncoder(): MediaCodec {
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, RATE, CHANNELS).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, 160_000)
        }
        return MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC).apply {
            configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        }
    }

    /** Only this app's sound: never the microphone, never another app. */
    @SuppressLint("MissingPermission", "NewApi")
    private fun openSound(): AudioRecord {
        val capture = AudioPlaybackCaptureConfiguration.Builder(projection)
            .addMatchingUid(Process.myUid())
            .build()
        val format = AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(RATE)
            .setChannelMask(AudioFormat.CHANNEL_IN_STEREO).build()
        return AudioRecord.Builder().setAudioPlaybackCaptureConfig(capture).setAudioFormat(format)
            .setBufferSizeInBytes(RATE).build()
    }

    companion object {
        private const val RATE = 48_000
        private const val CHANNELS = 2
    }
}

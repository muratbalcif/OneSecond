package com.mzglabs.onesecond.phonebot

import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.net.ServerSocket
import kotlin.concurrent.thread

/** A small stand-in for YouTube: an interrupted upload must become one video, never two. */
class YouTubeUploadTest {
    private val server = ServerSocket(0)
    private val file = File.createTempFile("clip", ".mp4")
    private val session = File(file.path + ".session")
    private val content = ByteArray(300_000) { (it % 251).toByte() }
    private val received = ByteArrayOutputStream()
    private var opened = 0
    private var failAfter = -1 // accept this many bytes of the next upload, then report a server error
    private var gone = false

    @Before
    fun start() {
        file.writeBytes(content)
        YouTubeUpload.api = "http://127.0.0.1:${server.localPort}"
        YouTubeUpload.accounts = YouTubeUpload.api
        thread(isDaemon = true) {
            while (!server.isClosed) runCatching { server.accept().use { answer(it.getInputStream(), it.getOutputStream()) } }
        }
    }

    @After
    fun stop() {
        server.close()
        file.delete()
        session.delete()
    }

    private fun line(input: InputStream): String {
        val text = StringBuilder()
        while (true) when (val c = input.read()) { -1, 10 -> return text.toString().trim(); else -> text.append(c.toChar()) }
    }

    private fun answer(input: InputStream, output: java.io.OutputStream) {
        val request = line(input)
        val headers = generateSequence { line(input).ifEmpty { null } }.associate { it.substringBefore(':').lowercase() to it.substringAfter(':').trim() }
        val body = input.readNBytes(headers["content-length"]?.toInt() ?: 0)
        fun reply(status: String, text: String = "", extra: String = "") =
            output.write("HTTP/1.1 $status\r\n${extra}Content-Length: ${text.length}\r\nConnection: close\r\n\r\n$text".toByteArray())
        val video = """{"id":"video$opened"}"""
        when {
            request.startsWith("POST /token") -> reply("200 OK", """{"access_token":"t"}""")
            request.startsWith("POST") -> {
                opened += 1
                gone = false
                received.reset()
                reply("200 OK", extra = "Location: ${YouTubeUpload.api}/session\r\n")
            }
            gone -> reply("404 Not Found", "gone")
            headers["content-range"]?.startsWith("bytes */") == true ->
                if (received.size() == content.size) reply("200 OK", video)
                else reply("308 Resume Incomplete", extra = if (received.size() > 0) "Range: bytes=0-${received.size() - 1}\r\n" else "")
            failAfter >= 0 -> {
                received.write(body, 0, failAfter)
                failAfter = -1
                reply("503 Service Unavailable", "try later")
            }
            else -> { received.write(body); reply("200 OK", video) }
        }
    }

    private fun send() = YouTubeUpload.send(file, "t", "d", "tr", "unlisted", "c", "s", "r")

    private fun interrupt(bytes: Int) {
        failAfter = bytes
        assertTrue(runCatching { send() }.isFailure)
        assertTrue(session.exists())
    }

    private fun complete(id: String) {
        assertEquals(id, send())
        assertArrayEquals(content, received.toByteArray())
        assertFalse(session.exists())
    }

    @Test fun plainUpload() = complete("video1")

    @Test fun continuesWhereItStopped() { interrupt(120_000); complete("video1") }

    @Test fun nothingArrived() { interrupt(0); complete("video1") }

    @Test fun answerWasLostAfterTheLastByte() { interrupt(content.size); complete("video1") }

    @Test fun startsAgainWhenTheSessionIsGone() { interrupt(1000); gone = true; complete("video2") }
}

package com.mzglabs.onesecond.phonebot

import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

/** Resumable YouTube upload using a refresh token. No model, no Google SDK. */
object YouTubeUpload {
    internal var api = "https://www.googleapis.com"
    internal var accounts = "https://oauth2.googleapis.com"

    fun send(file: File, title: String, description: String, locale: String, privacy: String,
             clientId: String, clientSecret: String, refreshToken: String): String {
        val token = accessToken(clientId, clientSecret, refreshToken)
        val meta = JSONObject()
            .put("snippet", JSONObject()
                .put("title", title)
                .put("description", description)
                .put("categoryId", "20")
                .put("defaultLanguage", locale))
            .put("status", JSONObject()
                .put("privacyStatus", privacy)
                .put("selfDeclaredMadeForKids", false))
        // YouTube keeps an upload open for a week. Reusing its address after a lost connection continues the same
        // video, and finds out when it had in fact arrived, instead of publishing it twice.
        val session = File(file.path + ".session")
        if (session.exists()) {
            val (done, offset) = progress(session.readText(), file, token)
            if (done != null) return finish(session, done)
            if (offset >= 0) return finish(session, put(session.readText(), file, offset, token))
            session.delete()
        }
        val start = connection("$api/upload/youtube/v3/videos?uploadType=resumable&part=snippet,status")
        start.requestMethod = "POST"
        start.setRequestProperty("Authorization", "Bearer $token")
        start.setRequestProperty("Content-Type", "application/json; charset=UTF-8")
        start.setRequestProperty("X-Upload-Content-Type", "video/mp4")
        start.setRequestProperty("X-Upload-Content-Length", file.length().toString())
        start.doOutput = true
        start.outputStream.use { it.write(meta.toString().toByteArray()) }
        val location = start.getHeaderField("Location") ?: error(httpError(start))
        session.writeText(location)
        return finish(session, put(location, file, 0, token))
    }

    private fun finish(session: File, id: String): String {
        session.delete()
        return id
    }

    /** The video id when YouTube already has everything, else the first missing byte, or -1 for a dead address. */
    private fun progress(location: String, file: File, token: String): Pair<String?, Long> {
        val ask = connection(location)
        ask.requestMethod = "PUT"
        ask.setRequestProperty("Authorization", "Bearer $token")
        ask.setRequestProperty("Content-Range", "bytes */${file.length()}")
        ask.doOutput = true
        ask.setFixedLengthStreamingMode(0)
        ask.outputStream.close()
        return when (ask.responseCode) {
            200, 201 -> JSONObject(ask.inputStream.bufferedReader().readText()).getString("id") to 0L
            308 -> null to (ask.getHeaderField("Range")?.substringAfter('-')?.toLongOrNull()?.plus(1) ?: 0L)
            in 400..499 -> null to -1L
            else -> error(httpError(ask))
        }
    }

    private fun put(location: String, file: File, offset: Long, token: String): String {
        val put = connection(location)
        put.requestMethod = "PUT"
        put.setRequestProperty("Authorization", "Bearer $token")
        put.setRequestProperty("Content-Type", "video/mp4")
        if (offset > 0) put.setRequestProperty("Content-Range", "bytes $offset-${file.length() - 1}/${file.length()}")
        put.setFixedLengthStreamingMode(file.length() - offset)
        put.doOutput = true
        file.inputStream().use { input ->
            input.channel.position(offset)
            put.outputStream.use { output -> input.copyTo(output) }
        }
        if (put.responseCode !in 200..299) error(httpError(put))
        return JSONObject(put.inputStream.bufferedReader().readText()).getString("id")
    }

    private fun accessToken(clientId: String, clientSecret: String, refreshToken: String): String {
        val form = "client_id=${enc(clientId)}&client_secret=${enc(clientSecret)}&refresh_token=${enc(refreshToken)}&grant_type=refresh_token"
        val post = connection("$accounts/token")
        post.requestMethod = "POST"
        post.setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
        post.doOutput = true
        post.outputStream.use { it.write(form.toByteArray()) }
        val body = (if (post.responseCode in 200..299) post.inputStream else post.errorStream).bufferedReader().readText()
        if (post.responseCode !in 200..299) error(body.take(400))
        return JSONObject(body).getString("access_token")
    }

    private fun connection(url: String): HttpURLConnection = (URL(url).openConnection() as HttpURLConnection).apply {
        connectTimeout = 20000
        readTimeout = 120000
        instanceFollowRedirects = false // 308 means "continue", not a redirect
    }

    private fun httpError(connection: HttpURLConnection): String =
        (connection.errorStream ?: connection.inputStream)?.bufferedReader()?.readText()?.take(400) ?: "upload failed"

    private fun enc(value: String): String = URLEncoder.encode(value, "UTF-8")
}

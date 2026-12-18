package com.hanifimaduddin.reelo

import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val worker = Executors.newFixedThreadPool(2)
    private val main = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "reelo/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "thumbnail" -> {
                        val path = call.arguments as String
                        worker.execute {
                            val out = try { thumbnail(path) } catch (_: Exception) { null }
                            main.post { result.success(out) }
                        }
                    }
                    "scan" -> {
                        @Suppress("UNCHECKED_CAST")
                        val paths = (call.arguments as List<String>).toTypedArray()
                        MediaScannerConnection.scanFile(this, paths, null, null)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** JPEG of a frame at 10% of the video (at least 1s in, clamped to the end), cached in cacheDir. */
    private fun thumbnail(path: String): String? {
        val src = File(path)
        if (!src.exists()) return null
        val dir = File(cacheDir, "thumbs").apply { mkdirs() }
        val out = File(dir, "${(path + src.lastModified()).hashCode().toUInt()}.jpg")
        if (out.exists()) return out.path

        val r = MediaMetadataRetriever()
        try {
            r.setDataSource(path)
            val durMs = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
            val atMs = maxOf(durMs / 10, minOf(1000L, durMs / 2))
            val us = atMs * 1000
            val opt = MediaMetadataRetriever.OPTION_CLOSEST_SYNC
            val bmp: Bitmap = (if (Build.VERSION.SDK_INT >= 27) {
                r.getScaledFrameAtTime(us, opt, 360, 360)
            } else {
                r.getFrameAtTime(us, opt)?.let { full ->
                    val s = 360f / maxOf(full.width, full.height)
                    Bitmap.createScaledBitmap(full, (full.width * s).toInt(), (full.height * s).toInt(), true)
                        .also { if (it !== full) full.recycle() }
                }
            }) ?: return null
            out.outputStream().use { bmp.compress(Bitmap.CompressFormat.JPEG, 80, it) }
            bmp.recycle()
            return out.path
        } finally {
            r.release()
        }
    }
}

package com.example.velocity

import android.content.ContentValues
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import android.util.Log
import android.content.Intent
import androidx.core.net.toUri
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {

    companion object {
        const val CHANNEL = "velocity/media_store"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result ->

            when (call.method) {

                "saveFile" -> {

                    val path = call.argument<String>("path")
                    val type = call.argument<String>("type")
                    if (path == null || type == null) {
                        result.error(
                            "INVALID_ARGS",
                            "Path or type is null",
                            null
                        )
                        return@setMethodCallHandler
                    }

                    try {
    val resultMap = saveFile(path, type)
    result.success(resultMap)
} catch (e: Exception) {
    result.error(
        "SAVE_FAILED",
        e.message,
        null
    )
}
                }

                "fileExists" -> {

                    val uriString = call.argument<String>("uri")

                    if (uriString == null) {
                        result.error(
                            "INVALID_ARGS",
                            "Uri is null",
                            null
                        )
                        return@setMethodCallHandler
                    }

                    try {
                        result.success(fileExists(uriString))
                    } catch (e: Exception) {
                        result.error(
                            "CHECK_FAILED",
                            e.message,
                            null
                        )
                    }
                }
                "deleteFile" -> {
    val uri = call.argument<String>("uri")!!

    try {
        deleteMediaStoreFile(uri)
        result.success(null)
    } catch (e: Exception) {
        result.error("DELETE_FAILED", e.message, null)
    }
}

"openFile" -> {
    val uri = call.argument<String>("uri")!!

    try {
        openFile(uri)
        result.success(null)
    } catch (e: Exception) {
        result.error("OPEN_FAILED", e.message, null)
    }
}

"shareFile" -> {
    val uri = call.argument<String>("uri")!!

    try {
        shareFile(uri)
        result.success(null)
    } catch (e: Exception) {
        result.error("SHARE_FAILED", e.message, null)
    }
}
"decodeHeicToPng" -> {
    val path = call.argument<String>("path")
    Log.d("VelocityHEIC", "Native HEIC decoder called: $path")

    if (path.isNullOrBlank()) {
        result.error("INVALID_ARGS", "File path is missing", null)
        return@setMethodCallHandler
    }

    decodeHeicFileToPng(path, result)
}
"getImageDimensions" -> {
    val path = call.argument<String>("path")

    if (path.isNullOrBlank()) {
        result.error(
            "INVALID_ARGS",
            "Image path is missing.",
            null
        )
        return@setMethodCallHandler
    }

    readImageDimensions(path, result)
}
else -> result.notImplemented()
            }
        }
    }


    private fun saveFile(
        path: String,
        type: String
    ): HashMap<String, String> {

        val file = File(path)
        val resolver = applicationContext.contentResolver

        val (collection, relativePath) = when (type) {

            "image" -> Pair(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                Environment.DIRECTORY_PICTURES + "/Velocity"
            )

            "video" -> Pair(
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
                Environment.DIRECTORY_MOVIES + "/Velocity"
            )

            "audio" -> Pair(
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                Environment.DIRECTORY_MUSIC + "/Velocity"
            )

            else -> Pair(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                Environment.DIRECTORY_DOWNLOADS + "/Velocity"
            )
        }

        val values = ContentValues().apply {

            put(
                MediaStore.MediaColumns.DISPLAY_NAME,
                file.name
            )

            val extension = file.extension.lowercase()

            val mimeType =
                MimeTypeMap.getSingleton()
                    .getMimeTypeFromExtension(extension)
                    ?: "*/*"

            put(
                MediaStore.MediaColumns.MIME_TYPE,
                mimeType
            )

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(
                    MediaStore.MediaColumns.RELATIVE_PATH,
                    relativePath
                )
            }
        }

        val uri = resolver.insert(
            collection,
            values
        ) ?: throw Exception("Couldn't create MediaStore entry")

        resolver.openOutputStream(uri).use { output ->
            file.inputStream().use { input ->
                input.copyTo(output!!)
            }
        }

        var finalName = file.name

        try {

            val projection = arrayOf(
                MediaStore.MediaColumns.DISPLAY_NAME
            )

            resolver.query(
                uri,
                projection,
                null,
                null,
                null
            )?.use { cursor ->

                if (cursor.moveToFirst()) {

                    val index = cursor.getColumnIndex(
                        MediaStore.MediaColumns.DISPLAY_NAME
                    )

                    if (index != -1) {
                        finalName = cursor.getString(index)
                    }
                }
            }

        } catch (_: Exception) {
            // Keep original filename if query fails.
        }

        val resultMap = HashMap<String, String>()
        resultMap["uri"] = uri.toString()
        resultMap["name"] = finalName

        return resultMap
    }

    private fun fileExists(uriString: String): Boolean {

        val uri = Uri.parse(uriString)

        return try {
            contentResolver.openInputStream(uri)?.use {
                true
            } ?: false
        } catch (_: Exception) {
            false
        }
    }
    private fun deleteMediaStoreFile(uriString: String) {

    contentResolver.delete(
        Uri.parse(uriString),
        null,
        null
    )
}
private fun openFile(uriString: String) {

    val uri = Uri.parse(uriString)

    val intent = Intent(Intent.ACTION_VIEW).apply {
        setDataAndType(uri, contentResolver.getType(uri))
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }

    startActivity(intent)
}

private fun shareFile(uriString: String) {

    val uri = Uri.parse(uriString)

    val intent = Intent(Intent.ACTION_SEND).apply {
        type = contentResolver.getType(uri)
        putExtra(Intent.EXTRA_STREAM, uri)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }

    startActivity(
        Intent.createChooser(intent, "Share File")
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    )
}

private fun readImageDimensions(
    path: String,
    result: MethodChannel.Result
) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
        result.error(
            "UNSUPPORTED_ANDROID_VERSION",
            "HEIC requires Android 9 or newer.",
            null
        )
        return
    }

    val inputFile = File(path)

    if (!inputFile.exists()) {
        result.error(
            "SOURCE_MISSING",
            "Image file does not exist.",
            null
        )
        return
    }

    Thread {
        try {
            var sourceWidth = 0
            var sourceHeight = 0

            // Decode to a tiny output bitmap. The dimensions are captured
            // from ImageInfo before the bitmap is produced.
            val bitmap = ImageDecoder.decodeBitmap(
                ImageDecoder.createSource(inputFile)
            ) { decoder, info, _ ->

                sourceWidth = info.size.width
                sourceHeight = info.size.height

                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                decoder.setTargetSize(1, 1)
            }

            bitmap.recycle()

            if (sourceWidth <= 0 || sourceHeight <= 0) {
                throw IllegalStateException(
                    "Image dimensions are invalid."
                )
            }

            runOnUiThread {
                result.success(
                    mapOf(
                        "width" to sourceWidth,
                        "height" to sourceHeight
                    )
                )
            }
        } catch (e: Exception) {
            Log.e(
                "VelocityImage",
                "Could not read image dimensions.",
                e
            )

            runOnUiThread {
                result.error(
                    "DIMENSION_READ_FAILED",
                    e.message ?: "Unable to read image dimensions.",
                    null
                )
            }
        }
    }.start()
}
private fun decodeHeicFileToPng(
    path: String,
    result: MethodChannel.Result
) {
    Log.d("VelocityHEIC", "Starting ImageDecoder...")

    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
        result.error(
            "UNSUPPORTED_ANDROID_VERSION",
            "HEIC decoding requires Android 9 or newer.",
            null
        )
        return
    }

    Thread {
        var outputFile: File? = null

        try {
            val inputFile = File(path)

            if (!inputFile.exists()) {
                throw IllegalArgumentException(
                    "HEIC source file does not exist."
                )
            }

            val bitmap = ImageDecoder.decodeBitmap(
                ImageDecoder.createSource(inputFile)
            ) { decoder, _, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            }

            Log.d(
                "VelocityHEIC",
                "Decoded successfully: ${bitmap.width}x${bitmap.height}"
            )

            try {
                val pngFile = File.createTempFile(
                    "velocity_heic_",
                    ".png",
                    cacheDir
                )

                outputFile = pngFile

                FileOutputStream(pngFile).use { stream ->
                    if (!bitmap.compress(
                        Bitmap.CompressFormat.PNG,
                        100,
                        stream
                    )) {
                        throw IllegalStateException(
                            "Failed to encode HEIC as PNG."
                        )
                    }
                }

                Log.d(
                    "VelocityHEIC",
                    "PNG successfully created: ${pngFile.absolutePath}"
                )

                runOnUiThread {
                    result.success(pngFile.absolutePath)
                }
            } finally {
                bitmap.recycle()
            }

        } catch (e: Exception) {
            Log.e("VelocityHEIC", "Native decoding failed", e)

            outputFile?.delete()

            runOnUiThread {
                result.error(
                    "HEIC_DECODE_FAILED",
                    e.message ?: "Unable to decode HEIC image.",
                    null
                )
            }
        }
    }.start()
}
}
// Open one private course document using an Android viewer.
package com.uniyaar.uniyaar

import android.content.Intent
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "uniyaar/library")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "directory" -> result.success(filesDir.absolutePath)
                    "open" -> try {
                        val name = call.arguments as String
                        require(name.matches(Regex("[0-9]+[.][a-z0-9]+")))
                        val file = File(filesDir, "course_materials/$name")
                        require(file.isFile)
                        val uri = FileProvider.getUriForFile(this, "$packageName.library", file)
                        val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(file.extension)
                        val view = Intent(Intent.ACTION_VIEW)
                            .setDataAndType(uri, mime ?: "application/octet-stream")
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        startActivity(view)
                        result.success(null)
                    } catch (error: Exception) {
                        result.error("viewer", "Cannot open this document", null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}

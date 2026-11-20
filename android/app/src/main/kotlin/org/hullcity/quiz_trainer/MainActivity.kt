package org.hullcity.quiz_trainer

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.Locale

class MainActivity : FlutterActivity() {
    private var documentResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        explainExternal(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        explainExternal(intent)
    }

    private fun explainExternal(intent: Intent?) {
        if (intent?.action == Intent.ACTION_VIEW && intent.data?.scheme == "content") {
            android.widget.Toast.makeText(this, "请选择目标题库及导入用途，然后点击浏览文件。", android.widget.Toast.LENGTH_LONG).show()
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "quiz_trainer/documents")
            .setMethodCallHandler { call, result ->
                if (call.method == "pickBankFile") openBankDocument(result, call.argument<Boolean>("explanations") == true)
                else result.notImplemented()
            }
    }

    private fun openBankDocument(result: MethodChannel.Result, explanations: Boolean) {
        if (documentResult != null) {
            result.error("picker_active", "文件选择器已打开。", null)
            return
        }
        val incoming = intent
        if (incoming.action == Intent.ACTION_VIEW && incoming.data?.scheme == "content") {
            documentResult = result
            setIntent(Intent(Intent.ACTION_MAIN))
            onActivityResult(PICK_BANK_DOCUMENT, Activity.RESULT_OK, incoming)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("text/plain", "application/json", "application/pdf", "application/vnd.openxmlformats-officedocument.wordprocessingml.document", "text/csv", "text/tab-separated-values", "application/vnd.ms-excel", "application/octet-stream"))
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                putExtra(DocumentsContract.EXTRA_INITIAL_URI, DocumentsContract.buildDocumentUri(
                    "com.android.externalstorage.documents", "primary:Download"
                ))
            }
        }
        documentResult = result
        try {
            startActivityForResult(intent, PICK_BANK_DOCUMENT)
        } catch (_: ActivityNotFoundException) {
            documentResult = null
            result.error("picker_missing", "设备没有可用的系统文档选择器。", null)
        } catch (_: SecurityException) {
            documentResult = null
            result.error("picker_denied", "系统拒绝打开文件选择器。", null)
        }
    }

    @Deprecated("Invoked by the Android activity result callback.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK_BANK_DOCUMENT) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = documentResult ?: return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            documentResult = null
            result.success(null)
            return
        }

        Thread {
            var temporary: File? = null
            try {
                val name = documentName(uri)
                val extension = name.substringAfterLast('.', "").lowercase(Locale.ROOT)
                if (extension !in BANK_EXTENSIONS) {
                    reply(result) { it.error("file_type", "请选择支持的题库文档。", null) }
                    return@Thread
                }
                val file = File.createTempFile("bank_import_", ".$extension", cacheDir)
                temporary = file
                contentResolver.openInputStream(uri)?.use { input ->
                    file.outputStream().use { output ->
                        val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
                        var total = 0L
                        while (true) {
                            val read = input.read(buffer)
                            if (read < 0) break
                            total += read
                            if (total > MAX_BANK_BYTES) throw DocumentTooLarge()
                            output.write(buffer, 0, read)
                        }
                    }
                } ?: throw IOException("No document stream")
                reply(result) {
                    it.success(mapOf("name" to name, "path" to file.path, "size" to file.length()))
                }
            } catch (_: DocumentTooLarge) {
                temporary?.delete()
                reply(result) { it.error("file_size", "题库文件超过 50 MB。", null) }
            } catch (_: Exception) {
                temporary?.delete()
                reply(result) { it.error("file_read", "无法读取所选文件。", null) }
            }
        }.start()
    }

    private fun documentName(uri: Uri): String =
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
            ?: uri.lastPathSegment.orEmpty()

    private fun reply(result: MethodChannel.Result, complete: (MethodChannel.Result) -> Unit) {
        runOnUiThread {
            documentResult = null
            complete(result)
        }
    }

    private class DocumentTooLarge : IOException()

    companion object {
        private const val PICK_BANK_DOCUMENT = 7211
        private const val MAX_BANK_BYTES = 50L * 1024 * 1024
        private val BANK_EXTENSIONS = setOf("txt", "json", "pdf", "docx", "csv", "tsv")
    }
}

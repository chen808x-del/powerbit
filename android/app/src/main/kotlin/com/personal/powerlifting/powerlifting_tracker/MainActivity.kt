package com.personal.powerlifting.powerlifting_tracker

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.provider.MediaStore
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import java.util.UUID

class MainActivity : FlutterActivity() {
    private val preferences by lazy {
        getSharedPreferences("secure_configuration", MODE_PRIVATE)
    }
    private var pendingImageResult: MethodChannel.Result? = null
    private var pendingImagesResult: MethodChannel.Result? = null
    private var pendingFilesResult: MethodChannel.Result? = null
    private var pendingBackupRestoreResult: MethodChannel.Result? = null
    private var pendingBackupSaveResult: MethodChannel.Result? = null
    private var pendingBackupBytes: ByteArray? = null

    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?,
    ) {
        super.onActivityResult(requestCode, resultCode, data)
        if (
            requestCode != IMAGE_PICK_REQUEST &&
            requestCode != IMAGE_MULTI_PICK_REQUEST &&
            requestCode != FILE_PICK_REQUEST &&
            requestCode != BACKUP_OPEN_REQUEST &&
            requestCode != BACKUP_SAVE_REQUEST
        ) return
        if (requestCode == BACKUP_SAVE_REQUEST) {
            handleBackupSaveResult(resultCode, data)
            return
        }
        if (
            requestCode == IMAGE_MULTI_PICK_REQUEST ||
            requestCode == FILE_PICK_REQUEST
        ) {
            handleMultiFileResult(requestCode, resultCode, data)
            return
        }
        val result = if (requestCode == IMAGE_PICK_REQUEST) {
            pendingImageResult.also { pendingImageResult = null }
        } else {
            pendingBackupRestoreResult.also { pendingBackupRestoreResult = null }
        }
        if (result == null) return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK) {
            result.success(null)
            return
        }
        if (uri == null) {
            result.success(null)
            return
        }
        try {
            val directory = if (requestCode == BACKUP_OPEN_REQUEST) {
                File(cacheDir, "backups")
            } else {
                File(filesDir, "attachments/template_imports")
            }
            directory.mkdirs()
            val target = if (requestCode == BACKUP_OPEN_REQUEST) {
                File.createTempFile("backup_", ".zip", directory)
            } else {
                targetFile(uri, directory)
            }
            contentResolver.openInputStream(uri).use { input ->
                if (input == null) throw IllegalStateException("无法读取文件")
                target.outputStream().use { output -> input.copyTo(output) }
            }
            result.success(target.absolutePath)
        } catch (error: Exception) {
            result.error("file_picker_error", error.message, null)
        }
    }

    private fun handleMultiFileResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?,
    ) {
        val result = if (requestCode == IMAGE_MULTI_PICK_REQUEST) {
            pendingImagesResult.also { pendingImagesResult = null }
        } else {
            pendingFilesResult.also { pendingFilesResult = null }
        }
        if (result == null) return
        if (resultCode != Activity.RESULT_OK) {
            result.success(emptyList<String>())
            return
        }
        val uris = mutableListOf<Uri>()
        data?.clipData?.let { clip ->
            for (index in 0 until clip.itemCount) {
                uris.add(clip.getItemAt(index).uri)
            }
        }
        data?.data?.let { uri ->
            if (!uris.contains(uri)) uris.add(uri)
        }
        if (uris.isEmpty()) {
            result.success(emptyList<String>())
            return
        }
        try {
            val directory = File(filesDir, "attachments/template_imports")
            directory.mkdirs()
            val paths = uris.map { uri ->
                val target = targetFile(uri, directory)
                contentResolver.openInputStream(uri).use { input ->
                    if (input == null) throw IllegalStateException("无法读取文件")
                    target.outputStream().use { output -> input.copyTo(output) }
                }
                target.absolutePath
            }
            result.success(paths)
        } catch (error: Exception) {
            result.error("file_picker_error", error.message, null)
        }
    }

    private fun targetFile(uri: Uri, directory: File): File {
        val displayName = contentResolver.query(
            uri,
            arrayOf(OpenableColumns.DISPLAY_NAME),
            null,
            null,
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) cursor.getString(0) else null
        }
        val safeName = displayName
            ?.replace(Regex("[\\\\/:*?\"<>|]"), "_")
            ?.takeIf { it.isNotBlank() }
            ?: "template_${UUID.randomUUID()}.${fileExtension(uri)}"
        return File(directory, "${System.currentTimeMillis()}_$safeName")
    }

    private fun fileSuffix(uri: Uri): String {
        val displayName = contentResolver.query(
            uri,
            arrayOf(OpenableColumns.DISPLAY_NAME),
            null,
            null,
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) cursor.getString(0) else null
        }
        val fromName = displayName
            ?.substringAfterLast('.', "")
            ?.lowercase()
            ?.takeIf { it.isNotEmpty() }
        val fromMime = contentResolver.getType(uri)
            ?.let { MimeTypeMap.getSingleton().getExtensionFromMimeType(it) }
            ?.lowercase()
            ?.takeIf { it.isNotEmpty() }
        return ".${fromName ?: fromMime ?: "dat"}"
    }

    private fun fileExtension(uri: Uri): String = fileSuffix(uri).removePrefix(".")

    private fun handleBackupSaveResult(resultCode: Int, data: Intent?) {
        val result = pendingBackupSaveResult
        val bytes = pendingBackupBytes
        pendingBackupSaveResult = null
        pendingBackupBytes = null
        if (result == null) return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || bytes == null) {
            result.success(null)
            return
        }
        try {
            contentResolver.openOutputStream(uri, "w").use { output ->
                if (output == null) throw IllegalStateException("无法写入备份文件")
                output.write(bytes)
                output.flush()
            }
            result.success(uri.toString())
        } catch (error: Exception) {
            result.error("file_picker_error", error.message, null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.personal.powerlifting/storage",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getDataDirectory" -> result.success(filesDir.absolutePath)
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.personal.powerlifting/files",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "pickImage" -> {
                    if (pendingImageResult != null) {
                        result.error(
                            "file_picker_busy",
                            "另一个图片选择窗口仍然打开",
                            null,
                        )
                    } else {
                        pendingImageResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            type = "image/*"
                            addCategory(Intent.CATEGORY_OPENABLE)
                        }
                        startActivityForResult(intent, IMAGE_PICK_REQUEST)
                    }
                }
                "pickImages" -> {
                    if (pendingImagesResult != null) {
                        result.error(
                            "file_picker_busy",
                            "另一个图片选择窗口仍然打开",
                            null,
                        )
                    } else {
                        pendingImagesResult = result
                        val primaryIntent = if (
                            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
                        ) {
                            Intent(MediaStore.ACTION_PICK_IMAGES).apply {
                                type = "image/*"
                                putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, 5)
                            }
                        } else {
                            documentImageIntent()
                        }
                        if (!tryStartPicker(primaryIntent, IMAGE_MULTI_PICK_REQUEST)) {
                            if (primaryIntent.action != Intent.ACTION_OPEN_DOCUMENT) {
                                if (!tryStartPicker(
                                        documentImageIntent(),
                                        IMAGE_MULTI_PICK_REQUEST,
                                    )
                                ) {
                                    pendingImagesResult = null
                                    result.error(
                                        "file_picker_error",
                                        "无法打开图片选择器，请稍后重试",
                                        null,
                                    )
                                }
                            } else {
                                pendingImagesResult = null
                                result.error(
                                    "file_picker_error",
                                    "无法打开图片选择器，请稍后重试",
                                    null,
                                )
                            }
                        }
                    }
                }
                "pickFiles" -> {
                    if (pendingFilesResult != null) {
                        result.error(
                            "file_picker_busy",
                            "另一个文件选择窗口仍然打开",
                            null,
                        )
                    } else {
                        pendingFilesResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            type = "*/*"
                            addCategory(Intent.CATEGORY_OPENABLE)
                            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                        }
                        startActivityForResult(intent, FILE_PICK_REQUEST)
                    }
                }
                "pickBackup" -> {
                    if (pendingBackupRestoreResult != null) {
                        result.error(
                            "file_picker_busy",
                            "另一个文件选择窗口仍然打开",
                            null,
                        )
                    } else {
                        pendingBackupRestoreResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            type = "application/zip"
                            addCategory(Intent.CATEGORY_OPENABLE)
                        }
                        startActivityForResult(intent, BACKUP_OPEN_REQUEST)
                    }
                }
                "saveBackup" -> {
                    if (pendingBackupSaveResult != null) {
                        result.error(
                            "file_picker_busy",
                            "另一个文件保存窗口仍然打开",
                            null,
                        )
                    } else {
                        val arguments = call.arguments as Map<*, *>
                        val fileName = arguments["fileName"] as String
                        val bytes = arguments["bytes"] as ByteArray
                        pendingBackupSaveResult = result
                        pendingBackupBytes = bytes
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            type = "application/zip"
                            addCategory(Intent.CATEGORY_OPENABLE)
                            putExtra(Intent.EXTRA_TITLE, fileName)
                        }
                        startActivityForResult(intent, BACKUP_SAVE_REQUEST)
                    }
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.personal.powerlifting/secrets",
        ).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "saveApiKey" -> {
                        saveApiKey(call.arguments as String)
                        result.success(null)
                    }
                    "loadApiKey" -> result.success(loadApiKey())
                    "clearApiKey" -> {
                        preferences.edit().remove(API_KEY).apply()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("secure_storage_error", error.message, null)
            }
        }
    }

    private fun documentImageIntent(): Intent {
        return Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            type = "image/*"
            addCategory(Intent.CATEGORY_OPENABLE)
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }
    }

    private fun tryStartPicker(intent: Intent, requestCode: Int): Boolean {
        return try {
            startActivityForResult(intent, requestCode)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun getOrCreateSecretKey(): SecretKey {
        val keyStore = KeyStore.getInstance(ANDROID_KEY_STORE).apply { load(null) }
        val existing = keyStore.getKey(KEY_ALIAS, null) as? SecretKey
        if (existing != null) return existing

        val generator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            ANDROID_KEY_STORE,
        )
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build(),
        )
        return generator.generateKey()
    }

    private fun saveApiKey(value: String) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateSecretKey())
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        val combined = cipher.iv + encrypted
        preferences.edit()
            .putString(API_KEY, Base64.encodeToString(combined, Base64.NO_WRAP))
            .apply()
    }

    private fun loadApiKey(): String? {
        val encoded = preferences.getString(API_KEY, null) ?: return null
        val combined = Base64.decode(encoded, Base64.NO_WRAP)
        if (combined.size <= IV_SIZE) return null
        val iv = combined.copyOfRange(0, IV_SIZE)
        val encrypted = combined.copyOfRange(IV_SIZE, combined.size)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(
            Cipher.DECRYPT_MODE,
            getOrCreateSecretKey(),
            GCMParameterSpec(128, iv),
        )
        return String(cipher.doFinal(encrypted), Charsets.UTF_8)
    }

    companion object {
        private const val ANDROID_KEY_STORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "powerlifting_api_key"
        private const val API_KEY = "api_key"
        private const val IV_SIZE = 12
        private const val IMAGE_PICK_REQUEST = 4317
        private const val BACKUP_OPEN_REQUEST = 4318
        private const val BACKUP_SAVE_REQUEST = 4319
        private const val IMAGE_MULTI_PICK_REQUEST = 4320
        private const val FILE_PICK_REQUEST = 4321
    }
}

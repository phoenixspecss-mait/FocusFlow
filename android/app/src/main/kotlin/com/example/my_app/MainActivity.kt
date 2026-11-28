package com.example.FocusFlow

import android.app.Activity
import android.app.ActivityManager
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.OpenableColumns
import android.view.HapticFeedbackConstants
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val audioSettings by lazy { getSharedPreferences("focus_audio", MODE_PRIVATE) }
    private val cueHandler = Handler(Looper.getMainLooper())
    private val stopCue = Runnable { stopReminder() }
    private var player: MediaPlayer? = null
    private var pendingPicker: MethodChannel.Result? = null
    private var pendingPreview: MethodChannel.Result? = null
    private var focusDeadline = 0L
    private var lastCueAt: Long? = null
    private var pinRequested = false
    private var pinWasActive = false
    private var lastExitAt: Long? = null
    private val activityManager by lazy { getSystemService(ActivityManager::class.java) }
    private val watchPin = object : Runnable {
        override fun run() {
            if (!pinRequested || System.currentTimeMillis() >= focusDeadline) return
            val pinned = isTaskPinned()
            if (pinWasActive && !pinned && getSystemService(PowerManager::class.java)?.isInteractive == true) {
                notifyExitAttempt(unpinned = true)
            }
            pinWasActive = pinned
            cueHandler.postDelayed(this, 350L)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example.FocusFlow/lockTask")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "startLockTask" -> {
                            focusDeadline = (call.arguments as? Number)?.toLong() ?: 0L
                            lastCueAt = null
                            lastExitAt = null
                            cueHandler.removeCallbacks(watchPin)
                            startLockTask()
                            pinRequested = true
                            pinWasActive = isTaskPinned()
                            cueHandler.post(watchPin)
                            result.success(null)
                        }
                        "stopLockTask" -> {
                            focusDeadline = 0L
                            cueHandler.removeCallbacks(watchPin)
                            pinWasActive = false
                            stopReminder()
                            if (pinRequested) {
                                pinRequested = false
                                stopLockTask()
                            }
                            result.success(null)
                        }
                        "getFocusAudio" -> result.success(audioSettings.getString("name", null))
                        "chooseFocusAudio" -> openAudioPicker(result)
                        "removeFocusAudio" -> {
                            stopReminder()
                            releasePermission(audioSettings.getString("uri", null))
                            audioSettings.edit().clear().apply()
                            result.success(null)
                        }
                        "previewFocusAudio" -> {
                            stopReminder()
                            playReminder(previewResult = result)
                        }
                        "playExitCue" -> {
                            playReminder()
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("FOCUS_ACTION_FAILED", "Could not complete the focus action.", null)
                }
            }
    }

    private fun openAudioPicker(result: MethodChannel.Result) {
        if (pendingPicker != null) {
            result.error("PICKER_BUSY", "Audio picker is already open.", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "audio/*"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        }
        pendingPicker = result
        try {
            startActivityForResult(intent, AUDIO_PICKER)
        } catch (error: Exception) {
            pendingPicker = null
            throw error
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != AUDIO_PICKER) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingPicker ?: return
        pendingPicker = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { if (it.moveToFirst()) it.getString(0) else null }
                ?: "Selected audio"
            contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            val previous = audioSettings.getString("uri", null)
            audioSettings.edit().putString("uri", uri.toString()).putString("name", name).apply()
            if (previous != uri.toString()) releasePermission(previous)
            result.success(name)
        } catch (_: Exception) {
            result.error("AUDIO_UNAVAILABLE", "Could not keep access to this audio file.", null)
        }
    }

    private fun releasePermission(value: String?) {
        if (value == null) return
        try {
            contentResolver.releasePersistableUriPermission(Uri.parse(value), Intent.FLAG_GRANT_READ_URI_PERMISSION)
        } catch (_: SecurityException) {
            // The document provider may already have revoked access.
        }
    }

    private fun playReminder(previewResult: MethodChannel.Result? = null, unpinned: Boolean = false) {
        val isPreview = previewResult != null
        val remaining = focusDeadline - System.currentTimeMillis()
        val now = SystemClock.elapsedRealtime()
        if (!isPreview && (remaining <= 0 || player != null ||
                (!unpinned && lastCueAt?.let { now - it < 2500 } == true))) return

        val uri = audioSettings.getString("uri", null)
        if (uri == null) {
            previewResult?.error("NO_AUDIO", "Choose an audio file first.", null)
            return
        }
        if (!isPreview) lastCueAt = now
        pendingPreview = previewResult

        try {
            val next = MediaPlayer()
            player = next
            next.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
            )
            next.setDataSource(this, Uri.parse(uri))
            next.setOnPreparedListener {
                if (player !== it) return@setOnPreparedListener
                if (!isPreview && System.currentTimeMillis() >= focusDeadline) {
                    stopReminder()
                    return@setOnPreparedListener
                }
                try {
                    it.setVolume(0.8f, 0.8f)
                    it.start()
                    pendingPreview?.success(null)
                    pendingPreview = null
                    cueHandler.removeCallbacks(stopCue)
                    val duration = if (isPreview) 4_000L else
                        minOf(12_000L, focusDeadline - System.currentTimeMillis())
                    cueHandler.postDelayed(stopCue, duration.coerceAtLeast(0))
                } catch (_: IllegalStateException) {
                    stopReminder()
                }
            }
            next.setOnCompletionListener { if (player === it) stopReminder() }
            next.setOnErrorListener { failed, _, _ ->
                if (player === failed) stopReminder()
                true
            }
            cueHandler.postDelayed(stopCue, if (isPreview) 8_000L else minOf(12_000L, remaining))
            next.prepareAsync()
        } catch (_: Exception) {
            stopReminder()
        }
    }

    private fun stopReminder() {
        cueHandler.removeCallbacks(stopCue)
        val current = player
        player = null
        current?.release()
        pendingPreview?.error("AUDIO_UNAVAILABLE", "Could not play this file. Choose another audio file.", null)
        pendingPreview = null
    }

    @Suppress("DEPRECATION")
    private fun isTaskPinned(): Boolean {
        val manager = activityManager ?: return false
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            manager.lockTaskModeState != ActivityManager.LOCK_TASK_MODE_NONE
        } else {
            manager.isInLockTaskMode
        }
    }

    private fun notifyExitAttempt(unpinned: Boolean = false) {
        if (System.currentTimeMillis() >= focusDeadline) return
        val now = SystemClock.elapsedRealtime()
        if (!unpinned && lastExitAt?.let { now - it < 2500 } == true) return
        lastExitAt = now
        window.decorView.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
        playReminder(unpinned = unpinned)
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        notifyExitAttempt()
    }

    override fun onStop() {
        super.onStop()
        val power = getSystemService(PowerManager::class.java)
        if (!isChangingConfigurations && !isFinishing && power?.isInteractive == true) {
            // Some launchers background the activity without sending a leave hint.
            playReminder()
        }
    }

    override fun onResume() {
        super.onResume()
        stopReminder()
    }

    override fun onDestroy() {
        cueHandler.removeCallbacks(watchPin)
        stopReminder()
        pendingPicker?.success(null)
        pendingPicker = null
        super.onDestroy()
    }

    companion object {
        private const val AUDIO_PICKER = 4217
    }
}

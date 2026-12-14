package com.zaffa.zaffa

import android.Manifest
import android.content.pm.PackageManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingCamera: MethodChannel.Result? = null

    // Camera permission for the permissions screen: "granted", "denied"
    // (can ask) or "blocked" (only changeable in Settings).
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gahza/camera")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "status" -> result.success(if (granted()) "granted" else "denied")
                    "request" -> {
                        if (granted()) return@setMethodCallHandler result.success("granted")
                        pendingCamera?.success("denied")
                        pendingCamera = result
                        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.CAMERA), CAMERA_REQUEST)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun granted() =
        ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != CAMERA_REQUEST) return
        val status = when {
            granted() -> "granted"
            !ActivityCompat.shouldShowRequestPermissionRationale(this, Manifest.permission.CAMERA) -> "blocked"
            else -> "denied"
        }
        pendingCamera?.success(status)
        pendingCamera = null
    }

    companion object {
        private const val CAMERA_REQUEST = 4201
    }
}

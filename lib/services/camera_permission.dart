// lib/services/camera_permission.dart
//
// Camera permission through a small native bridge (MainActivity.kt on
// Android, AppDelegate.swift on iOS). Picking photos from the gallery
// uses the system photo picker, which needs no permission.

import 'package:flutter/services.dart';

enum CameraAccess { granted, denied, blocked }

class CameraPermission {
  CameraPermission._();

  static const _channel = MethodChannel('gahza/camera');

  static CameraAccess _parse(String? s) => switch (s) {
        'granted' => CameraAccess.granted,
        'blocked' => CameraAccess.blocked,
        _ => CameraAccess.denied,
      };

  static Future<CameraAccess> status() async {
    try {
      return _parse(await _channel.invokeMethod<String>('status'));
    } on MissingPluginException {
      return CameraAccess.denied;
    }
  }

  static Future<CameraAccess> request() async {
    try {
      return _parse(await _channel.invokeMethod<String>('request'));
    } on MissingPluginException {
      return CameraAccess.denied;
    }
  }
}

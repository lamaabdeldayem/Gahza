import AVFoundation
import Flutter
import GoogleMaps
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Google Maps key: GMSApiKey in Info.plist (from the MAPS_API_KEY build setting).
    if let key = Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String, !key.isEmpty {
      GMSServices.provideAPIKey(key)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "CameraPermission") {
      CameraPermission.register(with: registrar)
    }
  }
}


/// Camera permission for the permissions screen: "granted", "denied"
/// (can ask) or "blocked" (only changeable in Settings).
class CameraPermission: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "gahza/camera", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(CameraPermission(), channel: channel)
  }

  private static func status() -> String {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized: return "granted"
    case .notDetermined: return "denied"
    default: return "blocked"
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "status":
      result(CameraPermission.status())
    case "request":
      guard AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined else {
        return result(CameraPermission.status())
      }
      AVCaptureDevice.requestAccess(for: .video) { _ in
        DispatchQueue.main.async { result(CameraPermission.status()) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

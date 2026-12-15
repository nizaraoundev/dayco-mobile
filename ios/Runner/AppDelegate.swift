import Flutter
import GoogleMaps
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Same key as `googleMapsApiKey` (map_service.dart) and AndroidManifest.xml.
    GMSServices.provideAPIKey("AIzaSyAvt6T4bGTPH_oRXArlQQ8l6vMo_LIhP_o")
    GeneratedPluginRegistrant.register(with: self)
    // Lets the tour's GPS task register plugins in its own engine.
    SwiftFlutterForegroundTaskPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

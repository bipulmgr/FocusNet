import Flutter
import UIKit

public class FocusnetPlatformPlugin: NSObject, FlutterPlugin, FocusnetPlatformPluginApi {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = FocusnetPlatformPlugin()
    FocusnetPlatformPluginApiSetup.setUp(binaryMessenger: registrar.messenger(), api: instance)
  }

  public func getPlatformVersion() throws -> String {
    return "iOS " + UIDevice.current.systemVersion
  }
}

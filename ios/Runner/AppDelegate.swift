import Flutter
import UIKit
import PDFKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(name: "study_core/document", binaryMessenger: controller.binaryMessenger)
      channel.setMethodCallHandler { call, result in
        guard call.method == "page" else { result(FlutterMethodNotImplemented); return }
        guard let args = call.arguments as? [String: Any], let path = args["path"] as? String,
              let index = args["index"] as? Int else { result(FlutterError(code: "PDF", message: "잘못된 페이지 요청", details: nil)); return }
        DispatchQueue.global(qos: .userInitiated).async {
          guard let doc = PDFDocument(url: URL(fileURLWithPath: path)), let page = doc.page(at: index) else {
            DispatchQueue.main.async { result(FlutterError(code: "PDF", message: "페이지 열기 실패", details: nil)) }; return
          }
          let box = page.bounds(for: .cropBox)
          let scale = 1800 / max(1, max(box.width, box.height))
          let image = page.thumbnail(of: CGSize(width: box.width * scale, height: box.height * scale), for: .cropBox)
          guard let png = image.pngData() else {
            DispatchQueue.main.async { result(FlutterError(code: "PDF", message: "이미지 변환 실패", details: nil)) }; return
          }
          DispatchQueue.main.async { result(["bytes": FlutterStandardTypedData(bytes: png), "count": doc.pageCount]) }
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

import Flutter
import UniformTypeIdentifiers
import Photos
import PhotosUI
import UIKit
import UserNotifications
import Vision

@main
@objc
class AppDelegate: FlutterAppDelegate, UIImagePickerControllerDelegate,
  UINavigationControllerDelegate, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate
{
  private var bridge: FlutterMethodChannel!
  private var pending: FlutterResult?
  private var tapped: String?
  private var root: FlutterViewController { window!.rootViewController as! FlutterViewController }
  private let center = UNUserNotificationCenter.current()
  private func failure(_ message: String) -> FlutterError {
    FlutterError(code: "native", message: message, details: nil)
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    #if DEVICE_ONLY
      // The device-only build omits Main.storyboard and its Flutter controller.
      window = UIWindow(frame: UIScreen.main.bounds)
      window.rootViewController = FlutterViewController(project: nil, nibName: nil, bundle: nil)
      window.makeKeyAndVisible()
    #endif
    GeneratedPluginRegistrant.register(with: self)
    bridge = FlutterMethodChannel(name: "suiyong", binaryMessenger: root.binaryMessenger)
    bridge.setMethodCallHandler(handle)
    center.delegate = self
    NotificationCenter.default.addObserver(
      self, selector: #selector(refresh), name: UIApplication.significantTimeChangeNotification,
      object: nil)
    return super.application(application, didFinishLaunchingWithOptions: options)
  }
  @objc private func refresh() { bridge.invokeMethod("refresh", arguments: nil) }
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    tapped = String(response.notification.request.identifier.prefix(32))
    refresh()
    completionHandler()
  }
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) { completionHandler([.banner, .list, .sound]) }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let path = call.arguments as? String ?? ""
    let url = URL(fileURLWithPath: path)
    switch call.method {
    case "directory":
      do {
        result(
          try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil,
            create: true
          ).path)
      } catch { result(failure("无法访问本机存储")) }
    case "signature": result(UserDefaults.standard.string(forKey: "signed"))
    case "signed":
      UserDefaults.standard.set(path, forKey: "signed")
      result(nil)
    case "version": result(Bundle.main.infoDictionary?["CFBundleShortVersionString"])
    case "tap":
      result(tapped)
      tapped = nil
    case "open", "settings":
      guard
        let link = URL(
          string: call.method == "settings" ? UIApplication.openSettingsURLString : path)
      else {
        result(false)
        return
      }
      UIApplication.shared.open(link, options: [:]) { result($0) }
    case "authorize":
      center.requestAuthorization(options: [.alert, .sound]) { ok, _ in
        DispatchQueue.main.async { result(ok) }
      }
    case "schedule": schedule(call.arguments as? [[String: Any]] ?? [], result)
    case "pick", "import":
      guard pending == nil else {
        result(failure("请先关闭选择器"))
        return
      }
      pending = result
      let picker: UIViewController
      if call.method == "import" {
        let p = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: true)
        p.delegate = self
        picker = p
      } else if #available(iOS 14, *) {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.preferredAssetRepresentationMode = .current
        let p = PHPickerViewController(configuration: config)
        p.delegate = self
        picker = p
      } else {
        let p = UIImagePickerController()
        p.sourceType = .photoLibrary
        p.delegate = self
        picker = p
      }
      picker.presentationController?.delegate = self
      root.present(picker, animated: true)
    case "scan", "check":
      DispatchQueue.global(qos: .userInitiated).async {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateThumbnailAtIndex(
            src, 0,
            [
              kCGImageSourceCreateThumbnailFromImageAlways: true,
              kCGImageSourceCreateThumbnailWithTransform: true,
              kCGImageSourceThumbnailMaxPixelSize: call.method == "scan" ? 3000 : 256,
            ] as CFDictionary),
          CGImageSourceGetStatusAtIndex(src, 0) == .statusComplete
        else {
          DispatchQueue.main.async { result(self.failure("照片损坏或格式不支持")) }
          return
        }
        var codes = [String]()
        if call.method == "scan" {
          let request = VNDetectBarcodesRequest()
          request.symbologies = [.qr]
          try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
          codes = (request.results ?? []).compactMap {
            $0.payloadStringValue
          }
        }
        let found = codes
        DispatchQueue.main.async { result(found) }
      }
    case "save":
      let save = {
        var created = false
        PHPhotoLibrary.shared().performChanges({
          created = PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url) != nil
        }) { ok, _ in DispatchQueue.main.async { result(ok && created) } }
      }
      if #available(iOS 14, *) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
          DispatchQueue.main.async {
            if status == .authorized || status == .limited { save() } else { result(false) }
          }
        }
      } else {
        save()
      }
    case "share":
      let vc = UIActivityViewController(activityItems: [url], applicationActivities: nil)
      vc.popoverPresentationController?.sourceView = root.view
      vc.popoverPresentationController?.sourceRect = CGRect(
        x: root.view.bounds.midX, y: root.view.bounds.midY, width: 1, height: 1)
      vc.completionWithItemsHandler = { _, _, _, err in
        result(err == nil ? nil : self.failure("导出失败"))
      }
      root.present(vc, animated: true)
    default: result(FlutterMethodNotImplemented)
    }
  }
  private func finish(_ value: Any?) {
    let reply = pending
    pending = nil
    reply?(value)
  }
  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    finish(nil)
  }
  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish(nil) }
  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL])
  { finish(urls.first?.path) }
  func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
    picker.dismiss(animated: true)
    finish(nil)
  }
  func imagePickerController(
    _ picker: UIImagePickerController,
    didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
  ) {
    picker.dismiss(animated: true)
    if let url = info[.imageURL] as? URL { copyPhoto(url) } else { finish(failure("无法读取照片")) }
  }
  private func copyPhoto(_ url: URL?) {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      .appendingPathExtension(url?.pathExtension ?? "jpg")
    var ok = false
    if let url = url {
      do {
        try FileManager.default.copyItem(at: url, to: temp)
        ok = true
      } catch {}
    }
    let value: Any = ok ? temp.path : failure("无法导入照片，请检查本机照片和可用空间")
    DispatchQueue.main.async { self.finish(value) }
  }
  private func schedule(_ rows: [[String: Any]], _ reply: @escaping FlutterResult) {
    center.getNotificationSettings { settings in
      let allowed =
        settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
      self.center.getPendingNotificationRequests { old in
        let wanted = allowed ? rows : []
        let ids = Set(wanted.compactMap { $0["id"] as? String })
        self.center.removePendingNotificationRequests(
          withIdentifiers: old.map { $0.identifier }.filter { !ids.contains($0) })
        let group = DispatchGroup()
        for row in wanted.prefix(64) {
          guard let id = row["id"] as? String, let ms = row["at"] as? NSNumber,
            let body = row["body"] as? String
          else { continue }
          let content = UNMutableNotificationContent()
          content.title = id == "signature" ? "续签提醒" : "生日提醒"
          content.body = body
          content.sound = .default
          let calendar = Calendar(identifier: .gregorian)
          var parts = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: Date(timeIntervalSince1970: ms.doubleValue / 1000))
          parts.calendar = calendar
          let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
          group.enter()
          self.center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
          { _ in group.leave() }
        }
        group.notify(queue: .main) {
          self.center.getPendingNotificationRequests { pending in
            DispatchQueue.main.async {
              reply([
                "status": allowed
                  ? "已授权" : settings.authorizationStatus == .notDetermined ? "未请求" : "未授权",
                "count": pending.count,
              ])
            }
          }
        }
      }
    }
  }
}
@available(iOS 14, *)
extension AppDelegate: PHPickerViewControllerDelegate {
  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let provider = results.first?.itemProvider else {
      finish(nil)
      return
    }
    provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
      self.copyPhoto(url)
    }
  }
}

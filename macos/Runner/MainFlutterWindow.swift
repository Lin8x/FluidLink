import Cocoa
import FlutterMacOS
import UserNotifications

class MainFlutterWindow: NSWindow {
  private var ring: RingNotice?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    ring = RingNotice(flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}

/// "... is ringing this computer", with a button to stop. Clicking or closing it stops it too.
class RingNotice: NSObject, UNUserNotificationCenterDelegate {
  private let channel: FlutterMethodChannel
  private let center = UNUserNotificationCenter.current()
  private let id = "ring"
  private var title: String?

  init(_ messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "fluidlink/ring", binaryMessenger: messenger)
    super.init()
    center.delegate = self
    let stop = UNNotificationAction(identifier: "stop", title: "Stop ringing", options: [])
    center.setNotificationCategories([
      UNNotificationCategory(identifier: id, actions: [stop], intentIdentifiers: [], options: [.customDismissAction])
    ])
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return result(nil) }
      switch call.method {
      case "show":
        self.title = (call.arguments as? [String: Any])?["title"] as? String ?? "Ringing"
        self.show(result)
      case "hide":
        self.title = nil
        self.center.removeDeliveredNotifications(withIdentifiers: [self.id])
        self.center.removePendingNotificationRequests(withIdentifiers: [self.id])
        result(nil)
      case "ask":
        self.center.requestAuthorization(options: [.alert]) { _, _ in }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func show(_ result: @escaping FlutterResult) {
    center.getNotificationSettings { settings in
      DispatchQueue.main.async {
        switch settings.authorizationStatus {
        case .denied:
          result(false)
        case .notDetermined:
          // macOS asks now; the answer can take a while, so the other device doesn't wait for it.
          self.center.requestAuthorization(options: [.alert]) { ok, _ in
            DispatchQueue.main.async { if ok { self.post() } }
          }
          result(true)
        default:
          self.post()
          result(true)
        }
      }
    }
  }

  private func post() {
    guard let title = title else { return }  // stopped meanwhile
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = "Click to stop ringing."
    content.categoryIdentifier = id
    center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
  }

  // Also while FluidLink is the app in front.
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list])
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    DispatchQueue.main.async {
      self.channel.invokeMethod("stop", arguments: nil)
      completionHandler()
    }
  }
}

import Flutter
import UIKit

/// iOS 端入口 + 听辨通道注册。
///
/// 通道名 "minnan/analysis" 必须与 Dart 侧一致。
/// 分析放到后台队列，结果回主线程，因为 MethodChannel 的 result 必须在主线程调用。
@main
@objc class AppDelegate: FlutterAppDelegate {

    private let analyzer = AudioAnalyzer()
    private let worker = DispatchQueue(label: "minnan.analysis", qos: .userInitiated)

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {

        GeneratedPluginRegistrant.register(with: self)

        if let controller = window?.rootViewController as? FlutterViewController {
            let channel = FlutterMethodChannel(
                name: "minnan/analysis",
                binaryMessenger: controller.binaryMessenger
            )

            channel.setMethodCallHandler { [weak self] call, result in
                guard let self = self else {
                    result(nil)
                    return
                }
                switch call.method {
                case "analyzeFile":
                    guard let args = call.arguments as? [String: Any],
                          let path = args["path"] as? String else {
                        result(FlutterError(code: "BAD_ARGS",
                                            message: "缺少 path 参数",
                                            details: nil))
                        return
                    }
                    self.worker.async {
                        do {
                            let json = try self.analyzer.analyze(path: path)
                            DispatchQueue.main.async { result(json) }
                        } catch let e as AnalysisError {
                            DispatchQueue.main.async {
                                result(FlutterError(code: e.code,
                                                    message: e.message,
                                                    details: nil))
                            }
                        } catch {
                            DispatchQueue.main.async {
                                result(FlutterError(code: "ANALYZE_FAILED",
                                                    message: error.localizedDescription,
                                                    details: nil))
                            }
                        }
                    }

                case "cancel":
                    self.analyzer.cancel()
                    result(nil)

                default:
                    result(FlutterMethodNotImplemented)
                }
            }
        }

        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }
}

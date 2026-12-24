import CoreGraphics
import Darwin
import Foundation

// デバイス画面情報から Gemini API パラメータを決定するヘルパー
enum DisplayHelper {
    // Nano Banana 2.1 がサポートする縦長比率と 2K 時のピクセルサイズ
    // 参考: https://ai.google.dev/gemini-api/docs/image-generation
    // ratio label → (w/h 比率, 2K サイズ px)
    private static let supportedPortraitRatios: [(label: String, whRatio: Double)] = [
        ("9:16", 9.0 / 16.0),   // 1536×2752
        ("2:3",  2.0 / 3.0),    // 1696×2528
        ("3:4",  3.0 / 4.0),    // 1792×2400
        ("4:5",  4.0 / 5.0),    // 1856×2304
    ]

    // Duo は開閉状態によらず正方形、それ以外は保存済みの画面サイズに近い縦長比率を返す。
    // 保存済み寸法を使い、画面を持たないバックグラウンド生成でも同じ比率を選ぶ。
    static func preferredGeminiAspectRatio(
        screenPixelWidth: Double?,
        screenPixelHeight: Double?,
        deviceModelIdentifier: String = currentDeviceModelIdentifier
    ) -> String {
        // iPhone Duo のモデル識別子。アプリの表示領域や画面の向きからは判定しない。
        if deviceModelIdentifier == "iPhone19,4" {
            return "1:1"
        }

        guard let width = screenPixelWidth,
              let height = screenPixelHeight,
              width > 0,
              height > 0
        else {
            return "9:16"
        }

        let size = CGSize(width: min(width, height), height: max(width, height))
        return closestGeminiAspectRatio(for: size)
    }

    private static let currentDeviceModelIdentifier: String = {
        #if targetEnvironment(simulator)
        return ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? ""
        #else
        var systemInfo = utsname()
        guard uname(&systemInfo) == 0 else { return "" }
        return withUnsafeBytes(of: systemInfo.machine) { bytes in
            String(decoding: bytes.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        #endif
    }()

    // ネイティブ画面サイズから最も近い Gemini 対応比率文字列を返す
    private static func closestGeminiAspectRatio(for size: CGSize) -> String {
        let ratio = size.width / size.height  // 縦長前提なので < 1
        return supportedPortraitRatios
            .min(by: { abs($0.whRatio - ratio) < abs($1.whRatio - ratio) })?
            .label ?? "9:16"
    }
}

import UIKit

/// Asks StikDebug to attach and enable JIT. Adapted from MeloNX's EnableJIT.swift (MIT).
///
/// On iOS 26 the request carries StikDebug's universal script (Resources/UniversalJIT.js). On TXM
/// devices, which include every iPhone Duo, the core then gets its executable memory from the
/// debugger: it stops on `brk #0xf00d` and the script maps a region and steps past it. The
/// debugger stays attached while games run.
@MainActor
enum JIT {
    static func requestFromStikDebug(completion: @escaping @MainActor (Bool) -> Void) {
        guard let bundleID = Bundle.main.bundleIdentifier,
              var components = URLComponents(string: "stikjit://enable-jit") else {
            completion(false)
            return
        }
        var query = [URLQueryItem(name: "bundle-id", value: bundleID)]
        if #available(iOS 26.0, *), let script = scriptBase64 {
            query.append(URLQueryItem(name: "script-data", value: script))
        }
        components.queryItems = query
        // URLComponents leaves '+', '/' and '=' as-is; base64 needs them escaped in a query.
        components.percentEncodedQuery = components.percentEncodedQuery?
            .replacingOccurrences(of: "+", with: "%2B")
            .replacingOccurrences(of: "/", with: "%2F")
            .replacingOccurrences(of: "=", with: "%3D")

        guard let url = components.url else {
            completion(false)
            return
        }
        UIApplication.shared.open(url, options: [:]) { opened in
            completion(opened)
        }
    }

    private static var scriptBase64: String? {
        guard let url = Bundle.main.url(forResource: "UniversalJIT", withExtension: "js"),
              let data = try? Data(contentsOf: url) else { return nil }
        return data.base64EncodedString()
    }
}

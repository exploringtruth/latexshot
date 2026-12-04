import CoreGraphics
import Foundation
import Security

@MainActor
enum ScreenCaptureAccess {
    case allowed
    case requested
    case unavailable

    // The ad-hoc signed release can have a new code-directory hash even at the same version.
    private static let currentBuild: String = {
        let flags = SecCSFlags()
        var code: SecCode?
        var staticCode: SecStaticCode?
        var signingInfo: CFDictionary?
        if SecCodeCopySelf(flags, &code) == errSecSuccess, let code,
            SecCodeCopyStaticCode(code, flags, &staticCode) == errSecSuccess, let staticCode,
            SecCodeCopySigningInformation(staticCode, flags, &signingInfo) == errSecSuccess,
            let hash = (signingInfo as? [String: Any])?[kSecCodeInfoUnique as String] as? Data,
            !hash.isEmpty
        {
            return "cdhash:\(hash.base64EncodedString())"
        }
        if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String {
            return "version:\(version)"
        }
        return "launch:\(UUID())"
    }()

    static func check(
        preferences: Preferences,
        build: String? = nil,
        preflight: () -> Bool = CGPreflightScreenCaptureAccess,
        request: () -> Bool = CGRequestScreenCaptureAccess
    ) -> Self {
        if preflight() { return .allowed }
        let identity = build ?? currentBuild
        // Older versions stored a single Bool that could suppress requests after an update.
        guard preferences.lastScreenAccessRequestBuild != identity else { return .unavailable }
        preferences.lastScreenAccessRequestBuild = identity
        return request() ? .allowed : .requested
    }
}

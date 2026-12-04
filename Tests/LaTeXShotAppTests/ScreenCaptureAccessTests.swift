import Foundation
import Testing
@testable import LaTeXShotApp

@MainActor
struct ScreenCaptureAccessTests {
    @Test func legacyAttemptDoesNotSuppressTheCurrentBuildRequest() throws {
        let domain = "LaTeXShotAppTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set(true, forKey: "attemptedScreenAccess")
        let preferences = Preferences(defaults: defaults)

        var requests = 0
        func request() -> Bool {
            requests += 1
            return false
        }
        let first = ScreenCaptureAccess.check(
            preferences: preferences, build: "cdhash:original", preflight: { false }, request: request
        )
        let repeated = ScreenCaptureAccess.check(
            preferences: Preferences(defaults: defaults), build: "cdhash:original",
            preflight: { false }, request: request
        )

        #expect(first == .requested)
        #expect(repeated == .unavailable)
        #expect(requests == 1)

        let rebuilt = ScreenCaptureAccess.check(
            preferences: preferences, build: "cdhash:rebuilt", preflight: { false }, request: request
        )
        #expect(rebuilt == .requested)
        #expect(requests == 2)
        #expect(preferences.lastScreenAccessRequestBuild == "cdhash:rebuilt")
    }

    @Test func aLaterGrantPassesPreflightForTheSameBuild() throws {
        let domain = "LaTeXShotAppTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let preferences = Preferences(defaults: defaults)
        preferences.lastScreenAccessRequestBuild = "cdhash:current"

        let result = ScreenCaptureAccess.check(
            preferences: preferences, build: "cdhash:current", preflight: { true },
            request: {
                Issue.record("An authorized process should not request access.")
                return false
            }
        )
        #expect(result == .allowed)
    }

    @Test func anImmediateGrantFromTheSystemRequestAllowsCapture() throws {
        let domain = "LaTeXShotAppTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let result = ScreenCaptureAccess.check(
            preferences: Preferences(defaults: defaults), build: "cdhash:current",
            preflight: { false }, request: { true }
        )
        #expect(result == .allowed)
    }
}

import XCTest
@testable import DewCore

/// Base class for shell-state tests: a fresh named `UserDefaults` suite per test (removed in
/// tearDown) and a deterministic `ManualScheduler` (no real sleeping).
@MainActor
class ShellTestCase: XCTestCase {
  private var testSuiteName: String!
  var testDefaults: UserDefaults!
  var scheduler: ManualScheduler!

  override func setUp() async throws {
    try await super.setUp()
    testSuiteName = "DewCoreTests.Shell.\(name)"
    testDefaults = UserDefaults(suiteName: testSuiteName)!
    testDefaults.removePersistentDomain(forName: testSuiteName)
    scheduler = ManualScheduler()
  }

  override func tearDown() async throws {
    testDefaults.removePersistentDomain(forName: testSuiteName)
    testDefaults = nil
    testSuiteName = nil
    scheduler = nil
    try await super.tearDown()
  }
}

/// Main-actor counter for closures handed to schedulers/toasts/undo.
@MainActor
final class ShellCallLog {
  private(set) var entries: [String] = []
  var count: Int { entries.count }

  func record(_ entry: String = "") {
    entries.append(entry)
  }
}

/// Records whether an Observation `onChange` fired.
final class ShellChangeFlag: @unchecked Sendable {
  var fired = false
}

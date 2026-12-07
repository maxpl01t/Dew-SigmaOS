#if DEW_HARNESS_BUNDLE
@testable import Dew
#endif
import AppKit
import DewCore

/// A page's location request from a host that only looks like a bank's (`PermissionModalView`).
@MainActor
final class LongHostPermission: PermissionRequest {
  let origin: URL?
  let kinds: Set<PermissionKind> = [.geolocation]
  private(set) var answered: PermissionDecision?

  init(origin: URL?) { self.origin = origin }

  func respond(_ decision: PermissionDecision, remember: Bool) { answered = decision }
}

import AppKit
import ApplicationServices
import Foundation
import Testing
@testable import Lanterna

// MARK: - ListingPromiseTests

/// The listing promise, checked over its whole input domain.
///
/// Promise: a window the user can see, owned by another process, becomes a
/// row. Every combination below runs through the real candidacy rule, the
/// real accessibility reader (fed by `FakeApplication`), and the real
/// enumerator, so a rule added to any of them is checked here.
@MainActor
struct ListingPromiseTests {

  // MARK: Internal

  @Test
  func everyVisibleWindowOfAnotherProcessBecomesARow() {
    var violations = [Property: [String]]()
    var checked = 0
    for listing in ListingCase.domain {
      checked += 1
      let rows = Self.rows(for: listing)
      for property in Property.allCases {
        if let message = property.violation(of: listing, rows: rows) {
          violations[property, default: []].append(message)
        }
      }
    }
    // A domain that quietly shrank would pass by checking less.
    #expect(checked == 15558, "listing promise: checked \(checked) cases")
    for property in Property.allCases {
      guard let found = violations[property], !found.isEmpty else { continue }
      Issue.record(Comment(rawValue: "\(property.rawValue): \(found.count) counterexamples, e.g.\n  "
          + found.prefix(5).joined(separator: "\n  ")))
    }
  }

  // MARK: Private

  /// The rows one application with at most one window turns into.
  ///
  /// `listableApplications()` reads the live workspace and window server, so
  /// the harness calls the decision it makes per application, `admission`,
  /// with what the window server would report for this case.
  private static func rows(for listing: ListingCase) -> [WindowItem] {
    let processIdentifier: pid_t = 4242
    let current: pid_t = listing.ownProcess ? processIdentifier : 1
    let fake = FakeApplication(windowCount: listing.hasWindow ? 1 : 0)
    let role = listing.role
    let subrole = listing.subrole
    let title = listing.title
    let minimized = listing.isMinimized
    let fullscreen = listing.isFullscreen
    let windowID = listing.windowID
    fake.attributeResult = { index, name in
      guard index == 0 else { return nil }
      switch name {
      case kAXRoleAttribute: return answer(role)
      case kAXSubroleAttribute: return answer(subrole)
      case kAXTitleAttribute: return answer(title)
      case kAXMinimizedAttribute: return (.success, minimized ? kCFBooleanTrue : kCFBooleanFalse)
      case fullscreenAttributeName: return (.success, fullscreen ? kCFBooleanTrue : kCFBooleanFalse)
      default: return nil
      }
    }
    fake.windowIDResult = { _ in
      windowID.map { (.success, $0) } ?? (.illegalArgument, 0)
    }
    let result = fake.reader().read(processIdentifier: processIdentifier, otherSpaceWindows: [], isHidden: false)
    let ordinary: Set<CGWindowID> =
      switch listing.windowServer {
      case .showsThisWindow: windowID.map { [$0] } ?? []
      case .showsAnotherWindow: [99]
      case .showsNothing: []
      }
    let candidates = RunningApplicationInfo.admission(
      activationPolicy: listing.policy,
      processIdentifier: processIdentifier,
      currentProcess: current,
      ordinaryWindows: ordinary
    ).map { [application(processIdentifier, name: "Probe", admission: $0)] } ?? []
    return WindowEnumerator(
      reader: FakeReader([processIdentifier: result]),
      locator: FakeSpaceLocator()
    ).enumerate(applications: candidates, startedAt: .now).items
  }

}

// MARK: - ListingCase

/// One application with zero or one window, described by what the
/// accessibility API and the workspace would report for it.
private struct ListingCase {

  static let policies: [NSApplication.ActivationPolicy] = [.regular, .accessory, .prohibited]
  static let roles: [String?] = [kAXWindowRole, kAXScrollAreaRole, nil]
  static let subroles: [String?] = [
    kAXStandardWindowSubrole,
    kAXDialogSubrole,
    kAXSystemDialogSubrole,
    kAXFloatingWindowSubrole,
    kAXSystemFloatingWindowSubrole,
    kAXUnknownSubrole,
    "AXSomethingNewInTheNextRelease",
    nil,
  ]
  static let titles = ["", " ", "Update available"]
  static let windowIDs: [CGWindowID?] = [nil, 0, 42]

  /// Every combination, plus each application with no window at all.
  static var domain: [ListingCase] {
    var all = [ListingCase]()
    for policy in policies {
      for ownProcess in [false, true] {
        all.append(ListingCase(policy: policy, ownProcess: ownProcess, hasWindow: false))
        for role in roles {
          for subrole in subroles {
            for title in titles {
              for isMinimized in [false, true] {
                for isFullscreen in [false, true] {
                  for windowID in windowIDs {
                    for windowServer in WindowServerReport.allCases {
                      all.append(ListingCase(
                        policy: policy,
                        ownProcess: ownProcess,
                        hasWindow: true,
                        role: role,
                        subrole: subrole,
                        title: title,
                        isMinimized: isMinimized,
                        isFullscreen: isFullscreen,
                        windowID: windowID,
                        windowServer: windowServer
                      ))
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
    return all
  }

  let policy: NSApplication.ActivationPolicy
  let ownProcess: Bool
  let hasWindow: Bool
  var role: String? = nil
  var subrole: String? = nil
  var title = ""
  var isMinimized = false
  var isFullscreen = false
  var windowID: CGWindowID? = nil
  var windowServer = WindowServerReport.showsNothing

  /// A window the user can see and switch to: a window role (or one that
  /// could not be read), a standard or dialog subrole, and a real id.
  var isVisibleWindow: Bool {
    hasWindow
      && (role == kAXWindowRole || role == nil)
      && [kAXStandardWindowSubrole, kAXDialogSubrole, kAXSystemDialogSubrole].contains(subrole)
      && windowID != nil && windowID != 0
  }

  /// An element that must never become a window row whoever owns it.
  var isNeverAWindowRow: Bool {
    !hasWindow
      || role == kAXScrollAreaRole
      || [kAXFloatingWindowSubrole, kAXSystemFloatingWindowSubrole].contains(subrole)
      || windowID == nil || windowID == 0
  }

  var summary: String {
    let policyName =
      switch policy {
      case .regular: "regular"
      case .accessory: "accessory"
      case .prohibited: "prohibited"
      @unknown default: "unknown"
      }
    guard hasWindow else { return "\(policyName) app\(ownProcess ? " (own process)" : "") with no window" }
    return "\(policyName) app\(ownProcess ? " (own process)" : ""), role \(role ?? "unreadable"), "
      + "subrole \(subrole ?? "unreadable"), title \"\(title)\", minimized \(isMinimized), "
      + "fullscreen \(isFullscreen), id \(windowID.map(String.init) ?? "none"), "
      + "window server \(windowServer)"
  }

}

// MARK: - WindowServerReport

/// What the window server lists as an ordinary on-screen window (below the
/// menu bar's level, not transparent) for the application.
private enum WindowServerReport: CaseIterable {
  case showsThisWindow
  /// The application has another ordinary window, so it is read, and this
  /// one must still be held back.
  case showsAnotherWindow
  case showsNothing
}

// MARK: - Property

/// The promise, split into parts that fail separately.
private enum Property: String, CaseIterable {
  /// A: a visible window of another regular process, or of an accessory
  /// process when the window server shows it as ordinary, is a row.
  case visibleWindowIsListed = "A visible window of another regular app, or a shown one of a menu-bar app, becomes a row"
  /// B: floating panels, non-windows, and windows without an id never are.
  case nonWindowIsNotListed = "A non-window, floating panel, or window without an id never becomes a window row"
  /// C: only a regular app may stand in as a windowless row; menu-bar
  /// agents would otherwise flood the list.
  case onlyRegularAppsGetWindowlessRows = "Only a regular app gets a row standing for the app itself"
  /// D: the switcher never lists itself.
  case ownProcessIsNotListed = "Lanterna's own process never gets a row"
  /// E: a menu-bar app's window the window server does not show as ordinary
  /// (menu-bar level, transparent, off screen) never is a row.
  case unshownMenuBarWindowIsNotListed = "A menu-bar app's window the window server does not show never becomes a row"

  // MARK: Internal

  func violation(of listing: ListingCase, rows: [WindowItem]) -> String? {
    switch self {
    case .visibleWindowIsListed:
      guard
        !listing.ownProcess, listing.isVisibleWindow,
        listing.policy == .regular || listing.policy == .accessory && listing.windowServer == .showsThisWindow
      else { return nil }
      return rows.contains { $0.id.windowID == listing.windowID }
        ? nil
        : "\(listing.summary) -> no row"

    case .nonWindowIsNotListed:
      guard listing.isNeverAWindowRow else { return nil }
      return rows.contains { $0.id.windowID != nil } ? "\(listing.summary) -> listed as a window" : nil

    case .onlyRegularAppsGetWindowlessRows:
      guard listing.policy != .regular else { return nil }
      return rows.contains { $0.id.windowID == nil } ? "\(listing.summary) -> listed as an app row" : nil

    case .ownProcessIsNotListed:
      guard listing.ownProcess else { return nil }
      return rows.isEmpty ? nil : "\(listing.summary) -> \(rows.count) rows"

    case .unshownMenuBarWindowIsNotListed:
      guard listing.policy == .accessory, listing.windowServer != .showsThisWindow else { return nil }
      return rows.isEmpty ? nil : "\(listing.summary) -> \(rows.count) rows"
    }
  }
}

/// An attribute answer: the value, or "no value" for one that is absent.
private func answer(_ value: String?) -> (AXError, CFTypeRef?) {
  value.map { (.success, $0 as CFString) } ?? (.noValue, nil)
}

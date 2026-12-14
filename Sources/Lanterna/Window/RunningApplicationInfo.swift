import AppKit

// MARK: - RunningApplicationInfo

/// One running application the switcher may list windows for.
///
/// Built on the main thread before any window is read, and kept there by
/// `@MainActor` on this type: the `NSRunningApplication` it is built from and
/// the `NSImage` it holds are used from the main thread only, by policy, not
/// because they could not be sent. Only the process identifier travels to the
/// reading threads; the name and icon wait here and are attached to the rows
/// afterwards.
@MainActor
struct RunningApplicationInfo {
  let processIdentifier: pid_t
  let name: String
  let bundleIdentifier: String?
  /// Whether the application is hidden. Read here, on the main thread,
  /// beside the names and icons — never by the parallel reading.
  let isHidden: Bool
  let icon: NSImage
  let admission: WindowAdmission

  /// Applications that may own a window the user switches to, in the order
  /// the workspace reports. Ordering for display happens later, from the
  /// process identifier, because this order is not guaranteed.
  static func listableApplications() -> [RunningApplicationInfo] {
    // The pool frees this pass's Objective-C temporaries as it ends,
    // rather than when the run loop next drains.
    autoreleasepool {
      let currentProcess = getpid()
      let onScreen = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
      let ordinary = ordinaryWindowsByOwner(onScreen as? [[String: Any]] ?? [])
      return NSWorkspace.shared.runningApplications.compactMap { application in
        guard
          let admission = admission(
            activationPolicy: application.activationPolicy,
            processIdentifier: application.processIdentifier,
            currentProcess: currentProcess,
            ordinaryWindows: ordinary[application.processIdentifier] ?? []
          )
        else {
          return nil
        }
        return RunningApplicationInfo(
          processIdentifier: application.processIdentifier,
          name: displayName(
            localizedName: application.localizedName,
            bundleURL: application.bundleURL,
            executableURL: application.executableURL,
            processIdentifier: application.processIdentifier
          ),
          bundleIdentifier: application.bundleIdentifier,
          isHidden: application.isHidden,
          icon: resolvedIcon(application.icon),
          admission: admission
        )
      }
    }
  }

  /// A menu-bar app (`.accessory`, as `LSUIElement` apps are) is read only
  /// while it shows an ordinary window, such as an update dialog: reading
  /// every agent costs a pass about a second. Background-only processes
  /// show nothing, and the switcher's own panel must not list itself.
  nonisolated static func admission(
    activationPolicy: NSApplication.ActivationPolicy,
    processIdentifier: pid_t,
    currentProcess: pid_t,
    ordinaryWindows: Set<CGWindowID>
  ) -> WindowAdmission? {
    guard processIdentifier != currentProcess else { return nil }
    switch activationPolicy {
    case .regular: return .everyWindow
    case .accessory: return ordinaryWindows.isEmpty ? nil : .only(ordinaryWindows)
    default: return nil
    }
  }

  /// On-screen windows below the menu bar's level and not fully transparent,
  /// by owner. Menu-bar managers and dictation overlays keep invisible or
  /// menu-bar-level windows that the accessibility API reports as dialogs.
  nonisolated static func ordinaryWindowsByOwner(_ windows: [[String: Any]]) -> [pid_t: Set<CGWindowID>] {
    let menuBarLevel = Int(CGWindowLevelForKey(.mainMenuWindow))
    var result = [pid_t: Set<CGWindowID>]()
    for window in windows {
      guard
        let owner = window[kCGWindowOwnerPID as String] as? pid_t,
        let number = window[kCGWindowNumber as String] as? CGWindowID,
        let layer = window[kCGWindowLayer as String] as? Int, layer < menuBarLevel,
        (window[kCGWindowAlpha as String] as? Double ?? 1) > 0
      else { continue }
      result[owner, default: []].insert(number)
    }
    return result
  }

  /// The name shown in the Dock, or the closest thing to it that can be
  /// found. Never empty: a row without a name is worse than a row named after
  /// its process, and the name is also what an untitled window shows.
  nonisolated static func displayName(
    localizedName: String?,
    bundleURL: URL?,
    executableURL: URL?,
    processIdentifier: pid_t
  ) -> String {
    if let localizedName, !localizedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      return localizedName
    }
    if let name = bundleURL?.deletingPathExtension().lastPathComponent, !name.isEmpty {
      return name
    }
    if let name = executableURL?.lastPathComponent, !name.isEmpty {
      return name
    }
    return "pid \(processIdentifier)"
  }

  /// The icon slot is never empty, so an application that reports no icon
  /// shares the generic one.
  static func resolvedIcon(_ icon: NSImage?) -> NSImage {
    icon ?? AppIconResolver.placeholder
  }
}

// MARK: - WindowAdmission

/// Which of an application's windows may become rows.
enum WindowAdmission: Equatable {
  /// A Dock app: every window it reports, and a row of its own when it has
  /// none.
  case everyWindow
  /// A menu-bar app: only these windows, never a row of its own, or every
  /// agent would crowd the list.
  case only(Set<CGWindowID>)
}

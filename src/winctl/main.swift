// winctl places app windows at fractional positions on screen. Raycast script
// commands call it from hotkeys, so it runs and exits instead of staying
// resident; the Accessibility grant it relies on is the calling app's.

import AppKit
import ApplicationServices

let usage = """
  usage: winctl summon <bundle-id> <x,y,w,h>
         winctl split <left-bundle-id> <right-bundle-id> <ratio,...>

    summon  Open the app and place its window on the main screen, remembering
            where the window was. If the app is already in front and in place,
            put the window back where it was and return focus to the app that
            had it. With nothing remembered, hide the app instead.
    split   Put two apps side by side on the main screen, the left one taking
            the first ratio of the width. If both are already split at one of
            the ratios, step to the next ratio instead.

  Positions are fractions of the screen's usable area, as decimals or a/b,
  for example 0.2,0.03,0.6,0.94 or 1/6,0,2/3,1.
  """

enum WinctlError: Error {
  case usage(String)
  case failed(String)
}

// Misplaced windows and slow runs are rare and hard to reproduce, so a run that
// is slow or notes something odd leaves one line in ~/Library/Logs/winctl.log.
// WINCTL_TRACE=1 prints the line for every run, to stderr.
final class Trace: @unchecked Sendable {
  private let start = Date()
  private let lock = NSLock()
  private var entries: [String] = []
  private var odd = false

  private func milliseconds(_ seconds: TimeInterval) -> Int { Int((seconds * 1000).rounded()) }

  func mark(_ name: String) {
    lock.lock()
    entries.append("\(name)=\(milliseconds(Date().timeIntervalSince(start)))ms")
    lock.unlock()
  }

  func note(_ text: String) {
    lock.lock()
    odd = true
    entries.append(text)
    lock.unlock()
  }

  func finish(_ args: [String]) {
    let total = Date().timeIntervalSince(start)
    let verbose = ProcessInfo.processInfo.environment["WINCTL_TRACE"] == "1"
    guard verbose || odd || total > 0.4 else { return }
    let stamp = ISO8601DateFormatter().string(from: Date())
    let line =
      "\(stamp) \(args.joined(separator: " ")) total=\(milliseconds(total))ms "
      + entries.joined(separator: " ") + "\n"
    if verbose { FileHandle.standardError.write(Data(line.utf8)) }
    guard odd || total > 0.4 else { return }
    let path = NSHomeDirectory() + "/Library/Logs/winctl.log"
    if !FileManager.default.fileExists(atPath: path) {
      FileManager.default.createFile(atPath: path, contents: nil)
    }
    if let handle = FileHandle(forWritingAtPath: path) {
      handle.seekToEndOfFile()
      handle.write(Data(line.utf8))
      try? handle.close()
    }
  }
}

let trace = Trace()

// Where summon found a window before it moved it, and which app had focus, so
// the next press can put both back instead of hiding the app.
struct Origin: Codable {
  let x: Double
  let y: Double
  let width: Double
  let height: Double
  let previous: String?

  init(frame: CGRect, previous: String?) {
    x = frame.minX
    y = frame.minY
    width = frame.width
    height = frame.height
    self.previous = previous
  }

  var frame: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

let originsPath = NSHomeDirectory() + "/Library/Application Support/winctl/origins.json"

func loadOrigins() -> [String: Origin] {
  guard let data = FileManager.default.contents(atPath: originsPath),
    let origins = try? JSONDecoder().decode([String: Origin].self, from: data)
  else { return [:] }
  return origins
}

func saveOrigins(_ origins: [String: Origin]) {
  let directory = (originsPath as NSString).deletingLastPathComponent
  try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
  if let data = try? JSONEncoder().encode(origins) {
    try? data.write(to: URL(fileURLWithPath: originsPath), options: .atomic)
  }
}

func remember(_ bundleID: String, frame: CGRect, previous: String?) {
  var origins = loadOrigins()
  origins[bundleID] = Origin(frame: frame, previous: previous ?? origins[bundleID]?.previous)
  saveOrigins(origins)
}

func parseFraction(_ text: String) throws -> Double {
  let pieces = text.split(separator: "/", omittingEmptySubsequences: false)
  let numbers = pieces.compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
  let value: Double
  switch (pieces.count, numbers.count) {
  case (1, 1): value = numbers[0]
  case (2, 2) where numbers[1] != 0: value = numbers[0] / numbers[1]
  default: throw WinctlError.usage("bad fraction \(text)")
  }
  guard (0...1).contains(value) else {
    throw WinctlError.usage("fraction \(text) is outside 0-1")
  }
  return value
}

func parseRatios(_ spec: String) throws -> [Double] {
  let ratios = try spec.split(separator: ",").map { try parseFraction(String($0)) }
  guard !ratios.isEmpty, ratios.allSatisfy({ $0 > 0 && $0 < 1 }) else {
    throw WinctlError.usage("bad ratios \(spec): want fractions between 0 and 1")
  }
  return ratios
}

struct UnitRect {
  let x: Double
  let y: Double
  let width: Double
  let height: Double

  func frame(in area: CGRect) -> CGRect {
    CGRect(
      x: (area.minX + x * area.width).rounded(),
      y: (area.minY + y * area.height).rounded(),
      width: (width * area.width).rounded(),
      height: (height * area.height).rounded())
  }
}

extension UnitRect {
  init(parsing spec: String) throws {
    let parts = spec.split(separator: ",").map { try? parseFraction(String($0)) }
    guard parts.count == 4, let x = parts[0], let y = parts[1], let w = parts[2], let h = parts[3]
    else { throw WinctlError.usage("bad position \(spec): want four fractions x,y,w,h") }
    // Tolerance for float sums like 1/3 + 2/3.
    guard x + w <= 1.0001, y + h <= 1.0001, w > 0, h > 0
    else { throw WinctlError.usage("bad position \(spec): window must fit on the screen") }
    self.init(x: x, y: y, width: w, height: h)
  }
}

// MARK: - Screens

// NSScreen frames have a bottom-left origin; AX positions are top-left, anchored
// at the primary screen's top edge.
func usableArea(of screen: NSScreen) -> CGRect {
  let primaryHeight = NSScreen.screens[0].frame.height
  let visible = screen.visibleFrame
  return CGRect(
    x: visible.minX, y: primaryHeight - visible.maxY, width: visible.width, height: visible.height)
}

// MARK: - Accessibility

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
  var value: CFTypeRef?
  guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else {
    return nil
  }
  return value
}

func elementAttribute(_ element: AXUIElement, _ name: String) -> AXUIElement? {
  guard let value = attribute(element, name), CFGetTypeID(value) == AXUIElementGetTypeID() else {
    return nil
  }
  return (value as! AXUIElement)
}

func isStandardWindow(_ window: AXUIElement) -> Bool {
  attribute(window, kAXSubroleAttribute) as? String == kAXStandardWindowSubrole
}

// The focused window can be a dialog, a floating panel, or picture-in-picture,
// none of which should fill half the screen. Falls back to it only when the app
// reports no standard window at all.
// Each lookup is a call into the other app, so it stops at the first standard
// window and reads the whole window list only when the focused and main
// windows are not one.
func primaryWindow(of app: AXUIElement) -> AXUIElement? {
  let focused = elementAttribute(app, kAXFocusedWindowAttribute)
  if let focused, isStandardWindow(focused) { return focused }
  let main = elementAttribute(app, kAXMainWindowAttribute)
  if let main, isStandardWindow(main) { return main }
  let windows = attribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
  return windows.first(where: isStandardWindow) ?? focused ?? main
}

func frame(of window: AXUIElement) -> CGRect? {
  guard let position = attribute(window, kAXPositionAttribute),
    let size = attribute(window, kAXSizeAttribute)
  else { return nil }
  var origin = CGPoint.zero
  var dimensions = CGSize.zero
  guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
    AXValueGetValue(size as! AXValue, .cgSize, &dimensions)
  else { return nil }
  return CGRect(origin: origin, size: dimensions)
}

// Apps round or clamp a requested size by a few points, so an exact match
// would never count as in place for some of them.
func roughlyEqual(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 8) -> Bool {
  abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
    && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
}

@discardableResult
func setPosition(_ window: AXUIElement, _ origin: CGPoint) -> AXError {
  var origin = origin
  let value = AXValueCreate(.cgPoint, &origin)!
  return AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
}

@discardableResult
func setSize(_ window: AXUIElement, _ size: CGSize) -> AXError {
  var size = size
  let value = AXValueCreate(.cgSize, &size)!
  return AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
}

struct Move {
  let app: AXUIElement
  let window: AXUIElement
  let target: CGRect
}

func setFrames(_ moves: [Move]) {
  // While AXEnhancedUserInterface is on, Zen ignores AX moves but still
  // applies resizes (Chromium and Electron apps misbehave similarly).
  // Activating an app switches it back on, and the apps being opened can
  // activate while the windows are placed, so it goes off again before each one.
  let enhancedUI = "AXEnhancedUserInterface"
  let apps = moves.map(\.app)
  let enhancedApps = apps.filter { attribute($0, enhancedUI) as? Bool == true }
  let disableEnhancedUI = {
    for app in apps { AXUIElementSetAttributeValue(app, enhancedUI as CFString, kCFBooleanFalse) }
  }
  defer {
    for app in enhancedApps {
      AXUIElementSetAttributeValue(app, enhancedUI as CFString, kCFBooleanTrue)
    }
  }

  for move in moves where attribute(move.window, kAXMinimizedAttribute) as? Bool == true {
    AXUIElementSetAttributeValue(move.window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
  }

  // Windows that grow go first, then the ones that shrink, so the wallpaper
  // never shows between two split windows while one waits for the other. Each
  // group lands at once: apps answer at different speeds, and one after the
  // other the slow one would lag the fast one.
  let starts = moves.map { frame(of: $0.window) }
  let growing = moves.indices.filter {
    moves[$0].target.width * moves[$0].target.height
      >= (starts[$0].map { $0.width * $0.height } ?? 0)
  }
  let shrinking = moves.indices.filter { !growing.contains($0) }
  let deadline = Date().addingTimeInterval(landingBudget)
  for group in [growing, shrinking] where !group.isEmpty {
    disableEnhancedUI()
    DispatchQueue.concurrentPerform(iterations: group.count) { index in
      let move = moves[group[index]]
      land(move.window, at: move.target, from: starts[group[index]], until: deadline)
    }
  }
}

// Every call into an app that has stopped answering waits out the Accessibility
// timeout, and the run holds the lock the whole time. After this long, landing
// gives up and logs.
let landingBudget: TimeInterval = 1.5

// The frame is read back right after each pass, because apps sometimes apply a
// request late or round it. The 5ms wait comes only when the read-back is off,
// so a window that landed first time costs no sleep and no second read. Writes
// that would change nothing are skipped: each one costs the app a repaint.
// Three passes, then it gives up and logs. An app that stops answering ends it
// at once, and so does the deadline.
//
// The order inside a pass decides what shows between two writes, and it must
// never be the desktop. A window moving right goes first: with its old size it
// hangs past the screen edge, which shows nothing, while resizing first would
// leave a strip of desktop along the right edge. Otherwise the size goes first.
// A resize that would run past the screen edge from where the window is now,
// including on another screen, gets clamped to fit, so after the move the size
// is written again at once, not on the next pass: the next pass starts after a
// read and a sleep, which is long enough to see.
func land(_ window: AXUIElement, at target: CGRect, from start: CGRect?, until deadline: Date) {
  var current = start
  for pass in 0..<3 {
    guard let before = current else { return }
    if roughlyEqual(before, target, tolerance: 1) { return }
    if Date() >= deadline {
      trace.note("landing ran out of time")
      return
    }
    let resizes =
      abs(before.width - target.width) > 0.5 || abs(before.height - target.height) > 0.5
    let moves = abs(before.minX - target.minX) > 0.5 || abs(before.minY - target.minY) > 0.5
    var unresponsive = false
    func put(_ write: () -> AXError) {
      if !unresponsive && write() == .cannotComplete { unresponsive = true }
    }
    if moves && target.minX > before.minX {
      put { setPosition(window, target.origin) }
      if resizes { put { setSize(window, target.size) } }
    } else {
      if resizes { put { setSize(window, target.size) } }
      if moves {
        put { setPosition(window, target.origin) }
        if resizes { put { setSize(window, target.size) } }
      }
    }
    if unresponsive {
      trace.note("app stopped answering")
      return
    }
    current = frame(of: window)
    if let after = current, roughlyEqual(after, target, tolerance: 1) { return }
    if pass < 2 {
      Thread.sleep(forTimeInterval: 0.005)
      current = frame(of: window)
    }
  }
  if let final = current, !roughlyEqual(final, target) {
    trace.note("missed target \(target) got \(final)")
  }
}

// MARK: - Apps

// NSWorkspace.openApplication instead of NSRunningApplication.activate: since
// macOS 14 a background process cannot reliably take focus for another app,
// and opening also launches the app or reopens its window when none is
// showing. It runs on a background queue while the window is waited for
// instead of before it.
final class Opening {
  let bundleIDs: [String]
  private let done = DispatchSemaphore(value: 0)
  private var failed = false

  // Opens the apps in order, so the last one ends up focused.
  init(_ bundleIDs: [String]) throws {
    var urls: [URL] = []
    for id in bundleIDs {
      guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
        throw WinctlError.failed("cannot open \(id): not installed")
      }
      urls.append(url)
    }
    self.bundleIDs = bundleIDs
    DispatchQueue.global(qos: .userInteractive).async { [self] in
      for url in urls {
        let step = DispatchSemaphore(value: 0)
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        var ok = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
          ok = error == nil
          step.signal()
        }
        step.wait()
        if !ok {
          failed = true
          break
        }
      }
      done.signal()
    }
  }

  func finish() throws {
    done.wait()
    if failed {
      throw WinctlError.failed("cannot open \(bundleIDs.joined(separator: ", "))")
    }
  }
}

func waitForWindow(of bundleID: String, timeout: TimeInterval) -> (AXUIElement, AXUIElement)? {
  let deadline = Date().addingTimeInterval(timeout)
  repeat {
    if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
    {
      let app = AXUIElementCreateApplication(running.processIdentifier)
      if let window = primaryWindow(of: app) { return (app, window) }
    }
    Thread.sleep(forTimeInterval: 0.015)
  } while Date() < deadline
  return nil
}

// MARK: - Commands

// The default AX timeout is about 6s per call. A beachballing app would hold
// the lock that long for each call, and every later press queues behind it.
let accessibilityTimeout: Float = 1

// The second press puts the window back where the first one found it and gives
// focus back to the app that had it. With nothing remembered, or nowhere on a
// screen to go back to, it hides the app instead.
func putBack(
  _ bundleID: String, app: AXUIElement, window: AXUIElement, front: NSRunningApplication,
  target: CGRect
) {
  var origins = loadOrigins()
  let remembered = origins.removeValue(forKey: bundleID)
  if remembered != nil { saveOrigins(origins) }
  guard let origin = remembered,
    NSScreen.screens.contains(where: {
      usableArea(of: $0).contains(CGPoint(x: origin.frame.midX, y: origin.frame.midY))
    }),
    !roughlyEqual(origin.frame, target)
  else {
    front.hide()
    return
  }
  setFrames([Move(app: app, window: window, target: origin.frame)])
  trace.mark("restored")
  if let previous = origin.previous, previous != bundleID,
    !NSRunningApplication.runningApplications(withBundleIdentifier: previous).isEmpty,
    let opening = try? Opening([previous])
  {
    try? opening.finish()
  }
}

func summon(_ bundleID: String, at unit: UnitRect) throws {
  let target = unit.frame(in: usableArea(of: NSScreen.screens[0]))
  let front = NSWorkspace.shared.frontmostApplication
  if let front, front.bundleIdentifier == bundleID {
    let app = AXUIElementCreateApplication(front.processIdentifier)
    if let window = primaryWindow(of: app) {
      let current = frame(of: window)
      if let current, roughlyEqual(current, target) {
        putBack(bundleID, app: app, window: window, front: front, target: target)
      } else {
        if let current { remember(bundleID, frame: current, previous: nil) }
        setFrames([Move(app: app, window: window, target: target)])
      }
      return
    }
  }
  let previous = front?.bundleIdentifier
  func place(_ app: AXUIElement, _ window: AXUIElement) {
    trace.mark("window")
    if let current = frame(of: window), !roughlyEqual(current, target) {
      remember(bundleID, frame: current, previous: previous)
    }
    setFrames([Move(app: app, window: window, target: target)])
    trace.mark("placed")
  }

  // A window that is already there is placed while its app is still in the
  // background and raised afterwards. opening raises it, so opening first
  // would show the window at its old spot, in front, before it moves.
  if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
    let app = AXUIElementCreateApplication(running.processIdentifier)
    if let window = primaryWindow(of: app) {
      place(app, window)
      try Opening([bundleID]).finish()
      trace.mark("opened")
      return
    }
  }
  let opening = try Opening([bundleID])
  guard let (app, window) = waitForWindow(of: bundleID, timeout: 5) else {
    throw WinctlError.failed("\(bundleID) has no window to place")
  }
  place(app, window)
  try opening.finish()
  trace.mark("opened")
}

func split(_ leftID: String, _ rightID: String, ratios: [Double]) throws {
  let area = usableArea(of: NSScreen.screens[0])
  let leftFrame = { (ratio: Double) in UnitRect(x: 0, y: 0, width: ratio, height: 1).frame(in: area)
  }
  let rightFrame = { (ratio: Double) in
    UnitRect(x: ratio, y: 0, width: 1 - ratio, height: 1).frame(in: area)
  }

  // Opened last ends up focused: keep focus on whichever of the pair had it.
  let frontID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
  let focusID = frontID == rightID ? rightID : leftID
  let opening = try Opening([leftID, rightID].filter { $0 != focusID } + [focusID])
  guard let (leftApp, leftWindow) = waitForWindow(of: leftID, timeout: 5) else {
    throw WinctlError.failed("\(leftID) has no window to place")
  }
  guard let (rightApp, rightWindow) = waitForWindow(of: rightID, timeout: 5) else {
    throw WinctlError.failed("\(rightID) has no window to place")
  }
  trace.mark("windows")

  // The current ratio is read back from the windows, so nothing is stored
  // between runs. A press only steps to the next ratio when both windows are
  // in place; otherwise it restores the left window's ratio, or the first
  // ratio when the left window matches none.
  var ratio = ratios[0]
  if let current = frame(of: leftWindow),
    let index = ratios.firstIndex(where: { roughlyEqual(current, leftFrame($0)) })
  {
    let rightInPlace = frame(of: rightWindow).map { roughlyEqual($0, rightFrame(ratios[index])) }
    ratio = rightInPlace == true ? ratios[(index + 1) % ratios.count] : ratios[index]
  }
  setFrames([
    Move(app: leftApp, window: leftWindow, target: leftFrame(ratio)),
    Move(app: rightApp, window: rightWindow, target: rightFrame(ratio)),
  ])
  trace.mark("placed")
  try opening.finish()
  trace.mark("opened")
}

// Overlapping presses would place the same window at two targets and leave
// it stuck between them, so runs take turns. The lock is released on exit.
// A press that waits more than 300ms is dropped: queued behind a slow run, it
// would replay later as a toggle and undo the press before it.
func waitForTurn() -> Bool {
  let lock = open(NSTemporaryDirectory() + "winctl.lock", O_CREAT | O_RDWR, 0o600)
  guard lock >= 0 else { return true }
  let deadline = Date().addingTimeInterval(0.3)
  while flock(lock, LOCK_EX | LOCK_NB) != 0 {
    if Date() >= deadline { return false }
    Thread.sleep(forTimeInterval: 0.01)
  }
  return true
}

func run(_ args: [String]) throws {
  guard let command = args.first else { throw WinctlError.usage(usage) }
  guard AXIsProcessTrusted() else {
    throw WinctlError.failed(
      "no Accessibility permission: grant it to the app that runs winctl (Raycast or your terminal)"
    )
  }
  AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), accessibilityTimeout)
  guard waitForTurn() else {
    trace.note("dropped: another run held the lock for 300ms")
    return
  }
  trace.mark("lock")
  switch (command, args.count) {
  case ("summon", 3): try summon(args[1], at: UnitRect(parsing: args[2]))
  case ("split", 4): try split(args[1], args[2], ratios: parseRatios(args[3]))
  default: throw WinctlError.usage(usage)
  }
}

let arguments = Array(CommandLine.arguments.dropFirst())
var status: Int32 = 0
do {
  try run(arguments)
} catch WinctlError.usage(let message) {
  FileHandle.standardError.write(Data((message + "\n").utf8))
  status = 2
} catch WinctlError.failed(let message) {
  FileHandle.standardError.write(Data(("winctl: " + message + "\n").utf8))
  trace.note("failed: \(message)")
  status = 1
} catch {
  FileHandle.standardError.write(Data("winctl: \(error)\n".utf8))
  trace.note("failed: \(error)")
  status = 1
}
trace.finish(arguments)
exit(status)

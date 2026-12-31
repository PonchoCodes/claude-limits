// Claude Limits: a menu bar meter and a Claude Code status line in one binary.
//   ClaudeLimits               menu bar app
//   ClaudeLimits --statusline  reads Claude Code's JSON on stdin, saves the limits, prints the line
//   ClaudeLimits --statusline --wrap '<command>'
//                              saves the limits, then runs your own status line command instead
//   ClaudeLimits --render out.png <session%> <week%> [dark]   draws the meter to a file
import AppKit

let args = CommandLine.arguments

struct Window: Codable { var used: Double; var resets: Double }
struct Seen: Codable { var five: Window?; var week: Window?; var at: Double }
struct State: Codable {
    var five: Window?
    var week: Window?
    var updated: Double = 0
    var sessions: [String: Seen] = [:]
}

let dir: URL = ProcessInfo.processInfo.environment["CLAUDE_LIMITS_DIR"].map { URL(fileURLWithPath: $0) }
    ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/ClaudeLimits")
let stateFile = dir.appendingPathComponent("state.json")

func loadState() -> State {
    (try? Data(contentsOf: stateFile)).flatMap { try? JSONDecoder().decode(State.self, from: $0) } ?? State()
}

/// Once the reset time has passed, the saved percentage no longer applies.
func percent(_ w: Window?, _ now: Date = Date()) -> Int? {
    guard let w else { return nil }
    return w.resets <= now.timeIntervalSince1970 ? 0 : Int(w.used.rounded())
}

func clock(_ w: Window) -> String {
    let d = Date(timeIntervalSince1970: w.resets), f = DateFormatter()
    f.setLocalizedDateFormatFromTemplate(Calendar.current.isDateInToday(d) ? "jmm" : "EEEjmm")
    return f.string(from: d)
}

func span(_ seconds: Double) -> String {
    let m = max(0, Int(seconds / 60))
    if m >= 1440 { return "\(m / 1440)d \(m % 1440 / 60)h" }
    return m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
}

// MARK: status line

/// Runs another status line command with the same JSON on stdin. Its output goes straight through.
func run(_ command: String, _ input: Data) -> Int32 {
    signal(SIGPIPE, SIG_IGN)  // the command may not read its input
    let p = Process(), pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    p.arguments = ["-c", command]
    p.standardInput = pipe
    do { try p.run() } catch { return 1 }
    try? pipe.fileHandleForWriting.write(contentsOf: input)
    try? pipe.fileHandleForWriting.close()
    p.waitUntilExit()
    return p.terminationStatus
}

func statusLine() {
    let input = FileHandle.standardInput.readDataToEndOfFile()
    let json = (try? JSONSerialization.jsonObject(with: input)) as? [String: Any] ?? [:]
    let limits = json["rate_limits"] as? [String: Any] ?? [:]
    func window(_ key: String) -> Window? {
        guard let w = limits[key] as? [String: Any], let u = w["used_percentage"] as? Double,
              let r = w["resets_at"] as? Double else { return nil }
        return Window(used: u, resets: r)
    }
    let five = window("five_hour"), week = window("seven_day"), now = Date().timeIntervalSince1970

    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let lock = open(dir.appendingPathComponent("lock").path, O_CREAT | O_RDWR, 0o600)
    if lock >= 0 { flock(lock, LOCK_EX) }
    var s = loadState()
    if five != nil || week != nil {
        // Several sessions can be open, and an idle one keeps repeating old numbers.
        // A session's number replaces the shared one when it changed since that session's last
        // report. Its first report may already be old, so that one can only move the number forward.
        let id = json["session_id"] as? String ?? "unknown"
        let last = s.sessions[id]
        func same(_ a: Window?, _ b: Window?) -> Bool { a?.used == b?.used && a?.resets == b?.resets }
        func isNewer(_ new: Window, own: Window?, shared: Window?) -> Bool {
            if let own { return !same(new, own) }
            guard let shared else { return true }
            if abs(new.resets - shared.resets) < 60 { return new.used > shared.used }
            return new.resets > shared.resets
        }
        if let five, isNewer(five, own: last?.five, shared: s.five) { s.five = five; s.updated = now }
        if let week, isNewer(week, own: last?.week, shared: s.week) { s.week = week; s.updated = now }
        s.sessions[id] = Seen(five: five ?? last?.five, week: week ?? last?.week, at: now)
        s.sessions = s.sessions.filter { now - $0.value.at < 8 * 86400 }
        if let d = try? JSONEncoder().encode(s) { try? d.write(to: stateFile, options: .atomic) }
    }
    if lock >= 0 { close(lock) }

    if let i = args.firstIndex(of: "--wrap"), i + 1 < args.count { exit(run(args[i + 1], input)) }

    func part(_ name: String, _ w: Window?) -> String? {
        guard let w, let p = percent(w) else { return nil }
        let color = p >= 95 ? "\u{1b}[31m" : p >= 80 ? "\u{1b}[33m" : ""
        let reset = w.resets > now ? "  \u{1b}[2mresets \(clock(w))\u{1b}[0m" : ""
        return "\(name) \(color)\(p)%\u{1b}[0m\(reset)"
    }
    var parts = [part("Session", s.five), part("Week", s.week)].compactMap { $0 }
    if parts.isEmpty { parts = ["Limits show after the first reply"] }
    if let c = (json["context_window"] as? [String: Any])?["used_percentage"] as? Double {
        parts.append("Context \(Int(c.rounded()))%")
    }
    print(parts.joined(separator: "     "))
}

// MARK: meter

func tint(_ p: Int?) -> NSColor? {
    guard let p, p >= 80 else { return nil }
    return p >= 95 ? .systemRed : .systemOrange
}

func meter(_ session: Int?, _ week: Int?, dark: Bool) -> NSImage {
    let colored = tint(session) != nil || tint(week) != nil
    let ink: NSColor = colored && dark ? .white : .black
    let font = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .semibold)
    let image = NSImage(size: NSSize(width: 102, height: 22), flipped: false) { _ in
        for (label, p, y) in [("Session", session, 11.0), ("Week", week, 0.0)] {
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
            label.draw(at: NSPoint(x: 0, y: y), withAttributes: attrs)
            let track = NSRect(x: 39, y: y + 3.5, width: 34, height: 4)
            ink.withAlphaComponent(0.28).setFill()
            NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
            if let p, p > 0 {
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).addClip()
                (tint(p) ?? ink).setFill()
                NSRect(x: track.minX, y: track.minY, width: max(1.5, track.width * min(1, Double(p) / 100)), height: 4).fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            let text = p.map { "\($0)%" } ?? "--"
            let w = text.size(withAttributes: attrs).width
            text.draw(at: NSPoint(x: 102 - w, y: y), withAttributes: attrs)
        }
        return true
    }
    image.isTemplate = !colored  // macOS picks black or white itself unless a warning colour is showing
    return image
}

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var shown = ""

    func applicationDidFinishLaunching(_ n: Notification) {
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        item.autosaveName = "ClaudeLimits"
        refresh()
        let t = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.refresh() }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
    }

    func refresh() {
        let s = loadState(), a = percent(s.five), b = percent(s.week)
        guard let button = item.button else { return }
        let dark = button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let key = "\(a ?? -1) \(b ?? -1) \(dark)"
        if key == shown { return }
        shown = key
        button.image = meter(a, b, dark: dark)
        button.setAccessibilityLabel("Claude limits. Session \(a.map { "\($0) percent" } ?? "unknown"). Week \(b.map { "\($0) percent" } ?? "unknown").")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let s = loadState(), now = Date().timeIntervalSince1970
        func row(_ name: String, _ w: Window?) {
            let line = NSMenuItem(title: "", action: nil, keyEquivalent: "")
            let text = NSMutableAttributedString(string: "\(name)  \(percent(w).map { "\($0)% used" } ?? "no data yet")",
                attributes: [.font: NSFont.menuFont(ofSize: 13).bold, .foregroundColor: NSColor.labelColor])
            if let w {
                let detail = w.resets > now ? "Resets \(clock(w)), in \(span(w.resets - now))" : "Has reset since the last reply"
                text.append(NSAttributedString(string: "\n\(detail)",
                    attributes: [.font: NSFont.menuFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]))
            }
            line.attributedTitle = text
            menu.addItem(line)
        }
        row("Session", s.five)
        row("Week", s.week)
        menu.addItem(.separator())
        let age = s.updated == 0 ? "Send a message in Claude Code to start"
            : now - s.updated < 60 ? "Last change just now" : "Last change \(span(now - s.updated)) ago"
        menu.addItem(NSMenuItem(title: age, action: nil, keyEquivalent: ""))
        let open = NSMenuItem(title: "Open usage page", action: #selector(openUsage), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc func openUsage() { NSWorkspace.shared.open(URL(string: "https://claude.ai/settings/usage")!) }
}

extension NSFont {
    var bold: NSFont { NSFontManager.shared.convert(self, toHaveTrait: .boldFontMask) }
}

if args.contains("--statusline") {
    statusLine()
} else if args.count >= 5, args[1] == "--render" {
    let dark = args.last == "dark", img = meter(Int(args[3]), Int(args[4]), dark: dark)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 520, pixelsHigh: 120, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: 130, height: 30)
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    (dark ? NSColor(white: 0.15, alpha: 1) : NSColor(white: 0.93, alpha: 1)).setFill()
    NSRect(x: 0, y: 0, width: 130, height: 30).fill()
    if img.isTemplate && dark {  // stand in for macOS's own tinting
        let white = NSImage(size: img.size, flipped: false) { r in
            img.draw(in: r); NSColor.white.set(); r.fill(using: .sourceIn); return true }
        white.draw(at: NSPoint(x: 14, y: 4), from: .zero, operation: .sourceOver, fraction: 1)
    } else { img.draw(at: NSPoint(x: 14, y: 4), from: .zero, operation: .sourceOver, fraction: 1) }
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
} else {
    let app = NSApplication.shared, delegate = App()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}

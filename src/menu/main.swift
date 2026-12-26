import AppKit
import IOKit.ps

let stateDir = "/private/tmp/claude-led"
let cfgPath = stateDir + "/.config"
let agentPath = NSHomeDirectory() + "/Library/LaunchAgents/com.claude.magsafe-led-menu.plist"
let defaults = UserDefaults.standard

final class App: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    let header = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    let status = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    let toggle = NSMenuItem(title: "Enable LED status", action: #selector(toggleEnabled), keyEquivalent: "")
    let login = NSMenuItem(title: "Launch at login", action: #selector(toggleLogin), keyEquivalent: "")
    var enabled = defaults.object(forKey: "enabled") as? Bool ?? true

    func applicationDidFinishLaunching(_ n: Notification) {
        menu.autoenablesItems = false
        toggle.target = self; login.target = self
        for i in [header, status, NSMenuItem.separator(), toggle, NSMenuItem.separator(), login,
                  NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q")] {
            if i.action == #selector(quit) { i.target = self }
            menu.addItem(i)
        }
        header.isEnabled = false; status.isEnabled = false
        item.menu = menu
        writeConfig(); refresh()
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in self.refresh() }
    }

    func chargerConnected() -> Bool { IOPSCopyExternalPowerAdapterDetails()?.takeRetainedValue() != nil }
    func daemonInstalled() -> Bool { FileManager.default.fileExists(atPath: stateDir) }

    func counts() -> (working: Int, done: Int) {
        var w = 0, d = 0
        let now = Date()
        for f in (try? FileManager.default.contentsOfDirectory(atPath: stateDir)) ?? [] where !f.hasPrefix(".") {
            let age = ((try? FileManager.default.attributesOfItem(atPath: stateDir + "/" + f)[.modificationDate]) as? Date).map { now.timeIntervalSince($0) } ?? 1e9
            if f.hasSuffix(".done") && age < 7200 { d += 1 }
            else if (f.hasSuffix(".main") || f.contains(".sub.")) && age < 1800 { w += 1 }
        }
        return (w, d)
    }

    func writeConfig() {
        guard daemonInstalled() else { return }
        try? "\(enabled ? 1 : 0)\n".write(toFile: cfgPath, atomically: true, encoding: .utf8)
    }

    func refresh() {
        let on = chargerConnected(), installed = daemonInstalled()
        let usable = on && installed
        header.title = !installed ? "LED daemon not installed" : (on ? "Charger connected" : "No charger connected")
        let c = counts()
        status.title = !usable ? "LED inactive" : !enabled ? "Disabled" :
            c.working > 0 ? "\(c.working) agent\(c.working == 1 ? "" : "s") working" :
            c.done > 0 ? "Done, waiting for next prompt" : "Idle"
        toggle.isEnabled = usable; toggle.state = enabled ? .on : .off
        login.state = FileManager.default.fileExists(atPath: agentPath) ? .on : .off
        if let b = item.button {
            b.image = NSImage(systemSymbolName: "bolt.circle.fill", accessibilityDescription: "MagSafe LED")
            b.alphaValue = usable && enabled ? 1.0 : 0.4
        }
    }

    @objc func toggleEnabled() { enabled.toggle(); defaults.set(enabled, forKey: "enabled"); writeConfig(); refresh() }
    @objc func toggleLogin() {
        if FileManager.default.fileExists(atPath: agentPath) { try? FileManager.default.removeItem(atPath: agentPath) }
        else {
            let exe = Bundle.main.executablePath ?? ""
            let plist = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<plist version=\"1.0\"><dict><key>Label</key><string>com.claude.magsafe-led-menu</string><key>ProgramArguments</key><array><string>\(exe)</string></array><key>RunAtLoad</key><true/></dict></plist>\n"
            try? plist.write(toFile: agentPath, atomically: true, encoding: .utf8)
        }
        refresh()
    }
    @objc func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

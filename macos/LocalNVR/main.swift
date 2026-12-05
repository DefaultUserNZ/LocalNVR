// LocalNVR — native macOS shell.
// Starts the bundled Python server on 127.0.0.1 and shows the viewer in a WKWebView window.
import AppKit
import WebKit

let kPort = Int(ProcessInfo.processInfo.environment["LOCALNVR_PORT"] ?? "") ?? 8765
let kBaseURL = URL(string: "http://127.0.0.1:\(kPort)/")!
let kDataDir = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/LocalNVR", isDirectory: true)

final class ServerController {
    private(set) var process: Process?
    private var logHandle: FileHandle?

    /// Returns true if something answering like LocalNVR is already listening.
    func isRunning(timeout: TimeInterval = 0.8) -> Bool {
        var req = URLRequest(url: kBaseURL.appendingPathComponent("api/devices"), timeoutInterval: timeout)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        let sem = DispatchSemaphore(value: 0)
        var ok = false
        URLSession.shared.dataTask(with: req) { _, resp, _ in
            ok = (resp as? HTTPURLResponse)?.statusCode == 200
            sem.signal()
        }.resume()
        _ = sem.wait(timeout: .now() + timeout + 0.5)
        return ok
    }

    static func findPython() -> String? {
        var candidates = ["/Library/Frameworks/Python.framework/Versions/Current/bin/python3"]
        if let vers = try? FileManager.default.contentsOfDirectory(atPath: "/Library/Frameworks/Python.framework/Versions") {
            candidates += vers.sorted(by: >).map { "/Library/Frameworks/Python.framework/Versions/\($0)/bin/python3" }
        }
        candidates += ["/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"]
        for c in candidates where FileManager.default.isExecutableFile(atPath: c) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: c)
            p.arguments = ["-c", "import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)"]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            do { try p.run(); p.waitUntilExit() } catch { continue }
            if p.terminationStatus == 0 { return c }
        }
        return nil
    }

    enum StartError: Error { case noPython, noServerScript, failed(String) }

    func start() throws {
        if isRunning() { return }   // reuse an already running server
        guard let python = ServerController.findPython() else { throw StartError.noPython }
        guard let script = Bundle.main.url(forResource: "server", withExtension: "py", subdirectory: "app") else {
            throw StartError.noServerScript
        }
        try FileManager.default.createDirectory(at: kDataDir, withIntermediateDirectories: true)
        let logURL = kDataDir.appendingPathComponent("server.log")
        if !FileManager.default.fileExists(atPath: logURL.path) {
            FileManager.default.createFile(atPath: logURL.path, contents: nil)
        }
        let log = try FileHandle(forWritingTo: logURL)
        log.seekToEndOfFile()
        logHandle = log

        let p = Process()
        p.executableURL = URL(fileURLWithPath: python)
        p.arguments = [script.path]
        var env = ProcessInfo.processInfo.environment
        env["LOCALNVR_DATA"] = kDataDir.path
        env["LOCALNVR_PORT"] = String(kPort)
        env["PYTHONUNBUFFERED"] = "1"
        env["PYTHONDONTWRITEBYTECODE"] = "1"   // keep the signed app bundle unmodified
        p.environment = env
        p.standardOutput = log
        p.standardError = log
        do { try p.run() } catch { throw StartError.failed(error.localizedDescription) }
        process = p

        let deadline = Date().addingTimeInterval(12)
        while Date() < deadline {
            if !p.isRunning { throw StartError.failed("The server stopped during start-up. See server.log.") }
            if isRunning(timeout: 0.4) { return }
            Thread.sleep(forTimeInterval: 0.2)
        }
        throw StartError.failed("The server didn't answer within 12 seconds. See server.log.")
    }

    func stop() {
        guard let p = process, p.isRunning else { return }
        p.terminate()
        let deadline = Date().addingTimeInterval(2)
        while p.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if p.isRunning { kill(p.processIdentifier, SIGKILL) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    var window: NSWindow!
    var webView: WKWebView!
    let server = ServerController()
    private var downloadDest: [ObjectIdentifier: URL] = [:]

    func applicationDidFinishLaunching(_ note: Notification) {
        buildMenu()
        buildWindow()
        showMessage("Starting LocalNVR…")
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try self.server.start()
                DispatchQueue.main.async { self.webView.load(URLRequest(url: kBaseURL)) }
            } catch {
                DispatchQueue.main.async { self.handleStartError(error) }
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ note: Notification) { server.stop() }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    // MARK: window
    func buildWindow() {
        let cfg = WKWebViewConfiguration()
        cfg.preferences.isElementFullscreenEnabled = true
        // Let camera sound start from the click that opens full view.
        cfg.mediaTypesRequiringUserActionForPlayback = []
        cfg.preferences.setValue(true, forKey: "developerExtrasEnabled")
        cfg.websiteDataStore = .default()
        webView = WKWebView(frame: .zero, configuration: cfg)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsMagnification = true
        webView.setValue(false, forKey: "drawsBackground")

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1400, height: 880),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "LocalNVR"
        // The page already shows the LocalNVR name and icon, so don't draw the
        // title text. AppKit can also lay it out under the traffic lights
        // after zooming or un-minimising. The title is still used by the
        // Window menu, Mission Control and the Dock.
        window.titleVisibility = .hidden
        window.minSize = NSSize(width: 900, height: 600)
        window.contentView = webView
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.center()
        window.setFrameAutosaveName("LocalNVRMain")
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showMessage(_ text: String) {
        let esc = text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        webView.loadHTMLString("""
        <html><body style="margin:0;height:100vh;display:flex;align-items:center;justify-content:center;
        font:15px -apple-system;color:#8b95a3;background:#0f1216">\(esc)</body></html>
        """, baseURL: nil)
    }

    func handleStartError(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "LocalNVR couldn't start"
        switch error {
        case ServerController.StartError.noPython:
            alert.informativeText = "LocalNVR needs Python 3.8 or later, which is free from python.org.\n\nInstall Python 3, then open LocalNVR again."
            alert.addButton(withTitle: "Get Python")
            alert.addButton(withTitle: "Quit")
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string: "https://www.python.org/downloads/macos/")!)
            }
            NSApp.terminate(nil)
            return
        case ServerController.StartError.failed(let msg):
            alert.informativeText = msg
        default:
            alert.informativeText = "\(error)"
        }
        alert.addButton(withTitle: "Show Log")
        alert.addButton(withTitle: "Quit")
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.activateFileViewerSelecting([kDataDir.appendingPathComponent("server.log")])
        }
        NSApp.terminate(nil)
    }

    // MARK: menus
    func buildMenu() {
        let main = NSMenu()
        func item(_ title: String, _ action: Selector?, _ key: String = "", _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.keyEquivalentModifierMask = mods
            return i
        }
        func sub(_ title: String, _ items: [NSMenuItem]) {
            let m = NSMenu(title: title)
            items.forEach { m.addItem($0) }
            let top = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            top.submenu = m
            main.addItem(top)
        }
        sub("LocalNVR", [
            item("About LocalNVR", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
            .separator(),
            item("Open Exports Folder", #selector(openExports), "e", [.command, .shift]),
            item("Open Settings Folder", #selector(openDataDir)),
            .separator(),
            item("Hide LocalNVR", #selector(NSApplication.hide(_:)), "h"),
            item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            item("Show All", #selector(NSApplication.unhideAllApplications(_:))),
            .separator(),
            item("Quit LocalNVR", #selector(NSApplication.terminate(_:)), "q"),
        ])
        sub("Edit", [
            item("Undo", Selector(("undo:")), "z"),
            item("Redo", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
        ])
        sub("View", [
            item("Live", #selector(showLive), "1"),
            item("Playback & Export", #selector(showPlayback), "2"),
            item("Devices", #selector(showDevices), "3"),
            .separator(),
            item("Reload", #selector(reload), "r"),
            item("Actual Size", #selector(zoomReset), "0"),
            item("Zoom In", #selector(zoomIn), "+"),
            item("Zoom Out", #selector(zoomOut), "-"),
            .separator(),
            item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(item("Minimise", #selector(NSWindow.performMiniaturize(_:)), "m"))
        windowMenu.addItem(item("Zoom", #selector(NSWindow.performZoom(_:))))
        let wTop = NSMenuItem(title: "Window", action: nil, keyEquivalent: "")
        wTop.submenu = windowMenu
        main.addItem(wTop)
        NSApp.windowsMenu = windowMenu
        sub("Help", [item("LocalNVR on GitHub", #selector(openHelp))])
        NSApp.mainMenu = main
    }

    func clickNav(_ view: String) {
        webView.evaluateJavaScript("document.querySelector('nav button[data-view=\"\(view)\"]')?.click()")
    }
    @objc func showLive() { clickNav("live") }
    @objc func showPlayback() { clickNav("playback") }
    @objc func showDevices() { clickNav("devices") }
    @objc func reload() { webView.load(URLRequest(url: kBaseURL)) }
    @objc func zoomIn() { webView.pageZoom = min(webView.pageZoom + 0.1, 2.0) }
    @objc func zoomOut() { webView.pageZoom = max(webView.pageZoom - 0.1, 0.6) }
    @objc func zoomReset() { webView.pageZoom = 1.0 }
    @objc func openExports() {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies/LocalNVR Exports")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }
    @objc func openDataDir() { NSWorkspace.shared.open(kDataDir) }
    @objc func openHelp() { NSWorkspace.shared.open(URL(string: "https://github.com/DefaultUserNZ/LocalNVR")!) }

    // MARK: navigation — keep the app on 127.0.0.1; anything else opens in the default browser
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.shouldPerformDownload { decisionHandler(.download); return }
        if let url = action.request.url, let host = url.host,
           !(host == "127.0.0.1" || host == "localhost"), url.scheme?.hasPrefix("http") == true {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        decisionHandler(response.canShowMIMEType ? .allow : .download)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    // target=_blank links → default browser
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url { NSWorkspace.shared.open(url) }
        return nil
    }

    // MARK: JavaScript dialogs
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let a = NSAlert(); a.messageText = message; a.addButton(withTitle: "OK")
        a.beginSheetModal(for: window) { _ in completionHandler() }
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let a = NSAlert(); a.messageText = message
        a.addButton(withTitle: "OK"); a.addButton(withTitle: "Cancel")
        a.beginSheetModal(for: window) { completionHandler($0 == .alertFirstButtonReturn) }
    }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let a = NSAlert(); a.messageText = prompt
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = defaultText ?? ""
        a.accessoryView = field
        a.addButton(withTitle: "OK"); a.addButton(withTitle: "Cancel")
        a.beginSheetModal(for: window) { completionHandler($0 == .alertFirstButtonReturn ? field.stringValue : nil) }
    }

    // MARK: downloads (snapshots) → save panel, defaulting to ~/Downloads
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = suggestedFilename
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        panel.beginSheetModal(for: window) { r in
            guard r == .OK, let url = panel.url else { completionHandler(nil); return }
            try? FileManager.default.removeItem(at: url)
            self.downloadDest[ObjectIdentifier(download)] = url
            completionHandler(url)
        }
    }
    func downloadDidFinish(_ download: WKDownload) {
        if let url = downloadDest.removeValue(forKey: ObjectIdentifier(download)) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }
    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        downloadDest.removeValue(forKey: ObjectIdentifier(download))
        NSAlert(error: error).beginSheetModal(for: window)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()

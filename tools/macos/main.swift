import AppKit
import UniformTypeIdentifiers
import WebKit

private let appName = "Home Sweet Home"
private let homeURL = URL(string: "home-sweet-home://app/")!

func isBundledURL(_ url: URL?) -> Bool {
    url?.scheme == homeURL.scheme && url?.host == homeURL.host
}

func showProjectAlert(_ title: String, detail: String, in window: NSWindow,
                      completion: @escaping () -> Void = {}) {
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = title
    alert.informativeText = detail
    alert.addButton(withTitle: "OK")
    alert.beginSheetModal(for: window) { _ in completion() }
}

final class BundledAssets: NSObject, WKURLSchemeHandler {
    private let root: URL
    private let types = [
        "html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8",
        "css": "text/css; charset=utf-8", "json": "application/json", "glb": "model/gltf-binary",
        "wav": "audio/wav"
    ]

    init(root: URL) {
        self.root = root.resolvingSymlinksInPath().standardizedFileURL
    }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url, isBundledURL(url), task.request.httpMethod == "GET" else {
            task.didFailWithError(URLError(.unsupportedURL))
            return
        }
        let path = url.path == "/" ? "index.html" : String(url.path.dropFirst())
        let file = root.appendingPathComponent(path).resolvingSymlinksInPath().standardizedFileURL
        guard file.path.hasPrefix(root.path + "/"),
              let data = try? Data(contentsOf: file, options: .mappedIfSafe) else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let mime = types[file.pathExtension] ?? UTType(filenameExtension: file.pathExtension)?.preferredMIMEType
        let policy = "default-src 'none'; script-src home-sweet-home: 'wasm-unsafe-eval'; "
            + "style-src home-sweet-home: 'unsafe-inline'; connect-src home-sweet-home: blob:; "
            + "img-src home-sweet-home: blob: data:"
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: [
            "Content-Type": mime ?? "application/octet-stream",
            "Content-Length": String(data.count),
            "Access-Control-Allow-Origin": "*",
            "Content-Security-Policy": policy
        ])!
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}

final class ProjectStorage: NSObject, WKScriptMessageHandlerWithReply {
    private let fileManager = FileManager.default
    private let toolbar: HouseToolbar

    init(toolbar: HouseToolbar) {
        self.toolbar = toolbar
    }

    private func savedProject() throws -> URL {
        try fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                            appropriateFor: nil, create: false)
            .appendingPathComponent(appName, isDirectory: true)
            .appendingPathComponent("project.json")
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler reply: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, isBundledURL(message.frameInfo.request.url),
              let payload = message.body as? [String: Any], let action = payload["action"] as? String else {
            reply(nil, "Invalid project request.")
            return
        }
        do {
            switch action {
            case "confirmReplace":
                toolbar.confirmProjectChange(.open) { reply($0, nil) }
            case "load":
                let url = try savedProject()
                do {
                    reply(try String(contentsOf: url, encoding: .utf8), nil)
                } catch CocoaError.fileReadNoSuchFile {
                    reply(NSNull(), nil)
                }
            case "save":
                guard let json = payload["json"] as? String else {
                    reply(nil, "Missing project JSON.")
                    return
                }
                let url = try savedProject()
                try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data(json.utf8).write(to: url, options: .atomic)
                reply(NSNull(), nil)
            case "export":
                guard let json = payload["json"] as? String, let window = message.webView?.window else {
                    reply(nil, "Could not open the export dialog.")
                    return
                }
                let panel = NSSavePanel()
                panel.allowedContentTypes = [.json]
                panel.canCreateDirectories = true
                panel.nameFieldStringValue = "home-studio.json"
                panel.beginSheetModal(for: window) { result in
                    do {
                        if result == .OK, let url = panel.url {
                            try Data(json.utf8).write(to: url, options: .atomic)
                        }
                        reply(NSNull(), nil)
                    } catch {
                        reply(nil, error.localizedDescription)
                    }
                }
            default:
                reply(nil, "Unknown project action.")
            }
        } catch {
            reply(nil, error.localizedDescription)
        }
    }
}

final class SceneMenu: NSObject, WKScriptMessageHandlerWithReply {
    private static let actions: Set<String> = ["walls", "cutWalls", "roof", "floor", "site"]
    private var selection: String?
    private var isTracking = false

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler reply: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, isBundledURL(message.frameInfo.request.url),
              let view = message.webView, view.window?.isVisible == true,
              let payload = message.body as? [String: Any],
              let x = payload["x"] as? Double, let y = payload["y"] as? Double, x.isFinite, y.isFinite,
              let options = payload["options"] as? [[String: Any]], !options.isEmpty,
              options.count <= Self.actions.count else {
            reply(nil, "Invalid scene menu request.")
            return
        }
        guard !isTracking else {
            reply(NSNull(), nil)
            return
        }

        guard (0...view.bounds.width).contains(x), (0...view.bounds.height).contains(y) else {
            reply(NSNull(), nil)
            return
        }
        // CSS client coordinates start at the top left of the visible WebKit view.
        let point = NSPoint(x: view.bounds.minX + x, y: view.isFlipped ? view.bounds.minY + y : view.bounds.maxY - y)

        let menu = NSMenu()
        menu.autoenablesItems = false
        for option in options {
            guard let action = option["action"] as? String, Self.actions.contains(action),
                  let title = option["title"] as? String, !title.isEmpty, let checked = option["checked"] as? Bool else {
                reply(nil, "Invalid scene menu item.")
                return
            }
            if option["disabled"] as? Bool == true { continue }
            let item = NSMenuItem(title: title, action: #selector(choose(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = action
            item.state = checked ? .on : .off
            menu.addItem(item)
        }
        guard menu.numberOfItems > 0 else {
            reply(NSNull(), nil)
            return
        }

        isTracking = true
        selection = nil
        menu.popUp(positioning: nil, at: point, in: view)
        isTracking = false
        if let selection { reply(selection, nil) }
        else { reply(NSNull(), nil) }
    }

    @objc private func choose(_ item: NSMenuItem) {
        selection = item.representedObject as? String
    }
}

final class HomeApp: NSObject, NSApplicationDelegate, NSWindowDelegate, WKUIDelegate, WKNavigationDelegate {
    private var window: NSWindow!
    private let houseToolbar = HouseToolbar()
    private var approvedExit = false
    private var terminationPending = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        setUpMenu()
        let configuration = WKWebViewConfiguration()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let assets = Bundle.main.resourceURL!.appendingPathComponent("Web", isDirectory: true)
        configuration.setURLSchemeHandler(BundledAssets(root: assets), forURLScheme: homeURL.scheme!)
        configuration.userContentController.addScriptMessageHandler(ProjectStorage(toolbar: houseToolbar), contentWorld: .page, name: "project")
        configuration.userContentController.addScriptMessageHandler(SpotifyConnect(), contentWorld: .page, name: "spotify")
        configuration.userContentController.addScriptMessageHandler(WeatherBridge(), contentWorld: .page, name: "weather")
        configuration.userContentController.addScriptMessageHandler(SceneMenu(), contentWorld: .page, name: "sceneMenu")
        configuration.userContentController.add(houseToolbar, name: "houseToolbar")
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = self
        view.uiDelegate = self

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.delegate = self
        window.title = appName
        window.minSize = NSSize(width: 820, height: 560)
        window.contentView = view
        houseToolbar.install(in: window, webView: view, menu: NSApp.mainMenu!)
        window.center()
        window.setFrameAutosaveName(appName)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        view.load(URLRequest(url: homeURL))
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if approvedExit { return true }
        guard !terminationPending else { return false }
        houseToolbar.confirmProjectChange(.close) { [weak self] allowed in
            guard let self, allowed else { return }
            self.approvedExit = true
            sender.close()
        }
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if approvedExit || window == nil { return .terminateNow }
        if terminationPending { return .terminateLater }
        guard !houseToolbar.confirmingProjectChange, window.attachedSheet == nil else { return .terminateCancel }
        terminationPending = true
        DispatchQueue.main.async {
            self.houseToolbar.confirmProjectChange(.quit) { allowed in
                self.terminationPending = false
                self.approvedExit = allowed
                sender.reply(toApplicationShouldTerminate: allowed)
            }
        }
        return .terminateLater
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(isBundledURL(action.request.url) && action.targetFrame?.isMainFrame == true ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.beginSheetModal(for: window) { result in
            completionHandler(result == .OK ? panel.urls : nil)
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let parts = message.split(separator: "\n", maxSplits: 1).map(String.init)
        showProjectAlert(parts.first ?? appName, detail: parts.dropFirst().first ?? "",
                         in: window, completion: completionHandler)
    }

    private func setUpMenu() {
        let main = NSMenu()
        let app = NSMenu(title: appName)
        app.addItem(withTitle: "About \(appName)", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "Hide \(appName)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "Quit \(appName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        NSApp.windowsMenu = window

        for menu in [app, edit, window] {
            let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
            item.submenu = menu
            main.addItem(item)
        }
        NSApp.mainMenu = main
    }
}

let app = NSApplication.shared
let delegate = HomeApp()
app.setActivationPolicy(.regular)
app.delegate = delegate
app.run()

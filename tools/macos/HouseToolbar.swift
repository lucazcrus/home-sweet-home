import AppKit
import UniformTypeIdentifiers
import WebKit

private typealias HouseChoice = (value: String, title: String)

enum ProjectChangeAction {
    case open, close, quit

    var detail: String {
        switch self {
        case .open: return "You have unsaved changes. Save them before opening another project."
        case .close: return "You have unsaved changes. Save them before closing this window."
        case .quit: return "You have unsaved changes. Save them before quitting Home Sweet Home."
        }
    }
}

private final class HousePicker: NSView {
    private static let normalFont = NSFont.systemFont(ofSize: 15, weight: .medium)
    private static let selectedFont = NSFont.systemFont(ofSize: 15, weight: .semibold)
    private let buttons: [NSButton]
    private let size: NSSize

    init(choices: [HouseChoice], label: String, target: AnyObject, action: Selector) {
        let widths = choices.map { choice in
            ceil((choice.title as NSString).size(withAttributes: [.font: Self.selectedFont]).width) + 36
        }
        size = NSSize(width: widths.reduce(8, +), height: 44)
        buttons = choices.enumerated().map { index, choice in
            let button = NSButton(title: choice.title, target: target, action: action)
            button.tag = index
            button.setButtonType(.toggle)
            button.isBordered = false
            button.focusRingType = .default
            button.setAccessibilityRole(.radioButton)
            button.setAccessibilityLabel(choice.title)
            button.wantsLayer = true
            button.layer?.cornerRadius = 18
            return button
        }
        super.init(frame: NSRect(origin: .zero, size: size))
        setAccessibilityElement(true)
        setAccessibilityRole(.radioGroup)
        setAccessibilityLabel(label)

        let content = NSView(frame: bounds)
        let stack = NSStackView(views: buttons)
        stack.orientation = .horizontal
        stack.spacing = 0
        stack.distribution = .fill
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 4),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -4),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 4),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -4)
        ])
        for (button, width) in zip(buttons, widths) {
            button.widthAnchor.constraint(equalToConstant: width).isActive = true
            button.heightAnchor.constraint(equalToConstant: 36).isActive = true
        }

        let material: NSView
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView(frame: bounds)
            glass.cornerRadius = 22
            glass.contentView = content
            material = glass
        } else {
            let glass = NSVisualEffectView(frame: bounds)
            glass.material = .popover
            glass.blendingMode = .withinWindow
            glass.state = .followsWindowActiveState
            glass.wantsLayer = true
            glass.layer?.cornerRadius = 22
            glass.layer?.masksToBounds = true
            content.autoresizingMask = [.width, .height]
            glass.addSubview(content)
            material = glass
        }
        material.autoresizingMask = [.width, .height]
        addSubview(material)
        update(selected: 0, enabled: false)
    }

    required init?(coder: NSCoder) { nil }

    override var intrinsicContentSize: NSSize { size }

    func update(selected: Int?, enabled: Bool) {
        for (index, button) in buttons.enumerated() {
            let active = index == selected
            let title = NSAttributedString(string: button.title, attributes: [
                .font: active ? Self.selectedFont : Self.normalFont,
                .foregroundColor: active ? NSColor.controlAccentColor : NSColor.labelColor
            ])
            button.attributedTitle = title
            button.attributedAlternateTitle = title
            button.state = active ? .on : .off
            button.isEnabled = enabled
            button.setAccessibilityValue(NSNumber(value: active))
            button.layer?.backgroundColor = active ? NSColor.labelColor.withAlphaComponent(0.10).cgColor : nil
        }
    }
}

final class HouseToolbar: NSObject, WKScriptMessageHandler {
    private static let views: [HouseChoice] = [
        ("3D", "3D"), ("Planta", "Floor Plan"), ("Entrar", "Walkthrough"), ("Frente", "Front"), ("Piscina", "Pool")
    ]
    private static let lights: [HouseChoice] = [
        ("auto", "Auto"), ("day", "Day"), ("night", "Night"), ("dinner", "Dinner")
    ]
    private lazy var viewPicker = HousePicker(
        choices: Array(Self.views.prefix(3)), label: "House view", target: self, action: #selector(selectView(_:))
    )
    private lazy var lightPicker = HousePicker(
        choices: Array(Self.lights.prefix(3)), label: "Home lighting", target: self, action: #selector(selectLight(_:))
    )
    private weak var webView: WKWebView?
    private weak var window: NSWindow?
    private let roomMenu = NSMenu(title: "Isolate Room")
    private var rooms: [[String: String]] = []
    private var roomItems: [String: NSMenuItem] = [:]
    private var viewItems: [String: NSMenuItem] = [:]
    private var lightItems: [String: NSMenuItem] = [:]
    private var cameraItems: [String: NSMenuItem] = [:]
    private var contextItems: [String: NSMenuItem] = [:]
    private var projectItems: [NSMenuItem] = []
    private var editorItem: NSMenuItem?
    private var roomActionsItem: NSMenuItem?
    private var roomMenuItem: NSMenuItem?
    private(set) var confirmingProjectChange = false

    func install(in window: NSWindow, webView: WKWebView, menu: NSMenu) {
        self.window = window
        self.webView = webView

        let content = NSView()
        window.contentView = content
        webView.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(webView)
        for picker in [viewPicker, lightPicker] {
            picker.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(picker, positioned: .above, relativeTo: webView)
        }
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            webView.topAnchor.constraint(equalTo: content.topAnchor),
            webView.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            viewPicker.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            viewPicker.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            lightPicker.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            lightPicker.topAnchor.constraint(equalTo: content.topAnchor, constant: 20)
        ])
        content.setAccessibilityChildren([viewPicker, lightPicker, webView])

        let file = NSMenu(title: "File")
        file.autoenablesItems = false
        projectItems = [
            menuItem("Open Project…", action: #selector(openFile), key: "o"),
            menuItem("Save Project", action: #selector(save), key: "s"),
            menuItem("Export JSON…", action: #selector(exportFile), key: "e")
        ]
        for item in projectItems {
            item.isEnabled = false
            file.addItem(item)
        }
        menu.insertItem(submenuItem(file), at: 1)

        let viewMenu = NSMenu(title: "View")
        viewMenu.autoenablesItems = false
        for choice in Self.views {
            let item = menuItem(choice.title, action: #selector(viewFromMenu(_:)), value: choice.value)
            viewItems[choice.value] = item
            viewMenu.addItem(item)
        }

        viewMenu.addItem(.separator())
        roomMenu.autoenablesItems = false
        let roomItem = submenuItem(roomMenu)
        roomMenuItem = roomItem
        viewMenu.addItem(roomItem)

        let lightMenu = NSMenu(title: "Lighting")
        lightMenu.autoenablesItems = false
        for choice in Self.lights {
            let item = menuItem(choice.title, action: #selector(lightFromMenu(_:)), value: choice.value)
            lightItems[choice.value] = item
            lightMenu.addItem(item)
        }
        viewMenu.addItem(submenuItem(lightMenu))

        let actions = NSMenu(title: "Room Actions")
        actions.autoenablesItems = false
        for choice: HouseChoice in [
            ("tv", "Toggle TV and Soundbar"), ("echo", "Activate Echo"),
            ("office-door", "Open Hidden Door"), ("spotify", "Spotify Connect…")
        ] {
            let item = menuItem(choice.title, action: #selector(roomAction(_:)), value: choice.value)
            item.isHidden = true
            contextItems[choice.value] = item
            actions.addItem(item)
        }
        let actionsItem = submenuItem(actions)
        actionsItem.isHidden = true
        roomActionsItem = actionsItem
        viewMenu.addItem(actionsItem)

        viewMenu.addItem(.separator())
        let cameraControls: [(String, String, String)] = [
            ("fit", "Fit View", "0"), ("zoomIn", "Zoom In", "="), ("zoomOut", "Zoom Out", "-"),
            ("orbit", "Orbit Tool", ""), ("pan", "Pan Tool", "")
        ]
        for (value, title, key) in cameraControls {
            let item = menuItem(title, action: #selector(cameraFromMenu(_:)), value: value, key: key)
            cameraItems[value] = item
            viewMenu.addItem(item)
        }
        viewMenu.addItem(.separator())
        let editor = menuItem("Show Editor", action: #selector(toggleEditor))
        editorItem = editor
        viewMenu.addItem(editor)

        let viewIndex = menu.items.firstIndex { $0.submenu === NSApp.windowsMenu } ?? menu.items.count
        menu.insertItem(submenuItem(viewMenu), at: viewIndex)

        let helpMenu = NSMenu(title: "Help")
        helpMenu.addItem(menuItem("Home Sweet Home Help", action: #selector(help)))
        menu.addItem(submenuItem(helpMenu))
        NSApp.helpMenu = helpMenu
    }

    private func menuItem(_ title: String, action: Selector, value: String? = nil, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        item.representedObject = value
        return item
    }

    private func submenuItem(_ submenu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, isBundledURL(message.frameInfo.request.url),
              let state = message.body as? [String: Any] else { return }
        if let updated = state["rooms"] as? [[String: String]], updated != rooms {
            rooms = updated
            roomMenu.removeAllItems()
            roomItems.removeAll(keepingCapacity: true)
            for room in rooms {
                guard let id = room["id"], let label = room["label"] else { continue }
                let item = menuItem(label, action: #selector(roomFromMenu(_:)), value: id)
                roomItems[id] = item
                roomMenu.addItem(item)
            }
        }
        let room = state["room"] as? String
        let view = state["view"] as? String
        let light = state["light"] as? String
        let ready = state["ready"] as? Bool == true
        let projectReady = state["projectReady"] as? Bool ?? ready
        let editor = state["editor"] as? Bool == true
        viewPicker.update(selected: Self.views.prefix(3).firstIndex { $0.value == view }, enabled: ready)
        lightPicker.update(selected: Self.lights.prefix(3).firstIndex { $0.value == light }, enabled: ready)
        viewPicker.isHidden = editor
        lightPicker.isHidden = editor

        for (key, item) in viewItems {
            item.state = key == view ? .on : .off
            item.isEnabled = ready
        }
        for (key, item) in roomItems {
            item.state = key == room ? .on : .off
            item.isEnabled = ready
        }
        for (key, item) in lightItems {
            item.state = key == light ? .on : .off
            item.isEnabled = ready && (key != "dinner" || room == "living")
        }
        for item in cameraItems.values { item.isEnabled = ready }
        let cameraTool = state["navigationTool"] as? String ?? "orbit"
        cameraItems["orbit"]?.state = cameraTool == "orbit" ? .on : .off
        cameraItems["pan"]?.state = cameraTool == "pan" ? .on : .off
        editorItem?.title = editor ? "Hide Editor" : "Show Editor"
        editorItem?.isEnabled = ready
        roomMenuItem?.isEnabled = ready
        for item in projectItems { item.isEnabled = projectReady }

        contextItems["tv"]?.isHidden = state["hasTv"] as? Bool != true
        contextItems["echo"]?.isHidden = state["hasEcho"] as? Bool != true
        contextItems["office-door"]?.isHidden = state["hasOfficeDoor"] as? Bool != true
        contextItems["office-door"]?.title = state["officeDoorOpen"] as? Bool == true ? "Close Hidden Door" : "Open Hidden Door"
        contextItems["spotify"]?.isHidden = state["hasSpotify"] as? Bool != true
        roomActionsItem?.isHidden = !contextItems.values.contains { !$0.isHidden }
        window?.isDocumentEdited = state["saved"] as? Bool == false
    }

    func confirmProjectChange(_ action: ProjectChangeAction, completion: @escaping (Bool) -> Void) {
        guard let window, let webView else { completion(true); return }
        guard !confirmingProjectChange, window.attachedSheet == nil else { completion(false); return }
        confirmingProjectChange = true
        let finish: (Bool) -> Void = { [weak self] allowed in
            self?.confirmingProjectChange = false
            completion(allowed)
        }

        webView.callAsyncJavaScript("return window.houseProject?.hasChanges();", arguments: [:], in: nil, in: .page) { result in
            guard window.attachedSheet == nil else { finish(false); return }
            let edited = (try? result.get() as? Bool) ?? window.isDocumentEdited
            guard edited else { finish(true); return }
            if window.isMiniaturized { window.deminiaturize(nil) }
            if !window.isVisible { window.makeKeyAndOrderFront(nil) }

            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Save changes to this project?"
            alert.informativeText = action.detail
            alert.addButton(withTitle: "Save")
            alert.addButton(withTitle: "Discard Changes").hasDestructiveAction = true
            alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1B}"
            alert.beginSheetModal(for: window) { response in
                switch response {
                case .alertFirstButtonReturn:
                    webView.callAsyncJavaScript("return await (window.houseProject?.save() ?? false);",
                                                arguments: [:], in: nil, in: .page) { result in
                        switch result {
                        case let .success(value): finish(value as? Bool == true)
                        case let .failure(error):
                            NSLog("Project save failed: %@", error.localizedDescription)
                            showProjectAlert("Couldn’t save the project",
                                             detail: "Your current changes are still open.", in: window) { finish(false) }
                        }
                    }
                case .alertSecondButtonReturn: finish(true)
                default: finish(false)
                }
            }
        }
    }

    private func send(_ action: String, value: String = "") {
        webView?.callAsyncJavaScript("window.dispatchEvent(new CustomEvent('house-toolbar', { detail: command }));",
            arguments: ["command": ["action": action, "value": value]], in: nil, in: .page) { result in
                if case .failure(let error) = result { NSLog("Toolbar command failed: %@", error.localizedDescription) }
            }
    }

    @objc private func selectView(_ sender: NSButton) {
        viewPicker.update(selected: sender.tag, enabled: true)
        send("view", value: Self.views[sender.tag].value)
    }
    @objc private func selectLight(_ sender: NSButton) {
        lightPicker.update(selected: sender.tag, enabled: true)
        send("light", value: Self.lights[sender.tag].value)
    }
    @objc private func roomFromMenu(_ sender: NSMenuItem) {
        if let value = sender.representedObject as? String { send("room", value: value) }
    }
    @objc private func viewFromMenu(_ sender: NSMenuItem) {
        if let value = sender.representedObject as? String { send("view", value: value) }
    }
    @objc private func lightFromMenu(_ sender: NSMenuItem) {
        if let value = sender.representedObject as? String { send("light", value: value) }
    }
    @objc private func cameraFromMenu(_ sender: NSMenuItem) {
        if let value = sender.representedObject as? String { send("camera", value: value) }
    }
    @objc private func roomAction(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String else { return }
        if value == "tv" || value == "echo" { send("device", value: value) }
        else { send(value) }
    }
    @objc private func toggleEditor() { send("editor") }
    @objc private func save() { send("save") }
    @objc private func exportFile() { send("export") }
    @objc private func help() { send("help") }
    @objc private func openFile() {
        guard let window, window.attachedSheet == nil, !confirmingProjectChange else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.beginSheetModal(for: window) { [weak self] result in
            guard result == .OK, let url = panel.url else { return }
            do { self?.send("import", value: try String(contentsOf: url, encoding: .utf8)) }
            catch {
                showProjectAlert("Couldn’t read the project", detail: "Check that you can open the file and that it contains a Home Sweet Home JSON project.", in: window)
            }
        }
    }
}

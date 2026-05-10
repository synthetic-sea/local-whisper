import AppKit

enum AppStatus {
    case idle
    case recording
    case processing
}

class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let inputDeviceManager: AudioInputDeviceManager
    private let modelManager: WhisperModelManager
    private let onModelSelected: (String) -> Void

    init(
        inputDeviceManager: AudioInputDeviceManager,
        modelManager: WhisperModelManager,
        onModelSelected: @escaping (String) -> Void
    ) {
        self.inputDeviceManager = inputDeviceManager
        self.modelManager = modelManager
        self.onModelSelected = onModelSelected
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        setStatus(.idle)
        buildMenu()
    }

    func setStatus(_ status: AppStatus) {
        DispatchQueue.main.async {
            let image = self.image(for: status)
            image?.isTemplate = true
            self.statusItem.button?.image = image
        }
    }

    private func image(for status: AppStatus) -> NSImage? {
        let symbol: String
        let fallbackSymbol: String?
        let description: String

        switch status {
        case .idle:
            symbol = "waveform.circle"
            fallbackSymbol = "waveform"
            description = "Idle"
        case .recording:
            symbol = "waveform.circle.fill"
            fallbackSymbol = "waveform"
            description = "Recording"
        case .processing:
            symbol = "hourglass.circle"
            fallbackSymbol = "hourglass"
            description = "Processing"
        }

        return NSImage(systemSymbolName: symbol, accessibilityDescription: description)
            ?? fallbackSymbol.flatMap {
                NSImage(systemSymbolName: $0, accessibilityDescription: description)
            }
    }

    private func buildMenu() {
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        rebuildMenu(menu)
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu(menu)
    }

    private func rebuildMenu(_ menu: NSMenu) {
        menu.removeAllItems()

        let inputMenuItem = NSMenuItem(title: "Input Source", action: nil, keyEquivalent: "")
        let inputMenu = NSMenu()
        inputMenu.autoenablesItems = false
        buildInputMenu(inputMenu)
        inputMenuItem.submenu = inputMenu
        menu.addItem(inputMenuItem)

        let modelMenuItem = NSMenuItem(title: "Model", action: nil, keyEquivalent: "")
        let modelMenu = NSMenu()
        modelMenu.autoenablesItems = false
        buildModelMenu(modelMenu)
        modelMenuItem.submenu = modelMenu
        menu.addItem(modelMenuItem)

        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Quit LocalWhisper",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
    }

    private func buildInputMenu(_ menu: NSMenu) {
        let devices = inputDeviceManager.inputDevices()
        let selectedUID = inputDeviceManager.selectedUID
        let selectedDeviceAvailable = selectedUID.map { uid in
            devices.contains { $0.uid == uid }
        } ?? true

        let defaultItem = NSMenuItem(
            title: selectedDeviceAvailable ? "System Default" : "System Default (fallback)",
            action: #selector(selectSystemDefault),
            keyEquivalent: ""
        )
        defaultItem.target = self
        defaultItem.state = selectedUID == nil || !selectedDeviceAvailable ? .on : .off
        menu.addItem(defaultItem)

        if let selectedUID, !selectedDeviceAvailable {
            let title = "\(inputDeviceManager.selectedName ?? selectedUID) (Unavailable)"
            let unavailableItem = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            unavailableItem.isEnabled = false
            menu.addItem(unavailableItem)
        }

        if !devices.isEmpty {
            menu.addItem(.separator())
        }

        for device in devices {
            let title = device.isDefault ? "\(device.name) (System Default)" : device.name
            let item = NSMenuItem(
                title: title,
                action: #selector(selectInputDevice(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = device.uid
            item.state = device.uid == selectedUID ? .on : .off
            menu.addItem(item)
        }
    }

    @objc private func selectSystemDefault() {
        inputDeviceManager.selectSystemDefault()
    }

    @objc private func selectInputDevice(_ sender: NSMenuItem) {
        guard let uid = sender.representedObject as? String else { return }
        guard let device = inputDeviceManager.inputDevices().first(where: { $0.uid == uid }) else {
            return
        }
        inputDeviceManager.selectDevice(device)
    }

    private func buildModelMenu(_ menu: NSMenu) {
        let selectedModel = modelManager.selectedModel

        for model in WhisperModelManager.availableModels {
            let exists = modelManager.modelExists(model)
            let item = NSMenuItem(
                title: exists ? model.displayName : "\(model.displayName) (Missing)",
                action: #selector(selectModel(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = model.id
            item.state = model.id == selectedModel.id ? .on : .off
            item.isEnabled = exists
            menu.addItem(item)
        }
    }

    @objc private func selectModel(_ sender: NSMenuItem) {
        guard let modelID = sender.representedObject as? String else { return }
        onModelSelected(modelID)
    }
}

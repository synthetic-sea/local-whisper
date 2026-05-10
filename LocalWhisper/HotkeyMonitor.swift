import AppKit

class HotkeyMonitor {
    private var monitor: Any?
    private var isDown = false

    init(onKeyDown: @escaping () -> Void, onKeyUp: @escaping () -> Void) {
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            guard let self, event.keyCode == 54 else { return }

            let commandDown = event.modifierFlags.contains(.command)

            if commandDown && !self.isDown {
                self.isDown = true
                onKeyDown()
            } else if !commandDown && self.isDown {
                self.isDown = false
                onKeyUp()
            }
        }
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}

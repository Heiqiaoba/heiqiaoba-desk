import AppKit
import Foundation
import DeskCore
import DeskLocalization
import DeskStorage

/// Thin shell: owns the status item and popover, forwards lifecycle ticks to the core,
/// hands core notification intents to the system notification adapter, and renders
/// whatever snapshot the core produces. No business rules live here.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var engine: DeskEngine!
    private var panelModel: PanelModel!
    private var hostingController: PanelHostingController!
    private var notifier: NotificationCenterAdapter!
    private var refreshTimer: Timer?
    private var globalClickMonitor: Any?
    private let store = LocalJSONStore(fileURL: LocalJSONStore.defaultFileURL())

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory) // menu bar only: no Dock icon, not in app switcher

        do {
            engine = try DeskEngine(clock: SystemClock(), calendar: .autoupdatingCurrent, store: store)
        } catch {
            NSLog("HeiQiaoBaDesk failed to initialize core: \(error)")
            NSApp.terminate(nil)
            return
        }

        notifier = NotificationCenterAdapter()
        notifier.onPermissionChanged = { [weak self] permission in
            self?.panelModel?.permission = permission
        }
        notifier.onReminderClicked = { [weak self] reminderID in
            self?.openPanel(selecting: reminderID)
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: nil)
            image?.isTemplate = true
            button.image = image
            button.title = "" // pure icon: no countdown text, no cup count
            button.target = self
            button.action = #selector(togglePopover(_:))
        }

        panelModel = PanelModel(engine: engine)
        hostingController = PanelHostingController(model: panelModel)
        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = hostingController
        popover.contentSize = hostingController.refresh()
        deliverPendingNotifications()
        updateAccessibility()

        // Permission is requested only once, on first launch; later launches just read the state.
        notifier.requestAuthorizationOnceIfNeeded()

        // One shared refresh tick. The countdown is always derived from absolute wall-clock dates in the core.
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer

        // Evaluating on wake/activate recovers cycles that elapsed while asleep; missed cycles are never replayed.
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(reevaluate), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(reevaluate), name: NSApplication.didBecomeActiveNotification, object: nil)

        // Backup for closing on outside clicks when the status item is not the key window.
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, self.popover?.isShown == true else { return }
            self.popover.performClose(nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        refreshTimer?.invalidate()
        if let globalClickMonitor { NSEvent.removeMonitor(globalClickMonitor) }
    }

    private func tick() {
        let size = hostingController.refresh()
        deliverPendingNotifications()
        if popover.isShown {
            popover.contentSize = size
        }
        updateAccessibility()
    }

    private func deliverPendingNotifications() {
        let intents = panelModel.takePendingIntents()
        guard !intents.isEmpty else { return }
        notifier.deliver(intents)
    }

    private func updateAccessibility() {
        guard let button = statusItem?.button else { return }
        let snapshot = engine.snapshot()
        button.toolTip = DeskLocalization.string(.statusBarLabel, language: snapshot.language)
        button.setAccessibilityLabel(DeskLocalization.string(.statusBarLabel, language: snapshot.language))
    }

    @objc private func reevaluate() {
        tick()
    }

    private func openPanel(selecting reminderID: UUID) {
        panelModel.select(reminderID)
        if popover.isShown {
            popover.contentSize = hostingController.refresh()
            return
        }
        openPopover()
    }

    private func openPopover() {
        guard let button = statusItem.button else { return }
        popover.contentSize = hostingController.refresh()
        deliverPendingNotifications()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        notifier.refreshPermissionState()
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let popover else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            openPopover()
        }
    }
}

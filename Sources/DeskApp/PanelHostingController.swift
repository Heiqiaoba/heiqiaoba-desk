import AppKit
import SwiftUI
import DeskCore

/// Bridges the SwiftUI panel into an `NSPopover` and re-renders it from the core snapshot.
final class PanelHostingController: NSViewController {
    private let engine: DeskEngine
    private var hostingView: NSHostingView<PanelView>!

    init(engine: DeskEngine) {
        self.engine = engine
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        let created = NSHostingView(rootView: PanelView(snapshot: engine.snapshot()))
        hostingView = created
        self.view = created
    }

    /// Rebuilds the view from the latest read-model snapshot and returns the preferred popover size.
    @discardableResult
    func refresh() -> NSSize {
        loadViewIfNeeded()
        hostingView.rootView = PanelView(snapshot: engine.snapshot())
        hostingView.layoutSubtreeIfNeeded()
        return hostingView.fittingSize
    }
}

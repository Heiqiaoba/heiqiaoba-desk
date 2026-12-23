import AppKit
import SwiftUI
import DeskCore

/// Bridges the SwiftUI panel into an `NSPopover`; the hosted view stays alive across ticks
/// and re-renders from the observable panel model.
final class PanelHostingController: NSViewController {
    let model: PanelModel

    init(model: PanelModel) {
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        self.view = NSHostingView(rootView: PanelView(model: model))
    }

    /// Re-evaluates the core, pushes a fresh snapshot into the model and returns the preferred popover size.
    @discardableResult
    func refresh() -> NSSize {
        model.refresh()
        loadViewIfNeeded()
        view.layoutSubtreeIfNeeded()
        return view.fittingSize
    }
}

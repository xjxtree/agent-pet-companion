import AppKit
import SwiftUI

// Release builds use the macOS 26 SDK. Declare the public AppKit 27 selectors
// for Objective-C dispatch so those builds can enable the control on a newer OS.
@objc private protocol NativeRefreshSelectors {
    @objc(refreshController) func attachedRefreshController() -> NSObject?
    @objc(setRefreshController:) func installRefreshController(_ controller: NSObject?)
    @objc(target) func refreshTarget() -> AnyObject?
    @objc(setTarget:) func setRefreshTarget(_ target: AnyObject?)
    @objc(setAction:) func setRefreshAction(_ action: Selector?)
    @objc(isRefreshing) func refreshInProgress() -> Bool
    @objc(endRefreshing) func finishRefresh()
}

@available(macOS 27.0, *)
struct ConnectionRefreshControl: NSViewRepresentable {
    let refresh: @MainActor () async -> Void

    func makeNSView(context: Context) -> Anchor {
        Anchor()
    }

    func updateNSView(_ view: Anchor, context: Context) {
        view.refresh = refresh
        view.attach(to: view.window == nil ? nil : view.enclosingScrollView)
    }

    static func dismantleNSView(_ view: Anchor, coordinator: ()) {
        view.attach(to: nil)
    }

    final class Anchor: NSView {
        var refresh: (@MainActor () async -> Void)?
        private static let ownedIndicators = NSHashTable<NSObject>.weakObjects()
        private weak var controller: NSObject?
        private weak var scrollView: NSScrollView?
        private var task: Task<Void, Never>?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else {
                attach(to: nil)
                return
            }
            // SwiftUI finishes mounting the scroll document after this callback.
            Task { @MainActor [weak self] in
                guard let self, window != nil else { return }
                attach(to: enclosingScrollView)
            }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        func attach(to scroll: NSScrollView?) {
            if scroll === scrollView, (controller as AnyObject?)?.refreshTarget?() === self { return }
            task?.cancel()
            task = nil
            if let controller, (controller as AnyObject).refreshTarget?() === self {
                let indicator: AnyObject = controller
                indicator.setRefreshTarget?(nil)
                indicator.setRefreshAction?(nil)
                if indicator.refreshInProgress?() == true { indicator.finishRefresh?() }
                if let previous = scrollView, (previous as AnyObject).attachedRefreshController?() === controller {
                    (previous as AnyObject).installRefreshController?(nil)
                }
            }
            controller = nil
            scrollView = nil
            guard let scroll else { return }
            let host: AnyObject = scroll
            let owned: NSObject
            if let current = host.attachedRefreshController?() {
                // AppKit can retain our indicator during its dismissal.
                guard Self.ownedIndicators.contains(current),
                      (current as AnyObject).refreshTarget?() == nil else { return }
                owned = current
            } else {
                guard let type = NSClassFromString("NSRefreshController") as? NSObject.Type else { return }
                owned = type.init()
                Self.ownedIndicators.add(owned)
                host.installRefreshController?(owned)
            }
            let indicator: AnyObject = owned
            indicator.setRefreshTarget?(self)
            indicator.setRefreshAction?(#selector(refreshRequested))
            controller = owned
            scrollView = scroll
        }

        @objc private func refreshRequested() {
            guard task == nil else { return }
            task = Task { @MainActor [weak self] in
                guard let self, !Task.isCancelled else { return }
                await refresh?()
                guard !Task.isCancelled else { return }
                (controller as AnyObject?)?.finishRefresh?()
                task = nil
            }
        }
    }
}

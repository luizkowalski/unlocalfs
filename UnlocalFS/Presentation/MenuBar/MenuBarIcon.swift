import AppKit
import SwiftUI
import UnlocalFSPresentation

final class MenuBarIconView: NSHostingView<MenuBarIcon> {
    override func hitTest(_: NSPoint) -> NSView? { nil }
}

struct MenuBarIcon: View {
    let model: AppViewModel
    weak var button: NSStatusBarButton?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle = 0.0

    private var activity: AppViewModel.Activity { model.activity }

    var body: some View {
        Image(nsImage: image)
            .onChange(of: activity, initial: true) { button?.setAccessibilityValue(accessibilityValue) }
            .task(id: animatesUploads) {
                guard animatesUploads else { return }
                while !Task.isCancelled {
                    do {
                        try await Task.sleep(for: .milliseconds(125))
                    } catch { return }
                    angle -= 15
                }
            }
    }

    private var animatesUploads: Bool { activity == .uploading && !reduceMotion }

    private var image: NSImage {
        switch activity {
        case .idle: Self.drive("externaldrive.badge.icloud")
        case .connected: Self.drive("externaldrive.fill.badge.icloud")
        case .uploading: Self.drive(overlay: "arrow.triangle.2.circlepath", angle: angle)
        case .downloading: Self.drive(overlay: "arrow.down")
        }
    }

    private var accessibilityValue: String {
        switch activity {
        case .idle: String(localized: "No drives connected")
        case .connected: String(localized: "Connected")
        case .uploading: String(localized: "Uploading")
        case .downloading: String(localized: "Downloading")
        }
    }

    private static func drive(_ symbol: String, badge: NSColor = .labelColor) -> NSImage {
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)!
            .withSymbolConfiguration(.init(pointSize: 16, weight: .regular).applying(.init(paletteColors: [badge, .labelColor])))!
        image.isTemplate = true
        return image
    }

    private static func drive(overlay symbol: String, angle: Double = 0) -> NSImage {
        let drive = drive("externaldrive.fill.badge.icloud", badge: .clear)
        let overlay = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)!
            .withSymbolConfiguration(.init(pointSize: 7.5, weight: .bold))!
        let image = NSImage(size: drive.size, flipped: false) { rect in
            drive.draw(in: rect)
            let rotation = NSAffineTransform()
            rotation.translateX(by: 6.2, yBy: 6.25)
            rotation.rotate(byDegrees: angle)
            rotation.concat()
            overlay.draw(in: NSRect(x: -overlay.size.width / 2, y: -overlay.size.height / 2, width: overlay.size.width, height: overlay.size.height))
            return true
        }
        image.isTemplate = true
        return image
    }
}

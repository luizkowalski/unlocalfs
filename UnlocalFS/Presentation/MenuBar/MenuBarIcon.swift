import AppKit
import SwiftUI
import UnlocalFSPresentation

final class MenuBarIconView: NSHostingView<MenuBarIcon> {
    override func hitTest(_: NSPoint) -> NSView? { nil }
}

struct MenuBarIcon: View {
    let model: AppViewModel
    weak var item: NSStatusItem?
    @AppStorage(AppDelegate.showsMenuBarSpeedsKey) private var showsSpeeds = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle = 0.0

    private var activity: AppViewModel.Activity { model.activity }

    var body: some View {
        let speeds = showsSpeeds ? model.menuBarSpeeds : []
        let animatesUploads = speeds.isEmpty && activity == .uploading && !reduceMotion
        HStack(spacing: 6) {
            Image(nsImage: speeds.isEmpty ? image : Self.drive("externaldrive.fill"))
            ForEach(speeds, id: \.direction) { speed in
                HStack(spacing: 2) {
                    Image(systemName: speed.direction == .upload ? "arrow.up" : "arrow.down")
                    ZStack(alignment: .leading) {
                        Self.speedText(Self.widestUsualSpeed).hidden()
                        Self.speedText(speed.bytesPerSecond)
                    }
                    .monospacedDigit()
                }
            }
        }
        .fixedSize()
        .onGeometryChange(for: CGFloat.self) { proxy in
            speeds.isEmpty ? NSStatusItem.squareLength : ceil(proxy.size.width) + 8
        } action: { width in
            item?.length = width
        }
        .onChange(of: accessibilityValue(speeds), initial: true) { _, value in
            item?.button?.setAccessibilityValue(value)
        }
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

    private var image: NSImage {
        switch activity {
        case .idle: Self.drive("externaldrive.badge.icloud")
        case .connected: Self.drive("externaldrive.fill.badge.icloud")
        case .uploading: Self.drive(overlay: "arrow.triangle.2.circlepath", angle: angle)
        case .downloading: Self.drive(overlay: "arrow.down")
        }
    }

    private func accessibilityValue(_ speeds: [MenuBarSpeed]) -> String {
        if !speeds.isEmpty {
            return speeds.map { speed in
                let label = speed.direction == .upload ? String(localized: "Uploading") : String(localized: "Downloading")
                return "\(label) \(speed.bytesPerSecond.formatted(.size))/s"
            }.joined(separator: ", ")
        }
        return switch activity {
        case .idle: String(localized: "No drives connected")
        case .connected: String(localized: "Connected")
        case .uploading: String(localized: "Uploading")
        case .downloading: String(localized: "Downloading")
        }
    }

    private static let widestUsualSpeed: Int64 = 88_800_000

    private static func speedText(_ bytesPerSecond: Int64) -> Text {
        Text("\(bytesPerSecond.formatted(.size))/s")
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

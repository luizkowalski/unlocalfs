import AppKit
import UnlocalFSPresentation

@MainActor struct DriveMenuTitle {
    private static let pin: NSAttributedString = {
        let attachment = NSTextAttachment()
        attachment.image = NSImage(systemSymbolName: "pin.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .regular))
        return NSAttributedString(attachment: attachment)
    }()

    private let name: NSAttributedString
    private let status: NSAttributedString
    let accessibilityLabel: String
    let toolTip: String?

    init(name: String, condition: DriveCondition, pinned: Bool) {
        let (text, color) = condition.menuStatus
        let accessibleName = pinned ? "\(name), \(String(localized: "Pinned"))" : name
        accessibilityLabel = "\(accessibleName), \(text)"
        let displayName = name.count > 32 ? "\(name.prefix(16))…\(name.suffix(15))" : name
        toolTip = displayName == name ? nil : name
        let title = NSMutableAttributedString(string: displayName, attributes: [.font: NSFont.menuFont(ofSize: 0)])
        if pinned {
            title.append(NSAttributedString(string: " "))
            title.append(Self.pin)
        }
        self.name = title
        let label = NSMutableAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor])
        label.append(NSAttributedString(string: "  ●", attributes: [.font: NSFont.systemFont(ofSize: 10), .foregroundColor: color, .baselineOffset: 1]))
        status = label
    }

    var width: CGFloat { ceil(name.size().width + 24 + status.size().width) }

    func aligned(to width: CGFloat) -> NSAttributedString {
        let title = NSMutableAttributedString(attributedString: name)
        title.append(NSAttributedString(string: "\t"))
        title.append(status)
        let style = NSMutableParagraphStyle()
        style.tabStops = [NSTextTab(textAlignment: .right, location: width)]
        title.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: title.length))
        return title
    }
}

private extension DriveCondition {
    var menuStatus: (String, NSColor) {
        switch self {
        case let .uploading(count, _):
            let label = AttributedString(localized: "Uploading ^[\(count) file](inflect: true)")
            return (String(label.characters), .systemBlue)
        case .uploadFailed: return (String(localized: "Upload failed"), .systemOrange)
        case .needsReconnect, .needsAttention, .offline, .needsSignIn: return (text, .systemOrange)
        case .connected: return (text, .systemGreen)
        case .working: return (text, .systemBlue)
        case .checking, .disconnected, .ejected: return (text, .tertiaryLabelColor)
        }
    }
}

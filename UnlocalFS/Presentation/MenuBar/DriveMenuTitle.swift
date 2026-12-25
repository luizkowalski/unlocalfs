import AppKit
import UnlocalFSPresentation

struct DriveMenuTitle {
    private let name: NSAttributedString
    private let status: NSAttributedString
    let accessibilityLabel: String
    let toolTip: String?

    init(name: String, condition: DriveCondition) {
        let (text, color) = condition.menuStatus
        accessibilityLabel = "\(name), \(text)"
        let displayName = name.count > 32 ? "\(name.prefix(16))…\(name.suffix(15))" : name
        toolTip = displayName == name ? nil : name
        self.name = NSAttributedString(string: displayName, attributes: [.font: NSFont.menuFont(ofSize: 0)])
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

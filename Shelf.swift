import AppKit

/// This index owns paths and ordinary, non-authorizing bookmarks, never the files.
final class FileShelf {
    private struct Entry: Codable {
        var url: URL
        var bookmark: Data?

        init(_ url: URL) {
            self.url = url
            bookmark = try? url.bookmarkData(options: [.withoutImplicitSecurityScope],
                                             includingResourceValuesForKeys: nil, relativeTo: nil)
        }

        func resolved() -> Entry {
            guard let bookmark else { return self }
            var stale = false
            guard let current = try? URL(resolvingBookmarkData: bookmark,
                                          options: [.withoutUI, .withoutMounting, .withoutImplicitStartAccessing],
                                          relativeTo: nil, bookmarkDataIsStale: &stale),
                  let local = FileShelf.local(current) else { return self }
            if stale || url.path != local.path {
                var updated = Entry(local)
                if updated.bookmark == nil { updated.bookmark = bookmark }
                return updated
            }
            return self
        }
    }

    private static func local(_ url: URL) -> URL? {
        guard url.isFileURL, ["", "localhost"].contains(url.host?.lowercased() ?? ""),
              url.path.hasPrefix("/"), !url.path.utf8.contains(0) else { return nil }
        return url.standardizedFileURL
    }

    private let store: URL?
    private var records: [Entry] = []
    private var history: [[Entry]] = []
    var changed: (() -> Void)?
    var canUndo: Bool { !history.isEmpty }
    var count: Int { records.count }
    var isEmpty: Bool { records.isEmpty }
    var urls: [URL] { records.map(\.url) }

    init(store: URL?) {
        self.store = store.flatMap(Self.local)
        guard let file = self.store,
              let data = try? Data(contentsOf: file),
              let saved = try? PropertyListDecoder().decode([Entry].self, from: data) else { return }
        var seen = Set<String>()
        for item in saved where Self.local(item.url) != nil {
            let entry = item.resolved()
            if seen.insert(entry.url.path).inserted { records.append(entry) }
        }
    }

    /// Resolve a moved item again before using it during a long-running session.
    fileprivate func locate(_ url: URL) -> URL? {
        guard let ref = records.first(where: { $0.url.path == url.path }) else { return nil }
        let current = ref.resolved().url
        return FileManager.default.fileExists(atPath: current.path) ? current : nil
    }

    @discardableResult
    func add(_ items: [URL]) -> Int {
        var seen = Set(records.map { $0.url.path })
        var additions = [Entry]()
        for item in items {
            guard let local = Self.local(item),
                  seen.insert(local.path).inserted else { continue }
            additions.append(Entry(local))
        }
        guard !additions.isEmpty else { return 0 }
        checkpoint()
        records.insert(contentsOf: additions, at: 0)
        commit()
        return additions.count
    }

    func forget(_ url: URL) {
        guard let path = Self.local(url)?.path,
              let index = records.firstIndex(where: { $0.url.path == path }) else { return }
        checkpoint()
        records.remove(at: index)
        commit()
    }

    func undo() {
        guard let previous = history.popLast() else { return }
        records = previous
        commit()
    }

    private func checkpoint() {
        history.append(records)
        if history.count > 20 { history.removeFirst() }
    }

    private func commit() {
        if let store {
            do {
                try FileManager.default.createDirectory(at: store.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                let encoder = PropertyListEncoder()
                encoder.outputFormat = .binary
                try encoder.encode(records).write(to: store, options: .atomic)
            } catch {
                // The session stays usable if the index cannot be written.
                NSLog("FileShelf: unable to save the local reference index (%ld).", (error as NSError).code)
            }
        }
        changed?()
    }
}

private extension NSButton {
    static func shelfSymbol(_ icon: String, _ title: String, _ size: CGFloat, target: AnyObject, action: Selector) -> NSButton {
        let config = NSImage.SymbolConfiguration(pointSize: size, weight: .semibold)
        let image = NSImage(systemSymbolName: icon, accessibilityDescription: title)?.withSymbolConfiguration(config)
        let button = NSButton(image: image ?? NSImage(), target: target, action: action)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.contentTintColor = NSColor(calibratedRed: 0.90, green: 0.86, blue: 1, alpha: 0.84)
        button.toolTip = title
        button.setAccessibilityLabel(title)
        button.unregisterDraggedTypes()
        return button
    }
}

final class ShelfStrip: NSView {
    private let shelf: FileShelf
    private let viewport = NSView()
    private var cards: [ShelfCard] = []
    private var offset: CGFloat = 0
    private var pitch: CGFloat = 100
    private var selected: URL?
    private lazy var back = NSButton.shelfSymbol("chevron.left", "向左滚动", 11, target: self, action: #selector(previous))
    private lazy var forward = NSButton.shelfSymbol("chevron.right", "向右滚动", 11, target: self, action: #selector(nextPage))

    init(shelf: FileShelf, frame: NSRect) {
        self.shelf = shelf
        super.init(frame: frame)
        viewport.clipsToBounds = true
        addSubview(viewport)
        addSubview(back)
        addSubview(forward)
        setAccessibilityElement(false)
        refresh()
    }
    required init?(coder: NSCoder) { nil }

    /// The host owns shelf.changed and calls this method after model updates.
    func refresh() {
        let urls = shelf.urls
        let previous = Dictionary(uniqueKeysWithValues: cards.map { ($0.url, $0) })
        if let first = urls.first, previous[first] == nil { offset = 0 }
        if let selected, !urls.contains(selected) { self.selected = nil }
        for item in cards where !urls.contains(item.url) { item.removeFromSuperview() }
        cards = urls.map { url in
            if let card = previous[url] { return card }
            let card = ShelfCard(url: url, shelf: shelf)
            card.select = { [weak self] in self?.choose(url) }
            viewport.addSubview(card)
            return card
        }
        choose(selected)
        arrange()
    }

    private func choose(_ url: URL?) {
        selected = url
        for item in cards { item.isChosen = item.url == url }
    }

    override func layout() {
        super.layout()
        arrange()
    }

    private func arrange() {
        let columns = max(1, min(4, Int(bounds.width / 80)))
        let overflow = cards.count > columns
        let gutter: CGFloat = overflow ? 19 : 0
        viewport.frame = bounds.insetBy(dx: gutter, dy: 0)
        let gap: CGFloat = 6
        pitch = max(1, (viewport.bounds.width + gap) / CGFloat(columns))
        let limit = CGFloat(max(0, cards.count - columns)) * pitch
        offset = min(max(0, offset), limit)
        back.isHidden = !overflow
        forward.isHidden = !overflow
        back.frame = NSRect(x: 0, y: 0, width: gutter, height: bounds.height)
        forward.frame = NSRect(x: bounds.width - gutter, y: 0, width: gutter, height: bounds.height)
        back.isEnabled = offset > 0
        forward.isEnabled = offset < limit
        let height = max(1, min(66, viewport.bounds.height - 2))
        for (index, card) in cards.enumerated() {
            let x = (CGFloat(index) * pitch - offset).rounded()
            let rect = NSRect(x: x, y: (viewport.bounds.height - height) / 2,
                              width: max(1, (pitch - gap).rounded()), height: height)
            card.frame = rect
            card.isHidden = !viewport.bounds.intersects(rect)
        }
    }

    @objc private func previous() { offset -= pitch; arrange() }
    @objc private func nextPage() { offset += pitch; arrange() }

    override func scrollWheel(with event: NSEvent) {
        guard !back.isHidden else { super.scrollWheel(with: event); return }
        let x = event.scrollingDeltaX, y = event.scrollingDeltaY
        let delta = abs(x) >= abs(y) ? x : y
        offset -= event.hasPreciseScrollingDeltas ? delta : delta * 28
        arrange()
    }
}

private final class ShelfCard: NSView, NSDraggingSource {
    let url: URL
    private let shelf: FileShelf
    private let icon: NSImage
    private let name: String
    private var highlight: NSTrackingArea?
    private var hovered = false { didSet { needsDisplay = true } }
    private var down: NSPoint?
    var select: (() -> Void)?
    var isChosen = false {
        didSet {
            if isChosen != oldValue {
                needsDisplay = true
                setAccessibilitySelected(isChosen)
            }
        }
    }
    private lazy var close = NSButton.shelfSymbol("xmark.circle.fill", "移出暂存，保留原件", 12, target: self, action: #selector(forget))

    init(url: URL, shelf: FileShelf) {
        self.url = url
        self.shelf = shelf
        name = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
        icon = NSWorkspace.shared.icon(forFile: url.path)
        super.init(frame: .zero)
        addSubview(close)
        toolTip = "\(url.path)\n双击在访达中显示 · 拖出可复制"
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(name)
        setAccessibilityHelp(toolTip)
    }
    required init?(coder: NSCoder) { nil }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool { reveal(); return true }
    override func layout() {
        super.layout()
        close.frame = NSRect(x: bounds.width - 23, y: bounds.height - 23, width: 22, height: 22)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let highlight { removeTrackingArea(highlight) }
        let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeAlways, .mouseEnteredAndExited],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        highlight = area
    }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

    private var iconRect: NSRect {
        let length = min(36, max(10, bounds.height - 26))
        return NSRect(x: (bounds.midX - length/2).rounded(), y: 20, width: length, height: length)
    }
    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.8, dy: 0.8), xRadius: 15, yRadius: 15)
        let base = NSColor(calibratedRed: 0.075, green: 0.055, blue: 0.16, alpha: 0.64)
        let tint = NSColor(calibratedRed: 0.72, green: 0.62, blue: 1, alpha: 1)
        base.setFill()
        shape.fill()
        let top = tint.withAlphaComponent(isChosen ? 0.40 : (hovered ? 0.25 : 0.14))
        NSGradient(starting: tint.withAlphaComponent(0.045), ending: top)?.draw(in: shape, angle: 90)
        (isChosen ? tint : NSColor.white.withAlphaComponent(hovered ? 0.32 : 0.14)).setStroke()
        shape.lineWidth = isChosen ? 1.5 : 0.8
        shape.stroke()
        icon.draw(in: iconRect, from: .zero, operation: .sourceOver, fraction: 1)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingMiddle
        style.alignment = .center
        let attr: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.96), .paragraphStyle: style
        ]
        let title = name.components(separatedBy: .newlines).joined(separator: " ")
        (title as NSString).draw(in: NSRect(x: 5, y: 4, width: max(1, bounds.width - 10), height: 15), withAttributes: attr)
    }

    override func mouseDown(with event: NSEvent) {
        down = event.locationInWindow
        select?()
    }
    override func mouseUp(with event: NSEvent) {
        defer { down = nil }
        if down != nil, event.clickCount == 2, bounds.contains(convert(event.locationInWindow, from: nil)) { reveal() }
    }
    override func mouseDragged(with event: NSEvent) {
        guard let origin = down, hypot(event.locationInWindow.x - origin.x, event.locationInWindow.y - origin.y) > 3 else { return }
        down = nil
        guard let live = shelf.locate(url) else { NSSound.beep(); return }
        let item = NSDraggingItem(pasteboardWriter: live as NSURL)
        let pt = convert(event.locationInWindow, from: nil)
        item.setDraggingFrame(NSRect(x: pt.x-20, y: pt.y-20, width: 40, height: 40), contents: icon)
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }
    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }

    override func menu(for event: NSEvent) -> NSMenu? {
        select?()
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(withTitle: name, action: nil, keyEquivalent: "").isEnabled = false
        menu.addItem(.separator())
        let show = menu.addItem(withTitle: "在访达中显示", action: #selector(reveal), keyEquivalent: "")
        show.target = self
        if shelf.locate(url) == nil { show.title = "暂时找不到原件"; show.isEnabled = false }
        menu.addItem(withTitle: "移出暂存，保留原件", action: #selector(forget), keyEquivalent: "").target = self
        return menu
    }
    @objc private func reveal() {
        guard let current = shelf.locate(url) else { NSSound.beep(); return }
        NSWorkspace.shared.activateFileViewerSelecting([current])
    }
    @objc private func forget() { shelf.forget(url) }
}

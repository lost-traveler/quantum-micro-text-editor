import AppKit

/// Vista de cursor rectangular estilo terminal que no intercepta clics.
/// Dibuja el bloque sólido e invierte el carácter debajo para mantener legibilidad.
private final class BlockCursorView: NSView {
    var cursorColor: NSColor = .white { didSet { needsDisplay = true } }
    var textBackgroundColor: NSColor = .black { didSet { needsDisplay = true } }
    var glyph: String? { didSet { needsDisplay = true } }
    var glyphFont: NSFont? { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        return nil
    }

    override func draw(_ dirtyRect: NSRect) {
        cursorColor.setFill()
        bounds.fill()

        if let ch = glyph, !ch.isEmpty, ch != "\n", ch != "\r", let font = glyphFont {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: textBackgroundColor
            ]
            (ch as NSString).draw(at: .zero, withAttributes: attrs)
        }
    }
}

/// Editor de texto plano minimalista con menú contextual localizado, persistencia de fuente
/// y cursor rectangular parpadeante estilo terminal (compatible con TextKit 2 en macOS 14–27).
final class QuantumTextView: NSTextView {
    var onFontChanged: ((NSFont) -> Void)?
    var onResetFileRequested: (() -> Void)?
    var onOpenConfigRequested: (() -> Void)?
    var onQuitRequested: (() -> Void)?

    private let blockCursor = BlockCursorView()
    private var blinkTimer: Timer?
    private var cursorVisible = true
    private let blinkInterval: TimeInterval = 0.53

    func configurePlainText(with config: QuantumConfig) {
        isEditable = true
        isSelectable = true
        isRichText = false
        importsGraphics = false
        allowsUndo = true
        usesFontPanel = true
        usesFindBar = true
        usesRuler = false
        usesInspectorBar = false
        isVerticallyResizable = true
        isHorizontallyResizable = false
        autoresizingMask = [.width]

        // Desactivar sustituciones y correcciones automáticas molestas.
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isAutomaticDataDetectionEnabled = false
        isAutomaticLinkDetectionEnabled = false
        isAutomaticTextCompletionEnabled = false
        isContinuousSpellCheckingEnabled = false
        isGrammarCheckingEnabled = false
        smartInsertDeleteEnabled = false

        // Sin padding interno adicional: el margen exacto de 10 pt lo aplican las constraints de NSScrollView.
        textContainerInset = .zero
        textContainer?.lineFragmentPadding = 0
        textContainer?.widthTracksTextView = true
        textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        // Paleta extraída de la captura del usuario.
        drawsBackground = true
        backgroundColor = config.colors.backgroundColor
        textColor = config.colors.foregroundColor
        insertionPointColor = config.colors.cursorColor
        selectedTextAttributes = [
            .backgroundColor: config.colors.selectionColor,
            .foregroundColor: config.colors.foregroundColor
        ]

        // Preparar overlay del cursor rectangular estilo terminal.
        blockCursor.cursorColor = config.colors.cursorColor
        blockCursor.textBackgroundColor = config.colors.backgroundColor
        if blockCursor.superview == nil {
            addSubview(blockCursor)
        }
        hideNativeInsertionIndicators()

        let font = config.resolvedFont()
        applyUniformFont(font)
        observeWindowKeyChanges()
        restartBlinkTimer()
        updateBlockCursor()
    }

    deinit {
        blinkTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    private func observeWindowKeyChanges() {
        NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(handleWindowKeyChange), name: NSWindow.didBecomeKeyNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(handleWindowKeyChange), name: NSWindow.didResignKeyNotification, object: nil)
    }

    @objc private func handleWindowKeyChange() {
        hideNativeInsertionIndicators()
        restartBlinkTimer()
        updateBlockCursor()
    }

    func applyUniformFont(_ newFont: NSFont) {
        font = newFont
        var attrs = typingAttributes
        attrs[.font] = newFont
        attrs[.foregroundColor] = textColor ?? .white
        typingAttributes = attrs

        if let storage = textStorage, storage.length > 0 {
            let fullRange = NSRange(location: 0, length: storage.length)
            storage.beginEditing()
            storage.addAttribute(.font, value: newFont, range: fullRange)
            if let color = textColor {
                storage.addAttribute(.foregroundColor, value: color, range: fullRange)
            }
            storage.endEditing()
        }
        updateBlockCursor()
    }

    // MARK: - Supresión del cursor vertical nativo (|) de TextKit 1 y TextKit 2

    override var shouldDrawInsertionPoint: Bool {
        return false
    }

    override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
        // Deshabilitado intencionalmente: usamos BlockCursorView para el cursor rectangular.
    }

    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)
        if subview !== blockCursor && isInsertionIndicatorView(subview) {
            subview.isHidden = true
            subview.alphaValue = 0
        }
    }

    private func isInsertionIndicatorView(_ view: NSView) -> Bool {
        let name = String(describing: type(of: view))
        return name.contains("InsertionIndicator")
    }

    private func hideNativeInsertionIndicators() {
        for subview in subviews where subview !== blockCursor && isInsertionIndicatorView(subview) {
            subview.isHidden = true
            subview.alphaValue = 0
        }
    }

    override func updateInsertionPointStateAndRestartTimer(_ restartFlag: Bool) {
        super.updateInsertionPointStateAndRestartTimer(restartFlag)
        hideNativeInsertionIndicators()
        if restartFlag {
            restartBlinkTimer()
        }
        updateBlockCursor()
    }

    // MARK: - Posición, tamaño y parpadeo del cursor rectangular

    private func shouldShowBlockCursor() -> Bool {
        guard let window = window else { return false }
        return window.isKeyWindow &&
            window.firstResponder === self &&
            isEditable &&
            selectedRange().length == 0
    }

    private func restartBlinkTimer() {
        blinkTimer?.invalidate()
        cursorVisible = true
        guard shouldShowBlockCursor() else {
            blockCursor.isHidden = true
            return
        }
        blockCursor.isHidden = false
        blinkTimer = Timer.scheduledTimer(withTimeInterval: blinkInterval, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            guard self.shouldShowBlockCursor() else {
                self.blockCursor.isHidden = true
                return
            }
            self.cursorVisible.toggle()
            self.blockCursor.isHidden = !self.cursorVisible
        }
        if let timer = blinkTimer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func computeBlockCursorRect() -> (rect: NSRect, glyph: String?)? {
        guard let textContainer = textContainer,
              let layoutManager = layoutManager else {
            return nil
        }

        layoutManager.ensureLayout(for: textContainer)
        let origin = textContainerOrigin
        let currentFont = self.font ?? NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        let defaultSpaceWidth = (" " as NSString).size(withAttributes: [.font: currentFont]).width
        let lineHeight = layoutManager.defaultLineHeight(for: currentFont)

        let selLoc = selectedRange().location
        let textLength = textStorage?.length ?? 0

        if textLength == 0 {
            let rect = NSRect(
                x: origin.x,
                y: origin.y,
                width: ceil(max(6.0, defaultSpaceWidth)),
                height: ceil(lineHeight)
            )
            return (rect, nil)
        }

        if selLoc < textLength {
            let ch = textStorage?.attributedSubstring(from: NSRange(location: selLoc, length: 1)).string ?? ""
            let glyphRange = layoutManager.glyphRange(forCharacterRange: NSRange(location: selLoc, length: 1), actualCharacterRange: nil)
            let rect = layoutManager.boundingRect(forGlyphRange: glyphRange, in: textContainer)

            if ch == "\n" || ch == "\r" {
                let blockRect = NSRect(
                    x: origin.x + rect.minX,
                    y: origin.y + rect.minY,
                    width: ceil(max(6.0, defaultSpaceWidth)),
                    height: ceil(max(lineHeight, rect.height))
                )
                return (blockRect, nil)
            }

            let chWidth = (ch as NSString).size(withAttributes: [.font: currentFont]).width
            let width = max(6.0, max(rect.width, chWidth))
            let blockRect = NSRect(
                x: origin.x + rect.minX,
                y: origin.y + rect.minY,
                width: ceil(width),
                height: ceil(max(lineHeight, rect.height))
            )
            return (blockRect, ch)
        } else {
            // Final del documento: usar extraLineFragmentRect si termina en salto de línea.
            let lastChar = textStorage?.attributedSubstring(from: NSRange(location: textLength - 1, length: 1)).string ?? ""
            if lastChar == "\n" || lastChar == "\r" {
                let extra = layoutManager.extraLineFragmentRect
                let blockRect = NSRect(
                    x: origin.x + extra.minX,
                    y: origin.y + extra.minY,
                    width: ceil(max(6.0, defaultSpaceWidth)),
                    height: ceil(max(lineHeight, extra.height))
                )
                return (blockRect, nil)
            } else {
                let lastGlyphRange = layoutManager.glyphRange(forCharacterRange: NSRange(location: textLength - 1, length: 1), actualCharacterRange: nil)
                let lastRect = layoutManager.boundingRect(forGlyphRange: lastGlyphRange, in: textContainer)
                let blockRect = NSRect(
                    x: origin.x + lastRect.maxX,
                    y: origin.y + lastRect.minY,
                    width: ceil(max(6.0, defaultSpaceWidth)),
                    height: ceil(max(lineHeight, lastRect.height))
                )
                return (blockRect, nil)
            }
        }
    }

    private func updateBlockCursor() {
        hideNativeInsertionIndicators()
        guard shouldShowBlockCursor(), let info = computeBlockCursorRect() else {
            blockCursor.isHidden = true
            return
        }

        let currentFont = self.font ?? NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        blockCursor.cursorColor = insertionPointColor ?? .white
        blockCursor.textBackgroundColor = backgroundColor
        blockCursor.glyphFont = currentFont
        blockCursor.glyph = info.glyph
        blockCursor.frame = info.rect
        blockCursor.isHidden = !cursorVisible
        if blockCursor.superview === self && subviews.last !== blockCursor {
            blockCursor.removeFromSuperview()
            addSubview(blockCursor)
        }
        blockCursor.needsDisplay = true
    }

    override func didChangeText() {
        super.didChangeText()
        restartBlinkTimer()
        updateBlockCursor()
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
        restartBlinkTimer()
        updateBlockCursor()
    }

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok {
            hideNativeInsertionIndicators()
            restartBlinkTimer()
            updateBlockCursor()
        }
        return ok
    }

    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        blinkTimer?.invalidate()
        blockCursor.isHidden = true
        return ok
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateBlockCursor()
    }

    // MARK: - Ratón, menú contextual y selector tipográfico

    override func mouseDown(with event: NSEvent) {
        // Arrastrar con ⌥ Option pulsada mueve la ventana sin afectar la selección de texto.
        if event.modifierFlags.contains(.option) {
            window?.performDrag(with: event)
            return
        }
        super.mouseDown(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu(title: "quantum")
        menu.autoenablesItems = true

        let undoItem = NSMenuItem(title: L10n.string("menu.undo"), action: Selector(("undo:")), keyEquivalent: "")
        undoItem.target = nil
        menu.addItem(undoItem)

        let redoItem = NSMenuItem(title: L10n.string("menu.redo"), action: Selector(("redo:")), keyEquivalent: "")
        redoItem.target = nil
        menu.addItem(redoItem)

        menu.addItem(.separator())

        let cutItem = NSMenuItem(title: L10n.string("menu.cut"), action: #selector(cut(_:)), keyEquivalent: "")
        cutItem.target = self
        menu.addItem(cutItem)

        let copyItem = NSMenuItem(title: L10n.string("menu.copy"), action: #selector(copy(_:)), keyEquivalent: "")
        copyItem.target = self
        menu.addItem(copyItem)

        let pasteItem = NSMenuItem(title: L10n.string("menu.paste"), action: #selector(paste(_:)), keyEquivalent: "")
        pasteItem.target = self
        menu.addItem(pasteItem)

        let deleteItem = NSMenuItem(title: L10n.string("menu.delete"), action: #selector(delete(_:)), keyEquivalent: "")
        deleteItem.target = self
        menu.addItem(deleteItem)

        let selectAllItem = NSMenuItem(title: L10n.string("menu.selectAll"), action: #selector(selectAll(_:)), keyEquivalent: "")
        selectAllItem.target = self
        menu.addItem(selectAllItem)

        menu.addItem(.separator())

        let fontItem = NSMenuItem(title: L10n.string("menu.fonts"), action: #selector(openFontPanel(_:)), keyEquivalent: "")
        fontItem.target = self
        menu.addItem(fontItem)

        let resetFileItem = NSMenuItem(title: L10n.string("menu.resetFile"), action: #selector(resetLinkedFile(_:)), keyEquivalent: "")
        resetFileItem.target = self
        menu.addItem(resetFileItem)

        let editConfigItem = NSMenuItem(title: L10n.string("menu.editConfig"), action: #selector(openConfigFile(_:)), keyEquivalent: "")
        editConfigItem.target = self
        menu.addItem(editConfigItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: L10n.string("menu.quit"), action: #selector(quitApp(_:)), keyEquivalent: "")
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    @objc func openFontPanel(_ sender: Any?) {
        window?.makeFirstResponder(self)
        let fontManager = NSFontManager.shared
        fontManager.target = self
        let currentFont = self.font ?? NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        fontManager.setSelectedFont(currentFont, isMultiple: false)
        fontManager.orderFrontFontPanel(sender)
    }

    func validModesForFontPanel(_ fontPanel: NSFontPanel) -> NSFontPanel.ModeMask {
        // Limitar exclusivamente a colección/familia, estilo/peso y tamaño (sin sobrescribir colores).
        return [.collection, .face, .size]
    }

    override func changeFont(_ sender: Any?) {
        guard let fontManager = sender as? NSFontManager else { return }
        let currentFont = self.font ?? NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
        let updatedFont = fontManager.convert(currentFont)
        applyUniformFont(updatedFont)
        onFontChanged?(updatedFont)
    }

    @objc func resetLinkedFile(_ sender: Any?) {
        onResetFileRequested?()
    }

    @objc func openConfigFile(_ sender: Any?) {
        onOpenConfigRequested?()
    }

    @objc func quitApp(_ sender: Any?) {
        if let onQuitRequested = onQuitRequested {
            onQuitRequested()
        } else {
            NSApp.terminate(sender)
        }
    }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(openFontPanel(_:)) ||
            item.action == #selector(resetLinkedFile(_:)) ||
            item.action == #selector(openConfigFile(_:)) ||
            item.action == #selector(quitApp(_:)) {
            return true
        }
        return super.validateUserInterfaceItem(item)
    }
}

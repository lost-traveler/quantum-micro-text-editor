import AppKit

/// Editor de texto plano minimalista con menú contextual localizado y persistencia de fuente.
final class QuantumTextView: NSTextView {
    var onFontChanged: ((NSFont) -> Void)?
    var onQuitRequested: (() -> Void)?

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

        let font = config.resolvedFont()
        applyUniformFont(font)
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
    }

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

    @objc func quitApp(_ sender: Any?) {
        if let onQuitRequested = onQuitRequested {
            onQuitRequested()
        } else {
            NSApp.terminate(sender)
        }
    }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(openFontPanel(_:)) || item.action == #selector(quitApp(_:)) {
            return true
        }
        return super.validateUserInterfaceItem(item)
    }
}

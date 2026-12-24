import AppKit
import Foundation
import UniformTypeIdentifiers

/// Coordinador principal: instancia única, persistencia del archivo vinculado,
/// autoguardado atómico cada 5 segundos y menú mínimo para atajos estándar.
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTextViewDelegate {
    private enum DefaultsKey {
        static let fileBookmark = "quantum.linkedFileBookmark"
        static let filePath = "quantum.linkedFilePath"
    }

    private var config = QuantumConfig.load()
    private var window: QuantumWindow!
    private var scrollView: NSScrollView!
    private var textView: QuantumTextView!

    private var linkedFileURL: URL?
    private var securityScopedActive = false
    private var hasUnsavedChanges = false
    private var autosaveTimer: Timer?
    private var isProgrammaticUpdate = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Garantizar una sola instancia en ejecución.
        if let bundleID = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            if let existing = others.first {
                existing.activate(options: [.activateAllWindows])
                NSApp.terminate(nil)
                return
            }
        }

        // Mostrar la app en el Dock y en ⌘Tab con su ícono personalizado.
        NSApp.setActivationPolicy(.regular)
        setupMainMenu()

        guard let targetURL = resolveOrPromptForFile() else {
            NSApp.terminate(nil)
            return
        }

        linkedFileURL = targetURL
        setupWindow()
        loadDocument(from: targetURL)
        startAutosaveTimer()

        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(textView)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    func applicationDidResignActive(_ notification: Notification) {
        saveIfNeeded(force: false)
    }

    func windowDidResignKey(_ notification: Notification) {
        saveIfNeeded(force: false)
    }

    func applicationWillTerminate(_ notification: Notification) {
        autosaveTimer?.invalidate()
        autosaveTimer = nil
        saveIfNeeded(force: false)
        releaseSecurityScopedAccess()
    }

    // MARK: - NSTextViewDelegate

    func textDidChange(_ notification: Notification) {
        guard !isProgrammaticUpdate else { return }
        hasUnsavedChanges = true
    }

    // MARK: - Configuración de ventana y editor

    private func setupWindow() {
        window = QuantumWindow(config: config)
        window.delegate = self

        let container = RoundedContainerView(config: config)
        window.contentView = container

        scrollView = NSScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = true
        scrollView.backgroundColor = config.colors.backgroundColor
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsetsZero

        textView = QuantumTextView(frame: .zero)
        textView.delegate = self
        textView.configurePlainText(with: config)
        textView.onFontChanged = { [weak self] newFont in
            guard let self = self else { return }
            self.config.fontName = newFont.fontName
            self.config.fontSize = Double(newFont.pointSize)
            self.config.save()
        }
        textView.onResetFileRequested = { [weak self] in
            self?.resetLinkedFile()
        }
        textView.onOpenConfigRequested = { [weak self] in
            self?.openConfigInDefaultEditor()
        }
        textView.onQuitRequested = { [weak self] in
            self?.saveIfNeeded(force: false)
            NSApp.terminate(nil)
        }

        scrollView.documentView = textView
        container.addSubview(scrollView)

        let pad = config.effectivePadding
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: container.topAnchor, constant: pad),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -pad),
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: pad),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -pad)
        ])
    }

    // MARK: - Menú principal mínimo (atajos ⌘Z, ⌘⇧Z, ⌘X, ⌘C, ⌘V, ⌘A, ⌘T, ⌘Q)

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // Menú de aplicación
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenu.addItem(NSMenuItem(title: L10n.string("menu.hide"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        let hideOthers = NSMenuItem(title: L10n.string("menu.hideOthers"), action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthers)
        appMenu.addItem(NSMenuItem(title: L10n.string("menu.showAll"), action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: ""))
        appMenu.addItem(.separator())
        let quitItem = NSMenuItem(title: L10n.string("menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenu.addItem(quitItem)
        appMenuItem.submenu = appMenu

        // Menú Edición
        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: L10n.string("menu.edit"))
        editMenu.addItem(NSMenuItem(title: L10n.string("menu.undo"), action: Selector(("undo:")), keyEquivalent: "z"))
        let redoItem = NSMenuItem(title: L10n.string("menu.redo"), action: Selector(("redo:")), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: L10n.string("menu.cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: L10n.string("menu.copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: L10n.string("menu.paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: L10n.string("menu.delete"), action: #selector(NSText.delete(_:)), keyEquivalent: ""))
        editMenu.addItem(NSMenuItem(title: L10n.string("menu.selectAll"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editMenuItem.submenu = editMenu

        // Menú Formato (⌘T para abrir NSFontPanel)
        let formatMenuItem = NSMenuItem()
        mainMenu.addItem(formatMenuItem)
        let formatMenu = NSMenu(title: L10n.string("menu.format"))
        let fontsItem = NSMenuItem(title: L10n.string("menu.fonts"), action: #selector(QuantumTextView.openFontPanel(_:)), keyEquivalent: "t")
        formatMenu.addItem(fontsItem)
        formatMenuItem.submenu = formatMenu

        NSApp.mainMenu = mainMenu
    }

    // MARK: - Persistencia de archivo único

    private func resolveOrPromptForFile() -> URL? {
        if let existingURL = resolveSavedFileURL(),
           FileManager.default.fileExists(atPath: existingURL.path),
           FileManager.default.isReadableFile(atPath: existingURL.path),
           FileManager.default.isWritableFile(atPath: existingURL.path) {
            return existingURL
        }

        return promptForNewFile()
    }

    private func resolveSavedFileURL() -> URL? {
        let defaults = UserDefaults.standard

        if let bookmarkData = defaults.data(forKey: DefaultsKey.fileBookmark) {
            var isStale = false
            if let url = try? URL(
                resolvingBookmarkData: bookmarkData,
                options: [.withSecurityScope, .withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                securityScopedActive = url.startAccessingSecurityScopedResource()
                if isStale {
                    saveFileReference(url)
                }
                return url
            }
            if let url = try? URL(
                resolvingBookmarkData: bookmarkData,
                options: [.withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                if isStale {
                    saveFileReference(url)
                }
                return url
            }
        }

        if let savedPath = defaults.string(forKey: DefaultsKey.filePath), !savedPath.isEmpty {
            return URL(fileURLWithPath: savedPath)
        }

        return nil
    }

    private func promptForNewFile() -> URL? {
        let panel = NSSavePanel()
        panel.title = L10n.string("savePanel.title")
        panel.message = L10n.string("savePanel.message")
        panel.prompt = L10n.string("savePanel.prompt")
        panel.nameFieldStringValue = L10n.string("savePanel.defaultName")
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false

        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else {
            return nil
        }

        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: Data(), attributes: nil)
        }

        saveFileReference(url)
        return url
    }

    private func saveFileReference(_ url: URL) {
        let defaults = UserDefaults.standard
        defaults.set(url.path, forKey: DefaultsKey.filePath)
        if let bookmark = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) {
            defaults.set(bookmark, forKey: DefaultsKey.fileBookmark)
        } else if let bookmark = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            defaults.set(bookmark, forKey: DefaultsKey.fileBookmark)
        }
    }

    private func resetLinkedFile() {
        saveIfNeeded(force: false)
        guard let newURL = promptForNewFile() else {
            // Si el usuario cancela, se conserva el archivo vinculado actual.
            return
        }
        releaseSecurityScopedAccess()
        linkedFileURL = newURL
        loadDocument(from: newURL)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(textView)
    }

    private func openConfigInDefaultEditor() {
        let configURL = QuantumConfig.defaultConfigURL
        if !FileManager.default.fileExists(atPath: configURL.path) {
            config.save()
        }
        if let textAppURL = NSWorkspace.shared.urlForApplication(toOpen: .plainText) {
            NSWorkspace.shared.open(
                [configURL],
                withApplicationAt: textAppURL,
                configuration: NSWorkspace.OpenConfiguration()
            )
        } else {
            NSWorkspace.shared.open(configURL)
        }
    }

    private func releaseSecurityScopedAccess() {
        if securityScopedActive, let url = linkedFileURL {
            url.stopAccessingSecurityScopedResource()
            securityScopedActive = false
        }
    }

    // MARK: - Carga y autoguardado atómico cada 5 segundos

    private func loadDocument(from url: URL) {
        let text: String
        if let loaded = try? String(contentsOf: url, encoding: .utf8) {
            text = loaded
        } else if let data = try? Data(contentsOf: url), let fallback = String(data: data, encoding: .utf8) {
            text = fallback
        } else {
            text = ""
        }

        isProgrammaticUpdate = true
        textView.string = text
        textView.applyUniformFont(config.resolvedFont())
        textView.undoManager?.removeAllActions()
        textView.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
        isProgrammaticUpdate = false
        hasUnsavedChanges = false
    }

    private func startAutosaveTimer() {
        autosaveTimer?.invalidate()
        let interval = config.effectiveAutosaveInterval
        autosaveTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.saveIfNeeded(force: false)
        }
        if let timer = autosaveTimer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func saveIfNeeded(force: Bool) {
        guard force || hasUnsavedChanges else { return }
        guard let url = linkedFileURL else { return }

        let content = textView.string
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            hasUnsavedChanges = false
        } catch {
            NSLog("quantum: error al guardar (%@): %@", url.path, error.localizedDescription)
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L10n.string("error.saveTitle")
            alert.informativeText = String(format: L10n.string("error.saveMessage"), url.path, error.localizedDescription)
            alert.runModal()
        }
    }
}

import AppKit

/// Vista raíz con máscara de esquinas continuas y borde de 1 px que sigue la misma curvatura.
/// Permite mover la ventana arrastrando desde el margen exterior de 10 pt.
final class RoundedContainerView: NSView {
    private let config: QuantumConfig

    init(config: QuantumConfig) {
        self.config = config
        super.init(frame: .zero)
        wantsLayer = true
        updateAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) no está soportado")
    }

    func updateAppearance() {
        guard let layer = layer else { return }
        layer.backgroundColor = config.colors.backgroundColor.cgColor
        layer.cornerRadius = config.effectiveCornerRadius
        layer.cornerCurve = .continuous
        layer.masksToBounds = true
        layer.borderWidth = 1.0
        layer.borderColor = config.colors.borderColor.cgColor
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance()
    }

    override func mouseDown(with event: NSEvent) {
        // Cualquier clic en el margen exterior (fuera de NSScrollView) permite arrastrar la ventana.
        window?.performDrag(with: event)
    }
}

/// Ventana única con estilo `.titled` + `.fullSizeContentView` y barra de título transparente/oculta.
/// Usar `.titled` permite que AppKit y WindowServer respeten de forma nativa tanto:
///   - `defaults write -g NSConvolutionOverride1 -float <radio>` (curvatura del sistema)
///   - `defaults write -g NSWindowShouldDragOnGesture -bool true` (Ctrl+⌘+arrastrar desde cualquier punto)
/// manteniendo una apariencia totalmente limpia sin barra de título ni botones semáforo visibles.
final class QuantumWindow: NSWindow {
    static let autosaveName = "QuantumMainWindow"

    init(config: QuantumConfig) {
        let defaultRect = NSRect(x: 0, y: 0, width: 640, height: 480)
        super.init(
            contentRect: defaultRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        title = "quantum"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        toolbar = nil

        // Ocultar los botones semáforo estándar sin perder el soporte nativo de NSThemeFrame.
        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true

        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovable = true
        isMovableByWindowBackground = false
        isReleasedWhenClosed = false
        minSize = NSSize(width: 240, height: 160)
        collectionBehavior = [.managed, .participatesInCycle, .fullScreenNone]

        let restored = setFrameAutosaveName(Self.autosaveName)
        if !restored || frame.width < minSize.width || frame.height < minSize.height {
            setContentSize(defaultRect.size)
            center()
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

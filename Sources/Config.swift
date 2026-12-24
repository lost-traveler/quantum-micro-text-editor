import AppKit
import Foundation

/// Colores hexadecimales extraídos de la captura de pantalla del usuario.
/// Todos se cargan y guardan en `~/Library/Application Support/quantum/config.json`.
struct QuantumColors: Codable {
    var background: String = "#000000"
    var foreground: String = "#ad795a"
    var cursor: String = "#ad795a"
    var selection: String = "#7495bd"
    var selectionAlpha: Double = 0.30
    var border: String = "#181818"
    var dimmed: String = "#81aa98"
    var code: String = "#7495bd"
    var codeBackground: String = "#000000"

    var backgroundColor: NSColor { NSColor(hex: background) ?? .black }
    var foregroundColor: NSColor { NSColor(hex: foreground) ?? .white }
    var cursorColor: NSColor { NSColor(hex: cursor) ?? foregroundColor }
    var selectionColor: NSColor {
        (NSColor(hex: selection) ?? .systemBlue).withAlphaComponent(CGFloat(max(0.05, min(1.0, selectionAlpha))))
    }
    var borderColor: NSColor { NSColor(hex: border) ?? .darkGray }
    var dimmedColor: NSColor { NSColor(hex: dimmed) ?? .gray }
    var codeColor: NSColor { NSColor(hex: code) ?? .systemBlue }
}

/// Configuración persistente única de quantum (`~/Library/Application Support/quantum/config.json`).
struct QuantumConfig: Codable {
    var colors: QuantumColors = QuantumColors()
    var padding: Double = 10.0
    /// `nil` usa automáticamente la curvatura estándar de la versión de macOS instalada.
    var cornerRadius: Double? = nil
    var autosaveInterval: Double = 5.0
    var fontName: String = "SFMono-Regular"
    var fontSize: Double = 14.0

    static let defaultConfigURL: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport
            .appendingPathComponent("quantum", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
    }()

    /// Radio de curvatura estándar de ventanas según la versión de macOS.
    /// Respeta la preferencia global `NSConvolutionOverride1` si el usuario la definió
    /// (por ejemplo: `defaults write -g NSConvolutionOverride1 -float 6`).
    static var systemCornerRadius: CGFloat {
        if let override = readGlobalCornerRadiusOverride() {
            return override
        }
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        if major >= 27 {
            return 20.0
        } else if major == 26 {
            return 16.0
        } else {
            return 10.0
        }
    }

    private static func readGlobalCornerRadiusOverride() -> CGFloat? {
        if let num = UserDefaults.standard.object(forKey: "NSConvolutionOverride1") as? NSNumber {
            let value = num.doubleValue
            if value > 0 {
                return CGFloat(value)
            }
        }
        if let globalDomain = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain),
           let num = globalDomain["NSConvolutionOverride1"] as? NSNumber {
            let value = num.doubleValue
            if value > 0 {
                return CGFloat(value)
            }
        }
        return nil
    }

    var effectiveCornerRadius: CGFloat {
        if let override = cornerRadius, override >= 0 {
            return CGFloat(override)
        }
        return Self.systemCornerRadius
    }

    var effectivePadding: CGFloat {
        CGFloat(max(0, padding))
    }

    var effectiveAutosaveInterval: TimeInterval {
        max(1.0, autosaveInterval)
    }

    func resolvedFont() -> NSFont {
        let size = CGFloat(max(6.0, min(256.0, fontSize)))
        if let font = NSFont(name: fontName, size: size) {
            return font
        }
        return NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    }

    static func load() -> QuantumConfig {
        let url = defaultConfigURL
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            do {
                let data = try Data(contentsOf: url)
                let decoder = JSONDecoder()
                return try decoder.decode(QuantumConfig.self, from: data)
            } catch {
                NSLog("quantum: no se pudo leer config.json (%@); usando valores por defecto.", error.localizedDescription)
            }
        }
        let defaults = QuantumConfig()
        defaults.save()
        return defaults
    }

    func save() {
        let url = Self.defaultConfigURL
        let dir = url.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(self)
            try data.write(to: url, options: .atomic)
        } catch {
            NSLog("quantum: no se pudo guardar config.json (%@).", error.localizedDescription)
        }
    }
}

extension NSColor {
    convenience init?(hex: String) {
        let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard trimmed.count == 6 || trimmed.count == 8,
              let value = UInt64(trimmed, radix: 16) else {
            return nil
        }
        if trimmed.count == 6 {
            let r = CGFloat((value & 0xFF0000) >> 16) / 255.0
            let g = CGFloat((value & 0x00FF00) >> 8) / 255.0
            let b = CGFloat(value & 0x0000FF) / 255.0
            self.init(srgbRed: r, green: g, blue: b, alpha: 1.0)
        } else {
            let r = CGFloat((value & 0xFF000000) >> 24) / 255.0
            let g = CGFloat((value & 0x00FF0000) >> 16) / 255.0
            let b = CGFloat((value & 0x0000FF00) >> 8) / 255.0
            let a = CGFloat(value & 0x000000FF) / 255.0
            self.init(srgbRed: r, green: g, blue: b, alpha: a)
        }
    }
}

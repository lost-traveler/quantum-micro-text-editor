import Foundation

/// Resuelve cadenas localizadas según el idioma del sistema (es / en).
enum L10n {
    private static let fallbackES: [String: String] = [
        "menu.undo": "Deshacer",
        "menu.redo": "Rehacer",
        "menu.cut": "Cortar",
        "menu.copy": "Copiar",
        "menu.paste": "Pegar",
        "menu.delete": "Eliminar",
        "menu.selectAll": "Seleccionar todo",
        "menu.fonts": "Tipografía…",
        "menu.resetFile": "Cambiar / restablecer archivo…",
        "menu.editConfig": "Editar config.json…",
        "menu.quit": "Cerrar aplicación",
        "menu.edit": "Edición",
        "menu.format": "Formato",
        "menu.hide": "Ocultar quantum",
        "menu.hideOthers": "Ocultar otros",
        "menu.showAll": "Mostrar todo",
        "savePanel.title": "Seleccionar archivo para quantum",
        "savePanel.message": "Elige dónde crear o abrir tu archivo de texto plano permanente.",
        "savePanel.prompt": "Usar archivo",
        "savePanel.defaultName": "quantum.txt",
        "error.saveTitle": "No se pudo guardar el archivo",
        "error.saveMessage": "quantum no pudo escribir en %@.\n%@"
    ]

    private static let fallbackEN: [String: String] = [
        "menu.undo": "Undo",
        "menu.redo": "Redo",
        "menu.cut": "Cut",
        "menu.copy": "Copy",
        "menu.paste": "Paste",
        "menu.delete": "Delete",
        "menu.selectAll": "Select All",
        "menu.fonts": "Fonts…",
        "menu.resetFile": "Reset Linked File…",
        "menu.editConfig": "Open config.json…",
        "menu.quit": "Quit quantum",
        "menu.edit": "Edit",
        "menu.format": "Format",
        "menu.hide": "Hide quantum",
        "menu.hideOthers": "Hide Others",
        "menu.showAll": "Show All",
        "savePanel.title": "Choose File for quantum",
        "savePanel.message": "Select where to create or open your permanent plain-text file.",
        "savePanel.prompt": "Use File",
        "savePanel.defaultName": "quantum.txt",
        "error.saveTitle": "Could Not Save File",
        "error.saveMessage": "quantum could not write to %@.\n%@"
    ]

    static func string(_ key: String) -> String {
        let localized = Bundle.main.localizedString(forKey: key, value: nil, table: "Localizable")
        if localized != key {
            return localized
        }
        let prefersSpanish = Locale.preferredLanguages.first?.lowercased().hasPrefix("es") == true
        return (prefersSpanish ? fallbackES[key] : fallbackEN[key]) ?? fallbackEN[key] ?? key
    }
}

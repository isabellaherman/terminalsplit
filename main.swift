// Terminal Layouts — ícone na barra de menus que organiza as janelas do iTerm2 / Terminal.
import Cocoa
import ServiceManagement
import Carbon.HIToolbox

let terminals: [(bundleID: String, name: String)] = [
    ("com.googlecode.iterm2", "iTerm2"),
    ("com.apple.Terminal", "Terminal"),
]

enum Layout: CaseIterable {
    case mainLeft, mainTop, columns, rows, grid, maximize

    var title: String {
        switch self {
        case .mainLeft: return "Principal à esquerda + resto à direita"
        case .mainTop:  return "Principal em cima + resto embaixo"
        case .columns:  return "Colunas lado a lado"
        case .rows:     return "Linhas empilhadas"
        case .grid:     return "Grade"
        case .maximize: return "Maximizar todas"
        }
    }
    var symbol: String {
        switch self {
        case .mainLeft: return "rectangle.lefthalf.inset.filled"
        case .mainTop:  return "rectangle.tophalf.inset.filled"
        case .columns:  return "rectangle.split.3x1"
        case .rows:     return "rectangle.split.1x2"
        case .grid:     return "square.grid.2x2"
        case .maximize: return "macwindow"
        }
    }
    var key: String {
        switch self {
        case .mainLeft: return "1"
        case .mainTop:  return "2"
        case .columns:  return "3"
        case .rows:     return "4"
        case .grid:     return "5"
        case .maximize: return "6"
        }
    }

    /// Divide `r` (coordenadas com origem no topo-esquerdo) em `n` retângulos.
    func frames(_ n: Int, in r: CGRect) -> [CGRect] {
        guard n > 0 else { return [] }
        if n == 1 || self == .maximize { return Array(repeating: r, count: n) }
        switch self {
        case .mainLeft:
            let half = r.width / 2
            let main = CGRect(x: r.minX, y: r.minY, width: half, height: r.height)
            let rest = CGRect(x: r.minX + half, y: r.minY, width: r.width - half, height: r.height)
            return [main] + Layout.rows.frames(n - 1, in: rest)
        case .mainTop:
            let half = r.height / 2
            let main = CGRect(x: r.minX, y: r.minY, width: r.width, height: half)
            let rest = CGRect(x: r.minX, y: r.minY + half, width: r.width, height: r.height - half)
            return [main] + Layout.columns.frames(n - 1, in: rest)
        case .columns:
            let w = r.width / CGFloat(n)
            return (0..<n).map { CGRect(x: r.minX + CGFloat($0) * w, y: r.minY, width: w, height: r.height) }
        case .rows:
            let h = r.height / CGFloat(n)
            return (0..<n).map { CGRect(x: r.minX, y: r.minY + CGFloat($0) * h, width: r.width, height: h) }
        case .grid:
            let cols = Int(ceil(sqrt(Double(n))))
            let rowCount = Int(ceil(Double(n) / Double(cols)))
            let h = r.height / CGFloat(rowCount)
            var out: [CGRect] = []
            for row in 0..<rowCount {
                let inRow = min(cols, n - row * cols)
                let line = CGRect(x: r.minX, y: r.minY + CGFloat(row) * h, width: r.width, height: h)
                out += Layout.columns.frames(inRow, in: line)
            }
            return out
        case .maximize:
            return []
        }
    }
}

@discardableResult
func runAppleScript(_ source: String) -> NSAppleEventDescriptor? {
    var err: NSDictionary?
    let result = NSAppleScript(source: source)?.executeAndReturnError(&err)
    if let err { NSLog("Terminal Layouts AppleScript error: \(err)") }
    return result
}

/// IDs das janelas visíveis (não minimizadas), da mais à frente para a mais atrás.
func windowIDs(of bundleID: String) -> [Int] {
    let script = """
    tell application id "\(bundleID)"
        set out to {}
        repeat with w in windows
            set ok to true
            try
                if miniaturized of w then set ok to false
            end try
            try
                if visible of w is false then set ok to false
            end try
            if ok then set end of out to id of w
        end repeat
        return out
    end tell
    """
    guard let list = runAppleScript(script), list.numberOfItems > 0 else { return [] }
    return (1...list.numberOfItems).compactMap { list.atIndex($0)?.int32Value }.map(Int.init)
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var gap: CGFloat = UserDefaults.standard.object(forKey: "gap") as? CGFloat ?? 6

    func applicationDidFinishLaunching(_ note: Notification) {
        // Começa perto do relógio (à direita) para não ficar escondido atrás do notch.
        UserDefaults.standard.register(defaults: ["NSStatusItem Preferred Position TerminalLayouts": 200])
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.autosaveName = "TerminalLayouts"
        let img = NSImage(systemSymbolName: "rectangle.split.2x2", accessibilityDescription: "Layouts do terminal")
        img?.isTemplate = true
        statusItem.button?.image = img
        // Na primeira vez, liga "Abrir ao ligar o Mac" (dá para desligar pelo menu).
        if !UserDefaults.standard.bool(forKey: "loginConfigured") {
            try? SMAppService.mainApp.register()
            UserDefaults.standard.set(true, forKey: "loginConfigured")
        }
        registerHotKeys()
        rebuildMenu()
    }

    func rebuildMenu() {
        let menu = NSMenu()
        let header = NSMenuItem(title: "Organizar janelas do terminal", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        for layout in Layout.allCases {
            let item = NSMenuItem(title: layout.title, action: #selector(apply(_:)), keyEquivalent: layout.key)
            item.keyEquivalentModifierMask = [.control, .option]
            item.representedObject = layout
            item.image = NSImage(systemSymbolName: layout.symbol, accessibilityDescription: nil)
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let rename = NSMenuItem(title: "Renomear tag do projeto…", action: #selector(renameTag), keyEquivalent: "t")
        rename.keyEquivalentModifierMask = [.control, .option]
        rename.target = self
        menu.addItem(rename)
        menu.addItem(.separator())

        let gapItem = NSMenuItem(title: "Espaço entre janelas", action: nil, keyEquivalent: "")
        let gapMenu = NSMenu()
        for g in [0, 6, 12] {
            let it = NSMenuItem(title: g == 0 ? "Nenhum" : "\(g) px", action: #selector(setGap(_:)), keyEquivalent: "")
            it.tag = g
            it.target = self
            it.state = Int(gap) == g ? .on : .off
            gapMenu.addItem(it)
        }
        gapItem.submenu = gapMenu
        menu.addItem(gapItem)

        let login = NSMenuItem(title: "Abrir ao ligar o Mac", action: #selector(toggleLogin(_:)), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Sair", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    // Tag do projeto: lê a sessão ativa do iTerm2, pergunta o nome e salva em ~/.terminal-tags.
    @objc func renameTag() {
        let iterm = "com.googlecode.iterm2"
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: iterm).isEmpty,
              let info = runAppleScript("""
                tell application id "\(iterm)" to tell current session of current window
                    return {variable named "user.tagroot", variable named "user.tag"}
                end tell
                """), info.numberOfItems == 2,
              let root = info.atIndex(1)?.stringValue, !root.isEmpty else {
            let a = NSAlert()
            a.messageText = "Nenhum terminal com tag encontrado"
            a.informativeText = "Abra uma janela nova do iTerm2 (ou dê Enter no terminal) e tente de novo."
            NSApp.activate(ignoringOtherApps: true); a.runModal(); return
        }
        let current = info.atIndex(2)?.stringValue ?? ""
        let folder = (root as NSString).lastPathComponent

        let alert = NSAlert()
        alert.messageText = "Tag do projeto"
        alert.informativeText = "\(root)\nDeixe vazio para voltar a \"\(folder)\"."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = current
        alert.accessoryView = field
        alert.addButton(withTitle: "Salvar")
        alert.addButton(withTitle: "Cancelar")
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\t", with: " ")
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".terminal-tags")
        var rows = ((try? String(contentsOf: file, encoding: .utf8)) ?? "")
            .split(separator: "\n").map(String.init)
            .filter { !$0.hasPrefix(root + "\t") }
        if !name.isEmpty && name != folder { rows.append(root + "\t" + name) }
        try? (rows.isEmpty ? "" : rows.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)

        // Atualiza na hora todas as sessões abertas desse projeto.
        let shown = (name.isEmpty ? folder : name)
            .replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let rootEsc = root.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        runAppleScript("""
            tell application id "\(iterm)"
                repeat with w in windows
                    repeat with t in tabs of w
                        repeat with s in sessions of t
                            try
                                tell s
                                    if (variable named "user.tagroot") is "\(rootEsc)" then set variable named "user.tag" to "\(shown)"
                                end tell
                            end try
                        end repeat
                    end repeat
                end repeat
            end tell
            """)
    }

    @objc func setGap(_ sender: NSMenuItem) {
        gap = CGFloat(sender.tag)
        UserDefaults.standard.set(gap, forKey: "gap")
        rebuildMenu()
    }

    @objc func toggleLogin(_ sender: NSMenuItem) {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("Terminal Layouts login item error: \(error)")
        }
        rebuildMenu()
    }

    @objc func apply(_ sender: NSMenuItem) {
        guard let layout = sender.representedObject as? Layout else { return }
        applyLayout(layout)
    }

    // Atalhos globais ⌃⌥1…6 (funcionam de qualquer app, sem permissão extra).
    var hotKeyRefs: [EventHotKeyRef?] = []
    func registerHotKeys() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let all = Layout.allCases
            if Int(hk.id) < all.count {
                DispatchQueue.main.async { delegate.applyLayout(all[Int(hk.id)]) }
            }
            return noErr
        }, 1, &spec, nil, nil)
        let codes = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6]
        for (i, code) in codes.enumerated() {
            var ref: EventHotKeyRef?
            RegisterEventHotKey(UInt32(code), UInt32(controlKey | optionKey),
                                EventHotKeyID(signature: OSType(0x544C4159), id: UInt32(i)),
                                GetApplicationEventTarget(), 0, &ref)
            hotKeyRefs.append(ref)
        }
    }

    func applyLayout(_ layout: Layout) {

        // Junta as janelas de todos os terminais abertos (sem abrir nenhum que esteja fechado).
        var windows: [(bundleID: String, id: Int)] = []
        for t in terminals where !NSRunningApplication.runningApplications(withBundleIdentifier: t.bundleID).isEmpty {
            windows += windowIDs(of: t.bundleID).map { (t.bundleID, $0) }
        }
        guard !windows.isEmpty else { NSSound.beep(); return }

        // Área útil da tela (sem barra de menus e Dock), convertida para origem no topo-esquerdo.
        guard let screen = NSScreen.main ?? NSScreen.screens.first,
              let primary = NSScreen.screens.first else { return }
        let vf = screen.visibleFrame
        let top = primary.frame.maxY - vf.maxY
        let area = CGRect(x: vf.minX, y: top, width: vf.width, height: vf.height)
            .insetBy(dx: gap / 2, dy: gap / 2)

        let frames = layout.frames(windows.count, in: area)
        var byApp: [String: [String]] = [:]
        for (w, f) in zip(windows, frames) {
            let r = f.insetBy(dx: gap / 2, dy: gap / 2)
            let b = "{\(Int(r.minX)), \(Int(r.minY)), \(Int(r.maxX)), \(Int(r.maxY))}"
            byApp[w.bundleID, default: []].append("try\nset bounds of window id \(w.id) to \(b)\nend try")
        }
        for (bundleID, lines) in byApp {
            runAppleScript("tell application id \"\(bundleID)\"\n\(lines.joined(separator: "\n"))\nend tell")
        }
        if let first = windows.first {
            runAppleScript("tell application id \"\(first.bundleID)\" to activate")
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

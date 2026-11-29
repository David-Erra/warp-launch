import AppKit
import Foundation
import SwiftUI
import Testing
@testable import WarpLaunchCore
@testable import WarpLaunchUI

// La disposició de l'editor amb cada bàner (1.0.6; docs/disseny.md, «Disposició», «Bàners»). Amb la 1.0.5, el bàner
// d'«Actualitza l'estat de Warp» feia les columnes de milers de punts d'alt, i la finestra de l'editor quedava en blanc
// (docs/fets-verificats.md). Aquí es dibuixa `VistaEditor` (dins de `PortaConsentiment`, com l'escena de l'app) en una finestra
// de debò, però fora de la pantalla, i es mesura el que s'hi veu: l'alçada de les `NSSplitView`, les files de les llistes que no
// tapa cap bàner i on són els botons dels bàners.
//
// És l'única prova que fa servir una finestra (`GuardaTests.lesProvesNoLlegeixenLEstatReal` i `laFinestraDeLaProvaNoEsVeu`): a
// -20000, -20000, que `constrainFrameRect` no deixa moure, sense ser mai la principal ni la clau, sense activar l'app i sense
// canviar-ne la política (amb `swift test`, cap: ni Dock ni menú). Dades fictícies i carpetes temporals: cap Warp ni Claude de debò.
// Amb `DISPOSICIO_IMATGES=<carpeta>`, hi desa una captura de cada pas (mai al repo).

private func uid(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
private func paneDe(_ n: Int) -> String { String(format: "%032d", n) }
private let iniciProva = "/Users/prova"
private let t0 = Date(timeIntervalSince1970: 1_793_750_400)
private let origenForaDeLaPantalla = NSPoint(x: -20000, y: -20000)

/// Una finestra que no es deixa portar dins de la pantalla, ni pot ser la principal ni la clau.
private final class FinestraForaDeLaPantalla: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// El que es veu a la finestra.
private struct Mesura: CustomStringConvertible {
    var etiqueta: String
    var finestra: CGSize
    var splits: [CGSize]
    /// Per llista (la barra lateral i la de pestanyes): les files senceres que no tapa res, i les que hi ha.
    var files: [(visibles: Int, total: Int)]
    /// Els controls dels bàners (els botons i el triangle de les notes) i la part de la columna de la llista que es veu, a la
    /// finestra.
    var controls: [CGRect]
    var columna: CGRect
    /// La part de dalt de la llista que tapen la barra d'eines i els bàners.
    var tapat: CGFloat

    var splitMesAlta: CGFloat { splits.map(\.height).max() ?? 0 }
    var controlsForaDeLaColumna: [CGRect] { controls.filter { !columna.insetBy(dx: -0.5, dy: -0.5).contains($0) } }

    var description: String {
        let s = splits.map { "\(Int($0.width))×\(Int($0.height))" }.joined(separator: ", ")
        let f = files.map { "\($0.visibles)/\($0.total)" }.joined(separator: ", ")
        let c = controls.map { "(\(Int($0.minX)),\(Int($0.minY)) \(Int($0.width))×\(Int($0.height)))" }.joined(separator: " ")
        return "[\(etiqueta)] finestra \(Int(finestra.width))×\(Int(finestra.height)) · NSSplitView \(s) · files \(f) · "
            + "tapat \(Int(tapat)) · columna \(Int(columna.minX))…\(Int(columna.maxX)) · controls \(c)"
    }
}

@MainActor
private final class Banc {
    let carpeta: URL
    let magatzem: MagatzemConfiguracio
    let editor: Editor
    let sessions: EstatSessions
    let consentiment: ConsentimentRestauracio
    let config: Configuracio
    let warp: EstatWarp
    var obertura: Obertura!
    var finestra: FinestraForaDeLaPantalla?

    /// Tres finestres de cinc pestanyes, totes lligades a un pane a `estat.json`. Amb `ambAvisosDeFormat`, al fitxer hi falta el
    /// bloc `claude` d'una pestanya: en carregar-lo surt el bàner del format.
    init(ambAvisosDeFormat: Bool = false) throws {
        carpeta = FileManager.default.temporaryDirectory.appending(path: "warp-launch-disposicio-\(UUID().uuidString)")
        magatzem = MagatzemConfiguracio(carpeta: carpeta, inici: iniciProva)
        var n = 0
        config = Configuracio(plantilla: .perOmissio, finestres: (0..<3).map { f in
            Finestra(id: uid(1000 + f), nom: "Finestra \(f + 1)", pestanyes: (0..<5).map { p in
                n += 1
                return Pestanya(id: uid(n), titol: "repo-\(f)-\(p)", carpeta: "/x/repo-\(f)-\(p)", claude: .perOmissio)
            })
        })
        try magatzem.desa(config, sobre: nil)
        if ambAvisosDeFormat {
            let json = try String(contentsOf: magatzem.fitxer, encoding: .utf8)
            let clau = try #require(json.range(of: #""claude""#))
            try json.replacingCharacters(in: clau, with: #""claud""#).write(to: magatzem.fitxer, atomically: true, encoding: .utf8)
        }
        var vincles: [UUID: VincleEstat] = [:]
        for pestanya in config.finestres.flatMap(\.pestanyes) {
            vincles[pestanya.id] = VincleEstat(pane: paneDe(Self.numero(pestanya.id)), origen: .importacio, vista: t0)
        }
        try MagatzemEstat(carpeta: carpeta).desa(EstatApp(pestanyes: vincles))
        editor = Editor(magatzem: magatzem, retardDesat: nil, carpetaExisteix: { _ in true })
        editor.carrega()
        sessions = EstatSessions(magatzem: MagatzemEstat(carpeta: carpeta), rellotge: { t0 })
        sessions.carrega()
        consentiment = ConsentimentRestauracio(magatzem: nil, creaEntornRefresc: nil)
        warp = EstatWarp(lector: { throw WarpLaunchCore.ErrorLectura.macOSNoDeixaLlegir })
        let carpeta = self.carpeta
        obertura = Obertura(editor: editor, sessions: sessions, consentiment: consentiment, entorn: Obertura.Entorn(
            llegeix: { .failure(EstatWarp.ErrorLectura(description: "sense Warp")) }, obre: { _ in }, engegaWarp: {},
            fitxers: FitxersLaunchWarp(carpeta: carpeta.appending(path: "warp")),
            transcripcions: LectorTranscripcions(carpeta: carpeta.appending(path: "projects")),
            confianca: LectorConfianca(ruta: carpeta.appending(path: "claude.json")),
            versioWarp: { nil }, inici: iniciProva))
        editor.obertura = obertura
    }

    deinit {
        try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: magatzem.fitxer.path)
        try? FileManager.default.removeItem(at: carpeta)
    }

    static func numero(_ id: UUID) -> Int { Int(id.uuidString.suffix(12))! }

    /// Warp, igual que la configuració: obert, la foto fresca, un terminal per pane. Amb `canvis`, sense una pestanya i, a cada
    /// finestra, amb una pestanya nova dividida en dos panes amb Claude (cada una, una nota).
    func lectura(canvis: Bool = false) -> LecturaWarp {
        var terminals: [TerminalViu] = []
        var l = LecturaWarp(finestres: config.finestres.enumerated().map { f, finestra in
            var pestanyes: [PestanyaLlegida] = finestra.pestanyes.enumerated().compactMap { p, pestanya in
                let n = Self.numero(pestanya.id)
                guard !canvis || n != 2 else { return nil }
                terminals.append(TerminalViu(pid: Int32(5000 + n), carpeta: pestanya.carpeta, pane: paneDe(n)))
                return PestanyaLlegida(posicio: p, titol: pestanya.titol, color: nil, panes: [
                    PaneLlegit(uuid: paneDe(n), carpeta: pestanya.carpeta, origenCarpeta: .pane, carpetaExisteix: true),
                ])
            }
            if canvis {
                let carpeta = "/x/nova-\(f)"
                let panes = [900 + 2 * f, 901 + 2 * f].map { n in
                    terminals.append(TerminalViu(pid: Int32(5000 + n), carpeta: carpeta, pane: paneDe(n), claude: true))
                    return PaneLlegit(uuid: paneDe(n), carpeta: carpeta, origenCarpeta: .pane, carpetaExisteix: true,
                                      claude: SessioClaude(pid: Int32(6000 + n), sessionId: "s-\(n)", carpeta: carpeta, iniciada: t0,
                                                           ordre: ["claude"], opcions: OpcionsClaude(), paneUUID: paneDe(n),
                                                           dinsDeWarp: true))
                }
                pestanyes.append(PestanyaLlegida(posicio: pestanyes.count, titol: nil, color: nil, panes: panes))
            }
            return FinestraLlegida(numero: f + 1, pestanyaActiva: 0, pestanyes: pestanyes)
        }, sessionsSensePestanya: [], avisos: [])
        l.warpObert = true
        l.warpDesaFinestres = true
        l.terminals = terminals
        return l
    }

    /// L'editor en una finestra fora de la pantalla, amb la mida mínima del contingut, com l'escena `Window` de l'app.
    func obre(amplada: CGFloat, alcada: CGFloat = 560) {
        _ = NSApplication.shared
        let marc = NSRect(origin: origenForaDeLaPantalla, size: CGSize(width: amplada, height: alcada))
        let finestra = FinestraForaDeLaPantalla(contentRect: marc,
                                                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                                backing: .buffered, defer: false)
        finestra.isReleasedWhenClosed = false
        let editor = self.editor, warp = self.warp
        let arrel = PortaConsentiment(consentiment: consentiment, carpetaDeProva: nil, surt: {}) {
            VistaEditor(editor: editor, warp: warp, inici: iniciProva)
        }
        let controlador = NSHostingController(rootView: arrel)
        controlador.sceneBridgingOptions = [.toolbars, .title]
        controlador.sizingOptions = [.minSize]
        finestra.contentViewController = controlador
        finestra.setFrame(marc, display: false)
        finestra.orderFrontRegardless()
        self.finestra = finestra
        estabilitza()
    }

    func tanca() {
        finestra?.orderOut(nil)
        finestra?.close()
        finestra = nil
    }

    /// Fa girar el bucle d'execució fins que la disposició no canvia (tres voltes seguides iguals), com a molt 2 s.
    func estabilitza() {
        let fi = Date().addingTimeInterval(2)
        var anterior = ""
        var iguals = 0
        while Date() < fi, iguals < 3 {
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02))
            finestra?.contentView?.layoutSubtreeIfNeeded()
            finestra?.displayIfNeeded()
            let ara = signatura()
            iguals = ara == anterior ? iguals + 1 : 0
            anterior = ara
        }
    }

    private func signatura() -> String {
        guard let vista = finestra?.contentView else { return "" }
        var parts: [String] = []
        recorre(vista) { v in
            if v is NSSplitView || v is NSScrollView || Self.esControl(v) { parts.append("\(v.convert(v.bounds, to: nil))") }
            if let s = v as? NSScrollView { parts.append("\(s.contentInsets.top)") }
        }
        return parts.joined(separator: ";")
    }

    private func recorre(_ v: NSView, _ f: (NSView) -> Void) {
        f(v)
        for s in v.subviews { recorre(s, f) }
    }

    /// Un control que es pot enfocar (un botó, el triangle de les notes): SwiftUI hi posa una vista per a l'anell del focus.
    private static func esControl(_ v: NSView) -> Bool { String(describing: type(of: v)).contains("FocusRing") }

    func mesura(_ etiqueta: String) -> Mesura {
        let finestra = self.finestra!
        let vista = finestra.contentView!
        let visible = finestra.contentLayoutRect
        var splits: [CGSize] = []
        var llistes: [NSScrollView] = []
        recorre(vista) { v in
            if let s = v as? NSSplitView { splits.append(s.frame.size) }
            if let s = v as? NSScrollView, s.documentView is NSTableView { llistes.append(s) }
        }
        var files: [(visibles: Int, total: Int)] = []
        for s in llistes {
            guard let taula = s.documentView as? NSTableView else { continue }
            let marc = s.convert(s.bounds, to: nil)
            let lliure = NSRect(x: marc.minX + s.contentInsets.left, y: marc.minY + s.contentInsets.bottom,
                                width: marc.width - s.contentInsets.left - s.contentInsets.right,
                                height: marc.height - s.contentInsets.top - s.contentInsets.bottom).intersection(visible)
            let zona = taula.convert(lliure, from: nil)
            let senceres = (0..<taula.numberOfRows).filter { r in
                let fila = taula.rect(ofRow: r)
                return fila.height > 0 && fila.minY >= zona.minY - 0.5 && fila.maxY <= zona.maxY + 0.5
            }
            files.append((lliure.isEmpty ? 0 : senceres.count, taula.numberOfRows))
        }
        // La llista de pestanyes s'estén per sota de la barra lateral: és la que té marge a l'esquerra.
        var columna = CGRect.zero
        var tapat: CGFloat = 0
        var controls: [CGRect] = []
        if let llista = llistes.first(where: { $0.contentInsets.left > 0 }) {
            let marc = llista.convert(llista.bounds, to: nil)
            columna = NSRect(x: marc.minX + llista.contentInsets.left, y: visible.minY,
                             width: marc.width - llista.contentInsets.left - llista.contentInsets.right, height: visible.height)
            tapat = llista.contentInsets.top
            // Els controls de la columna de la llista que no són de la llista ni del text d'un bàner (que es desplaça): els botons
            // dels bàners.
            // La vista de SwiftUI de la columna: la de dins de l'element de la `NSSplitView`.
            if let columnaSwiftUI = ancestre(de: llista, que: { $0.superview?.superview is NSSplitView }) {
                recorre(columnaSwiftUI) { v in
                    if Self.esControl(v), ancestre(de: v, que: { $0 is NSScrollView }) == nil {
                        controls.append(v.convert(v.bounds, to: nil))
                    }
                }
            }
        }
        let m = Mesura(etiqueta: etiqueta, finestra: finestra.frame.size, splits: splits, files: files, controls: controls,
                       columna: columna, tapat: tapat)
        print(m)
        desaImatge(etiqueta)
        return m
    }

    private func ancestre(de v: NSView, que condicio: (NSView) -> Bool) -> NSView? {
        var actual = v.superview
        while let a = actual {
            if condicio(a) { return a }
            actual = a.superview
        }
        return nil
    }

    private func desaImatge(_ nom: String) {
        guard let carpeta = ProcessInfo.processInfo.environment["DISPOSICIO_IMATGES"], let vista = finestra?.contentView,
              let rep = vista.bitmapImageRepForCachingDisplay(in: vista.bounds) else { return }
        vista.cacheDisplay(in: vista.bounds, to: rep)
        let fitxer = nom.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: " ", with: "_")
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(filePath: carpeta).appending(path: "\(fitxer).png"))
    }

    // MARK: - Els bàners

    /// La llengua on el text del permís (el més llarg dels bàners, amb la línia de la decisió 4) fa més amplada.
    nonisolated static let llenguaDelPermisMesLlarg: String = {
        let lletra = [NSAttributedString.Key.font: NSFont.systemFont(ofSize: NSFont.systemFontSize)]
        func amplada(_ llengua: String) -> CGFloat { (textDelPermis(llengua) as NSString).size(withAttributes: lletra).width }
        return Idioma.disponibles.max { amplada($0) < amplada($1) } ?? Idioma.original
    }()

    private nonisolated static func textDelPermis(_ llengua: String) -> String {
        Idioma.$deProva.withValue(llengua) {
            let error = EstatWarp.ErrorLectura(WarpLaunchCore.ErrorLectura.macOSNoDeixaLlegir)
            return Idioma.frases(t("No s'ha pogut llegir Warp (\(error.description)): la configuració no s'ha canviat."),
                                 WarpLaunchCore.ErrorLectura.siElPermisJaHiEsActivat)
        }
    }

    func posaElPermis() {
        Idioma.$deProva.withValue(Self.llenguaDelPermisMesLlarg) {
            editor.lecturaWarpHaFallat(EstatWarp.ErrorLectura(WarpLaunchCore.ErrorLectura.macOSNoDeixaLlegir))
        }
    }

    /// Un resultat d'obrir llarg, fet de textos de l'app, en la mateixa llengua.
    func posaUnaObertura() {
        obertura.resultat = Idioma.$deProva.withValue(Self.llenguaDelPermisMesLlarg) {
            Obertura.Resultat(correcte: false, text: Idioma.frases(Obertura.textWarpTancat(restaura: false, arrencaAmbFitxer: true),
                                                                   Obertura.textFeinesEnSegonPla, Obertura.warpRestaurara))
        }
    }

    /// Un desat que falla: el fitxer, en només lectura.
    func faFallarElDesat() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: magatzem.fitxer.path)
        editor.reanomenaFinestra(uid(1000), a: "Finestra reanomenada")
        #expect(!editor.desaSiCal())
        #expect(editor.errorDesat != nil)
    }

    func desaBe() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: magatzem.fitxer.path)
        #expect(editor.desaSiCal())
        #expect(editor.errorDesat == nil)
    }
}

/// El que s'ha de veure sempre: cap `NSSplitView` més alta que la finestra, files a les dues llistes, i els botons dels bàners
/// (`botons`, els textos), sencers i dins de la columna.
@MainActor
private func comprova(_ m: Mesura, botons: [String], sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(m.splitMesAlta <= m.finestra.height + 0.5, "una NSSplitView més alta que la finestra: \(m)", sourceLocation: sourceLocation)
    #expect(m.files.count == 2, "no s'han trobat les dues llistes: \(m)", sourceLocation: sourceLocation)
    #expect(m.files.allSatisfy { $0.visibles > 0 }, "una llista sense cap fila a la vista: \(m)", sourceLocation: sourceLocation)
    #expect(m.controlsForaDeLaColumna.isEmpty, "un botó d'un bàner no es veu sencer: \(m)", sourceLocation: sourceLocation)
    // Cap botó escurçat: per cada text, un botó com a mínim tan ample com el text amb les vores d'un botó (`Mides.boto`); si és
    // petit (`controlSize(.small)`, a la columna més estreta), amb la lletra petita i les seves vores.
    #expect(m.controls.count == botons.count, "s'esperaven \(botons.count) botons: \(m)", sourceLocation: sourceLocation)
    var lliures = m.controls
    for text in botons.sorted(by: { AmpladesTests.amplada($0, .cos) > AmpladesTests.amplada($1, .cos) }) {
        let cal = { (control: CGRect) -> CGFloat in
            control.height < Mides.alcadaBoto ? AmpladesTests.amplada(text, .subtitol) + Mides.botoPetit
                : AmpladesTests.amplada(text, .cos) + Mides.boto
        }
        let candidats = lliures.enumerated().filter { $0.element.width >= cal($0.element) - 1 }
        guard let triat = candidats.min(by: { $0.element.width < $1.element.width }) else {
            Issue.record("«\(text)», escurçat: \(m)", sourceLocation: sourceLocation)
            continue
        }
        lliures.remove(at: triat.offset)
    }
}

private extension Mides {
    /// Un botó normal fa 24 pt d'alt (el marc de l'anell del focus); un de petit (`controlSize(.small)`), 20.
    static let alcadaBoto: CGFloat = 23
    /// Les vores d'un botó petit, amb la lletra de 11 pt: «Torna-ho a provar» (93,7 pt) fa un botó de 114 (29/11/2026).
    static let botoPetit: CGFloat = 20
}

@MainActor
@Suite(.serialized) struct DisposicioEditorTests {
    /// Cada bàner, sol, a 680 pt (la finestra més estreta) i a 900 (la de sèrie), amb l'inspector obert i tancat.
    @Test(arguments: [(CGFloat(680), true), (680, false), (900, true), (900, false)])
    func capBanerNoBuidaLEditor(amplada: CGFloat, inspector: Bool) throws {
        let b = try Banc(ambAvisosDeFormat: true)
        b.editor.mostraInspector = inspector
        b.obre(amplada: amplada)
        defer { b.tanca() }
        let nom = "\(Int(amplada)) \(inspector ? "amb" : "sense") inspector"

        #expect(!b.editor.avisosFormat.isEmpty)
        let dacord = t("D'acord")
        comprova(b.mesura("\(nom): avisos del format"), botons: [t("Mostra-les"), dacord])
        b.editor.descartaAvisosFormat()
        b.estabilitza()
        comprova(b.mesura("\(nom): sense bàner"), botons: [])

        b.posaElPermis()
        b.estabilitza()
        comprova(b.mesura("\(nom): permís (\(Banc.llenguaDelPermisMesLlarg))"), botons: [dacord])

        b.editor.posaAlDiaAmbWarp(b.lectura(), sessions: b.sessions, ambRefresc: false)
        b.estabilitza()
        comprova(b.mesura("\(nom): configuració de prova"), botons: [dacord])

        b.editor.posaAlDiaAmbWarp(b.lectura(), sessions: b.sessions, ambRefresc: true)
        b.estabilitza()
        #expect(b.editor.resultatWarp?.text == "La configuració ja és igual que Warp.")
        comprova(b.mesura("\(nom): «ja és igual»"), botons: [dacord])

        b.editor.posaAlDiaAmbWarp(b.lectura(canvis: true), sessions: b.sessions, ambRefresc: true)
        b.estabilitza()
        #expect(b.editor.resultatWarp?.correcte == true && b.editor.resultatWarp?.notes.count == 3,
                "\(String(describing: b.editor.resultatWarp))")
        comprova(b.mesura("\(nom): posada al dia amb canvis i notes"), botons: [dacord])
        b.editor.descartaResultatWarp()

        b.posaUnaObertura()
        b.estabilitza()
        comprova(b.mesura("\(nom): obertura"), botons: [dacord])
        b.obertura.descartaResultat()

        try b.faFallarElDesat()
        b.estabilitza()
        comprova(b.mesura("\(nom): error de desat"), botons: [t("Torna-ho a provar")])
        try b.desaBe()
        b.estabilitza()
        comprova(b.mesura("\(nom): desat"), botons: [])
    }

    /// Els quatre bàners alhora, amb la finestra al mínim d'alçada (412 pt): entre tots no passen de la seva part de la columna, i
    /// la llista conserva files. A 680 pt sense l'inspector, a 900 amb l'inspector (la columna més estreta on el text dels quatre
    /// encara va al costat dels botons) i a 680 amb l'inspector (la finestra al mínim: els botons, a sota del text).
    @Test(arguments: [(CGFloat(680), false), (900, true), (680, true)])
    func elsQuatreBanersAlhoraAmbLaFinestraBaixa(amplada: CGFloat, inspector: Bool) throws {
        let b = try Banc(ambAvisosDeFormat: true)
        b.editor.mostraInspector = inspector
        b.obre(amplada: amplada, alcada: 412)
        defer { b.tanca() }
        b.posaUnaObertura()
        b.posaElPermis()
        try b.faFallarElDesat()
        b.estabilitza()
        let dacord = t("D'acord")
        comprova(b.mesura("\(Int(amplada))×412 \(inspector ? "amb" : "sense") inspector: els quatre bàners"),
                 botons: [dacord, dacord, t("Torna-ho a provar"), t("Mostra-les"), dacord])
        try b.desaBe()
    }
}

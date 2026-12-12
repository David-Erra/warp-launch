import AppKit
import Foundation
import SwiftUI
import Testing
@testable import WarpLaunchCore
@testable import WarpLaunchUI

// La disposició de l'editor amb cada bàner (1.0.6; docs/disseny.md, «Disposició», «Bàners»). Amb la 1.0.5, el bàner
// d'«Actualitza l'estat de Warp» feia les columnes de milers de punts d'alt, i la finestra de l'editor quedava en blanc
// (docs/fets-verificats.md). Aquí es dibuixa `VistaEditor` (dins de `PortaConsentiment`, com l'escena de l'app) en una finestra
// de debò, però fora de la pantalla, i es mesura el que s'hi veu: la mida de les `NSSplitView`, les files de les llistes que no
// tapa cap bàner, i de cada bàner, l'alçada, el text i els botons.
//
// És l'única prova que fa servir una finestra (`GuardaTests.lesProvesNoLlegeixenLEstatReal` i `laFinestraDeLaProvaNoEsVeu`): a
// -20000, -20000, que `constrainFrameRect` no deixa moure, sense posar-la mai a la pantalla (per dibuixar-la i mesurar-la, no
// cal), sense ser mai la principal ni la clau, sense activar l'app i sense canviar-ne la política (amb `swift test`, cap: ni Dock
// ni menú). Dades fictícies i carpetes temporals: cap Warp ni Claude de debò.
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

/// Un bàner, a la finestra: el seu text (el `ScrollView`) i els seus botons.
private struct BanerMesurat {
    var text: CGRect
    var botons: [CGRect]

    /// Els botons, al costat del text (si no, a sota).
    var botonsAlCostat: Bool { botons.contains { $0.minY < text.maxY - 0.5 && $0.maxY > text.minY + 0.5 } }
    /// L'alçada dels botons, junts.
    var alcadaBotons: CGFloat { (botons.map(\.maxY).max() ?? 0) - (botons.map(\.minY).min() ?? 0) }
    /// L'alçada del bàner: el text i els botons, i les vores.
    var alcada: CGFloat {
        let tot = botons.reduce(text) { $0.union($1) }
        return tot.height + 2 * AlcadaBaners.vora
    }
    /// El mínim (`AlcadaBaners`): una línia de text, els botons i les vores. Sense botons (el de progrés, 1.0.7), la línia i les
    /// vores.
    var minim: CGFloat {
        if botons.isEmpty { return 2 * AlcadaBaners.vora + AlcadaBaners.textMinim }
        return 2 * AlcadaBaners.vora + (botonsAlCostat ? max(AlcadaBaners.textMinim, alcadaBotons)
            : AlcadaBaners.textMinim + AlcadaBaners.separacioBotons + alcadaBotons)
    }
}

/// El que es veu a la finestra.
private struct Mesura: CustomStringConvertible {
    var etiqueta: String
    var finestra: CGSize
    var splits: [CGSize]
    /// Les amplades dels elements de cada `NSSplitView`.
    var elements: [[CGFloat]]
    /// Per llista (la barra lateral i la de pestanyes): les files senceres que no tapa res, i les que hi ha.
    var files: [(visibles: Int, total: Int)]
    /// Els controls dels bàners (els botons i el triangle de les notes) i la part de la columna de la llista que es veu, a la
    /// finestra.
    var controls: [CGRect]
    var columna: CGRect
    /// La part de dalt de la llista que tapen la barra d'eines i els bàners, i la de la barra d'eines sola.
    var tapat: CGFloat
    var barraDEines: CGFloat
    /// Els bàners, de dalt a baix.
    var baners: [BanerMesurat]

    var splitMesAlta: CGFloat { splits.map(\.height).max() ?? 0 }
    var splitMesAmple: CGFloat { splits.map(\.width).max() ?? 0 }
    var controlsForaDeLaColumna: [CGRect] { controls.filter { !columna.insetBy(dx: -0.5, dy: -0.5).contains($0) } }

    var description: String {
        let s = zip(splits, elements).map { "\(Int($0.width))×\(Int($0.height)) [\($1.map { "\(Int($0))" }.joined(separator: "|"))]" }
            .joined(separator: ", ")
        let f = files.map { "\($0.visibles)/\($0.total)" }.joined(separator: ", ")
        let c = controls.map { "(\(Int($0.minX)),\(Int($0.minY)) \(Int($0.width))×\(Int($0.height)))" }.joined(separator: " ")
        let b = baners.map { "\(Int($0.alcada)) (text \(Int($0.text.minX))…\(Int($0.text.maxX))×\(Int($0.text.height))"
            + "\($0.botons.isEmpty ? ", sense botons" : $0.botonsAlCostat ? "" : ", botons a sota"))" }.joined(separator: " ")
        return "[\(etiqueta)] finestra \(Int(finestra.width))×\(Int(finestra.height)) · NSSplitView \(s) · files \(f) · "
            + "tapat \(Int(tapat)) · columna \(Int(columna.minX))…\(Int(columna.maxX))×\(Int(columna.height)) · controls \(c) · "
            + "bàners \(b)"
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
    /// «Actualitza l'estat de Warp» a mig fer (1.0.7, `comencaLActualitzacio`): les portes on espera el refresc (a la volta 1,
    /// abans que es demani el gest, i a la 3, quan ja es demana: 1.0.8, `RefrescWarp.demanaGest`), i la feina.
    private var actualitzacio: (abansDelGest: Porta, ambElGest: Porta, feina: Task<Void, Never>)?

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
            codex: LectorCodex(sessions: carpeta.appending(path: "codex-sessions")),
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
        self.finestra = finestra
        estabilitza()
    }

    func tanca() {
        // Si la prova s'ha aturat amb l'actualització a mig fer, que acabi.
        if let actualitzacio {
            Task {
                await actualitzacio.abansDelGest.obre()
                await actualitzacio.ambElGest.obre()
            }
        }
        finestra?.orderOut(nil)
        finestra?.close()
        finestra = nil
    }

    /// Fa girar el bucle d'execució fins que la disposició no canvia (tres voltes seguides iguals), com a molt 2 s. Si no s'ha
    /// estabilitzat, ho diu: el que es mesuraria seria una disposició a mitges.
    func estabilitza(sourceLocation: SourceLocation = #_sourceLocation) {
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
        if iguals < 3 {
            Issue.record("la disposició no s'ha estabilitzat en 2 s (\(iguals) voltes iguals)", sourceLocation: sourceLocation)
        }
    }

    /// Mou el separador de la barra lateral fins a `posicio`, com si s'arrossegués: amb els límits d'AppKit (`setPosition`). No
    /// s'ha arrossegat de debò.
    func mouLaBarraLateral(a posicio: CGFloat) throws {
        let vista = try #require(finestra?.contentView)
        var splits: [NSSplitView] = []
        var barra: NSScrollView?
        recorre(vista) { v in
            if let s = v as? NSSplitView { splits.append(s) }
            if let s = v as? NSScrollView, s.documentView is NSTableView, s.contentInsets.left == 0 { barra = s }
        }
        let llista = try #require(barra)
        // La `NSSplitView` de la barra lateral: la que la té al primer element, i no tota la finestra.
        let candidats = splits.filter { s in
            guard let primer = s.arrangedSubviews.first else { return false }
            return llista.isDescendant(of: primer) && primer.frame.width < s.frame.width / 2
        }
        try #require(candidats.count == 1, "\(splits.map { $0.arrangedSubviews.map(\.frame.width) })")
        candidats[0].setPosition(posicio, ofDividerAt: 0)
        estabilitza()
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
        var elements: [[CGFloat]] = []
        var llistes: [NSScrollView] = []
        recorre(vista) { v in
            if let s = v as? NSSplitView {
                splits.append(s.frame.size)
                elements.append(s.arrangedSubviews.map(\.frame.width))
            }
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
        var textos: [CGRect] = []
        if let llista = llistes.first(where: { $0.contentInsets.left > 0 }) {
            let marc = llista.convert(llista.bounds, to: nil)
            columna = NSRect(x: marc.minX + llista.contentInsets.left, y: visible.minY,
                             width: marc.width - llista.contentInsets.left - llista.contentInsets.right, height: visible.height)
            tapat = llista.contentInsets.top
            // Els controls de la columna de la llista que no són de la llista ni del text d'un bàner (que es desplaça): els botons
            // dels bàners. I el text de cada bàner: els `ScrollView` que no són la llista.
            // La vista de SwiftUI de la columna: la de dins de l'element de la `NSSplitView`.
            if let columnaSwiftUI = ancestre(de: llista, que: { $0.superview?.superview is NSSplitView }) {
                recorre(columnaSwiftUI) { v in
                    if Self.esControl(v), ancestre(de: v, que: { $0 is NSScrollView }) == nil {
                        controls.append(v.convert(v.bounds, to: nil))
                    }
                    if let s = v as? NSScrollView, !(s.documentView is NSTableView) {
                        textos.append(s.convert(s.bounds, to: nil))
                    }
                }
            }
        }
        // Cada botó, al bàner del text de més avall que comença per sobre del botó (o al seu costat, centrat: com a molt 4 pt per
        // sota): el text del següent comença dues vores per sota dels botons.
        var baners = textos.sorted { $0.maxY > $1.maxY }.map { BanerMesurat(text: $0, botons: []) }
        for control in controls {
            if let i = baners.lastIndex(where: { $0.text.maxY >= control.maxY - AlcadaBaners.vora }) {
                baners[i].botons.append(control)
            }
        }
        let m = Mesura(etiqueta: etiqueta, finestra: finestra.frame.size, splits: splits, elements: elements, files: files,
                       controls: controls, columna: columna, tapat: tapat, barraDEines: vista.bounds.height - visible.maxY,
                       baners: baners)
        print(m)
        desaImatge(etiqueta)
        return m
    }

    /// Sense la llista (revisió de la 1.0.7): el text de cada bàner (els `ScrollView` que no són una llista), a la finestra. També
    /// en desa la captura, com `mesura`.
    func textosDeBaner(_ etiqueta: String) -> [CGRect] {
        guard let vista = finestra?.contentView else { return [] }
        var textos: [CGRect] = []
        recorre(vista) { v in
            if let s = v as? NSScrollView, !(s.documentView is NSTableView) { textos.append(s.convert(s.bounds, to: nil)) }
        }
        print("[\(etiqueta)] bàners \(textos)")
        desaImatge(etiqueta)
        return textos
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

    /// «Actualitza l'estat de Warp» comença (1.0.7): l'editor treballa (`Editor.ambActualitzacioWarp`, el mateix que fa l'ordre)
    /// fins a `acabaLActualitzacio`, sense resultat. La tasca és del fil principal, i no corre mentre la prova en fa girar el
    /// bucle d'execució (la cua principal no torna a entrar): la prova l'espera amb `await`.
    ///
    /// 1.0.8: la feina és la lectura amb les finestres, amb un refresc de prova (`refrescAturat`: Warp obert, la foto igual que
    /// la configuració), aturat mentre espera que Warp desi. Amb `demanantElGest` (el cas pitjor: el bàner amb les dues línies),
    /// a la volta 3, quan el refresc ja demana el gest; sense, a la volta 1, quan encara no (només «Llegint Warp…»), fins a
    /// `demanaElGest`.
    func comencaLActualitzacio(demanantElGest: Bool = true, sourceLocation: SourceLocation = #_sourceLocation) async {
        let abans = Porta(), amb = Porta(), editor = self.editor, warp = self.warp
        warp.refresc = refrescAturat(lectura(), a: [1: abans, RefrescWarp.voltesAbansDelGest + 1: amb])
        actualitzacio = (abans, amb, Task { await editor.ambActualitzacioWarp { await warp.llegeixAmbFinestres() } })
        #expect(await esperaQue { await abans.hiHaQuiEspera }, "el refresc no ha començat a esperar", sourceLocation: sourceLocation)
        #expect(editor.actualitzantWarp && !warp.demanaGest, "a la volta 1 encara no es demana el gest", sourceLocation: sourceLocation)
        if demanantElGest {
            await demanaElGest(sourceLocation: sourceLocation)
        } else {
            estabilitza(sourceLocation: sourceLocation)
        }
    }

    /// El refresc passa de la volta 2: ja demana el gest, i s'atura a la 3.
    func demanaElGest(sourceLocation: SourceLocation = #_sourceLocation) async {
        guard let actualitzacio else { return }
        await actualitzacio.abansDelGest.obre()
        #expect(await esperaQue { await actualitzacio.ambElGest.hiHaQuiEspera }, "el refresc no ha arribat a la volta 3",
                sourceLocation: sourceLocation)
        #expect(editor.actualitzantWarp && warp.demanaGest, "a la volta 3 ja es demana el gest", sourceLocation: sourceLocation)
        estabilitza(sourceLocation: sourceLocation)
    }

    /// I acaba.
    func acabaLActualitzacio(sourceLocation: SourceLocation = #_sourceLocation) async {
        guard let actualitzacio else { return }
        self.actualitzacio = nil
        await actualitzacio.abansDelGest.obre()
        await actualitzacio.ambElGest.obre()
        await actualitzacio.feina.value
        #expect(!editor.actualitzantWarp && !warp.demanaGest, sourceLocation: sourceLocation)
        estabilitza(sourceLocation: sourceLocation)
    }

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

/// El que s'ha de veure sempre: cap `NSSplitView` més gran que la finestra, files a les dues llistes, els `baners` bàners, cada
/// un com a molt la seva part de la columna o el seu mínim (`AlcadaBaners`), el text amb tota l'amplada que li deixen, i els
/// botons dels bàners (`botons`, els textos), sencers i dins de la columna. `senseBotons`: quants bàners no en tenen (el de
/// progrés, 1.0.7).
@MainActor
private func comprova(_ m: Mesura, botons: [String], baners: Int, senseBotons: Int = 0,
                      sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(m.splitMesAlta <= m.finestra.height + 0.5, "una NSSplitView més alta que la finestra: \(m)", sourceLocation: sourceLocation)
    #expect(m.splitMesAmple <= m.finestra.width + 0.5, "una NSSplitView més ampla que la finestra: \(m)", sourceLocation: sourceLocation)
    #expect(m.files.count == 2, "no s'han trobat les dues llistes: \(m)", sourceLocation: sourceLocation)
    #expect(m.baners.count == baners, "s'esperaven \(baners) bàners: \(m)", sourceLocation: sourceLocation)
    #expect(m.baners.map(\.botons.count).reduce(0, +) == m.controls.count, "un botó fora de tot bàner: \(m)",
            sourceLocation: sourceLocation)
    // Els bàners que s'han trobat fan tot el que tapen, sota la barra d'eines: no se n'ha perdut cap tros.
    let alcadaBaners = m.baners.map(\.alcada).reduce(0, +)
    #expect(abs(alcadaBaners - (m.tapat - m.barraDEines)) <= CGFloat(max(1, m.baners.count)), "els bàners no fan el que tapen: \(m)",
            sourceLocation: sourceLocation)
    let part = AlcadaBaners.partDeLaColumna * m.columna.height / CGFloat(max(1, m.baners.count))
    for (i, baner) in m.baners.enumerated() {
        #expect(baner.text.height <= AlcadaBaners.textMaxim + 0.5, "el text del bàner \(i + 1), massa alt: \(m)",
                sourceLocation: sourceLocation)
        #expect(baner.alcada <= max(part, baner.minim) + 1,
                "el bàner \(i + 1) passa de la seva part (\(Int(part)) pt) i del seu mínim (\(Int(baner.minim))): \(m)",
                sourceLocation: sourceLocation)
        // El text, de la vora fins als botons (al costat) o fins a l'altra vora (a sota, o sense botons); els botons, a la dreta.
        let marge: CGFloat = baner.botons.isEmpty || baner.botonsAlCostat ? 12 : 8
        let finalText = baner.botonsAlCostat ? (baner.botons.map(\.minX).min() ?? m.columna.maxX) - 8 : m.columna.maxX - marge
        #expect(baner.text.minX <= m.columna.minX + marge + 1 && baner.text.maxX >= finalText - 1,
                "el text del bàner \(i + 1) no fa tota l'amplada: \(m)", sourceLocation: sourceLocation)
        if !baner.botons.isEmpty {
            #expect((baner.botons.map(\.maxX).max() ?? 0) >= m.columna.maxX - marge - 1,
                    "els botons del bàner \(i + 1), no a la dreta: \(m)", sourceLocation: sourceLocation)
        }
    }
    #expect(m.baners.filter(\.botons.isEmpty).count == senseBotons, "s'esperaven \(senseBotons) bàners sense botons: \(m)",
            sourceLocation: sourceLocation)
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
    func capBanerNoBuidaLEditor(amplada: CGFloat, inspector: Bool) async throws {
        let b = try Banc(ambAvisosDeFormat: true)
        b.editor.mostraInspector = inspector
        b.obre(amplada: amplada)
        defer { b.tanca() }
        let nom = "\(Int(amplada)) \(inspector ? "amb" : "sense") inspector"

        #expect(!b.editor.avisosFormat.isEmpty)
        let dacord = t("D'acord")
        comprova(b.mesura("\(nom): avisos del format"), botons: [t("Mostra-les"), dacord], baners: 1)
        b.editor.descartaAvisosFormat()
        b.estabilitza()
        comprova(b.mesura("\(nom): sense bàner"), botons: [], baners: 0)

        b.posaElPermis()
        b.estabilitza()
        comprova(b.mesura("\(nom): permís (\(Banc.llenguaDelPermisMesLlarg))"), botons: [dacord], baners: 1)

        b.editor.posaAlDiaAmbWarp(b.lectura(), sessions: b.sessions, ambRefresc: false)
        b.estabilitza()
        comprova(b.mesura("\(nom): configuració de prova"), botons: [dacord], baners: 1)

        b.editor.posaAlDiaAmbWarp(b.lectura(), sessions: b.sessions, ambRefresc: true)
        b.estabilitza()
        #expect(b.editor.resultatWarp?.text == "La configuració ja és igual que Warp.")
        comprova(b.mesura("\(nom): «ja és igual»"), botons: [dacord], baners: 1)

        b.editor.posaAlDiaAmbWarp(b.lectura(canvis: true), sessions: b.sessions, ambRefresc: true)
        b.estabilitza()
        #expect(b.editor.resultatWarp?.correcte == true && b.editor.resultatWarp?.notes.count == 3,
                "\(String(describing: b.editor.resultatWarp))")
        comprova(b.mesura("\(nom): posada al dia amb canvis i notes"), botons: [dacord], baners: 1)

        // 1.0.7: «Actualitza l'estat de Warp» torna a començar. El bàner de progrés, al lloc del resultat d'abans, sense botons; i
        // en acabar (aquí, sense resultat), cap.
        // 1.0.8: els primers 2 s (Warp encara no ha notat l'ajust), només «Llegint Warp…»: menys alt que amb les dues línies.
        await b.comencaLActualitzacio(demanantElGest: false)
        #expect(b.editor.actualitzantWarp && b.editor.resultatWarp == nil)
        let abansDelGest = b.mesura("\(nom): llegint Warp, abans del gest")
        comprova(abansDelGest, botons: [], baners: 1, senseBotons: 1)
        // Després, també el gest: el cas pitjor.
        await b.demanaElGest()
        let llegint = b.mesura("\(nom): llegint Warp")
        comprova(llegint, botons: [], baners: 1, senseBotons: 1)
        // Les dues línies, senceres: no es desplacen. Aquí, en català (els textos de la vista surten en la llengua de les proves);
        // en les 10 llengües, `AmpladesTests.elBanerDeProgresNoEsDesplacaEnCapLlengua`.
        #expect(llegint.baners.first.map { $0.text.height >= 2 * AlcadaBaners.textMinim && $0.text.height < AlcadaBaners.textMaxim } == true,
                "\(llegint)")
        // La línia del gest és el que hi ha de més: sense ella, el text fa menys que amb ella (una línia menys, com a mínim).
        if let sense = abansDelGest.baners.first?.text.height, let amb = llegint.baners.first?.text.height {
            #expect(sense >= AlcadaBaners.textMinim && amb - sense >= AlcadaBaners.textMinim - 0.5,
                    "abans del gest \(sense) pt, amb el gest \(amb) pt")
        }
        await b.acabaLActualitzacio()
        comprova(b.mesura("\(nom): llegit"), botons: [], baners: 0)

        b.posaUnaObertura()
        b.estabilitza()
        comprova(b.mesura("\(nom): obertura"), botons: [dacord], baners: 1)
        b.obertura.descartaResultat()

        try b.faFallarElDesat()
        b.estabilitza()
        comprova(b.mesura("\(nom): error de desat"), botons: [t("Torna-ho a provar")], baners: 1)
        try b.desaBe()
        b.estabilitza()
        comprova(b.mesura("\(nom): desat"), botons: [], baners: 0)
    }

    /// Els quatre bàners alhora, amb la finestra al mínim d'alçada (412 pt): cada un, com a molt la seva part de la columna o el
    /// seu mínim (`comprova`), i la llista conserva files. A 680 pt sense l'inspector, a 900 amb l'inspector (la columna més
    /// estreta on el text dels quatre encara va al costat dels botons) i a 680 amb l'inspector (la finestra al mínim: els botons, a
    /// sota del text; cada bàner fa el seu mínim i junts en fan 274 pt de 360, el 76 %).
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
                 botons: [dacord, dacord, t("Torna-ho a provar"), t("Mostra-les"), dacord], baners: 4)
        try b.desaBe()
    }

    /// 1.0.7: el bàner de progrés d'«Actualitza l'estat de Warp» amb els altres tres (obrir, el desat i el format), amb la finestra
    /// baixa, com a `elsQuatreBanersAlhoraAmbLaFinestraBaixa`: el de progrés, al lloc del de la posada al dia (el del permís, que
    /// desapareix en començar).
    @Test(arguments: [(CGFloat(680), false), (900, true), (680, true)])
    func elBanerDeProgresAmbElsAltres(amplada: CGFloat, inspector: Bool) async throws {
        let b = try Banc(ambAvisosDeFormat: true)
        b.editor.mostraInspector = inspector
        b.obre(amplada: amplada, alcada: 412)
        defer { b.tanca() }
        b.posaUnaObertura()
        b.posaElPermis()
        try b.faFallarElDesat()
        await b.comencaLActualitzacio()
        #expect(b.editor.resultatWarp == nil)
        let dacord = t("D'acord")
        comprova(b.mesura("\(Int(amplada))×412 \(inspector ? "amb" : "sense") inspector: el de progrés i tres més"),
                 botons: [dacord, t("Torna-ho a provar"), t("Mostra-les"), dacord], baners: 4, senseBotons: 1)
        await b.acabaLActualitzacio()
        comprova(b.mesura("\(Int(amplada))×412 \(inspector ? "amb" : "sense") inspector: els tres d'abans"),
                 botons: [dacord, t("Torna-ho a provar"), t("Mostra-les"), dacord], baners: 3)
        try b.desaBe()
    }

    /// Revisió de la 1.0.7: sense la llista (sense configuració, el primer ús, o amb el fitxer que no es pot llegir), «Actualitza
    /// l'estat de Warp» del menú Arxiu també treballa uns segons: el bàner de progrés va a dalt de tot, amb tota l'amplada i les
    /// dues línies senceres, i en acabar desapareix. Abans, l'editor no ensenyava res.
    @Test(arguments: [false, true])
    func elBanerDeProgresSenseLlista(ambError: Bool) async throws {
        let b = try Banc()
        if ambError {
            try Data("{".utf8).write(to: b.magatzem.fitxer)
        } else {
            try FileManager.default.removeItem(at: b.magatzem.fitxer)
        }
        b.editor.carrega()
        if ambError {
            guard case .error = b.editor.estat else { Issue.record("\(b.editor.estat)"); return }
        } else {
            #expect(b.editor.estat == .senseConfiguracio)
        }
        b.obre(amplada: 680)
        defer { b.tanca() }
        let nom = ambError ? "amb un error" : "sense configuració"
        #expect(b.textosDeBaner(nom).isEmpty)

        // 1.0.8: abans que el refresc demani el gest, una sola línia («Llegint Warp…»), a dalt de tot.
        await b.comencaLActualitzacio(demanantElGest: false)
        let abansDelGest = b.textosDeBaner("\(nom): llegint Warp, abans del gest")
        try #require(abansDelGest.count == 1, "\(abansDelGest)")
        #expect(abansDelGest[0].height >= AlcadaBaners.textMinim && abansDelGest[0].height < 2 * AlcadaBaners.textMinim,
                "\(abansDelGest)")
        // I quan el demana, les dues: el cas pitjor.
        await b.demanaElGest()
        let textos = b.textosDeBaner("\(nom): llegint Warp")
        try #require(textos.count == 1, "\(textos)")
        let text = textos[0], visible = try #require(b.finestra?.contentLayoutRect)
        // A dalt de tot, amb la vora; d'una vora a l'altra; les dues línies, senceres.
        #expect(abs(text.maxY - (visible.maxY - AlcadaBaners.vora)) <= 1, "\(text) a \(visible)")
        #expect(abs(text.minX - AlcadaBaners.voraLateral) <= 1 && abs(text.maxX - (visible.maxX - AlcadaBaners.voraLateral)) <= 1,
                "\(text) a \(visible)")
        #expect(text.height >= 2 * AlcadaBaners.textMinim && text.height < AlcadaBaners.textMaxim, "\(text)")

        await b.acabaLActualitzacio()
        #expect(b.textosDeBaner("\(nom): llegit").isEmpty)
    }

    /// La barra lateral, eixamplada al màxim (320 pt) a la finestra més estreta: amb l'inspector obert, no s'hi pot eixamplar i la
    /// llista no es fa més estreta que `VistaEditor.llistaMinima` (sense el mínim, s'eixamplava i la llista feia 40 pt); sense
    /// l'inspector, s'hi eixampla, i en obrir-lo la finestra es fa més ampla (1.000 pt) i la llista conserva l'amplada. Els botons
    /// dels bàners, sencers. El separador es mou com si s'arrossegués (`setPosition`, amb els límits d'AppKit), no amb el ratolí.
    @Test(arguments: [true, false])
    func laBarraLateralNoEstrenyLaLlistaPerSotaDelMinim(inspectorObert: Bool) throws {
        let b = try Banc(ambAvisosDeFormat: true)
        b.editor.mostraInspector = inspectorObert
        b.obre(amplada: VistaEditor.ampladaMinima)
        defer { b.tanca() }
        b.posaElPermis()
        try b.faFallarElDesat()
        b.estabilitza()
        let dacord = t("D'acord")
        let botons = [dacord, t("Torna-ho a provar"), t("Mostra-les"), dacord]
        try b.mouLaBarraLateral(a: VistaEditor.barraLateralMaxima)
        let m = b.mesura("680 \(inspectorObert ? "amb" : "sense") inspector: la barra lateral, a 320")
        comprova(m, botons: botons, baners: 3)
        if inspectorObert {
            #expect(m.columna.width >= VistaEditor.llistaMinima - 0.5, "\(m)")
        } else {
            #expect(m.columna.minX >= VistaEditor.barraLateralMaxima - 0.5, "la barra lateral no s'ha eixamplat: \(m)")
            // Sense animació: a la finestra de la prova, les animacions d'AppKit no avancen (l'inspector es quedava a 0 pt).
            var transaccio = Transaction()
            transaccio.disablesAnimations = true
            withTransaction(transaccio) { b.editor.mostraInspector = true }
            b.estabilitza()
            let despres = b.mesura("680: la barra lateral a 320, i després l'inspector")
            #expect(despres.finestra.width - despres.columna.maxX >= VistaEditor.inspectorMinim - 0.5, "l'inspector no s'ha obert: \(despres)")
            #expect(despres.columna.width >= VistaEditor.llistaMinima - 0.5, "\(despres)")
            comprova(despres, botons: botons, baners: 3)
        }
        try b.desaBe()
    }

    /// 1.1.6: l'inspector d'una pestanya de Codex («Obre-hi» i el bloc de Codex), d'una de terminal i de tres triades (una de
    /// Codex, una de Claude i una de terminal: «Valors diversos»), a 680 pt (l'inspector al mínim) i a 900. L'editor no queda en
    /// blanc (com el defecte de la 1.0.6): cap `NSSplitView` més gran que la finestra, files a les dues llistes, l'inspector
    /// obert i la llista amb el seu mínim.
    @Test(arguments: [CGFloat(680), 900])
    func lInspectorDeCodexNoBuidaLEditor(amplada: CGFloat) throws {
        let b = try Banc()
        b.editor.mostraInspector = true
        b.editor.finestraSeleccionada = uid(1000)
        b.editor.posaAgent([uid(1)], .codex)
        b.editor.posaAgent([uid(3)], nil)
        b.editor.pestanyesSeleccionades = [uid(1)]
        b.obre(amplada: amplada)
        defer { b.tanca() }
        for (nom, triades) in [("Codex", [1]), ("terminal", [3]), ("tres agents", [1, 2, 3])] {
            b.editor.pestanyesSeleccionades = Set(triades.map(uid))
            b.estabilitza()
            let m = b.mesura("\(Int(amplada)) amb l'inspector: \(nom)")
            comprova(m, botons: [], baners: 0)
            #expect(m.finestra.width - m.columna.maxX >= VistaEditor.inspectorMinim - 0.5, "l'inspector no es veu: \(m)")
            #expect(m.columna.width >= VistaEditor.llistaMinima - 0.5, "\(m)")
        }
        #expect(b.editor.triaAgent == .diversos)
    }
}

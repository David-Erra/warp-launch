import Foundation
import Testing
@testable import WarpLaunchCore
@testable import WarpLaunchUI

// «Actualitza l'estat de Warp» posa al dia la configuració (1.0.5, decisió 3: «s'apliquen sols»): l'editor, el Desfés, la
// còpia, `estat.json` i el text. Lectures inventades i carpetes temporals: cap Warp ni Claude de debò.

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
private let t0 = Date(timeIntervalSince1970: 1_793_750_400)
private let inici = "/Users/prova"
private func pane(_ lletra: Character) -> String { String(repeating: lletra, count: 32) }

/// «W»: A i B, totes dues lligades al seu pane; i «Tancada», sense finestra a Warp.
private let configuracio = Configuracio(plantilla: .perOmissio, finestres: [
    Finestra(id: id(100), nom: "W", pestanyes: [
        Pestanya(id: id(1), titol: "A", carpeta: "/x/a", claude: .habituals),
        Pestanya(id: id(2), titol: "B", carpeta: "/x/b", claude: .habituals),
    ]),
    Finestra(id: id(200), nom: "Tancada", pestanyes: [Pestanya(id: id(3), titol: "C", carpeta: "/x/c", claude: .habituals)]),
])

private let lligams = EstatApp(pestanyes: [id(1): VincleEstat(pane: pane("a"), origen: .importacio, vista: t0),
                                           id(2): VincleEstat(pane: pane("b"), origen: .importacio, vista: t0)])

/// Warp obert i la foto fresca: un terminal viu per pane.
private func lectura(_ pestanyes: [(titol: String?, carpeta: String, pane: String)]) -> LecturaWarp {
    var l = LecturaWarp(finestres: [FinestraLlegida(numero: 1, pestanyaActiva: 0, pestanyes: pestanyes.enumerated().map { n, p in
        PestanyaLlegida(posicio: n, titol: p.titol, color: nil, panes: [
            PaneLlegit(uuid: p.pane, carpeta: p.carpeta, origenCarpeta: .pane, carpetaExisteix: true),
        ])
    })], sessionsSensePestanya: [], avisos: [])
    l.warpObert = true
    l.warpDesaFinestres = true
    l.terminals = pestanyes.enumerated().map { n, p in TerminalViu(pid: Int32(500 + n), carpeta: p.carpeta, pane: p.pane) }
    return l
}

/// A Warp, A i una de nova; B s'ha tancat.
private let ambUnaNova = lectura([("A", "/x/a", pane("a")), (nil, "/x/nova", pane("n"))])
/// Com la configuració.
private let igual = lectura([("A", "/x/a", pane("a")), ("B", "/x/b", pane("b"))])

/// Els id nous: 900, 901…
private final class Ids: @unchecked Sendable {
    var seguent = 900
    func nou() -> UUID {
        defer { seguent += 1 }
        return id(seguent)
    }
}

@MainActor
private final class Banc {
    let carpeta: URL
    let magatzem: MagatzemConfiguracio
    let editor: Editor
    let sessions: EstatSessions
    let ids = Ids()
    /// La configuració tal com l'ha llegida l'editor (amb el generador del fitxer).
    let original: Configuracio

    /// - Parameter estatEnBrut: el contingut d'`estat.json`, en lloc d'`estat` (per exemple, d'una versió més nova).
    init(estat: EstatApp = lligams, estatEnBrut: Data? = nil, configuracio: Configuracio = configuracio) throws {
        carpeta = FileManager.default.temporaryDirectory.appending(path: "warp-launch-posada-\(UUID().uuidString)")
        magatzem = MagatzemConfiguracio(carpeta: carpeta, inici: inici)
        try magatzem.desa(configuracio, sobre: nil)
        if let estatEnBrut {
            try estatEnBrut.write(to: MagatzemEstat(carpeta: carpeta).fitxer)
        } else {
            try MagatzemEstat(carpeta: carpeta).desa(estat)
        }
        editor = Editor(magatzem: magatzem, retardDesat: nil, carpetaExisteix: { _ in true }, nouId: ids.nou)
        editor.carrega()
        original = editor.configuracio
        sessions = EstatSessions(magatzem: MagatzemEstat(carpeta: carpeta), rellotge: { t0 })
        sessions.carrega()
    }

    deinit { try? FileManager.default.removeItem(at: carpeta) }

    /// L'obertura de l'app, que porta l'editor i `estat.json` a «Actualitza l'estat de Warp». Una sola, i l'editor la sap.
    private(set) lazy var obertura: Obertura = {
        let obertura = Obertura(editor: editor, sessions: sessions,
                                consentiment: ConsentimentRestauracio(magatzem: nil, creaEntornRefresc: nil),
                                entorn: Obertura.Entorn(
                                    llegeix: { .success(igual) }, obre: { _ in }, engegaWarp: {},
                                    fitxers: FitxersLaunchWarp(carpeta: carpeta.appending(path: "warp")),
                                    transcripcions: LectorTranscripcions(carpeta: carpeta.appending(path: "projects")),
                                    codex: LectorCodex(sessions: carpeta.appending(path: "codex-sessions")),
                                    confianca: LectorConfianca(ruta: carpeta.appending(path: "claude.json")),
                                    versioWarp: { nil }, inici: inici))
        editor.obertura = obertura
        return obertura
    }()

    var estatAlDisc: EstatApp { (try? MagatzemEstat(carpeta: carpeta).carrega()) ?? EstatApp() }
    var copies: [String] { ((try? FileManager.default.contentsOfDirectory(atPath: magatzem.copies.path)) ?? []).sorted() }
    var titols: [[String]] { editor.configuracio.finestres.map { $0.pestanyes.map(\.titol) } }
}

@MainActor
@Suite struct PosadaAlDiaTests {
    /// Decisió 3: s'aplica sola, en un pas de Desfés amb el seu nom, amb còpia abans de desar, i el bàner diu què ha canviat. Les
    /// noves queden lligades a `estat.json`; el nom de la finestra i la finestra tancada, igual. ⌘Z ho torna.
    @Test func sApliquenSolsAmbDesfesICopia() throws {
        let b = try Banc()
        b.editor.posaAlDiaAmbWarp(ambUnaNova, sessions: b.sessions, ambRefresc: true)
        #expect(b.titols == [["A", "nova"], ["C"]])
        #expect(b.editor.configuracio.finestres.map(\.nom) == ["W", "Tancada"])
        #expect(b.editor.undoManager.canUndo && b.editor.undoManager.undoActionName == "Actualitza des de Warp")
        #expect(b.editor.resultatWarp == Editor.ResultatWarp(
            correcte: true, text: "Configuració posada al dia amb Warp: «W» (1 pestanya nova i 1 pestanya tancada).",
            curt: "Configuració posada al dia amb Warp: 1 finestra canviada."))
        #expect(b.estatAlDisc.pestanyes[id(900)] == VincleEstat(pane: pane("n"), origen: .importacio, vista: t0))

        #expect(b.editor.desaSiCal())
        #expect(b.copies.count == 1 && b.copies[0].hasSuffix("-importacio.json"), "\(b.copies)")
        #expect(try b.magatzem.carrega()?.configuracio.finestres[0].pestanyes.map(\.titol) == ["A", "nova"])

        // ⌘Z ho torna, i el bàner, que ja no diria la veritat, se'n va.
        b.editor.undoManager.undo()
        #expect(b.editor.configuracio == b.original)
        #expect(b.editor.resultatWarp == nil)
    }

    /// El bàner se'n va amb «D'acord», i també si la configuració es torna a carregar (un canvi fet fora, per exemple): ja no
    /// seria la que diu. Un altre pas de Desfés no el treu.
    @Test func elBanerSeNVa() throws {
        let b = try Banc()
        b.editor.posaAlDiaAmbWarp(ambUnaNova, sessions: b.sessions, ambRefresc: true)
        b.editor.reanomenaFinestra(id(200), a: "Canviada")
        b.editor.undoManager.undo()
        #expect(b.editor.resultatWarp != nil)
        b.editor.descartaResultatWarp()
        #expect(b.editor.resultatWarp == nil)
        b.editor.posaAlDiaAmbWarp(ambUnaNova, sessions: b.sessions, ambRefresc: true)
        #expect(b.editor.resultatWarp != nil)
        b.editor.carrega()
        #expect(b.editor.resultatWarp == nil)
    }

    /// Les notes de les pestanyes noves (com al full d'importar) surten al bàner: una pestanya dividida en dos panes amb Claude
    /// en perd un, i ho ha de dir.
    @Test func lesNotesSurtenAlBaner() throws {
        let b = try Banc()
        var l = igual
        let segon = PaneLlegit(uuid: pane("t"), carpeta: "/x/nova", origenCarpeta: .pane, carpetaExisteix: true,
                               claude: SessioClaude(pid: 7, sessionId: "s-t", carpeta: "/x/nova", iniciada: t0, ordre: ["claude"],
                                                    opcions: OpcionsClaude(), paneUUID: pane("t"), dinsDeWarp: true))
        var primer = segon
        primer.uuid = pane("n")
        primer.claude?.sessionId = "s-n"
        primer.claude?.paneUUID = pane("n")
        l.finestres[0].pestanyes.append(PestanyaLlegida(posicio: 2, titol: nil, color: nil, panes: [primer, segon]))
        l.terminals += [TerminalViu(pid: 600, carpeta: "/x/nova", pane: pane("n"), claude: true),
                        TerminalViu(pid: 601, carpeta: "/x/nova", pane: pane("t"), claude: true)]
        b.editor.posaAlDiaAmbWarp(l, sessions: b.sessions, ambRefresc: true)
        #expect(b.titols == [["A", "B", "nova"], ["C"]])
        let notes = try #require(b.editor.resultatWarp?.notes)
        #expect(notes.count == 1 && notes[0].hasPrefix("W › nova: pestanya dividida en 2 panes; només s'importa el principal, i es perd 1 "), "\(notes)")
    }

    /// Revisió de la 1.1.10 i la 1.1.11: «Actualitza l'estat de Warp» passa a Claude una pestanya de Codex amb «Continua la
    /// conversa» desactivat. L'editor en recorda les opcions de Codex, com quan el canvi el fa l'usuari: si després la torna a
    /// Codex amb «Obre-hi», les recupera; i si la torna a Codex la posada al dia, també.
    @Test func lesOpcionsDeCodexEsRecordenTambeAmbLaPosadaAlDia() throws {
        let deCodex = Pestanya(id: id(1), titol: "A", carpeta: "/x/a", claude: .nomesTerminal, codex: CodexPestanya(continua: false))
        let ambCodex = Configuracio(plantilla: .perOmissio, finestres: [Finestra(id: id(100), nom: "W", pestanyes: [deCodex])])
        let estat = EstatApp(pestanyes: [id(1): VincleEstat(pane: pane("a"), origen: .importacio, vista: t0)])
        func ambAgent(claude: Bool) -> LecturaWarp {
            var l = lectura([("A", "/x/a", pane("a"))])
            if claude {
                l.finestres[0].pestanyes[0].panes[0].claude = SessioClaude(
                    pid: 7, sessionId: "s-a", carpeta: "/x/a", iniciada: t0, ordre: ["claude"], opcions: OpcionsClaude(),
                    paneUUID: pane("a"), dinsDeWarp: true)
                l.terminals[0].claude = true
            } else {
                let sessio = SessioCodex(pid: 8, sessionId: "019b0000-0000-7000-8000-00000000000a", carpeta: "/x/a", iniciada: t0,
                                         ordre: ["codex"], paneUUID: pane("a"), dinsDeWarp: true)
                l.finestres[0].pestanyes[0].panes[0].codex = sessio
                l.finestres[0].pestanyes[0].panes[0].carpetaCodexExisteix = true
                l.sessionsCodex = [sessio]
                l.terminals[0].codex = true
                l.terminals[0].pidCodex = 8
            }
            return l
        }

        // A Claude i, amb «Obre-hi», de tornada a Codex.
        let b = try Banc(estat: estat, configuracio: ambCodex)
        b.editor.posaAlDiaAmbWarp(ambAgent(claude: true), sessions: b.sessions, ambRefresc: true)
        #expect(b.editor.configuracio.finestres[0].pestanyes[0].agent == .claude, "\(String(describing: b.editor.resultatWarp))")
        #expect(b.editor.codexRecordats[id(1)] == CodexPestanya(continua: false))
        b.editor.posaAgent([id(1)], .codex)
        #expect(b.editor.configuracio.finestres[0].pestanyes[0].codex == CodexPestanya(continua: false))

        // A Claude i, amb una altra posada al dia, de tornada a Codex.
        let b2 = try Banc(estat: estat, configuracio: ambCodex)
        b2.editor.posaAlDiaAmbWarp(ambAgent(claude: true), sessions: b2.sessions, ambRefresc: true)
        b2.editor.posaAlDiaAmbWarp(ambAgent(claude: false), sessions: b2.sessions, ambRefresc: true)
        #expect(b2.editor.configuracio.finestres[0].pestanyes[0].codex == CodexPestanya(continua: false),
                "\(String(describing: b2.editor.resultatWarp))")
    }

    /// Si no ha canviat res, ni Desfés ni còpia ni cap escriptura; el bàner ho diu.
    @Test func senseCanvisNiDesfesNiCopia() throws {
        let b = try Banc()
        b.editor.posaAlDiaAmbWarp(igual, sessions: b.sessions, ambRefresc: true)
        #expect(b.editor.configuracio == b.original)
        #expect(!b.editor.undoManager.canUndo && !b.editor.canvisSenseDesar)
        #expect(b.editor.resultatWarp == Editor.ResultatWarp(correcte: true, text: "La configuració ja és igual que Warp."))
        #expect(b.editor.desaSiCal())
        #expect(b.copies.isEmpty && b.editor.escriptures == 0)
    }

    /// Sense lligams, es lliguen les que es reconeixen pel títol i la carpeta: el que abans feia «Lliga amb Warp…».
    @Test func lliguenLesQueReconeix() throws {
        let b = try Banc(estat: EstatApp())
        b.editor.posaAlDiaAmbWarp(igual, sessions: b.sessions, ambRefresc: true)
        #expect(b.editor.configuracio == b.original && !b.editor.undoManager.canUndo)
        #expect(b.estatAlDisc.pestanyes.mapValues(\.pane) == [id(1): pane("a"), id(2): pane("b")])
    }

    /// Amb una carpeta de prova no hi ha refresc (D19), amb Warp tancat la foto és l'última que va desar, i amb la foto antiga
    /// no se sap què hi ha obert: no es toca res, i es diu per què.
    @Test func quanNoEsTocaRes() throws {
        var tancat = ambUnaNova
        tancat.warpObert = false
        var vella = ambUnaNova
        vella.avisFoto = vella.avisFinestresAntigues
        var senseFinestres = ambUnaNova
        senseFinestres.finestres = []
        senseFinestres.warpDesaFinestres = false
        // 1.0.8: la foto no quadra (un terminal de més) i Warp no ha desat res en tot el refresc.
        var noHaDesat = ambUnaNova
        noHaDesat.terminals.append(TerminalViu(pid: 600))
        noHaDesat.fotoSenseCanvis = true
        noHaDesat.avisFoto = noHaDesat.avisFinestresAntigues
        // Warp sí que ha desat, i encara sobra un terminal (revisió de la 1.0.8): la foto desada no quadra, i cal esperar.
        var haDesat = noHaDesat
        haDesat.fotoSenseCanvis = false
        haDesat.avisFoto = haDesat.avisFinestresAntigues
        // I l'app no ha pogut demanar el desat: mana això, encara que la foto tampoc no quadri.
        var senseRefrescar = noHaDesat
        senseRefrescar.fotoSenseCanvis = nil
        senseRefrescar.fotoSenseRefrescar = true
        // El text i, des de la 1.0.8, el motiu que queda al registre: un codi fix, sense cap nom.
        let casos: [(LecturaWarp, Bool, String, String)] = [
            (ambUnaNova, false, "Amb una configuració de prova (--config), «Actualitza l'estat de Warp» no canvia la configuració.",
             "configuracio-de-prova"),
            (tancat, true, "Warp és tancat: la configuració no s'ha canviat.", "warp-tancat"),
            (vella, true, "Warp no ha desat les finestres a temps: la configuració no s'ha canviat.", "foto-vella"),
            (noHaDesat, true, "Warp no ha desat les finestres: la configuració no s'ha canviat. Warp només les desa quan hi fas "
                + "alguna cosa: torna-ho a provar i, mentre l'app llegeix, passa a Warp o canvia-hi de finestra.", "warp-no-ha-desat"),
            (haDesat, true, "La foto de Warp no quadra amb el que hi ha obert: la configuració no s'ha canviat. Si acabes de "
                + "tancar alguna pestanya o finestra a Warp, espera 1 minut i torna-ho a provar: Warp la manté aquest temps per si "
                + "la vols recuperar.", "foto-desada-no-quadra-tancada-fa-poc"),
            (senseRefrescar, true, "Ara no s'ha pogut demanar a Warp que desi les finestres: la configuració no s'ha canviat. "
                + "Torna-ho a provar d'aquí a uns segons.", "sense-refrescar"),
            (senseFinestres, true, LecturaWarp.senseFinestres + " La configuració no s'ha canviat.", "sense-finestres"),
        ]
        for (lectura, ambRefresc, text, codi) in casos {
            let b = try Banc()
            b.editor.posaAlDiaAmbWarp(lectura, sessions: b.sessions, ambRefresc: ambRefresc)
            #expect(b.editor.configuracio == b.original && !b.editor.undoManager.canUndo)
            #expect(b.editor.resultatWarp == Editor.ResultatWarp(correcte: false, text: text,
                                                                 curt: "La configuració no s'ha canviat: l'editor diu per què."))
            #expect(b.editor.darrerRegistreWarp == "no es toca la configuració: \(codi)")
            #expect(b.estatAlDisc == lligams)
        }
    }

    /// Sense poder fer servir `estat.json` (d'una versió més nova), les pestanyes noves no quedarien lligades i «Obre a Warp…»
    /// les tornaria a obrir: no es toca res, i es diu per què.
    @Test func ambEstatJsonBloquejatNoEsTocaRes() throws {
        let b = try Banc(estatEnBrut: Data(#"{"versio": 9}"#.utf8))
        #expect(b.sessions.motiuNoEsPotObrir != nil)
        b.editor.posaAlDiaAmbWarp(ambUnaNova, sessions: b.sessions, ambRefresc: true)
        #expect(b.editor.configuracio == b.original && !b.editor.undoManager.canUndo)
        #expect(b.editor.resultatWarp?.correcte == false)
        #expect(b.editor.resultatWarp?.text.hasPrefix("La configuració no s'ha canviat («estat.json» no es pot fer servir: ") == true)
    }

    /// Si els lligams no es poden desar, la configuració ha canviat igualment (⌘Z la torna), però el bàner no surt com a bo: «Obre
    /// a Warp…» tornaria a obrir les pestanyes noves.
    @Test func siElsLligamsNoEsDesenNoSurtComABo() throws {
        let b = try Banc()
        // La carpeta, només de lectura: `estat.json` no s'hi pot escriure.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: b.carpeta.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: b.carpeta.path) }
        b.editor.posaAlDiaAmbWarp(ambUnaNova, sessions: b.sessions, ambRefresc: true)
        #expect(b.titols == [["A", "nova"], ["C"]])
        let resultat = try #require(b.editor.resultatWarp)
        #expect(!resultat.correcte)
        #expect(resultat.text.hasPrefix("Configuració posada al dia amb Warp: «W» (1 pestanya nova i 1 pestanya tancada). Els lligams no s'han desat ("))
        #expect(resultat.curt == "Els lligams amb Warp no s'han desat: l'editor diu per què.")
    }

    /// Amb un full obert (importar, o la carpeta d'una pestanya nova), o amb canvis que el fitxer no ha pogut rebre perquè ha
    /// canviat fora, no es canvia res.
    @Test func ambUnFullObertOUnConflicteNoEsTocaRes() throws {
        let b = try Banc()
        b.editor.demanaImportacio = true
        b.editor.posaAlDiaAmbWarp(ambUnaNova, sessions: b.sessions, ambRefresc: true)
        #expect(b.editor.configuracio == b.original)
        #expect(b.editor.resultatWarp?.text == "Amb un full obert a l'editor, la configuració no es canvia: tanca'l i torna-ho a provar.")
        b.editor.demanaImportacio = false
        // El diàleg de la carpeta d'una pestanya nova.
        b.editor.demanaNovaPestanya = true
        b.editor.posaAlDiaAmbWarp(ambUnaNova, sessions: b.sessions, ambRefresc: true)
        #expect(b.editor.configuracio == b.original && b.editor.resultatWarp?.correcte == false)
        b.editor.demanaNovaPestanya = false

        b.editor.reanomenaFinestra(id(200), a: "Canviada")
        var fora = configuracio
        fora.finestres[0].nom = "Editada a mà"
        try MagatzemConfiguracio(carpeta: b.carpeta, inici: inici).desa(fora, sobre: try b.magatzem.bytesActuals())
        b.editor.posaAlDiaAmbWarp(ambUnaNova, sessions: b.sessions, ambRefresc: true)
        #expect(b.titols == [["A", "B"], ["C"]])
        #expect(b.editor.resultatWarp?.text == "La configuració té canvis que no s'han pogut desar: no es canvia fins que es desin.")
    }

    /// Amb el full d'obrir o el de lligar a la vista, tampoc: canviarien la configuració per sota.
    @Test func ambElFullDObrirODeLligarNoEsTocaRes() async throws {
        let b = try Banc()
        let obertura = Obertura(editor: b.editor, sessions: b.sessions,
                                consentiment: ConsentimentRestauracio(magatzem: nil, creaEntornRefresc: nil),
                                entorn: Obertura.Entorn(
                                    llegeix: { .success(igual) }, obre: { _ in }, engegaWarp: {},
                                    fitxers: FitxersLaunchWarp(carpeta: b.carpeta.appending(path: "warp")),
                                    transcripcions: LectorTranscripcions(carpeta: b.carpeta.appending(path: "projects")),
                                    codex: LectorCodex(sessions: b.carpeta.appending(path: "codex-sessions")),
                                    confianca: LectorConfianca(ruta: b.carpeta.appending(path: "claude.json")),
                                    versioWarp: { nil }, inici: inici))
        b.editor.obertura = obertura
        await obertura.demana(id(200))
        #expect(obertura.mostraFull)
        b.editor.posaAlDiaAmbWarp(ambUnaNova, sessions: b.sessions, ambRefresc: true)
        #expect(b.editor.configuracio == b.original)
        #expect(b.editor.resultatWarp?.text == "Amb un full obert a l'editor, la configuració no es canvia: tanca'l i torna-ho a provar.")
        obertura.cancela()

        let lligam = Lligam(editor: b.editor, sessions: b.sessions, inici: inici, llegeix: { .success(igual) }, ambRefresc: { true })
        b.editor.lligam = lligam
        await lligam.demana()
        #expect(lligam.mostraFull)
        b.editor.posaAlDiaAmbWarp(ambUnaNova, sessions: b.sessions, ambRefresc: true)
        #expect(b.editor.configuracio == b.original)
        #expect(b.editor.resultatWarp?.text == "Amb un full obert a l'editor, la configuració no es canvia: tanca'l i torna-ho a provar.")
    }

    /// Un nom a mig escriure es desa abans, en un altre pas de Desfés.
    @Test func unNomAMigEscriureEsDesaAbans() throws {
        let b = try Banc()
        b.editor.comencaNom(.finestra(id(100)))
        b.editor.textDelNom = "Principal"
        b.editor.posaAlDiaAmbWarp(ambUnaNova, sessions: b.sessions, ambRefresc: true)
        #expect(b.editor.configuracio.finestres[0].nom == "Principal" && b.titols[0] == ["A", "nova"])
        b.editor.undoManager.undo()
        #expect(b.editor.configuracio.finestres[0].nom == "Principal" && b.titols[0] == ["A", "B"])
        b.editor.undoManager.undo()
        #expect(b.editor.configuracio == b.original)
    }

    // MARK: - L'ordre

    /// L'ordre de l'app ho fa tot: refresca la foto, posa al dia la configuració i ho diu. Abans, treu el resultat d'abans. Si
    /// la lectura falla, el bàner també ho diu, i si és el permís de macOS, què fer si ja és activat (decisió 4): el menú ho diu
    /// només fins a la lectura de cada minut, que no llegeix la base.
    @Test func lOrdreDeLAppPosaAlDia() async throws {
        let b = try Banc()
        let falla = Bandera(false)
        let warp = EstatWarp(lector: { ambUnaNova })
        warp.refresc = RefrescWarp(entorn: RefrescWarp.Entorn(
            ajust: { false }, posa: { _ in .jaHiEra }, warpObert: { true },
            llegeixBase: {
                if falla.valor { throw ErrorLectura.macOSNoDeixaLlegir }
                return ambUnaNova
            },
            espera: { _ in }, segonsDespert: { 0 }))
        // Com l'app: cada lectura posa al dia els lligams.
        let editor = b.editor, sessions = b.sessions
        warp.enLlegir = { sessions.actualitza(amb: $0, configuracio: editor.configuracio) }
        let ordre = OrdreActualitzaWarp(warp: warp, consentiment: ConsentimentRestauracio(magatzem: nil, creaEntornRefresc: nil),
                                        obertura: b.obertura)

        await ordre.executa()
        #expect(b.titols == [["A", "nova"], ["C"]])
        #expect(b.editor.resultatWarp?.correcte == true)

        falla.valor = true
        await ordre.executa()
        let resultat = try #require(b.editor.resultatWarp)
        #expect(!resultat.correcte && resultat.calPermis)
        #expect(resultat.text == "No s'ha pogut llegir Warp (\(ErrorLectura.macOSNoDeixaLlegir.description)): la configuració no "
            + "s'ha canviat. \(ErrorLectura.siElPermisJaHiEsActivat)")
        #expect(resultat.curt == "La configuració no s'ha canviat: no s'ha pogut llegir Warp.")
        #expect(warp.calPermis)
        #expect(b.titols == [["A", "nova"], ["C"]])
        // La lectura de cada minut (sense la base) va bé: el bàner es queda fins a «D'acord».
        await warp.llegeix()
        #expect(!warp.calPermis && b.editor.resultatWarp?.calPermis == true)
    }

    /// 1.0.8, el defecte que l'autor va veure amb la 1.0.7 (07/12/2026): fa l'ordre i es queda a l'editor. Warp no desa res en
    /// tot el refresc (només desa quan hi passa alguna cosa), la foto continua sense la pestanya nova, i el bàner deia que
    /// esperés 1 minut. Ara diu que Warp no ha desat i què cal fer; el registre en porta el codi, i el menú de la icona,
    /// l'avís amb el mateix consell.
    @Test func siWarpNoDesaElBanerDiuQueCalPassarHi() async throws {
        let b = try Banc()
        // La foto de Warp, d'abans d'obrir la pestanya nova: A i B. Vius, tres terminals.
        var vella = igual
        vella.terminals.append(TerminalViu(pid: 600, carpeta: "/x/nova", pane: pane("n")))
        let foto = vella
        let esperes = Bandera(false)
        let warp = EstatWarp(lector: { foto })
        warp.refresc = RefrescWarp(entorn: RefrescWarp.Entorn(
            ajust: { false }, posa: { _ in .jaHiEra }, warpObert: { true }, llegeixBase: { foto },
            espera: { _ in esperes.valor = true }, segonsDespert: { 0 }))
        let editor = b.editor, sessions = b.sessions
        warp.enLlegir = { sessions.actualitza(amb: $0, configuracio: editor.configuracio) }
        let ordre = OrdreActualitzaWarp(warp: warp, consentiment: ConsentimentRestauracio(magatzem: nil, creaEntornRefresc: nil),
                                        obertura: b.obertura)

        await ordre.executa()
        #expect(esperes.valor, "el refresc ha esperat que Warp desés")
        #expect(b.editor.configuracio == b.original && !b.editor.undoManager.canUndo && !b.editor.actualitzantWarp)
        #expect(b.editor.resultatWarp == Editor.ResultatWarp(
            correcte: false,
            text: "Warp no ha desat les finestres: la configuració no s'ha canviat. Warp només les desa quan hi fas alguna cosa: "
                + "torna-ho a provar i, mentre l'app llegeix, passa a Warp o canvia-hi de finestra.",
            curt: "La configuració no s'ha canviat: l'editor diu per què."))
        #expect(b.editor.resultatWarp?.text.contains("1 minut") == false)
        #expect(b.editor.darrerRegistreWarp == "no es toca la configuració: warp-no-ha-desat")
        #expect(warp.avisFoto == "Warp no ha desat les finestres: n'hi ha 2 pestanyes desades i 3 terminals vius. Pot ser antic: "
            + "torna-ho a provar i, mentre l'app llegeix, passa a Warp o canvia-hi de finestra.")
    }

    /// Revisió de la 1.0.8: Warp sí que desa durant el refresc (la foto canvia), però encara hi ha un terminal de més, com quan
    /// s'acaba de tancar una pestanya, que Warp manté 1 minut. El bàner deia «Warp no ha desat les finestres a temps…», el
    /// contrari del que ha passat i del que diu l'avís del menú de la icona. Ara cap dels dos no diu que Warp no ha desat: tots
    /// dos, que el que ha desat no quadra amb el que hi ha obert i que cal esperar 1 minut. El registre en porta el codi.
    @Test func siWarpDesaIEncaraNoQuadraElBanerIElMenuNoEsContradiuen() async throws {
        let b = try Banc()
        // Vius: A, la nova i el de B, acabada de tancar. La foto d'abans, A i B; durant l'espera, Warp desa A i la nova.
        let vius = [TerminalViu(pid: 500, carpeta: "/x/a", pane: pane("a")), TerminalViu(pid: 501, carpeta: "/x/nova", pane: pane("n")),
                    TerminalViu(pid: 502, carpeta: "/x/b", pane: pane("b"))]
        var abans = igual, despres = ambUnaNova
        abans.terminals = vius
        despres.terminals = vius
        let fotoAbans = abans, fotoDespres = despres
        let haDesat = Bandera(false)
        let warp = EstatWarp(lector: { fotoDespres })
        warp.refresc = RefrescWarp(entorn: RefrescWarp.Entorn(
            ajust: { false }, posa: { _ in .jaHiEra }, warpObert: { true }, llegeixBase: { haDesat.valor ? fotoDespres : fotoAbans },
            espera: { _ in haDesat.valor = true }, segonsDespert: { 0 }))
        let editor = b.editor, sessions = b.sessions
        warp.enLlegir = { sessions.actualitza(amb: $0, configuracio: editor.configuracio) }
        let ordre = OrdreActualitzaWarp(warp: warp, consentiment: ConsentimentRestauracio(magatzem: nil, creaEntornRefresc: nil),
                                        obertura: b.obertura)

        await ordre.executa()
        #expect(haDesat.valor, "el refresc ha esperat que Warp desés")
        #expect(b.editor.configuracio == b.original && !b.editor.undoManager.canUndo && !b.editor.actualitzantWarp)
        let resultat = try #require(b.editor.resultatWarp)
        #expect(resultat == Editor.ResultatWarp(
            correcte: false,
            text: "La foto de Warp no quadra amb el que hi ha obert: la configuració no s'ha canviat. Si acabes de tancar alguna "
                + "pestanya o finestra a Warp, espera 1 minut i torna-ho a provar: Warp la manté aquest temps per si la vols recuperar.",
            curt: "La configuració no s'ha canviat: l'editor diu per què."))
        #expect(b.editor.darrerRegistreWarp == "no es toca la configuració: foto-desada-no-quadra-tancada-fa-poc")
        let avis = try #require(warp.avisFoto)
        #expect(avis == "Les finestres que Warp ha desat no quadren amb el que hi ha obert: n'hi ha 2 pestanyes desades i 3 "
            + "terminals vius. Si acabes de tancar alguna pestanya o finestra a Warp, espera 1 minut i torna-ho a provar.")
        // No es contradiuen: cap dels dos no diu que Warp no ha desat, i tots dos diuen que cal esperar 1 minut.
        for dit in [resultat.text, avis] {
            #expect(!dit.contains("no ha desat") && !dit.contains("a temps") && dit.contains("espera 1 minut"), "\(dit)")
        }
    }

    // MARK: - L'indicador (1.0.7)

    /// 1.0.7 (la petició de l'autor del 30/11/2026): mentre l'ordre treballa, l'editor ho sap (el bàner de progrés), des que
    /// comença fins que arriba el resultat. El bàner d'abans desapareix en començar, i el nou surt en acabar.
    @Test func lIndicadorDuraFinsAlResultat() async throws {
        let b = try Banc()
        b.editor.lecturaWarpHaFallat(EstatWarp.ErrorLectura(description: "la d'abans"))
        #expect(b.editor.resultatWarp != nil && !b.editor.actualitzantWarp)

        let actualitzacio = await ActualitzacioAturada(b) { ambUnaNova }
        #expect(b.editor.actualitzantWarp)
        #expect(b.editor.resultatWarp == nil, "el bàner d'abans desapareix en començar")
        #expect(b.titols == [["A", "B"], ["C"]], "encara no ha canviat res")
        await actualitzacio.acaba()
        #expect(!b.editor.actualitzantWarp)
        #expect(b.editor.resultatWarp?.correcte == true && b.titols == [["A", "nova"], ["C"]])
    }

    /// L'indicador no es queda mai encallat: torna a fals quan la lectura és bona però `posaAlDiaAmbWarp` la refusa (un full obert
    /// a l'editor), quan la lectura falla (el permís de macOS, després d'activar l'ajust) i quan la configuració es torna a
    /// carregar enmig, que no l'atura: la lectura continua, i el bàner en diu el resultat. L'ordre no es pot tornar a demanar
    /// mentre dura.
    @Test func lIndicadorNoEsQuedaEncallat() async throws {
        let b = try Banc()

        let refusada = await ActualitzacioAturada(b) { ambUnaNova }
        #expect(b.editor.actualitzantWarp && !refusada.ordre.potExecutar)
        b.editor.demanaImportacio = true
        await refusada.acaba()
        #expect(!b.editor.actualitzantWarp)
        #expect(b.editor.resultatWarp?.text == "Amb un full obert a l'editor, la configuració no es canvia: tanca'l i torna-ho a provar.")
        #expect(b.titols == [["A", "B"], ["C"]])
        b.editor.demanaImportacio = false

        let falla = Bandera(false)
        let fallida = await ActualitzacioAturada(b) {
            if falla.valor { throw ErrorLectura.macOSNoDeixaLlegir }
            return ambUnaNova
        }
        #expect(b.editor.actualitzantWarp && b.editor.resultatWarp == nil)
        falla.valor = true
        await fallida.acaba()
        #expect(!b.editor.actualitzantWarp)
        #expect(b.editor.resultatWarp?.calPermis == true, "\(String(describing: b.editor.resultatWarp))")

        let tornadaACarregar = await ActualitzacioAturada(b) { ambUnaNova }
        b.editor.carrega()
        #expect(b.editor.actualitzantWarp, "tornar a carregar no atura la lectura")
        await tornadaACarregar.acaba()
        #expect(!b.editor.actualitzantWarp && b.editor.resultatWarp?.correcte == true)
        #expect(b.titols == [["A", "nova"], ["C"]])
    }

    /// Revisió de la 1.0.7: mentre l'ordre treballa, no es pot obrir cap full que llegeixi Warp (importar, lligar, obrir una
    /// finestra o totes): amb el full obert, l'ordre, que ja ha esperat que Warp desés, acabaria sempre amb «Amb un full obert a
    /// l'editor…». Abans i després, sí.
    @Test func mentreTreballaNoEsPotObrirCapFull() async throws {
        let b = try Banc()
        let lligam = Lligam(editor: b.editor, sessions: b.sessions, inici: inici, llegeix: { .success(igual) }, ambRefresc: { true })
        b.editor.lligam = lligam
        let finestra = id(100)
        func fulls() -> [Bool] {
            [b.editor.potImportar, b.editor.potLligar, b.editor.potObrir(finestra), b.editor.potObrirTot]
        }
        _ = b.obertura
        #expect(fulls() == [true, true, true, true], "abans, tots")

        let actualitzacio = await ActualitzacioAturada(b) { ambUnaNova }
        #expect(b.editor.actualitzantWarp)
        #expect(fulls() == [false, false, false, false], "mentre treballa, cap")
        // Demanar-los no fa res.
        b.editor.demanaImportar()
        b.editor.demanaLligam()
        b.editor.demanaObertura(finestra)
        b.editor.demanaObreTot()
        #expect(!b.editor.demanaImportacio && !lligam.mostraFull && b.obertura.estat == .cap)

        await actualitzacio.acaba()
        #expect(b.editor.resultatWarp?.correcte == true, "\(String(describing: b.editor.resultatWarp))")
        #expect(b.titols == [["A", "nova"], ["C"]])
        #expect(fulls() == [true, true, true, true], "després, tots")
    }

    /// Només l'ordre posa l'indicador: el full d'importar llegeix Warp amb les finestres, i l'editor no en diu res (el full té
    /// el seu).
    @Test func elFullDImportarNoPosaLIndicador() async throws {
        let b = try Banc()
        let porta = Porta()
        let warp = EstatWarp(lector: { ambUnaNova })
        warp.refresc = RefrescWarp(entorn: RefrescWarp.Entorn(
            ajust: { false }, posa: { _ in .jaHiEra }, warpObert: { true }, llegeixBase: { ambUnaNova },
            espera: { _ in await porta.espera() }, segonsDespert: { 0 }))
        let full = try #require(FullImportacio(editor: b.editor, warp: warp))
        let lectura = Task { await full.llegeix() }
        #expect(await esperaQue { await porta.hiHaQuiEspera }, "el refresc no ha arribat a la porta")
        #expect(warp.llegint && !b.editor.actualitzantWarp)
        await porta.obre()
        await lectura.value
        #expect(!b.editor.actualitzantWarp && b.editor.resultatWarp == nil)
    }

    /// Revisió de la 1.0.8: mentre el full d'importar llegeix Warp, la línia del gest («Fes clic a una finestra de Warp.») només
    /// surt quan el refresc la demana (`FullImportacio.demanaGest`, d'`EstatWarp.demanaGest`): a la volta 1 de l'espera, encara
    /// no (Warp no ha notat l'ajust, i un clic no desaria res); a la 3, sí; i en acabar, ja no. Sense refresc (una carpeta de
    /// prova), mai.
    @Test func elFullDImportarNomesDemanaElGestQuanToca() async throws {
        let b = try Banc()
        let abans = Porta(), amb = Porta()
        let warp = EstatWarp(lector: { ambUnaNova })
        let full = try #require(FullImportacio(editor: b.editor, warp: warp))
        #expect(!full.demanaGest, "sense refresc, mai")
        warp.refresc = refrescAturat(ambUnaNova, a: [1: abans, RefrescWarp.voltesAbansDelGest + 1: amb])
        let lectura = Task { await full.llegeix() }
        #expect(await esperaQue { await abans.hiHaQuiEspera }, "el refresc no ha començat a esperar")
        if case .llegint = full.estat {} else { Issue.record("el full no llegeix: \(full.estat)") }
        #expect(!full.demanaGest, "a la volta 1, Warp encara no ha notat l'ajust")
        await abans.obre()
        #expect(await esperaQue { await amb.hiHaQuiEspera }, "el refresc no ha arribat a la volta 3")
        #expect(full.demanaGest, "a la volta 3 ja el demana")
        await amb.obre()
        await lectura.value
        #expect(!full.demanaGest, "en acabar, ja no")
        if case .llest = full.estat {} else { Issue.record("el full no ha acabat: \(full.estat)") }
    }

    /// El peu del full d'importar refresca només la previsualització: no toca la configuració.
    @Test func elFullDImportarNoPosaAlDia() async throws {
        let b = try Banc()
        let warp = EstatWarp(lector: { ambUnaNova })
        let full = try #require(FullImportacio(editor: b.editor, warp: warp))
        await full.llegeix()
        guard case .llest = full.estat else {
            Issue.record("\(full.estat)")
            return
        }
        #expect(b.editor.configuracio == b.original && b.editor.resultatWarp == nil)
    }

    /// Decisió 4: quan macOS no deixa llegir Warp, el full de lligar ho sap (i diu què fer si el permís ja és activat).
    @Test func elFullDeLligarSapQueEsElPermis() async throws {
        let b = try Banc()
        let lligam = Lligam(editor: b.editor, sessions: b.sessions, inici: inici,
                            llegeix: { .failure(EstatWarp.ErrorLectura(ErrorLectura.macOSNoDeixaLlegir)) }, ambRefresc: { true })
        b.editor.lligam = lligam
        await lligam.demana()
        #expect(lligam.calPermis)
        #expect(lligam.estat == .error(ErrorLectura.macOSNoDeixaLlegir.description))
        lligam.cancela()
        let bo = Lligam(editor: b.editor, sessions: b.sessions, inici: inici, llegeix: { .success(igual) }, ambRefresc: { true })
        await bo.demana()
        #expect(!bo.calPermis)
    }
}

/// «Actualitza l'estat de Warp» a mig fer (1.0.7): l'ordre de l'app, amb Warp obert, aturada a la porta (Warp desant les
/// finestres, després de llegir la base i activar l'ajust) fins que la prova l'obre (`acaba`). `base`: el que llegeix de la base
/// de Warp cada cop.
@MainActor
private struct ActualitzacioAturada {
    let ordre: OrdreActualitzaWarp
    let porta: Porta
    let feina: Task<Void, Never>

    init(_ b: Banc, base: @escaping @Sendable () throws -> LecturaWarp) async {
        let porta = Porta()
        let warp = EstatWarp(lector: { ambUnaNova })
        warp.refresc = RefrescWarp(entorn: RefrescWarp.Entorn(
            ajust: { false }, posa: { _ in .jaHiEra }, warpObert: { true }, llegeixBase: base,
            espera: { _ in await porta.espera() }, segonsDespert: { 0 }))
        // Com l'app: cada lectura posa al dia els lligams.
        let editor = b.editor, sessions = b.sessions
        warp.enLlegir = { sessions.actualitza(amb: $0, configuracio: editor.configuracio) }
        let ordre = OrdreActualitzaWarp(warp: warp, consentiment: ConsentimentRestauracio(magatzem: nil, creaEntornRefresc: nil),
                                        obertura: b.obertura)
        self.ordre = ordre
        self.porta = porta
        feina = Task { await ordre.executa() }
        #expect(await esperaQue { await porta.hiHaQuiEspera }, "el refresc no ha arribat a la porta")
    }

    func acaba() async {
        await porta.obre()
        await feina.value
    }
}

import Foundation
import Testing
@testable import WarpLaunchCore

// «Actualitza l'estat de Warp» posa al dia la configuració (1.0.5, decisions de l'autor del 29/11/2026). Lectures inventades:
// cap Warp ni Claude de debò, i les carpetes no existeixen (la ruta canònica és la mateixa).

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
private let t0 = Date(timeIntervalSince1970: 1_793_750_400)
private let inici = "/Users/prova"
private func pane(_ lletra: Character) -> String { String(repeating: lletra, count: 32) }

private func pestanya(_ n: Int, _ titol: String, _ carpeta: String, claude: ClaudePestanya = .habituals) -> Pestanya {
    Pestanya(id: id(n), titol: titol, carpeta: carpeta, claude: claude)
}

/// Les finestres F1, F2…, amb els id 101, 102…; o amb el nom que es digui.
private func configuracio(_ finestres: [(String, [Pestanya])]) -> Configuracio {
    Configuracio(plantilla: .perOmissio, finestres: finestres.enumerated().map { n, f in
        Finestra(id: id(101 + n), nom: f.0, pestanyes: f.1)
    })
}

/// Una pestanya de Warp: el primer pane i, si està dividida, els altres.
private struct DeWarp {
    var titol: String?
    var carpeta: String
    var pane: String
    var claude: SessioClaude? = nil
    var altres: [PaneLlegit] = []
}

private func claude(_ sessio: String, pane: String, carpeta: String, marca: UUID? = nil,
                    opcions: OpcionsClaude = OpcionsClaude()) -> SessioClaude {
    SessioClaude(pid: 100, sessionId: sessio, carpeta: carpeta, iniciada: t0, ordre: ["claude"], opcions: opcions,
                 paneUUID: pane, dinsDeWarp: true, marca: marca)
}

/// Warp obert, amb la foto fresca: un terminal viu per pane, que en diu el pane (té algun fill).
private func lectura(_ finestres: [[DeWarp]], terminals: [TerminalViu]? = nil) -> LecturaWarp {
    var l = LecturaWarp(finestres: finestres.enumerated().map { n, pestanyes in
        FinestraLlegida(numero: n + 1, pestanyaActiva: 0, pestanyes: pestanyes.enumerated().map { posicio, p in
            PestanyaLlegida(posicio: posicio, titol: p.titol, color: nil, panes: [
                PaneLlegit(uuid: p.pane, carpeta: p.carpeta, origenCarpeta: .pane, carpetaExisteix: true, claude: p.claude),
            ] + p.altres)
        })
    }, sessionsSensePestanya: [], avisos: [])
    l.warpObert = true
    l.warpDesaFinestres = true
    let panes = l.finestres.flatMap(\.pestanyes).flatMap(\.panes)
    l.terminals = terminals ?? panes.enumerated().map { i, p in
        TerminalViu(pid: Int32(1000 + i), carpeta: p.carpeta, pane: p.uuid, claude: p.claude != nil)
    }
    return l
}

/// L'estat amb el pane de cada pestanya.
private func lligades(_ panes: [Int: String]) -> EstatApp {
    EstatApp(pestanyes: Dictionary(uniqueKeysWithValues: panes.map { (id($0.key), VincleEstat(pane: $0.value, origen: .importacio, vista: t0)) }))
}

/// Els id nous: 900, 901…
private final class Ids {
    var seguent = 900
    func nou() -> UUID {
        defer { seguent += 1 }
        return id(seguent)
    }
}

private func calcula(_ c: Configuracio, _ l: LecturaWarp, estat: EstatApp = EstatApp(), ids: Ids = Ids()) -> PosadaAlDiaWarp.Sortida {
    PosadaAlDiaWarp.calcula(c, lectura: l, estat: estat, inici: inici, nouId: ids.nou)
}

private func posada(_ c: Configuracio, _ l: LecturaWarp, estat: EstatApp = EstatApp(), ids: Ids = Ids(),
                    sourceLocation: SourceLocation = #_sourceLocation) -> PosadaAlDiaWarp.Resultat? {
    switch calcula(c, l, estat: estat, ids: ids) {
    case let .posada(resultat): return resultat
    case let .noEsToca(motiu):
        Issue.record("no s'ha tocat: \(motiu)", sourceLocation: sourceLocation)
        return nil
    }
}

/// Els títols de cada finestra, amb el nom.
private func titols(_ c: Configuracio) -> [String] {
    c.finestres.map { "\($0.nom): \($0.pestanyes.map(\.titol).joined(separator: ", "))" }
}

@Suite struct PosadaAlDiaWarpTests {
    // MARK: - Les finestres obertes

    /// Una pestanya nova a la finestra de Warp: s'hi afegeix, on és a Warp, com a la importació (només terminal, sense Claude
    /// obert), i amb el seu lligam. El nom i l'id de la finestra no canvien, ni la pestanya que ja hi era.
    @Test func unaPestanyaNova() throws {
        let a = pestanya(1, "A", "/x/a")
        let c = configuracio([("Feina", [a])])
        let l = lectura([[DeWarp(titol: nil, carpeta: "/x/nova", pane: pane("n")), DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a"))]])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a")])))
        #expect(titols(r.configuracio) == ["Feina: nova, A"])
        #expect(r.configuracio.finestres[0].id == id(101))
        #expect(r.configuracio.finestres[0].pestanyes[1] == a, "la de la configuració, tal com és")
        let nova = r.configuracio.finestres[0].pestanyes[0]
        #expect(nova.id == id(900) && nova.carpeta == "/x/nova" && !nova.claude.activat)
        #expect(r.origens == [id(900): .nomesTerminal])
        #expect(r.vincles == [id(900): VincleImportat(pane: pane("n"))])
        #expect(r.canvis == [PosadaAlDiaWarp.Canvi(finestra: id(101), nom: "Feina", noves: 1)])
        #expect(r.configuracio.plantilla == c.plantilla)
    }

    /// Una pestanya nova amb Claude obert: amb les opcions de la seva ordre, continuant, i el lligam porta la conversa.
    @Test func unaPestanyaNovaAmbClaude() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a")])])
        var opcions = OpcionsClaude()
        opcions.model = "opus"
        let l = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a")),
                          DeWarp(titol: "B", carpeta: "/x/b", pane: pane("b"),
                                 claude: claude("s-b", pane: pane("b"), carpeta: "/x/b", opcions: opcions))]])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a")])))
        let nova = r.configuracio.finestres[0].pestanyes[1]
        #expect(nova.titol == "B" && nova.claude.activat && nova.claude.model == "opus" && nova.claude.continua)
        #expect(r.origens[nova.id] == .sessio)
        #expect(r.vincles[nova.id] == VincleImportat(pane: pane("b"), sessio: "s-b", carpetaSessio: "/x/b"))
    }

    /// Decisió 1: una pestanya que ja no és a la seva finestra de Warp, ni a cap altra, es treu.
    @Test func unaPestanyaTancadaEsTreu() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a"), pestanya(2, "B", "/x/b"), pestanya(3, "C", "/x/c")])])
        let l = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a")), DeWarp(titol: "C", carpeta: "/x/c", pane: pane("c"))]])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a"), 2: pane("b"), 3: pane("c")])))
        #expect(titols(r.configuracio) == ["F1: A, C"])
        #expect(r.canvis == [PosadaAlDiaWarp.Canvi(finestra: id(101), nom: "F1", tancades: 1)])
        #expect(r.vincles.isEmpty, "les que ja eren lligades no canvien")
    }

    /// Una pestanya que s'ha mogut a una altra finestra de Warp hi passa, tal com és; no surt mai a dues finestres.
    @Test func unaPestanyaMogudaEntreFinestres() throws {
        let b = pestanya(2, "B", "/x/b")
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a"), b]), ("F2", [pestanya(3, "C", "/x/c"), pestanya(4, "D", "/x/d")])])
        let l = lectura([
            [DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a"))],
            [DeWarp(titol: "C", carpeta: "/x/c", pane: pane("c")), DeWarp(titol: "B", carpeta: "/x/b", pane: pane("b")),
             DeWarp(titol: "D", carpeta: "/x/d", pane: pane("d"))],
        ])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a"), 2: pane("b"), 3: pane("c"), 4: pane("d")])))
        #expect(titols(r.configuracio) == ["F1: A", "F2: C, B, D"])
        #expect(r.configuracio.finestres[1].pestanyes[1] == b)
        #expect(r.canvis == [PosadaAlDiaWarp.Canvi(finestra: id(101), nom: "F1", sortides: 1),
                             PosadaAlDiaWarp.Canvi(finestra: id(102), nom: "F2", arribades: 1, reordenada: false)])
    }

    /// L'ordre és el de Warp.
    @Test func lOrdreEsElDeWarp() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a"), pestanya(2, "B", "/x/b"), pestanya(3, "C", "/x/c")])])
        let l = lectura([[DeWarp(titol: "C", carpeta: "/x/c", pane: pane("c")), DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a")),
                          DeWarp(titol: "B", carpeta: "/x/b", pane: pane("b"))]])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a"), 2: pane("b"), 3: pane("c")])))
        #expect(titols(r.configuracio) == ["F1: C, A, B"])
        #expect(r.canvis == [PosadaAlDiaWarp.Canvi(finestra: id(101), nom: "F1", reordenada: true)])
    }

    /// Sense res de nou: la mateixa configuració, cap canvi, i el text ho diu.
    @Test func senseCanvis() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a"), pestanya(2, "B", "/x/b")]), ("F2", [pestanya(3, "C", "/x/c")])])
        let l = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a")), DeWarp(titol: "B", carpeta: "/x/b", pane: pane("b"))]])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a"), 2: pane("b")])))
        #expect(r.esIgual && r.configuracio == c && r.vincles.isEmpty)
        #expect(r.descripcio == "La configuració ja és igual que Warp.")
    }

    /// Una pestanya sense lligam que és a Warp amb el mateix títol i la mateixa carpeta: es queda, i se'n desa el lligam (el que
    /// abans feia «Lliga amb Warp…»), encara que la configuració no canviï.
    @Test func lligaElQueReconeixPelTitolILaCarpeta() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a"), pestanya(2, "B", "/x/b")])])
        let l = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a")), DeWarp(titol: "B", carpeta: "/x/b", pane: pane("b"))]])
        let r = try #require(posada(c, l))
        #expect(r.esIgual)
        #expect(r.vincles == [id(1): VincleImportat(pane: pane("a")), id(2): VincleImportat(pane: pane("b"))])
    }

    /// El títol sol o la carpeta sola valen dins de la seva finestra: la pestanya es queda tal com és (amb la seva carpeta).
    @Test func elTitolSolValDinsDeLaSevaFinestra() throws {
        let api = pestanya(2, "api", "/x/api")
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a"), api])])
        let l = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a")), DeWarp(titol: "api", carpeta: inici, pane: pane("p"))]])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a")])))
        #expect(r.esIgual && r.configuracio.finestres[0].pestanyes[1] == api)
        #expect(r.vincles == [id(2): VincleImportat(pane: pane("p"))])
    }

    /// Les pestanyes de Warp que coincideixen amb la configuració pel títol i la carpeta però en són més que les de la
    /// configuració (no és inequívoc): totes noves, i la de la configuració, tancada.
    @Test func nomesSiEsInequivoc() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a"), pestanya(2, "T", "/x/t")])])
        let l = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a")), DeWarp(titol: "T", carpeta: "/x/t", pane: pane("b")),
                          DeWarp(titol: "T", carpeta: "/x/t", pane: pane("c"))]])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a")])))
        #expect(r.configuracio.finestres[0].pestanyes.map(\.id) == [id(1), id(900), id(901)])
        #expect(r.canvis == [PosadaAlDiaWarp.Canvi(finestra: id(101), nom: "F1", noves: 2, tancades: 1)])
    }

    // MARK: - Les finestres tancades

    /// Una finestra de la configuració sense finestra de Warp queda igual, també si una pestanya nova d'una finestra oberta té
    /// el seu títol i la seva carpeta, o el títol sol: només en surt una pestanya que segur que és a Warp.
    @Test func unaFinestraTancadaQuedaIgual() throws {
        let tancada = [pestanya(3, "web", "/x/web"), pestanya(4, "docs", "/x/docs"), pestanya(5, "api", "/x/api")]
        let c = configuracio([("Oberta", [pestanya(1, "A", "/x/a")]), ("Tancada", tancada)])
        let l = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a")), DeWarp(titol: nil, carpeta: "/x/web", pane: pane("w")),
                          DeWarp(titol: "docs", carpeta: "/y/docs", pane: pane("d"))]])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a")])))
        #expect(r.configuracio.finestres[1] == c.finestres[1])
        #expect(titols(r.configuracio) == ["Oberta: A, web, docs", "Tancada: web, docs, api"])
        #expect(r.configuracio.finestres[0].pestanyes.map(\.id) == [id(1), id(900), id(901)], "noves, no les de la tancada")
        #expect(r.canvis.map(\.nom) == ["Oberta"])
    }

    /// Una pestanya d'una finestra tancada que segur que és en una finestra oberta (el seu pane) hi passa; la resta de la tancada
    /// queda igual. Si una finestra es queda sense pestanyes, es queda buida, amb el seu nom: no s'esborra.
    @Test func unaFinestraTancadaPerdLaQueSegurQueEsOberta() throws {
        let c = configuracio([("Oberta", [pestanya(1, "A", "/x/a"), pestanya(2, "B", "/x/b")]),
                              ("Tancada", [pestanya(3, "C", "/x/c"), pestanya(4, "D", "/x/d")]),
                              ("Buida", [pestanya(5, "E", "/x/e")])])
        let l = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a")), DeWarp(titol: "B", carpeta: "/x/b", pane: pane("b")),
                          DeWarp(titol: "C", carpeta: "/x/c", pane: pane("c")), DeWarp(titol: "E", carpeta: "/x/e", pane: pane("e"))]])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a"), 2: pane("b"), 3: pane("c"), 5: pane("e")])))
        #expect(titols(r.configuracio) == ["Oberta: A, B, C, E", "Tancada: D", "Buida: "])
        #expect(r.configuracio.finestres.map(\.id) == [id(101), id(102), id(103)])
        #expect(r.canvis == [PosadaAlDiaWarp.Canvi(finestra: id(101), nom: "Oberta", arribades: 2),
                             PosadaAlDiaWarp.Canvi(finestra: id(102), nom: "Tancada", sortides: 1),
                             PosadaAlDiaWarp.Canvi(finestra: id(103), nom: "Buida", sortides: 1)])
    }

    /// Sense cap lligam, una finestra de Warp és una de la configuració pel títol i la carpeta, només si hi coincideixen més
    /// de la meitat de les seves pestanyes: una pestanya feta a mà que coincideix per casualitat no buida una finestra tancada.
    @Test func senseLligamsCalMesDeLaMeitat() throws {
        let c = configuracio([("Gran", [pestanya(1, "A", "/x/a"), pestanya(2, "B", "/x/b"), pestanya(3, "C", "/x/c")]),
                              ("Petita", [pestanya(4, "P", "/x/p"), pestanya(5, "Q", "/x/q")])])
        let l = lectura([
            [DeWarp(titol: nil, carpeta: "/x/a", pane: pane("a")), DeWarp(titol: nil, carpeta: "/x/z", pane: pane("z"))],
            [DeWarp(titol: "P", carpeta: "/x/p", pane: pane("p")), DeWarp(titol: "Q", carpeta: "/x/q", pane: pane("q")),
             DeWarp(titol: "R", carpeta: "/x/r", pane: pane("r"))],
        ])
        let r = try #require(posada(c, l))
        #expect(titols(r.configuracio) == ["Gran: A, B, C", "Petita: P, Q, R", "x: a, z"])
        #expect(r.configuracio.finestres[2].pestanyes.map(\.id) == [id(901), id(902)], "una de nova, no la «A» de «Gran»")
        #expect(r.canvis.map(\.nom) == ["Petita", "x"])
    }

    // MARK: - Les finestres noves

    /// Decisió 2: una finestra de Warp sense cap pestanya de la configuració s'afegeix al final, amb el nom de la carpeta comuna,
    /// únic. Una que només té pestanyes a la carpeta d'inici i sense Claude (la que Warp obre en arrencar), no.
    @Test func unaFinestraNovaAlFinal() throws {
        let c = configuracio([("repos", [pestanya(1, "A", "/x/a")])])
        let l = lectura([
            [DeWarp(titol: nil, carpeta: inici, pane: pane("h"))],
            [DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a"))],
            [DeWarp(titol: nil, carpeta: "/w/repos/p", pane: pane("p")), DeWarp(titol: "Q", carpeta: "/w/repos/q", pane: pane("q"))],
        ])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a")])))
        #expect(titols(r.configuracio) == ["repos: A", "repos 2: p, Q"])
        #expect(r.configuracio.finestres[1].id == id(902), "després de les seves pestanyes")
        #expect(r.canvis == [PosadaAlDiaWarp.Canvi(finestra: id(902), nom: "repos 2", nova: true, noves: 2)])
        #expect(Set(r.vincles.keys) == [id(900), id(901)])
        #expect(r.descripcio == "Configuració posada al dia amb Warp: 1 finestra nova, «repos 2».")
    }

    /// La carpeta d'inici amb Claude sí que compta (hi corre Claude); i sense carpeta comuna, «Finestra N».
    @Test func unaFinestraAIniciAmbClaudeSAfegeix() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a")])])
        let l = lectura([
            [DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a"))],
            [DeWarp(titol: nil, carpeta: inici, pane: pane("h"), claude: claude("s-h", pane: pane("h"), carpeta: inici))],
        ])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a")])))
        #expect(titols(r.configuracio) == ["F1: A", "Finestra 2: Pestanya 1"])
        #expect(r.origens[id(900)] == .sessio)
    }

    /// Una finestra de Warp que només té pestanyes que no són de terminal no té res per obrir: no s'afegeix.
    @Test func unaFinestraSensePestanyesDeTerminalNo() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a")])])
        var l = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a"))]])
        l.finestres.append(FinestraLlegida(numero: 2, pestanyaActiva: 0, pestanyes: []))
        let r = try #require(posada(c, l, estat: lligades([1: pane("a")])))
        #expect(r.esIgual)
    }

    /// Una finestra de la configuració partida en dues finestres de Warp: es queda la que en té més, i l'altra és nova, amb les
    /// pestanyes que hi ha (les de la configuració, tal com són). Cap no es perd.
    @Test func unaFinestraPartidaEnDues() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a"), pestanya(2, "B", "/x/b"), pestanya(3, "C", "/w/c")])])
        let l = lectura([
            [DeWarp(titol: "C", carpeta: "/w/c", pane: pane("c")), DeWarp(titol: nil, carpeta: "/w/d", pane: pane("d"))],
            [DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a")), DeWarp(titol: "B", carpeta: "/x/b", pane: pane("b"))],
        ])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a"), 2: pane("b"), 3: pane("c")])))
        #expect(titols(r.configuracio) == ["F1: A, B", "w: C, d"])
        #expect(r.canvis == [PosadaAlDiaWarp.Canvi(finestra: id(101), nom: "F1", sortides: 1),
                             PosadaAlDiaWarp.Canvi(finestra: id(901), nom: "w", nova: true, noves: 1, arribades: 1)])
    }

    /// Dues finestres de la configuració amb tantes pestanyes l'una com l'altra a la mateixa de Warp: la primera de la
    /// configuració. Sempre igual.
    @Test func ambUnEmpatLaPrimeraDeLaConfiguracio() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a")]), ("F2", [pestanya(2, "B", "/x/b")])])
        let l = lectura([[DeWarp(titol: "B", carpeta: "/x/b", pane: pane("b")), DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a"))]])
        for _ in 0..<3 {
            let r = try #require(posada(c, l, estat: lligades([1: pane("a"), 2: pane("b")])))
            #expect(titols(r.configuracio) == ["F1: B, A", "F2: "])
        }
    }

    // MARK: - Com es reconeix cada pestanya

    /// Pestanya dividida: la nova és la del pane amb Claude, amb la nota de la importació; i una de la configuració lligada al
    /// segon pane d'una pestanya dividida es reconeix.
    @Test func unaPestanyaDividida() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a")])])
        let segon = PaneLlegit(uuid: pane("s"), carpeta: "/x/s", origenCarpeta: .pane, carpetaExisteix: true,
                               claude: claude("s-s", pane: pane("s"), carpeta: "/x/s"))
        let a2 = PaneLlegit(uuid: pane("b"), carpeta: "/x/a", origenCarpeta: .pane, carpetaExisteix: true)
        let l = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a"), altres: [a2]),
                          DeWarp(titol: nil, carpeta: "/x/p", pane: pane("p"), altres: [segon])]])
        let r = try #require(posada(c, l, estat: lligades([1: pane("b")])))
        #expect(titols(r.configuracio) == ["F1: A, s"])
        let nova = r.configuracio.finestres[0].pestanyes[1]
        #expect(nova.carpeta == "/x/s" && nova.claude.activat)
        #expect(r.vincles == [nova.id: VincleImportat(pane: pane("s"), sessio: "s-s", carpetaSessio: "/x/s")])
        #expect(r.notes.map(\.description) == ["F1 › s: pestanya dividida en 2 panes; només s'importa el principal"])
    }

    /// Una pestanya només de terminal que l'app va obrir es reconeix pel seu shell (0.34.0), si el terminal en diu el pane; i
    /// se'n desa el pane. Les opcions de Claude de la configuració (apagat) no canvien.
    @Test func unaPestanyaNomesDeTerminalPelSeuShell() throws {
        let inici1 = IniciProces(segons: 1_793_750_000, microsegons: 7)
        let terminal = pestanya(1, "Terminal", "/x/t", claude: ClaudePestanya(activat: false))
        let c = configuracio([("F1", [terminal, pestanya(2, "B", "/x/b")])])
        let l = lectura([[DeWarp(titol: "Un altre títol", carpeta: "/y/altra", pane: pane("t")),
                          DeWarp(titol: "B", carpeta: "/x/b", pane: pane("b"))]],
                        terminals: [TerminalViu(pid: 41, carpeta: "/y/altra", pane: pane("t"), inici: inici1),
                                    TerminalViu(pid: 42, carpeta: "/x/b", pane: pane("b"))])
        var estat = lligades([2: pane("b")])
        estat.pestanyes[id(1)] = VincleEstat(origen: .llancament, vista: t0, shell: ShellRecordat(pid: 41, inici: inici1))
        let r = try #require(posada(c, l, estat: estat))
        #expect(r.esIgual && r.configuracio.finestres[0].pestanyes[0] == terminal)
        #expect(r.vincles == [id(1): VincleImportat(pane: pane("t"))])
    }

    /// Les pestanyes només de terminal que l'app va obrir, amb el shell a `estat.json` però sense pane (un shell sense fills no
    /// el diu), després d'un `cd` a algunes: el shell viu diu que són obertes, i es reconeixen pel pane de la foto a la carpeta
    /// del shell. La finestra no es duplica (abans, sortia com a finestra nova i «Obre-ho tot» obria cada pestanya dues vegades).
    @Test func lesPestanyesDeTerminalAmbElShellVivNoEsDupliquen() throws {
        let inicis = (0..<3).map { IniciProces(segons: 1_793_750_000 + Int64($0), microsegons: 7) }
        let terminal = ClaudePestanya(activat: false)
        func cas(_ noms: [String], ambCd: Set<String>, sourceLocation: SourceLocation = #_sourceLocation) throws {
            let seves = noms.enumerated().map { n, nom in pestanya(n + 1, nom, "/srv/\(nom)", claude: terminal) }
            let c = configuracio([("Servidors", seves)])
            let carpetes = noms.map { ambCd.contains($0) ? "/srv/\($0)/sub" : "/srv/\($0)" }
            let panes: [Character] = ["l", "d", "w"]
            let l = lectura([noms.indices.map { DeWarp(titol: noms[$0], carpeta: carpetes[$0], pane: pane(panes[$0])) }],
                            terminals: noms.indices.map { TerminalViu(pid: Int32(41 + $0), carpeta: carpetes[$0], inici: inicis[$0]) })
            var estat = EstatApp()
            for n in noms.indices {
                estat.pestanyes[id(n + 1)] = VincleEstat(origen: .llancament, vista: t0, shell: ShellRecordat(pid: Int32(41 + n), inici: inicis[n]))
            }
            let r = try #require(posada(c, l, estat: estat, sourceLocation: sourceLocation))
            #expect(r.esIgual && r.configuracio == c, "\(titols(r.configuracio))", sourceLocation: sourceLocation)
            #expect(r.vincles == Dictionary(uniqueKeysWithValues: noms.indices.map { (id($0 + 1), VincleImportat(pane: pane(panes[$0]))) }),
                    sourceLocation: sourceLocation)
        }
        try cas(["repo1", "repo2"], ambCd: ["repo1"])
        try cas(["notes"], ambCd: ["notes"])
        try cas(["logs", "db", "web"], ambCd: ["logs", "db"])
    }

    /// Si la carpeta no les distingeix (dos shells sense pane a la mateixa carpeta), el títol que l'app va posar a Warp: amb el
    /// shell viu, qualsevol coincidència és segura.
    @Test func ambElShellVivElTitolSolHiBasta() throws {
        let inici1 = IniciProces(segons: 1_793_750_000, microsegons: 1), inici2 = IniciProces(segons: 1_793_750_001, microsegons: 2)
        let terminal = ClaudePestanya(activat: false)
        let c = configuracio([("Eines", [pestanya(1, "repo1", "/x/repo1", claude: terminal), pestanya(2, "repo2", "/x/repo2", claude: terminal)])])
        let l = lectura([[DeWarp(titol: "repo1", carpeta: "/x/comu", pane: pane("a")), DeWarp(titol: "repo2", carpeta: "/x/comu", pane: pane("b"))]],
                        terminals: [TerminalViu(pid: 41, carpeta: "/x/comu", inici: inici1), TerminalViu(pid: 42, carpeta: "/x/comu", inici: inici2)])
        var estat = EstatApp()
        estat.pestanyes[id(1)] = VincleEstat(origen: .llancament, vista: t0, shell: ShellRecordat(pid: 41, inici: inici1))
        estat.pestanyes[id(2)] = VincleEstat(origen: .llancament, vista: t0, shell: ShellRecordat(pid: 42, inici: inici2))
        let r = try #require(posada(c, l, estat: estat))
        #expect(r.esIgual && r.configuracio == c, "\(titols(r.configuracio))")
    }

    /// La salvaguarda també mira els shells vius d'`estat.json`: una foto antiga que quadra pel nombre de terminals (T, oberta
    /// després de l'últim desat de Warp, sense fills; X, tancada després) no treu T ni afegeix X. No es toca res, i es diu quina.
    @Test func unaFotoAntigaQueQuadraNoTreuUnShellViu() {
        let inici1 = IniciProces(segons: 1_793_750_000, microsegons: 1)
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a"), pestanya(2, "T", "/x/t", claude: ClaudePestanya(activat: false))]),
                              ("Altra", [pestanya(3, "Z", "/x/z")])])
        var estat = lligades([1: pane("a"), 3: pane("z")])
        estat.pestanyes[id(2)] = VincleEstat(pane: pane("t"), origen: .llancament, vista: t0, shell: ShellRecordat(pid: 41, inici: inici1))
        let vius = [TerminalViu(pid: 40, carpeta: "/x/a", pane: pane("a")), TerminalViu(pid: 41, carpeta: "/x/t", inici: inici1)]
        // La foto porta A i una X feta a mà, que ja s'ha tancat; T no hi és.
        let ambX = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a")), DeWarp(titol: nil, carpeta: "/x/x", pane: pane("x"))]],
                           terminals: vius)
        #expect(ambX.finestresQuadrenAmbTerminals)
        #expect(calcula(c, ambX, estat: estat) == .noEsToca(.fotoIncompleta(lloc: "F1 › T")))
        // O Z, d'una altra finestra, que ja s'ha tancat.
        let ambZ = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a"))], [DeWarp(titol: "Z", carpeta: "/x/z", pane: pane("z"))]],
                           terminals: vius)
        #expect(calcula(c, ambZ, estat: estat) == .noEsToca(.fotoIncompleta(lloc: "F1 › T")))
    }

    /// Una finestra tancada no canvia per una coincidència de carpeta: una pestanya de Warp sense títol propi (feta a mà) té
    /// de títol el nom de la carpeta, i «el títol i la carpeta» vol dir només la carpeta. No compta per triar la finestra de
    /// Warp: la finestra de Warp és nova, i la tancada queda igual.
    @Test func unaCarpetaComunaNoCanviaUnaFinestraTancada() throws {
        // a. La finestra que Warp obre en arrencar, amb un `cd` a la carpeta de «WL» i dues pestanyes més.
        let wl = configuracio([("WL", [pestanya(1, "warp-launch", "/x/warp-launch")])])
        let arrencada = lectura([[DeWarp(titol: nil, carpeta: "/x/warp-launch", pane: pane("a")), DeWarp(titol: nil, carpeta: "/x/b", pane: pane("b")),
                                  DeWarp(titol: nil, carpeta: "/x/c", pane: pane("c"))]])
        let ra = try #require(posada(wl, arrencada))
        #expect(titols(ra.configuracio) == ["WL: warp-launch", "x: warp-launch, b, c"])
        #expect(ra.configuracio.finestres[0] == wl.finestres[0] && ra.configuracio.finestres[1].pestanyes.map(\.id) == [id(900), id(901), id(902)])
        // b. Una finestra feta a mà amb dues carpetes de «Projectes» i una altra.
        let projectes = configuracio([("Projectes", [pestanya(1, "repo1", "/x/repo1"), pestanya(2, "repo2", "/x/repo2"), pestanya(3, "repo3", "/x/repo3")])])
        let aMa = lectura([[DeWarp(titol: nil, carpeta: "/x/repo1", pane: pane("a")), DeWarp(titol: nil, carpeta: "/x/repo2", pane: pane("b")),
                            DeWarp(titol: nil, carpeta: "/x/altre", pane: pane("c"))]])
        let rb = try #require(posada(projectes, aMa))
        #expect(rb.configuracio.finestres[0] == projectes.finestres[0])
        #expect(rb.canvis.map(\.nom) == ["x"] && rb.canvis[0].nova)
        // Amb el títol que l'app hi va posar en obrir-la, sí que és la seva (sense cap lligam, com «Lliga amb Warp…»).
        let delApp = lectura([[DeWarp(titol: "repo1", carpeta: "/x/repo1", pane: pane("a")), DeWarp(titol: "repo2", carpeta: "/x/repo2", pane: pane("b")),
                               DeWarp(titol: nil, carpeta: "/x/altre", pane: pane("c"))]])
        let rc = try #require(posada(projectes, delApp))
        #expect(titols(rc.configuracio) == ["Projectes: repo1, repo2, altre"])
    }

    /// La conversa recordada, viva en una pestanya d'una finestra oberta (un `claude --continue` fet a mà, que reprèn la més
    /// recent de la carpeta), no treu la pestanya d'una finestra tancada: la de Warp és nova, i la tancada queda igual, també
    /// si només en té una.
    @Test func laConversaNoTreuResDUnaFinestraTancada() throws {
        for tancada in [[pestanya(2, "api", "/x/api"), pestanya(3, "web", "/x/web")], [pestanya(2, "api", "/x/api")]] {
            let c = configuracio([("Principal", [pestanya(1, "P", "/x/p")]), ("Feina", tancada)])
            let l = lectura([[DeWarp(titol: "P", carpeta: "/x/p", pane: pane("p")),
                              DeWarp(titol: nil, carpeta: "/x/api", pane: pane("q"), claude: claude("s-x", pane: pane("q"), carpeta: "/x/api"))]])
            var estat = lligades([1: pane("p")])
            estat.pestanyes[id(2)] = VincleEstat(sessio: "s-x", carpetaSessio: "/x/api", origen: .marca, vista: t0)
            let r = try #require(posada(c, l, estat: estat))
            #expect(r.configuracio.finestres[1] == c.finestres[1], "\(titols(r.configuracio))")
            #expect(r.configuracio.finestres[0].pestanyes.map(\.id) == [id(1), id(900)])
            #expect(r.canvis == [PosadaAlDiaWarp.Canvi(finestra: id(101), nom: "Principal", noves: 1)])
        }
        // Dins d'una finestra oberta, la conversa sí que reconeix la pestanya (la seva carpeta i les seves opcions es queden).
        let c = configuracio([("Principal", [pestanya(1, "P", "/x/p"), pestanya(2, "api", "/x/api")])])
        let l = lectura([[DeWarp(titol: "P", carpeta: "/x/p", pane: pane("p")),
                          DeWarp(titol: "Un altre", carpeta: "/y", pane: pane("q"), claude: claude("s-x", pane: pane("q"), carpeta: "/y"))]])
        var estat = lligades([1: pane("p")])
        estat.pestanyes[id(2)] = VincleEstat(sessio: "s-x", carpetaSessio: "/x/api", origen: .marca, vista: t0)
        let r = try #require(posada(c, l, estat: estat))
        #expect(r.esIgual && r.vincles[id(2)] == VincleImportat(pane: pane("q"), sessio: "s-x", carpetaSessio: "/y"))
    }

    /// La finestra que Warp obre en arrencar (només a `~`, sense Claude) no s'afegeix; sí que s'afegeix si hi arrenca un Claude
    /// (encara sense sessió) o si hi ha una pestanya de la configuració, que així no es perd.
    @Test func laFinestraAIniciNomesSiNoTeRes() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a")])])
        let foto = [[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a"))], [DeWarp(titol: nil, carpeta: inici, pane: pane("h"))]]
        let sola = try #require(posada(c, lectura(foto), estat: lligades([1: pane("a")])))
        #expect(sola.esIgual)
        // Un Claude que arrenca (el terminal ho diu, encara no ha escrit la sessió).
        let arrencant = lectura(foto, terminals: [TerminalViu(pid: 1, carpeta: "/x/a", pane: pane("a")),
                                                  TerminalViu(pid: 2, carpeta: inici, pane: pane("h"), claude: true)])
        let ambClaude = try #require(posada(c, arrencant, estat: lligades([1: pane("a")])))
        #expect(titols(ambClaude.configuracio) == ["F1: A", "Finestra 2: Pestanya 1"])
        // Una pestanya de la configuració a `~`, que ara és en una altra finestra de Warp: hi va, amb la finestra.
        let ambH = configuracio([("F1", [pestanya(1, "A", "/x/a"), pestanya(2, "Casa", inici, claude: ClaudePestanya(activat: false))])])
        let r = try #require(posada(ambH, lectura(foto), estat: lligades([1: pane("a"), 2: pane("h")])))
        #expect(titols(r.configuracio) == ["F1: A", "Finestra 2: Casa"])
        #expect(r.configuracio.finestres[1].pestanyes.map(\.id) == [id(2)])
    }

    /// Un Claude viu amb la marca d'una pestanya, a la seva carpeta, la reconeix, encara que `estat.json` no en sàpiga el pane
    /// i a Warp tingui un altre títol i una altra carpeta.
    @Test func perLaMarcaDelSeuClaude() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a"), pestanya(2, "B", "/x/b")])])
        let l = lectura([[DeWarp(titol: "B", carpeta: "/x/b", pane: pane("b")),
                          DeWarp(titol: "Canviat", carpeta: "/y", pane: pane("m"), claude: claude("s1", pane: pane("m"), carpeta: "/x/a", marca: id(1)))]])
        let r = try #require(posada(c, l, estat: lligades([2: pane("b")])))
        #expect(r.configuracio.finestres[0].pestanyes.map(\.id) == [id(2), id(1)])
        #expect(r.canvis == [PosadaAlDiaWarp.Canvi(finestra: id(101), nom: "F1", reordenada: true)])
        // A una altra carpeta, la marca també val si la pestanya de Warp té el seu títol (s'ha canviat la carpeta a l'editor).
        let ambElTitol = lectura([[DeWarp(titol: "B", carpeta: "/x/b", pane: pane("b")),
                                   DeWarp(titol: "A", carpeta: "/y", pane: pane("m"), claude: claude("s1", pane: pane("m"), carpeta: "/y", marca: id(1)))]])
        let r2 = try #require(posada(c, ambElTitol, estat: lligades([2: pane("b")])))
        #expect(r2.configuracio.finestres[0].pestanyes.map(\.id) == [id(2), id(1)])
    }

    /// Una línia de llançament tornada a executar des de l'historial (D16 desmentit) en una altra pestanya porta la marca de la
    /// pestanya que va obrir, a la carpeta d'aquesta: la marca no val, ni el pane que `ActualitzaEstat.amb` ja n'ha donat a la
    /// pestanya de la marca. Y es reconeix pel títol i la carpeta, i la finestra tancada queda igual.
    @Test func unaMarcaDeLHistorialNoMouRes() throws {
        let c = configuracio([("Principal", [pestanya(1, "A", "/x/a"), pestanya(2, "Y", "/x/y")]),
                              ("Tancada", [pestanya(3, "X", "/x/x")])])
        let l = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a")),
                          DeWarp(titol: "Y", carpeta: "/x/y", pane: pane("p"), claude: claude("s-y", pane: pane("p"), carpeta: "/x/y", marca: id(3)))]])
        // Com a l'app: abans, cada lectura posa al dia `estat.json` (la marca mana, i Y en perd el pane).
        let estat = ActualitzaEstat.amb(l, configuracio: c, estat: lligades([1: pane("a"), 2: pane("p")]), ara: t0)
        #expect(estat.pestanyes[id(3)]?.pane == pane("p") && estat.pestanyes[id(2)]?.pane == nil)
        let r = try #require(posada(c, l, estat: estat))
        #expect(titols(r.configuracio) == ["Principal: A, Y", "Tancada: X"])
        #expect(r.configuracio.finestres[0].pestanyes[1].id == id(2) && r.configuracio.finestres[1] == c.finestres[1])
        #expect(r.esIgual)
        #expect(r.vincles[id(2)]?.pane == pane("p"), "el lligam torna a Y")
    }

    // MARK: - Quan no es toca res

    /// Amb Warp tancat (la foto és l'última que va desar), amb una foto que pot ser antiga o sense les finestres de Warp, no es
    /// toca res.
    @Test func ambWarpTancatOUnaFotoVellaNoEsTocaRes() {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a")])])
        var l = lectura([[DeWarp(titol: nil, carpeta: "/x/nova", pane: pane("n"))]])
        l.warpObert = false
        #expect(calcula(c, l) == .noEsToca(.warpTancat))
        l.warpObert = nil
        #expect(calcula(c, l) == .noEsToca(.warpTancat))
        l.warpObert = true
        l.avisFoto = l.avisFinestresAntigues
        #expect(calcula(c, l) == .noEsToca(.fotoVella(tancadaFaPoc: false)))
        l.avisFoto = nil
        // El refresc no ha pogut demanar a Warp que desés (`settings.toml` acabava de canviar…): la foto és la d'abans.
        l.fotoSenseRefrescar = true
        #expect(calcula(c, l) == .noEsToca(.senseRefrescar))
        // 1.0.8: també si, a més, la foto no quadra i porta l'avís (abans guanyava la foto vella, «Warp no ha desat a
        // temps»): si l'app no ha pogut demanar el desat, no es pot dir que Warp no hagi desat.
        l.avisFoto = l.avisFinestresAntigues
        #expect(calcula(c, l) == .noEsToca(.senseRefrescar))
        l.avisFoto = nil
        l.fotoSenseRefrescar = nil
        l.warpDesaFinestres = false
        #expect(calcula(c, l) == .noEsToca(.senseFinestres))
    }

    /// El cas real del 07/12/2026 amb la 1.0.7: la foto de Warp té 4 finestres i 49 panes, i hi ha 56 terminals vius (els 7 de
    /// més són de després de la foto: no s'ha tancat res). Warp no ha desat en tot el refresc, perquè l'autor s'ha quedat a
    /// l'editor (`fotoSenseCanvis`): el motiu és que Warp no ha desat, i el text no diu que calgui esperar 1 minut. Si Warp sí
    /// que ha desat i encara sobren terminals, la foto desada no quadra (`fotoDesadaNoQuadra`); si no se sap, el text d'abans.
    @Test func siWarpNoHaDesatNoDiuQueCalEsperar() {
        func paneN(_ n: Int) -> String { String(format: "%032d", n) }
        let foto = [13, 12, 12, 12].enumerated().map { f, quantes in
            (0..<quantes).map { DeWarp(titol: "T\(f)-\($0)", carpeta: "/x/f\(f)/p\($0)", pane: paneN(f * 100 + $0)) }
        }
        let c = configuracio([("F1", [pestanya(1, "T0-0", "/x/f0/p0")])])
        var l = lectura(foto)
        #expect(l.finestres.count == 4 && l.terminals.count == 49)
        l.terminals += (0..<7).map { TerminalViu(pid: Int32(2000 + $0), carpeta: "/x/nova/p\($0)", pane: paneN(900 + $0)) }
        #expect(l.terminals.count == 56 && !l.finestresQuadrenAmbTerminals)

        // Com la deixa el refresc (`RefrescWarp`): amb `fotoSenseCanvis` i, després, l'avís de la foto.
        l.fotoSenseCanvis = true
        l.avisFoto = l.avisFinestresAntigues
        #expect(calcula(c, l) == .noEsToca(.warpNoHaDesat))
        let text = PosadaAlDiaWarp.Motiu.warpNoHaDesat.description
        #expect(text == "Warp no ha desat les finestres: la configuració no s'ha canviat. Warp només les desa quan hi fas alguna "
            + "cosa: torna-ho a provar i, mentre l'app llegeix, passa a Warp o canvia-hi de finestra.")
        #expect(!text.contains("1 minut") && !text.contains("a temps"))
        #expect(!text.contains("pestanya") && !text.lowercased().contains("clic"), "ni «canvia de pestanya» ni «fes clic»")

        l.fotoSenseCanvis = false
        l.avisFoto = l.avisFinestresAntigues
        #expect(calcula(c, l) == .noEsToca(.fotoDesadaNoQuadra(tancadaFaPoc: true)))
        l.fotoSenseCanvis = nil
        l.avisFoto = l.avisFinestresAntigues
        #expect(calcula(c, l) == .noEsToca(.fotoVella(tancadaFaPoc: true)))

        // Sense l'avís (una lectura que no ve del refresc), la salvaguarda dels terminals diu el mateix: 7 terminals de més
        // que no diuen el seu pane (sense fills).
        var senseAvis = lectura(foto)
        senseAvis.terminals += (0..<7).map { TerminalViu(pid: Int32(2000 + $0)) }
        senseAvis.fotoSenseCanvis = true
        #expect(calcula(c, senseAvis) == .noEsToca(.warpNoHaDesat))
        senseAvis.fotoSenseCanvis = false
        #expect(calcula(c, senseAvis) == .noEsToca(.fotoDesadaNoQuadra(tancadaFaPoc: true)))
        senseAvis.fotoSenseCanvis = nil
        #expect(calcula(c, senseAvis) == .noEsToca(.fotoVella(tancadaFaPoc: true)))
        // Si la foto quadra, `fotoSenseCanvis` no impedeix res: no hi havia res per desar.
        var quadra = lectura(foto)
        quadra.fotoSenseCanvis = true
        guard case .posada = calcula(c, quadra) else {
            Issue.record("havia de posar-la al dia")
            return
        }
    }

    /// Warp ha desat durant el refresc, o fa poc, i la foto encara no quadra (`fotoSenseCanvis` a `false`; revisió de la
    /// 1.0.8): el bàner no pot dir «Warp no ha desat les finestres a temps», que és el contrari del que ha passat i del que
    /// diu l'avís del menú («Les finestres que Warp ha desat no quadren…»). Diu que la foto no quadra i, només si sobren
    /// terminals (una pestanya acabada de tancar, que Warp manté 1 minut), que cal esperar. No s'accepta cap foto que abans
    /// es refusés: només canvia el motiu.
    @Test func siWarpHaDesatIEncaraNoQuadraElBanerNoDiuQueNoHaDesat() {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a"), pestanya(2, "B", "/x/b")])])
        // Un terminal de més que panes a la foto: com una pestanya acabada de tancar.
        var sobren = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a"))]],
                             terminals: [TerminalViu(pid: 1, carpeta: "/x/a", pane: pane("a")), TerminalViu(pid: 2)])
        sobren.fotoSenseCanvis = false
        // Menys terminals que panes (la foto encara porta una pestanya que ja no té terminal): no quadra, i no hi ha res per
        // esperar.
        var falten = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a")), DeWarp(titol: "B", carpeta: "/x/b", pane: pane("b"))]],
                             terminals: [TerminalViu(pid: 1, carpeta: "/x/a", pane: pane("a"))])
        falten.fotoSenseCanvis = false
        #expect(!sobren.finestresQuadrenAmbTerminals && !falten.finestresQuadrenAmbTerminals)

        let casos: [(LecturaWarp, PosadaAlDiaWarp.Motiu, String)] = [
            (sobren, .fotoDesadaNoQuadra(tancadaFaPoc: true), """
                La foto de Warp no quadra amb el que hi ha obert: la configuració no s'ha canviat. Si acabes de tancar alguna \
                pestanya o finestra a Warp, espera 1 minut i torna-ho a provar: Warp la manté aquest temps per si la vols recuperar.
                """),
            (falten, .fotoDesadaNoQuadra(tancadaFaPoc: false),
             "La foto de Warp no quadra amb el que hi ha obert: la configuració no s'ha canviat."),
        ]
        for (base, motiu, text) in casos {
            // Amb l'avís de la foto, com la deixa el refresc (`RefrescWarp`), i sense (la salvaguarda dels terminals).
            var ambAvis = base
            ambAvis.avisFoto = ambAvis.avisFinestresAntigues
            for l in [base, ambAvis] {
                #expect(calcula(c, l) == .noEsToca(motiu))
            }
            #expect(motiu.description == text)
            // Ni el bàner ni l'avís (el menú de la icona i els fulls d'importar i de lligar) no diuen que Warp no ha desat.
            let avis = base.avisFinestresAntigues
            #expect(avis.hasPrefix("Les finestres que Warp ha desat no quadren amb el que hi ha obert"), "\(avis)")
            for dit in [motiu.description, avis] {
                #expect(!dit.contains("no ha desat") && !dit.contains("a temps"), "\(dit)")
                #expect(!dit.contains("passa a Warp"), "no demana el gest: Warp ja ha desat")
            }
        }
        // En cada llengua: la primera frase és la de la foto que no quadra, no la de «Warp no ha desat les finestres a temps»;
        // i la segona, la mateixa de `fotoVella`, amb el separador de la llengua (en japonès i en xinès, cap).
        for llengua in Idioma.llenguesDisponibles {
            Idioma.$deProva.withValue(llengua) {
                let senseEsperar = PosadaAlDiaWarp.Motiu.fotoDesadaNoQuadra(tancadaFaPoc: false).description
                let esperant = PosadaAlDiaWarp.Motiu.fotoDesadaNoQuadra(tancadaFaPoc: true).description
                let aTemps = PosadaAlDiaWarp.Motiu.fotoVella(tancadaFaPoc: false).description
                let aTempsEsperant = PosadaAlDiaWarp.Motiu.fotoVella(tancadaFaPoc: true).description
                #expect(senseEsperar == PosadaAlDiaWarp.Motiu.fotoIncompleta(lloc: nil).description, "\(llengua)")
                #expect(senseEsperar != aTemps && !esperant.hasPrefix(aTemps), "\(llengua): \(esperant)")
                #expect(esperant == senseEsperar + aTempsEsperant.dropFirst(aTemps.count), "\(llengua): \(esperant)")
                #expect(esperant.count > senseEsperar.count, "\(llengua)")
            }
        }
        Idioma.$deProva.withValue("en") {
            #expect(PosadaAlDiaWarp.Motiu.fotoDesadaNoQuadra(tancadaFaPoc: true).description == "Warp's snapshot doesn't match what "
                + "is open: the configuration hasn't changed. If you've just closed a tab or a window in Warp, wait 1 minute and try "
                + "again: Warp keeps it that long in case you want it back.")
        }

        // Sense saber si Warp ha desat (`nil`), el motiu d'abans; i si se sap que no (`true`), que Warp no ha desat.
        var noSeSap = sobren
        noSeSap.fotoSenseCanvis = nil
        #expect(calcula(c, noSeSap) == .noEsToca(.fotoVella(tancadaFaPoc: true)))
        var noHaDesat = sobren
        noHaDesat.fotoSenseCanvis = true
        #expect(calcula(c, noHaDesat) == .noEsToca(.warpNoHaDesat))
    }

    /// El motiu al registre de l'app (1.0.8): un codi fix per motiu, en ASCII, que no canvia amb la llengua i no porta el nom
    /// de cap pestanya.
    @Test func elCodiDeCadaMotiuPerAlRegistre() {
        let motius: [PosadaAlDiaWarp.Motiu] = [.senseFinestres, .warpTancat, .senseRefrescar, .warpNoHaDesat,
                                               .fotoDesadaNoQuadra(tancadaFaPoc: false), .fotoDesadaNoQuadra(tancadaFaPoc: true),
                                               .fotoVella(tancadaFaPoc: false), .fotoVella(tancadaFaPoc: true),
                                               .fotoIncompleta(lloc: "F1 › Secreta"), .fotoIncompleta(lloc: nil)]
        let codis = motius.map(\.codi)
        #expect(codis == ["sense-finestres", "warp-tancat", "sense-refrescar", "warp-no-ha-desat", "foto-desada-no-quadra",
                          "foto-desada-no-quadra-tancada-fa-poc", "foto-vella", "foto-vella-tancada-fa-poc", "foto-incompleta",
                          "foto-incompleta"])
        #expect(Set(codis).count == codis.count - 1, "un codi per motiu (els dos de la foto incompleta, el mateix)")
        for codi in codis {
            #expect(codi.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || $0 == "-" }, "\(codi)")
        }
        Idioma.$deProva.withValue("ja") {
            #expect(motius.map(\.codi) == codis)
        }
    }

    /// Si s'acaba de tancar una pestanya, Warp en manté el shell 1 minut (docs/fets-verificats.md, «Processos»): hi ha més
    /// terminals vius que panes a la foto, i el text diu que cal esperar, en lloc de només que Warp no ha desat a temps.
    @Test func unaPestanyaTancadaFaPocDiuQueCalEsperar() {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a"), pestanya(2, "B", "/x/b")])])
        var l = lectura([[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a"))]],
                        terminals: [TerminalViu(pid: 1, carpeta: "/x/a", pane: pane("a")), TerminalViu(pid: 2, carpeta: "/x/b", pane: pane("b"))])
        l.avisFoto = l.avisFinestresAntigues
        let sortida = calcula(c, l, estat: lligades([1: pane("a"), 2: pane("b")]))
        #expect(sortida == .noEsToca(.fotoVella(tancadaFaPoc: true)))
        #expect(PosadaAlDiaWarp.Motiu.fotoVella(tancadaFaPoc: true).description == "Warp no ha desat les finestres a temps: la "
            + "configuració no s'ha canviat. Si acabes de tancar alguna pestanya o finestra a Warp, espera 1 minut i torna-ho a "
            + "provar: Warp la manté aquest temps per si la vols recuperar.")
        #expect(PosadaAlDiaWarp.Motiu.fotoVella(tancadaFaPoc: false).description
            == "Warp no ha desat les finestres a temps: la configuració no s'ha canviat.")
    }

    /// La salvaguarda: si una pestanya oberta, segons els processos, no surt a la foto, no es toca res, i es diu quina és. Mai no
    /// es treu una pestanya oberta per una foto incompleta.
    @Test func laSalvaguardaDeLaFotoIncompleta() {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a"), pestanya(2, "B", "/x/b")])])
        let estat = lligades([1: pane("a"), 2: pane("b")])
        let foto = [[DeWarp(titol: "A", carpeta: "/x/a", pane: pane("a"))]]
        // El terminal de B és viu, però la foto no el porta.
        let ambB = lectura(foto, terminals: [TerminalViu(pid: 1, carpeta: "/x/a", pane: pane("a")),
                                             TerminalViu(pid: 2, carpeta: "/x/b", pane: pane("b"))])
        #expect(calcula(c, ambB, estat: estat) == .noEsToca(.fotoIncompleta(lloc: "F1 › B")))
        // El Claude de B, amb la seva marca, és viu dins de Warp en un pane que la foto no porta.
        var ambClaude = lectura(foto)
        ambClaude.sessionsSensePestanya = [claude("s-b", pane: pane("q"), carpeta: "/x/b", marca: id(2))]
        #expect(calcula(c, ambClaude, estat: estat) == .noEsToca(.fotoIncompleta(lloc: "F1 › B")))
        // Un terminal de més, sense pane conegut (sense fills): la foto no quadra amb els terminals.
        let unDeMes = lectura(foto, terminals: [TerminalViu(pid: 1, carpeta: "/x/a", pane: pane("a")), TerminalViu(pid: 2)])
        #expect(calcula(c, unDeMes, estat: estat) == .noEsToca(.fotoVella(tancadaFaPoc: true)))
        // Amb la foto completa, B és tancada.
        guard case let .posada(r) = calcula(c, lectura(foto), estat: estat) else {
            Issue.record("havia de posar-la al dia")
            return
        }
        #expect(titols(r.configuracio) == ["F1: A"])
    }

    // MARK: - El text

    /// La línia del resultat, en català i en anglès: cada finestra entre parèntesis, les finestres noves al final, i les comes,
    /// els punts i comes i els parèntesis de la llengua.
    @Test func elText() {
        let canvis = [PosadaAlDiaWarp.Canvi(finestra: id(1), nom: "Principal", noves: 3, tancades: 1),
                      PosadaAlDiaWarp.Canvi(finestra: id(2), nom: "liquats-OT", noves: 1),
                      PosadaAlDiaWarp.Canvi(finestra: id(3), nom: "Feina", arribades: 2, sortides: 1, reordenada: true),
                      PosadaAlDiaWarp.Canvi(finestra: id(4), nom: "GitHub-Personal 2", nova: true, noves: 4)]
        let r = PosadaAlDiaWarp.Resultat(configuracio: Configuracio(), vincles: [:], canvis: canvis, origens: [:], notes: [])
        #expect(r.descripcio == "Configuració posada al dia amb Warp: «Principal» (3 pestanyes noves i 1 pestanya tancada); "
            + "«liquats-OT» (1 pestanya nova); «Feina» (2 pestanyes vingudes d'una altra finestra i 1 pestanya passada a una "
            + "altra finestra; ordre canviat); 1 finestra nova, «GitHub-Personal 2».")
        #expect(r.resum == "Configuració posada al dia amb Warp: 4 finestres canviades.")
        // Només l'ordre: sense enumeració.
        let nomesOrdre = PosadaAlDiaWarp.Resultat(configuracio: Configuracio(), vincles: [:], canvis: [
            PosadaAlDiaWarp.Canvi(finestra: id(1), nom: "F1", reordenada: true)], origens: [:], notes: [])
        #expect(nomesOrdre.descripcio == "Configuració posada al dia amb Warp: «F1» (ordre canviat).")
        #expect(nomesOrdre.resum == "Configuració posada al dia amb Warp: 1 finestra canviada.")
        Idioma.$deProva.withValue("en") {
            #expect(r.descripcio == "Configuration updated from Warp: “Principal” (3 new tabs and 1 closed tab); "
                + "“liquats-OT” (1 new tab); “Feina” (2 tabs from another window and 1 tab moved to another window; order "
                + "changed); 1 new window, “GitHub-Personal 2”.")
            #expect(r.resum == "Configuration updated from Warp: 4 windows changed.")
            #expect(PosadaAlDiaWarp.Resultat(configuracio: Configuracio(), vincles: [:], canvis: [], origens: [:], notes: [])
                .descripcio == "The configuration already matches Warp.")
            #expect(PosadaAlDiaWarp.Motiu.fotoIncompleta(lloc: "F1 › B").description
                == "Warp's snapshot doesn't include “F1 › B”, which is open: the configuration hasn't changed.")
        }
        Idioma.$deProva.withValue("ja") {
            #expect(r.descripcio.hasPrefix("Warpに合わせて構成を更新しました：“Principal”（"))
            #expect(r.descripcio.hasSuffix("。"))
        }
        #expect(PosadaAlDiaWarp.Motiu.warpTancat.description == "Warp és tancat: la configuració no s'ha canviat.")
        #expect(PosadaAlDiaWarp.Motiu.senseFinestres.description.hasPrefix(LecturaWarp.senseFinestres))
        // 1.0.8: Warp no ha desat. Dues frases, amb l'espai de la llengua (en japonès, cap).
        Idioma.$deProva.withValue("en") {
            #expect(PosadaAlDiaWarp.Motiu.warpNoHaDesat.description == "Warp hasn't saved its windows: the configuration hasn't "
                + "changed. Warp only saves them when you do something in it: try again and, while Warp Launch is reading, "
                + "switch to Warp or switch windows in it.")
        }
        Idioma.$deProva.withValue("ja") {
            let text = PosadaAlDiaWarp.Motiu.warpNoHaDesat.description
            #expect(text.hasPrefix("Warpはウインドウを保存していません：構成は変更されていません。Warpは、"))
            #expect(text.hasSuffix("。") && !text.contains("。 "))
        }
    }

    /// Decisió 4: què fer si el permís ja surt activat. Diu quina llista (Privacitat i seguretat en té diverses amb «−») i amb
    /// quina ordre es torna a provar.
    @Test func elTextDelPermis() {
        #expect(ErrorLectura.siElPermisJaHiEsActivat == "Si el permís ja hi és activat, treu Warp Launch de la llista d'Arxius i "
            + "carpetes amb «−», fes «Actualitza l'estat de Warp» i torna'l a activar.")
        Idioma.$deProva.withValue("en") {
            #expect(ErrorLectura.siElPermisJaHiEsActivat == "If the permission is already on, remove Warp Launch from the Files & "
                + "Folders list with “−”, choose “Refresh Warp Status” and turn it back on.")
        }
        // El diagnòstic, en anglès, també ho diu.
        #expect(Diagnostic.siElPermisJaHiEsActivat.contains("take Warp Launch off the Files and Folders list with “−”"))
    }
}

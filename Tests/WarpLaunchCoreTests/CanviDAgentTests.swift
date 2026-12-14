import Foundation
import Testing
@testable import WarpLaunchCore

// «Actualitza l'estat de Warp» i l'agent que corre a una pestanya que ja és de la configuració (1.1.10, D23, a, revisada per
// l'autor el 14/12/2026): «la pestanya de JDE CLI es de codex i a warp launch posa Claude després d'actualitzar». Lectures
// inventades: cap Warp, Claude ni Codex de debò, i les carpetes no existeixen (la ruta canònica és la mateixa).

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
private let t0 = Date(timeIntervalSince1970: 1_793_750_400)
private let inici = "/Users/prova"
private func pane(_ lletra: Character) -> String { String(repeating: lletra, count: 32) }
private let conversaCodex = "019b0000-0000-7000-8000-00000000000a"

private func codex(_ pid: Int32 = 500, sessio: String? = conversaCodex, carpeta: String, pane: String) -> SessioCodex {
    SessioCodex(pid: pid, sessionId: sessio, carpeta: carpeta, iniciada: t0, ordre: ["codex", "--yolo"], paneUUID: pane,
                dinsDeWarp: true)
}

private func claude(_ sessio: String, pane: String, carpeta: String) -> SessioClaude {
    SessioClaude(pid: 100, sessionId: sessio, carpeta: carpeta, iniciada: t0, ordre: ["claude"], opcions: OpcionsClaude(),
                 paneUUID: pane, dinsDeWarp: true)
}

private func panell(_ uuid: String, _ carpeta: String, claude: SessioClaude? = nil, codex: SessioCodex? = nil) -> PaneLlegit {
    PaneLlegit(uuid: uuid, carpeta: carpeta, origenCarpeta: .pane, carpetaExisteix: true, claude: claude,
               codex: codex, carpetaCodexExisteix: codex == nil ? nil : true)
}

/// Warp obert, amb la foto fresca, una finestra: un terminal viu per pane, que en diu el pane.
private func lectura(_ pestanyes: [(titol: String?, panes: [PaneLlegit])], terminals: [TerminalViu]? = nil) -> LecturaWarp {
    var l = LecturaWarp(finestres: [
        FinestraLlegida(numero: 1, pestanyaActiva: 0, pestanyes: pestanyes.enumerated().map { posicio, p in
            PestanyaLlegida(posicio: posicio, titol: p.titol, color: nil, panes: p.panes)
        }),
    ], sessionsSensePestanya: [], avisos: [])
    let panes = l.finestres.flatMap(\.pestanyes).flatMap(\.panes)
    l.sessionsCodex = panes.compactMap(\.codex)
    l.warpObert = true
    l.warpDesaFinestres = true
    l.terminals = terminals ?? panes.enumerated().map { i, p in
        TerminalViu(pid: Int32(1000 + i), carpeta: p.carpeta, pane: p.uuid, claude: p.claude != nil, codex: p.codex != nil,
                    pidCodex: p.codex?.pid)
    }
    return l
}

/// Les opcions de Claude que la pestanya ha de conservar.
private let opcions = ClaudePestanya(model: "opus", esforc: "high", saltaPermisos: true)

private func configuracio(_ pestanyes: [Pestanya], plantilla: ClaudePestanya = .perOmissio) -> Configuracio {
    Configuracio(plantilla: plantilla, finestres: [Finestra(id: id(101), nom: "Feina", pestanyes: pestanyes)])
}

/// L'estat amb el pane de cada pestanya i, si es diu, la conversa de Claude que recordava.
private func lligades(_ panes: [Int: String], sessio: [Int: String] = [:]) -> EstatApp {
    EstatApp(pestanyes: Dictionary(uniqueKeysWithValues: panes.map {
        (id($0.key), VincleEstat(pane: $0.value, sessio: sessio[$0.key], origen: .importacio, vista: t0))
    }))
}

private final class Ids {
    var seguent = 900
    func nou() -> UUID {
        defer { seguent += 1 }
        return id(seguent)
    }
}

private func posada(_ c: Configuracio, _ l: LecturaWarp, estat: EstatApp, codexRecordats: [UUID: CodexPestanya] = [:],
                    sourceLocation: SourceLocation = #_sourceLocation) -> PosadaAlDiaWarp.Resultat? {
    switch PosadaAlDiaWarp.calcula(c, lectura: l, estat: estat, inici: inici, codexRecordats: codexRecordats, nouId: Ids().nou) {
    case let .posada(resultat): return resultat
    case let .noEsToca(motiu):
        Issue.record("no s'ha tocat: \(motiu)", sourceLocation: sourceLocation)
        return nil
    }
}

@Suite struct CanviDAgentTests {
    /// El cas de l'autor (14/12/2026, amb la 1.1.9): una pestanya de Claude a la configuració, i al seu pane hi corre `codex
    /// --yolo`. Passa a Codex (continuant la conversa), amb el bloc de Claude desactivat i les seves opcions; la finestra compta
    /// com a canviada (el bàner ja no diu «ja és igual que Warp»), amb la nota de la pestanya; i el lligam porta la conversa de
    /// Codex, que és la que reprendria. La de Claude es queda a `estat.json`, per si la pestanya hi torna.
    @Test func elCasDeLAutorPassaACodex() throws {
        let jde = Pestanya(id: id(1), titol: "JDE CLI", carpeta: "/x/jde", claude: opcions)
        let altra = Pestanya(id: id(2), titol: "Altra", carpeta: "/x/altra", claude: opcions)
        let c = configuracio([jde, altra])
        let l = lectura([("JDE CLI", [panell(pane("a"), "/x/jde", codex: codex(carpeta: "/x/jde", pane: pane("a")))]),
                         ("Altra", [panell(pane("b"), "/x/altra", claude: claude("s-b", pane: pane("b"), carpeta: "/x/altra"))])])
        let estat = lligades([1: pane("a"), 2: pane("b")], sessio: [1: "s-claude-vella", 2: "s-b"])
        let r = try #require(posada(c, l, estat: estat))

        let pestanyes = r.configuracio.finestres[0].pestanyes
        #expect(pestanyes.map(\.id) == [id(1), id(2)])
        var esperada = opcions
        esperada.activat = false
        #expect(pestanyes[0] == Pestanya(id: id(1), titol: "JDE CLI", carpeta: "/x/jde", claude: esperada,
                                         codex: CodexPestanya(continua: true)))
        #expect(pestanyes[0].agent == .codex)
        #expect(pestanyes[1] == altra, "on ja hi corre el seu agent, no canvia")
        #expect(!r.esIgual)
        #expect(r.canvis == [PosadaAlDiaWarp.Canvi(finestra: id(101), nom: "Feina", agents: 1)])
        #expect(r.descripcio == "Configuració posada al dia amb Warp: «Feina» (1 pestanya passada a un altre agent).")
        #expect(r.resum == "Configuració posada al dia amb Warp: 1 finestra canviada.")
        #expect(r.notes.map(\.description) == [
            "Feina › JDE CLI: hi corre Codex; passa de Claude Code a Codex (les opcions de Claude es conserven, desactivades)",
        ])
        #expect(r.notes.first?.lloc?.pestanya == id(1))
        #expect(r.vincles == [id(1): VincleImportat(pane: pane("a"), sessioCodex: conversaCodex, carpetaSessioCodex: "/x/jde")])

        // Desat a `estat.json`: la conversa de Codex, i la de Claude que ja hi era, sense tocar.
        let desat = ActualitzaEstat.lliga(r.vincles, estat: estat, ara: t0)
        #expect(desat.pestanyes[id(1)]?.sessioCodex == conversaCodex)
        #expect(desat.pestanyes[id(1)]?.sessio == "s-claude-vella")
        #expect(desat.pestanyes[id(1)]?.pane == pane("a"))
    }

    /// De Codex a Claude: Claude s'activa amb les opcions que la pestanya conservava, i Codex se'n va. Si la pestanya no tenia
    /// cap opció de Claude (un fitxer sense el bloc `claude`), les de sèrie, i no les de la plantilla de pestanyes noves (1.1.12:
    /// fins a la 1.1.11, la plantilla; vegeu `deClaudeDeSerieACodexIAClaudeNoAgafaLaPlantilla`). El lligam porta la conversa de
    /// Claude. Les opcions de Codex que se'n van, a `codexDeixats`, perquè l'editor les recordi.
    @Test func deCodexAClaude() throws {
        var conservades = opcions
        conservades.activat = false
        let ambOpcions = Pestanya(id: id(1), titol: "A", carpeta: "/x/a", claude: conservades, codex: CodexPestanya(continua: false))
        let senseOpcions = Pestanya(id: id(2), titol: "B", carpeta: "/x/b", claude: .nomesTerminal, codex: CodexPestanya())
        var plantilla = ClaudePestanya(model: "sonnet", esforc: "max")
        plantilla.nom = "no es copia"
        let c = configuracio([ambOpcions, senseOpcions], plantilla: plantilla)
        let l = lectura([("A", [panell(pane("a"), "/x/a", claude: claude("s-a", pane: pane("a"), carpeta: "/x/a"))]),
                         ("B", [panell(pane("b"), "/x/b", claude: claude("s-b", pane: pane("b"), carpeta: "/x/b"))])])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a"), 2: pane("b")])))
        let pestanyes = r.configuracio.finestres[0].pestanyes
        #expect(pestanyes[0] == Pestanya(id: id(1), titol: "A", carpeta: "/x/a", claude: opcions))
        #expect(pestanyes[1] == Pestanya(id: id(2), titol: "B", carpeta: "/x/b", claude: .perOmissio))
        #expect(pestanyes[1].claude.nom == nil && pestanyes[1].claude.model == nil && pestanyes[1].claude.esforc == nil)
        #expect(r.codexDeixats == [id(1): CodexPestanya(continua: false), id(2): CodexPestanya()])
        #expect(r.canvis == [PosadaAlDiaWarp.Canvi(finestra: id(101), nom: "Feina", agents: 2)])
        #expect(r.descripcio == "Configuració posada al dia amb Warp: «Feina» (2 pestanyes passades a un altre agent).")
        #expect(r.notes.map(\.description) == [
            "Feina › A: hi corre Claude Code; passa de Codex a Claude Code",
            "Feina › B: hi corre Claude Code; passa de Codex a Claude Code",
        ])
        #expect(r.vincles[id(1)] == VincleImportat(pane: pane("a"), sessio: "s-a", carpetaSessio: "/x/a"))
        #expect(r.vincles[id(2)] == VincleImportat(pane: pane("b"), sessio: "s-b", carpetaSessio: "/x/b"))
    }

    /// Revisió de la 1.1.10 i la 1.1.11: una pestanya de Claude amb les opcions de sèrie passa a Codex (el bloc queda igual que
    /// `.nomesTerminal`) i després torna a Claude. Torna amb les seves opcions, les de sèrie, i no amb les de la plantilla de
    /// pestanyes noves: si la plantilla porta «Salta els permisos», la pestanya no l'ha d'agafar sense que ningú ho triï.
    @Test func deClaudeDeSerieACodexIAClaudeNoAgafaLaPlantilla() throws {
        let a = Pestanya(id: id(1), titol: "A", carpeta: "/x/a", claude: .perOmissio)
        let plantilla = ClaudePestanya(esforc: "max", ultracode: true, saltaPermisos: true)
        let c = configuracio([a], plantilla: plantilla)
        let estat = lligades([1: pane("a")])
        let ambCodex = lectura([("A", [panell(pane("a"), "/x/a", codex: codex(carpeta: "/x/a", pane: pane("a")))])])
        let r1 = try #require(posada(c, ambCodex, estat: estat))
        let deCodex = r1.configuracio.finestres[0].pestanyes[0]
        #expect(deCodex.agent == .codex)
        #expect(deCodex.claude == .nomesTerminal, "les opcions de sèrie, desactivades: el bloc és igual que només terminal")

        let ambClaude = lectura([("A", [panell(pane("a"), "/x/a", claude: claude("s-a", pane: pane("a"), carpeta: "/x/a"))])])
        let r2 = try #require(posada(r1.configuracio, ambClaude, estat: estat))
        let tornada = r2.configuracio.finestres[0].pestanyes[0]
        #expect(tornada == a, "torna amb les opcions de sèrie, com era")
        #expect(!tornada.claude.saltaPermisos && !tornada.claude.ultracode && tornada.claude.esforc == nil)
    }

    /// Revisió de la 1.1.10 i la 1.1.11: una pestanya de Codex amb «Continua la conversa» desactivat passa a Claude i després
    /// torna a Codex, totes dues vegades amb «Actualitza l'estat de Warp». La primera torna les opcions de Codex a
    /// `codexDeixats` (el format no les pot desar), i la segona, amb les que l'editor recorda (`codexRecordats`), les hi torna:
    /// no reprèn la conversa contra el que s'havia triat. Sense res recordat, les de sèrie.
    @Test func deCodexAClaudeIACodexConservaLesOpcionsDeCodex() throws {
        let a = Pestanya(id: id(1), titol: "A", carpeta: "/x/a", claude: opcions.desactivat, codex: CodexPestanya(continua: false))
        let c = configuracio([a])
        let estat = lligades([1: pane("a")])
        let ambClaude = lectura([("A", [panell(pane("a"), "/x/a", claude: claude("s-a", pane: pane("a"), carpeta: "/x/a"))])])
        let r1 = try #require(posada(c, ambClaude, estat: estat))
        #expect(r1.configuracio.finestres[0].pestanyes[0].agent == .claude)
        #expect(r1.codexDeixats == [id(1): CodexPestanya(continua: false)])

        let ambCodex = lectura([("A", [panell(pane("a"), "/x/a", codex: codex(carpeta: "/x/a", pane: pane("a")))])])
        let r2 = try #require(posada(r1.configuracio, ambCodex, estat: estat, codexRecordats: r1.codexDeixats))
        #expect(r2.configuracio.finestres[0].pestanyes[0] == a)
        #expect(r2.codexDeixats.isEmpty)
        let r3 = try #require(posada(r1.configuracio, ambCodex, estat: estat))
        #expect(r3.configuracio.finestres[0].pestanyes[0].codex == CodexPestanya(continua: true))
    }

    /// Una pestanya «Només terminal» on ara corre un agent no canvia (com ja passava amb Claude; pregunta oberta a l'autor,
    /// D23, a). Ni amb Codex ni amb Claude.
    @Test func unaPestanyaNomesTerminalNoCanvia() throws {
        let a = Pestanya(id: id(1), titol: "A", carpeta: "/x/a", claude: ClaudePestanya(activat: false, model: "opus"))
        let b = Pestanya(id: id(2), titol: "B", carpeta: "/x/b", claude: .nomesTerminal)
        let c = configuracio([a, b])
        let l = lectura([("A", [panell(pane("a"), "/x/a", codex: codex(carpeta: "/x/a", pane: pane("a")))]),
                         ("B", [panell(pane("b"), "/x/b", claude: claude("s-b", pane: pane("b"), carpeta: "/x/b"))])])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a"), 2: pane("b")])))
        #expect(r.configuracio == c)
        #expect(r.esIgual && r.notes.isEmpty)
        #expect(r.descripcio == "La configuració ja és igual que Warp.")
    }

    /// Sense cap agent viu al pane, no canvia res: ni una pestanya de Claude ni una de Codex. Tampoc si només el terminal diu
    /// que hi corre Codex (no se'n té la sessió: no és segur).
    @Test func senseAgentViuNoCanvia() throws {
        let deClaude = Pestanya(id: id(1), titol: "A", carpeta: "/x/a", claude: opcions)
        let deCodex = Pestanya(id: id(2), titol: "B", carpeta: "/x/b", claude: .nomesTerminal, codex: CodexPestanya())
        let c = configuracio([deClaude, deCodex])
        let l = lectura([("A", [panell(pane("a"), "/x/a")]), ("B", [panell(pane("b"), "/x/b")])])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a"), 2: pane("b")])))
        #expect(r.configuracio == c && r.esIgual)

        let terminals = [TerminalViu(pid: 1, carpeta: "/x/a", pane: pane("a"), codex: true, pidCodex: 9),
                         TerminalViu(pid: 2, carpeta: "/x/b", pane: pane("b"), claude: true)]
        let r2 = try #require(posada(c, lectura([("A", [panell(pane("a"), "/x/a")]), ("B", [panell(pane("b"), "/x/b")])],
                                                terminals: terminals),
                                     estat: lligades([1: pane("a"), 2: pane("b")])))
        #expect(r2.configuracio == c && r2.esIgual)
    }

    /// Una pestanya de Warp dividida, amb un pane de Claude i un de Codex: mana el primer (D23, b), com a la importació. Una de
    /// Claude amb el Codex al primer pane passa a Codex, i el lligam, al pane de Codex; una de Codex amb el Claude al primer,
    /// a Claude. Amb el mateix agent al primer pane, no canvia.
    @Test func ambClaudeICodexManaElPrimerPane() throws {
        let deClaude = Pestanya(id: id(1), titol: "A", carpeta: "/x/a", claude: opcions)
        let deCodex = Pestanya(id: id(2), titol: "B", carpeta: "/x/b", claude: opcions.desactivat, codex: CodexPestanya())
        let igual = Pestanya(id: id(3), titol: "C", carpeta: "/x/c", claude: opcions)
        let c = configuracio([deClaude, deCodex, igual])
        let l = lectura([
            ("A", [panell(pane("d"), "/x/a", codex: codex(501, carpeta: "/x/a", pane: pane("d"))),
                   panell(pane("a"), "/x/a", claude: claude("s-a", pane: pane("a"), carpeta: "/x/a"))]),
            ("B", [panell(pane("b"), "/x/b", claude: claude("s-b", pane: pane("b"), carpeta: "/x/b")),
                   panell(pane("e"), "/x/b", codex: codex(502, carpeta: "/x/b", pane: pane("e")))]),
            ("C", [panell(pane("c"), "/x/c", claude: claude("s-c", pane: pane("c"), carpeta: "/x/c")),
                   panell(pane("f"), "/x/c", codex: codex(503, carpeta: "/x/c", pane: pane("f")))]),
        ])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a"), 2: pane("e"), 3: pane("c")])))
        let pestanyes = r.configuracio.finestres[0].pestanyes
        #expect(pestanyes.map(\.agent) == [.codex, .claude, .claude])
        #expect(pestanyes[2] == igual)
        #expect(r.vincles[id(1)] == VincleImportat(pane: pane("d"), sessioCodex: conversaCodex, carpetaSessioCodex: "/x/a"))
        #expect(r.vincles[id(2)] == VincleImportat(pane: pane("b"), sessio: "s-b", carpetaSessio: "/x/b"))
        #expect(r.vincles[id(3)] == nil)
        #expect(r.canvis == [PosadaAlDiaWarp.Canvi(finestra: id(101), nom: "Feina", agents: 2)])
    }

    /// El text del bàner amb altres canvis a la mateixa finestra: l'agent, després de les finestres, i abans de l'ordre.
    @Test func elTextDelBaner() {
        let r = PosadaAlDiaWarp.Resultat(configuracio: Configuracio(), vincles: [:], canvis: [
            PosadaAlDiaWarp.Canvi(finestra: id(1), nom: "Feina", noves: 1, sortides: 1, reordenada: true, agents: 3),
            PosadaAlDiaWarp.Canvi(finestra: id(2), nom: "Casa", agents: 1),
        ], origens: [:], notes: [])
        #expect(r.descripcio == """
            Configuració posada al dia amb Warp: «Feina» (1 pestanya nova, 1 pestanya passada a una altra finestra i \
            3 pestanyes passades a un altre agent; ordre canviat); «Casa» (1 pestanya passada a un altre agent).
            """)
        #expect(r.resum == "Configuració posada al dia amb Warp: 2 finestres canviades.")
    }

    /// «Lliga amb Warp…» no canvia la configuració: una pestanya de Claude lligada a un pane on corre Codex es queda de Claude,
    /// i el lligam desa la conversa de Codex al costat de la de Claude que ja recordava. No és cap estat incoherent: cada agent
    /// té la seva conversa, i la pestanya reprèn la del seu (la de Claude) fins que «Actualitza l'estat de Warp» la passa a
    /// Codex, i llavors reprèn la de Codex.
    @Test func lligarNoCanviaLAgent() throws {
        let jde = Pestanya(id: id(1), titol: "JDE CLI", carpeta: "/x/jde", claude: opcions)
        let c = configuracio([jde])
        let l = lectura([("JDE CLI", [panell(pane("a"), "/x/jde", codex: codex(carpeta: "/x/jde", pane: pane("a")))])])
        var estat = EstatApp()
        estat.pestanyes[id(1)] = VincleEstat(sessio: "s-claude-vella", origen: .importacio, vista: t0)
        let proposta = LligamWarp.proposa(c, lectura: l, estat: estat, inici: inici)
        let parella = try #require(proposta.parelles.first)
        #expect(parella.pestanya == jde && parella.criteri == .titolICarpeta)
        let lligat = ActualitzaEstat.lliga(proposta.vincles(), estat: estat, ara: t0)
        #expect(lligat.pestanyes[id(1)]?.pane == pane("a"))
        #expect(lligat.pestanyes[id(1)]?.sessio == "s-claude-vella")
        #expect(lligat.pestanyes[id(1)]?.sessioCodex == conversaCodex)

        // Després, «Actualitza l'estat de Warp» la passa a Codex.
        let r = try #require(posada(c, l, estat: lligat))
        #expect(r.configuracio.finestres[0].pestanyes[0].agent == .codex)
    }
}

private extension ClaudePestanya {
    var desactivat: ClaudePestanya {
        var c = self
        c.activat = false
        return c
    }
}

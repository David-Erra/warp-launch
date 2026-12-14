import Foundation
import Testing
@testable import WarpLaunchCore

// Pestanyes de Codex a la importació, a «Actualitza l'estat de Warp», a «Lliga amb Warp…», als avisos i al text del CLI
// (1.1.7). Lectures inventades: cap Warp, Claude ni Codex de debò, i les carpetes no existeixen (la ruta canònica és la mateixa).

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
private let t0 = Date(timeIntervalSince1970: 1_793_750_400)
private let inici = "/Users/prova"
private func pane(_ lletra: Character) -> String { String(repeating: lletra, count: 32) }
private let conversaA = "019b0000-0000-7000-8000-00000000000a"
private let conversaB = "019b0000-0000-7000-8000-00000000000b"

private func codex(_ pid: Int32 = 500, sessio: String? = conversaA, carpeta: String?, pane: String?,
                   ordre: [String] = ["codex", "--dangerously-bypass-approvals-and-sandbox"], marca: UUID? = nil,
                   dinsDeWarp: Bool = true) -> SessioCodex {
    SessioCodex(pid: pid, sessionId: sessio, carpeta: carpeta, iniciada: t0, ordre: ordre, paneUUID: pane,
                dinsDeWarp: dinsDeWarp, marca: marca)
}

private func claude(_ sessio: String, pane: String, carpeta: String, marca: UUID? = nil) -> SessioClaude {
    SessioClaude(pid: 100, sessionId: sessio, carpeta: carpeta, iniciada: t0, ordre: ["claude"], opcions: OpcionsClaude(),
                 paneUUID: pane, dinsDeWarp: true, marca: marca)
}

private func panell(_ uuid: String, _ carpeta: String, claude: SessioClaude? = nil, codex: SessioCodex? = nil,
                    codexExisteix: Bool? = nil) -> PaneLlegit {
    PaneLlegit(uuid: uuid, carpeta: carpeta, origenCarpeta: .pane, carpetaExisteix: true, claude: claude,
               codex: codex, carpetaCodexExisteix: codex == nil ? nil : codexExisteix ?? true)
}

/// Una lectura amb una pestanya de Warp per cada llista de panes, totes a la mateixa finestra si no se'n diuen més.
private func lectura(_ finestres: [[(titol: String?, panes: [PaneLlegit])]], codex: [SessioCodex] = [],
                     terminals: [TerminalViu]? = nil) -> LecturaWarp {
    var l = LecturaWarp(finestres: finestres.enumerated().map { n, pestanyes in
        FinestraLlegida(numero: n + 1, pestanyaActiva: 0, pestanyes: pestanyes.enumerated().map { posicio, p in
            PestanyaLlegida(posicio: posicio, titol: p.titol, color: nil, panes: p.panes)
        })
    }, sessionsSensePestanya: [], avisos: [])
    l.sessionsCodex = codex
    l.warpObert = true
    l.warpDesaFinestres = true
    let panes = l.finestres.flatMap(\.pestanyes).flatMap(\.panes)
    l.terminals = terminals ?? panes.enumerated().map { i, p in
        TerminalViu(pid: Int32(1000 + i), carpeta: p.carpeta, pane: p.uuid, claude: p.claude != nil, codex: p.codex != nil,
                    pidCodex: p.codex?.pid)
    }
    return l
}

private final class Ids {
    var seguent = 900
    func nou() -> UUID {
        defer { seguent += 1 }
        return id(seguent)
    }
}

private func importa(_ l: LecturaWarp) -> Importacio {
    Importador.importa(l, inici: inici, plantilla: .perOmissio, nouId: Ids().nou)
}

private func pestanya(_ n: Int, _ titol: String, _ carpeta: String, codex: CodexPestanya? = nil) -> Pestanya {
    Pestanya(id: id(n), titol: titol, carpeta: carpeta, claude: ClaudePestanya(activat: codex == nil), codex: codex)
}

private func configuracio(_ finestres: [(String, [Pestanya])]) -> Configuracio {
    Configuracio(plantilla: .perOmissio, finestres: finestres.enumerated().map { n, f in
        Finestra(id: id(101 + n), nom: f.0, pestanyes: f.1)
    })
}

private func lligades(_ panes: [Int: String]) -> EstatApp {
    EstatApp(pestanyes: Dictionary(uniqueKeysWithValues: panes.map { (id($0.key), VincleEstat(pane: $0.value, origen: .importacio, vista: t0)) }))
}

private func posada(_ c: Configuracio, _ l: LecturaWarp, estat: EstatApp = EstatApp(),
                    sourceLocation: SourceLocation = #_sourceLocation) -> PosadaAlDiaWarp.Resultat? {
    switch PosadaAlDiaWarp.calcula(c, lectura: l, estat: estat, inici: inici, nouId: Ids().nou) {
    case let .posada(resultat): return resultat
    case let .noEsToca(motiu):
        Issue.record("no s'ha tocat: \(motiu)", sourceLocation: sourceLocation)
        return nil
    }
}

@Suite struct ImportarCodexTests {
    // MARK: - La importació

    /// On hi corre Codex, la pestanya és de Codex: continua la conversa, Claude hi queda apagat amb les opcions de la plantilla,
    /// i el lligam porta la conversa de Codex (no la de Claude). Les xifres la compten a part, i no com a només terminal.
    @Test func unaPestanyaAmbCodexEsDeCodex() throws {
        let l = lectura([[("Repo", [panell(pane("a"), "/x/repo", codex: codex(carpeta: "/x/repo", pane: pane("a")))]),
                          ("Altre", [panell(pane("b"), "/x/altre")])]])
        let importacio = importa(l)
        let pestanyes = importacio.configuracio.finestres.flatMap(\.pestanyes)
        let p = try #require(pestanyes.first)
        #expect(p.agent == .codex && p.codex == CodexPestanya(continua: true) && !p.claude.activat)
        #expect(p.carpeta == "/x/repo" && p.titol == "Repo")
        #expect(importacio.origens[p.id] == .codex)
        #expect(importacio.vincles[p.id] == VincleImportat(pane: pane("a"), sessioCodex: conversaA, carpetaSessioCodex: "/x/repo"))
        #expect(importacio.notes.isEmpty, "\(importacio.notes)")
        #expect(importacio.configuracio.versioNecessaria == 2)
        let resum = importacio.resum
        #expect(resum == ResumImportacio(finestres: 1, pestanyes: 2, ambSessio: 0, senseClaude: 1, senseClaudeObert: 1,
                                         saltenPermisos: 0, ambCodex: 1))
        #expect(resum.descripcio == "1 finestra · 2 pestanyes · 0 amb Claude · 1 amb Codex · 1 només terminal (1 sense Claude obert)")
        // Sense Codex, la descripció és la d'abans.
        #expect(ResumImportacio(finestres: 1, pestanyes: 1, ambSessio: 0, senseClaude: 1, senseClaudeObert: 0,
                                saltenPermisos: 0).descripcio == "1 finestra · 1 pestanya · 0 amb Claude · 1 només terminal")
    }

    /// Les regles de la carpeta són les de Claude, amb la del procés de Codex: si Warp és a `~`, mana la de Codex; si Codex és
    /// en una carpeta que no existeix i Warp a `~`, la pestanya queda a `~` i només terminal.
    @Test func laCarpetaDeCodex() throws {
        let aInici = importa(lectura([[(nil, [panell(pane("a"), inici, codex: codex(carpeta: "/x/repo", pane: pane("a")))])]]))
        let p = try #require(aInici.configuracio.finestres.first?.pestanyes.first)
        #expect(p.carpeta == "/x/repo" && p.agent == .codex && p.titol == "repo")
        #expect(aInici.notes.map(\.description) == ["x › repo: Warp diu «/Users/prova», però Codex corre a «/x/repo»; es fa servir la de Codex"])

        let diferents = importa(lectura([[("A", [panell(pane("a"), "/x/a", codex: codex(carpeta: "/x/b", pane: pane("a")))])]]))
        let d = try #require(diferents.configuracio.finestres.first?.pestanyes.first)
        #expect(d.carpeta == "/x/b")
        #expect(diferents.notes.map(\.description).first?.hasSuffix("Warp diu «/x/a» i Codex «/x/b»; es fa servir la de Codex (comprova-ho)") == true)
        // La carpeta de Warp, per a l'avís de «Per revisar».
        #expect(diferents.vincles[d.id]?.carpetaWarp == "/x/a")

        let perduda = importa(lectura([[(nil, [panell(pane("a"), inici, codex: codex(carpeta: "/x/perduda", pane: pane("a")),
                                                      codexExisteix: false)])]]))
        let q = try #require(perduda.configuracio.finestres.first?.pestanyes.first)
        #expect(q.carpeta == inici && q.esNomesTerminal && q.codex == nil)
        #expect(perduda.origens[q.id] == .carpetaInici)
        #expect(perduda.notes.count == 1)
        #expect(perduda.notes.first?.description.hasSuffix("Warp diu «/Users/prova» i Codex «/x/perduda», que no existeix; es queda a la carpeta d'inici, només terminal (comprova-ho)") == true)
    }

    /// Les opcions del Codex viu no es desen (decisió 3), i es diu: el primer missatge, `resume <id>`, les opcions, si no anava
    /// sense permisos i si no se sap quina conversa té.
    @Test func lesNotesDelCodexViu() throws {
        func notes(_ ordre: [String], sessio: String? = conversaA) -> [String] {
            importa(lectura([[("A", [panell(pane("a"), "/x/a", codex: codex(sessio: sessio, carpeta: "/x/a", pane: pane("a"),
                                                                            ordre: ordre))])]])).notes.map(\.description)
        }
        #expect(notes(["codex", "--yolo"]).isEmpty)
        #expect(notes(["codex", "--yolo", "-m", "gpt-5", "fes", "proves"]) == [
            "x › A: la sessió es va obrir amb el missatge «fes proves»; no es desa (s'enviaria a cada obertura)",
            "x › A: Codex es va obrir amb «-m gpt-5»; no es desa (les pestanyes de Codex s'obren sempre sense opcions, sense permisos ni sandbox)",
        ])
        #expect(notes(["codex", "resume", "--dangerously-bypass-approvals-and-sandbox", conversaA]) == [
            "x › A: la sessió es va obrir amb «resume» (una conversa concreta); es desa només que continua",
        ])
        #expect(notes(["codex"]) == [
            "x › A: Codex no anava sense permisos; la pestanya s'obrirà sense permisos ni sandbox, com totes les de Codex",
        ])
        #expect(notes(["codex", "--yolo"], sessio: nil) == [
            "x › A: hi corre Codex, però no se sap quina conversa té; en tornar-la a obrir, es reprendrà la més recent de la carpeta",
        ])
    }

    /// Una pestanya dividida amb un pane de Claude i un de Codex: mana el primer (D23, b, provisional), i la nota diu que es
    /// perd l'altre.
    @Test func unaPestanyaAmbClaudeICodexManaElPrimer() throws {
        let ambClaude = claude("s-1", pane: pane("c"), carpeta: "/x/a")
        let ambCodex = codex(carpeta: "/x/a", pane: pane("d"))
        let primerCodex = importa(lectura([[("A", [panell(pane("t"), "/x/a"), panell(pane("d"), "/x/a", codex: ambCodex),
                                                   panell(pane("c"), "/x/a", claude: ambClaude)])]]))
        let p = try #require(primerCodex.configuracio.finestres.first?.pestanyes.first)
        #expect(p.agent == .codex)
        #expect(primerCodex.vincles[p.id]?.pane == pane("d") && primerCodex.vincles[p.id]?.sessio == nil)
        // Es perd el Claude: la nota és la d'abans.
        #expect(primerCodex.notes.map(\.description) == [
            "x › A: pestanya dividida en 3 panes; només s'importa el principal, i es perd 1 sessió de Claude",
        ])
        let primerClaude = importa(lectura([[("A", [panell(pane("c"), "/x/a", claude: ambClaude),
                                                    panell(pane("d"), "/x/a", codex: ambCodex)])]]))
        let q = try #require(primerClaude.configuracio.finestres.first?.pestanyes.first)
        #expect(q.agent == .claude && q.codex == nil)
        #expect(primerClaude.vincles[q.id]?.sessioCodex == nil)
        #expect(primerClaude.notes.map(\.description) == [
            "x › A: pestanya dividida en 2 panes; només s'importa el principal, i es perd 1 sessió de Claude o de Codex",
        ])
        // Sense cap Codex, la nota és la d'abans.
        let nomesClaude = importa(lectura([[("A", [panell(pane("c"), "/x/a", claude: ambClaude), panell(pane("e"), "/x/a")])]]))
        #expect(nomesClaude.notes.map(\.description) == ["x › A: pestanya dividida en 2 panes; només s'importa el principal"])
    }

    /// 1.1.11: la concordança, en català: «es perd 1 sessió», però «es perden 2 sessions» (abans, «es perd 2 sessions»), amb
    /// Codex i sense. En les altres llengües, cada forma del plural ja porta el verb.
    @Test func lesSessionsQueEsPerdenConcorden() {
        let lloc = Lloc(pestanya: UUID(), text: "x › A")
        #expect(NotaImportacio.panesDescartatsAmbCodex(lloc, panes: 3, sessions: 2).description
            == "x › A: pestanya dividida en 3 panes; només s'importa el principal, i es perden 2 sessions de Claude o de Codex")
        #expect(NotaImportacio.panesDescartats(lloc, panes: 3, sessions: 2).description
            == "x › A: pestanya dividida en 3 panes; només s'importa el principal, i es perden 2 sessions de Claude")
        #expect(NotaImportacio.panesDescartatsAmbCodex(lloc, panes: 2, sessions: 1).description
            == "x › A: pestanya dividida en 2 panes; només s'importa el principal, i es perd 1 sessió de Claude o de Codex")
        Idioma.$deProva.withValue("es") {
            #expect(NotaImportacio.panesDescartatsAmbCodex(lloc, panes: 3, sessions: 2).description.hasSuffix(
                "y se pierden 2 sesiones de Claude o de Codex"))
        }
        Idioma.$deProva.withValue("en") {
            #expect(NotaImportacio.panesDescartatsAmbCodex(lloc, panes: 3, sessions: 2).description.hasSuffix(
                "and 2 Claude or Codex sessions are lost"))
        }
    }

    /// Un Codex viu que no és al pane de cap pestanya de la foto no s'importa, i es diu, amb les pestanyes de la seva carpeta
    /// que queden només terminal.
    @Test func unCodexSensePestanya() {
        let sol = codex(600, carpeta: "/x/a", pane: nil, dinsDeWarp: false)
        let alPane = codex(601, carpeta: "/x/b", pane: pane("b"))
        let l = lectura([[("A", [panell(pane("a"), "/x/a")]), ("B", [panell(pane("b"), "/x/b", codex: alPane)])]],
                        codex: [sol, alPane, codex(602, carpeta: nil, pane: nil, dinsDeWarp: false)])
        #expect(importa(l).notes.map(\.description) == [
            "sessió de Codex a «/x/a»: no s'importa (corre fora de Warp, o dins de tmux); a la mateixa carpeta hi ha «x › A», que queda només terminal",
        ])
    }

    // MARK: - «Actualitza l'estat de Warp»

    /// Una finestra de Warp nova amb només un Codex a `~` no és buida (abans, el pas 5 només mirava Claude): s'afegeix, amb la
    /// pestanya de Codex. També si el Codex només el diu el terminal.
    @Test func unaFinestraAmbCodexAIniciSAfegeix() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a")])])
        let foto: [[(titol: String?, panes: [PaneLlegit])]] = [
            [("A", [panell(pane("a"), "/x/a")])],
            [(nil, [panell(pane("h"), inici, codex: codex(carpeta: inici, pane: pane("h")))])],
        ]
        let r = try #require(posada(c, lectura(foto), estat: lligades([1: pane("a")])))
        #expect(r.configuracio.finestres.count == 2)
        let nova = try #require(r.configuracio.finestres.last?.pestanyes.first)
        #expect(nova.agent == .codex && nova.carpeta == inici)
        #expect(r.origens[nova.id] == .codex)
        #expect(r.vincles[nova.id]?.sessioCodex == conversaA)
        #expect(r.canvis.last?.nova == true)

        // Només el terminal sap que hi corre Codex (encara no se'n sap la sessió).
        let nomesTerminal: [[(titol: String?, panes: [PaneLlegit])]] = [[("A", [panell(pane("a"), "/x/a")])], [(nil, [panell(pane("h"), inici)])]]
        let terminals = [TerminalViu(pid: 1, carpeta: "/x/a", pane: pane("a")),
                         TerminalViu(pid: 2, carpeta: inici, pane: pane("h"), codex: true, pidCodex: 9)]
        let r2 = try #require(posada(c, lectura(nomesTerminal, terminals: terminals), estat: lligades([1: pane("a")])))
        #expect(r2.configuracio.finestres.count == 2)
        // Sense cap agent, com abans, no.
        let buida = try #require(posada(c, lectura(nomesTerminal), estat: lligades([1: pane("a")])))
        #expect(buida.esIgual)
    }

    /// Una pestanya nova on corre Codex entra com a Codex; una que ja és a la configuració, de Claude, on ara hi corre Codex,
    /// passa a Codex. Fins a la 1.1.9 no canviava d'agent (D23, a, provisional); l'autor la revisa el 14/12/2026 (1.1.10), i la
    /// prova ara diu el contrari. El cas sencer, a `CanviDAgentTests`.
    @Test func unaPestanyaQueJaHiEsPassaALAgentQueHiCorre() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a")])])
        let l = lectura([[("A", [panell(pane("a"), "/x/a", codex: codex(carpeta: "/x/a", pane: pane("a")))]),
                          ("B", [panell(pane("b"), "/x/b", codex: codex(501, sessio: conversaB, carpeta: "/x/b", pane: pane("b")))])]])
        let r = try #require(posada(c, l, estat: lligades([1: pane("a")])))
        let pestanyes = try #require(r.configuracio.finestres.first?.pestanyes)
        #expect(pestanyes.map(\.agent) == [.codex, .codex])
        #expect(pestanyes[0].id == id(1) && pestanyes[0].titol == "A" && pestanyes[0].carpeta == "/x/a")
        #expect(r.vincles[id(1)]?.sessioCodex == conversaA)
        #expect(r.vincles[pestanyes[1].id]?.sessioCodex == conversaB)
    }

    /// Un Codex viu amb la marca d'una pestanya, a la seva carpeta, la reconeix encara que `estat.json` no en sàpiga el pane i
    /// a Warp tingui un altre títol. I la salvaguarda també compta els Codex: un Codex dins de Warp en un pane que la foto no té
    /// vol dir que la foto és incompleta.
    @Test func perLaMarcaDelSeuCodex() throws {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a", codex: CodexPestanya()), pestanya(2, "B", "/x/b")])])
        let l = lectura([[("B", [panell(pane("b"), "/x/b")]),
                          ("Canviat", [panell(pane("m"), "/y", codex: codex(carpeta: "/x/a", pane: pane("m"), marca: id(1)))])]])
        let r = try #require(posada(c, l, estat: lligades([2: pane("b")])))
        #expect(r.configuracio.finestres[0].pestanyes.map(\.id) == [id(2), id(1)])

        var incompleta = lectura([[("A", [panell(pane("a"), "/x/a")]), ("B", [panell(pane("b"), "/x/b")])]])
        incompleta.sessionsCodex = [codex(carpeta: "/x/a", pane: pane("z"), marca: id(1))]
        switch PosadaAlDiaWarp.calcula(c, lectura: incompleta, estat: EstatApp(), inici: inici, nouId: Ids().nou) {
        case let .noEsToca(motiu): #expect(motiu == .fotoIncompleta(lloc: "F1 › A"))
        case .posada: Issue.record("una foto sense el pane del Codex no es pot fer servir")
        }
    }

    // MARK: - «Lliga amb Warp…»

    /// La conversa de Codex que recorda la pestanya, viva en un pane, la lliga (criteri `conversa`), i el lligam en porta la
    /// conversa de Codex. Un Codex viu amb la marca de la pestanya la dona per lligada.
    @Test func lligaPerLaConversaDeCodex() throws {
        let c = configuracio([("F1", [pestanya(1, "Feina", "/x/feina", codex: CodexPestanya()), pestanya(2, "Casa", "/x/casa")])])
        let l = lectura([[("Altre", [panell(pane("a"), "/x/altre", codex: codex(carpeta: "/x/altre", pane: pane("a")))]),
                          ("Casa", [panell(pane("c"), "/x/casa")])]])
        var estat = EstatApp()
        estat.pestanyes[id(1)] = VincleEstat(origen: .importacio, vista: t0, sessioCodex: conversaA)
        let proposta = LligamWarp.proposa(c, lectura: l, estat: estat, inici: inici)
        let parella = try #require(proposta.parelles.first { $0.id == id(1) })
        #expect(parella.criteri == .conversa && parella.pane == pane("a"))
        #expect(parella.codex?.sessionId == conversaA && parella.claude == nil)
        #expect(proposta.vincles()[id(1)] == VincleImportat(pane: pane("a"), sessioCodex: conversaA, carpetaSessioCodex: "/x/altre"))
        // La conversa de Claude recordada no lliga amb un Codex que per casualitat tingués el mateix id.
        var nomesClaude = EstatApp()
        nomesClaude.pestanyes[id(1)] = VincleEstat(sessio: conversaA, origen: .importacio, vista: t0)
        #expect(LligamWarp.proposa(c, lectura: l, estat: nomesClaude, inici: inici).parelles.first { $0.id == id(1) }?.criteri != .conversa)

        // Amb la marca, ja és lligada.
        let ambMarca = lectura([[("Altre", [panell(pane("a"), "/x/feina", codex: codex(carpeta: "/x/feina", pane: pane("a"), marca: id(1)))]),
                                 ("Casa", [panell(pane("c"), "/x/casa")])]])
        let p2 = LligamWarp.proposa(c, lectura: ambMarca, estat: EstatApp(), inici: inici)
        #expect(p2.jaLligades == 1 && !p2.parelles.contains { $0.id == id(1) })
    }

    // MARK: - Els avisos

    /// Una pestanya de Codex no té cap avís de Claude («Claude és apagat», les opcions): només els de la carpeta.
    @Test func elsAvisosDUnaPestanyaDeCodex() {
        func avisos(_ carpeta: String) -> [Avis.Tipus] {
            var claude = ClaudePestanya(modePermisos: "yolo")
            claude.activat = false
            return Validacio.avisos(Pestanya(id: id(1), titol: "A", carpeta: carpeta, claude: claude, codex: CodexPestanya()),
                                    inici: inici, carpetaExisteix: { $0 == "/x/a" }).map(\.tipus)
        }
        #expect(avisos("/x/a") == [])
        #expect(avisos(inici) == [.carpetaInici])
        #expect(avisos("/x/perduda") == [.carpetaNoExisteix])
    }

    /// L'avís de la carpeta de l'últim Codex, com el de Claude, i cadascun només a la seva pestanya.
    @Test func lAvisDeLaCarpetaDeCodex() {
        let deCodex = Pestanya(id: id(1), titol: "A", carpeta: "/x/a", claude: .nomesTerminal, codex: CodexPestanya())
        let deClaude = Pestanya(id: id(1), titol: "A", carpeta: "/x/a", claude: ClaudePestanya())
        let vincle = VincleEstat(sessio: "s", carpetaSessio: "/x/c", origen: .importacio, vista: t0, sessioCodex: conversaA,
                                 carpetaSessioCodex: "/x/b")
        func avis(_ p: Pestanya, warp: String? = nil) -> Avis? {
            Validacio.avisCarpetaDeLAgent(p, vincle: vincle, carpetaWarp: warp, inici: inici, carpetaExisteix: { _ in true })
        }
        #expect(avis(deCodex)?.tipus == .carpetesDiferentsCodex(warp: nil, codex: "/x/b", actual: "/x/a"))
        #expect(avis(deCodex)?.description == "L'últim Codex d'aquesta pestanya corria a «/x/b», no a aquesta carpeta (comprova-ho)")
        #expect(avis(deCodex)?.gravetat == .avis)
        #expect(avis(deClaude)?.tipus == .carpetesDiferents(warp: nil, claude: "/x/c", actual: "/x/a"))
        #expect(Validacio.avisCarpetaDeCodex(deClaude, vincle: vincle, carpetaWarp: nil, inici: inici, carpetaExisteix: { _ in true }) == nil)
        let ambWarp = Pestanya(id: id(1), titol: "A", carpeta: "/x/b", claude: .nomesTerminal, codex: CodexPestanya())
        #expect(avis(ambWarp, warp: "/x/w")?.description == "Warp diu «/x/w» i Codex corre a «/x/b»: es fa servir la de Codex (comprova-ho)")
        // A la carpeta de l'últim Codex, cap.
        #expect(avis(ambWarp) == nil)
    }

    // MARK: - El CLI

    /// `warp-launch importa`: la pestanya de Codex diu d'on surt, i les ordres de Codex surten a part de les de Claude.
    @Test func elTextDelCLI() {
        let c = configuracio([("F1", [pestanya(1, "A", "/x/a", codex: CodexPestanya()), pestanya(2, "B", "/x/b"),
                                      pestanya(3, "C", "/x/c", codex: CodexPestanya(continua: false))])])
        let text = InformeConfiguracio.text(c, avisos: AvisosConfiguracio(), origens: [id(1): .codex], inici: inici)
        #expect(text.contains("   1  A · /x/a · Codex, de la seva sessió\n"))
        #expect(text.contains("   3  C · /x/c · Codex\n"))
        #expect(text.contains("Ordres de Claude:\n   1  claude\n"))
        #expect(text.contains("Ordres de Codex:\n   2  codex --dangerously-bypass-approvals-and-sandbox\n"))
    }
}

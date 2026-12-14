import Foundation
import Testing
@testable import WarpLaunchCore

// Obrir pestanyes de Codex (1.1.5): l'ordre (`OrdreCodex`), el pla (`PlaObertura`), la confirmació (`ConfirmacioObertura`) i el
// resultat (`ExecucioObertura`). Funcions pures, amb lectures i converses fictícies: cap no llegeix ni executa Codex.

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
private let t0 = Date(timeIntervalSince1970: 1_793_750_400)  // 04/11/2026 00:00:00Z
private let inici = "/Users/prova"
private func pane(_ lletra: Character) -> String { String(repeating: lletra, count: 32) }
/// Converses de Codex (UUID en minúscules, com les guardades).
private func conv(_ n: Int) -> String { String(format: "0199a000-0000-7000-8000-%012d", n) }

private func codex(_ n: Int, carpeta: String? = nil, continua: Bool = true) -> Pestanya {
    // Les opcions de Claude, conservades però desactivades: en bypass, perquè es vegi que `EntornClaude` no s'hi aplica.
    var claude = ClaudePestanya(saltaPermisos: true)
    claude.activat = false
    return Pestanya(id: id(n), titol: "C\(n)", carpeta: carpeta ?? "/x/c\(n)", claude: claude,
                    codex: CodexPestanya(continua: continua))
}

private func claude(_ n: Int, carpeta: String? = nil) -> Pestanya {
    Pestanya(id: id(n), titol: "T\(n)", carpeta: carpeta ?? "/x/t\(n)", claude: ClaudePestanya(saltaPermisos: true))
}

private func finestra(_ pestanyes: [Pestanya]) -> Finestra { Finestra(id: id(100), nom: "feina", pestanyes: pestanyes) }

private func viu(_ pid: Int32, sessio: String? = nil, carpeta: String? = "/x/c1", pane: String? = nil, marca: UUID? = nil,
                 dinsDeWarp: Bool = true, iniciada: Date? = t0, desDInici: [String] = []) -> SessioCodex {
    SessioCodex(pid: pid, sessionId: sessio, carpeta: carpeta, iniciada: iniciada, ordre: ["codex"], paneUUID: pane,
                dinsDeWarp: dinsDeWarp, marca: marca, conversesDesDInici: desDInici)
}

private func lectura(codex: [SessioCodex] = [], terminals: [TerminalViu] = [], desaFinestres: Bool? = nil,
                     finestres: [FinestraLlegida] = []) -> LecturaWarp {
    LecturaWarp(finestres: finestres, sessionsSensePestanya: [], avisos: [], warpObert: true, terminals: terminals,
                warpDesaFinestres: desaFinestres, sessionsCodex: codex)
}

private func entrada(_ lectura: LecturaWarp, estat: EstatApp = EstatApp(),
                     recents: [String: [LectorTranscripcions.Recent]] = [:], guardades: Set<String> = [],
                     enCurs: [String: UUID] = [:], entornClaude: String? = nil) -> EntradaObertura {
    EntradaObertura(lectura: lectura, estat: estat, inici: inici, ara: t0, carpetaExisteix: { _ in true },
                    transcripcio: { _, _ in .enlloc }, confianca: nil, conversesEnCurs: enCurs, entornClaude: entornClaude,
                    conversesRecentsCodex: { recents[$0] ?? [] }, transcripcioCodex: { guardades.contains($0) })
}

private func recent(_ n: Int, fa hores: Double = 1) -> LectorTranscripcions.Recent {
    LectorTranscripcions.Recent(id: conv(n), darrerMissatge: t0.addingTimeInterval(-hores * 3600))
}

private func vincle(pane: String? = nil, sessio: String? = nil, sessioCodex: String? = nil,
                    shell: ShellRecordat? = nil) -> VincleEstat {
    VincleEstat(pane: pane, sessio: sessio, origen: .marca, vista: t0, shell: shell, sessioCodex: sessioCodex)
}

private func tipus(_ pla: Pla) -> [AvisObertura.Tipus] { pla.avisos.map(\.tipus) }

@Suite struct ObrirCodexTests {
    // MARK: L'ordre

    /// Decisió 3: sempre sense permisos ni sandbox, sense cap opció més. Represa amb `resume` i l'id; mai `--last` ni `resume`
    /// sense id; sense `-C` (la carpeta la posa el fitxer de Warp).
    @Test func lOrdreDeCodex() throws {
        let nova = try OrdreCodex.argv(CodexPestanya(), repren: nil)
        #expect(nova == ["codex", "--dangerously-bypass-approvals-and-sandbox"])
        let represa = try OrdreCodex.argv(CodexPestanya(), repren: conv(1))
        #expect(represa == ["codex", "resume", "--dangerously-bypass-approvals-and-sandbox", conv(1)])
        // Sense `continua`, la conversa no compta.
        #expect(try OrdreCodex.argv(CodexPestanya(continua: false), repren: conv(1)) == nova)
        // Un UUID en majúscules, en minúscules (com les converses guardades).
        #expect(try OrdreCodex.argv(CodexPestanya(), repren: conv(1).uppercased())?.last == conv(1))
        #expect(try OrdreCodex.argv(nil, repren: conv(1)) == nil)
        for argv in [nova, represa] {
            #expect(!(argv ?? []).contains { $0 == "--last" || $0 == "-C" || $0 == "--cd" })
        }
    }

    /// Un id buit, o que no és un UUID (el nom d'una conversa, o un text que es llegiria com una opció): cap ordre.
    @Test func unIdQueNoEsUnUUIDNoDonaCapOrdre() {
        #expect(throws: OrdreClaude.ErrorOrdre.sessioBuida) { try OrdreCodex.argv(CodexPestanya(), repren: "  ") }
        for dolent in ["la-meva", "--last", " \(conv(1))", conv(1) + "\n"] {
            #expect(throws: OrdreClaude.ErrorOrdre.sessioCodexNoValida(dolent)) { try OrdreCodex.argv(CodexPestanya(), repren: dolent) }
        }
        #expect(OrdreClaude.ErrorOrdre.sessioCodexNoValida("x").description == "«x» no és l'id d'una conversa de Codex")
    }

    /// L'ordre de l'agent de cada pestanya: Codex, Claude o cap.
    @Test func lOrdreSegonsLAgent() throws {
        #expect(try OrdreCodex.argv(de: codex(1), repren: nil)?.first == "codex")
        #expect(try OrdreCodex.argv(de: claude(2), repren: nil)?.first == "claude")
        var terminal = claude(3)
        terminal.claude.activat = false
        #expect(try OrdreCodex.argv(de: terminal, repren: nil) == nil)
    }

    // MARK: El pla

    /// La línia porta la marca de la pestanya i mai `EntornClaude`, encara que les opcions de Claude conservades siguin en
    /// bypass; `necessitaEntornClaude` no compta Codex. Ni la confiança ni `--fork-session`: són de Claude.
    @Test func laLiniaDeCodexPortaLaMarcaISenseEntornClaude() throws {
        let pla = PlaObertura.calcula(finestra([codex(1)]), entrada(lectura(), entornClaude: "/c/entorn-claude.sh"))
        let p = try #require(pla.aObrir.first)
        #expect(p.agent == .codex)
        #expect(p.yaml.exec == " WARP_LAUNCH_PESTANYA=\(id(1).uuidString) codex --dangerously-bypass-approvals-and-sandbox")
        #expect(!pla.necessitaEntornClaude)
        #expect(!tipus(pla).contains(.confianca) && !tipus(pla).contains(.forkSession))
        #expect(p.descripcio == "Codex, conversa nova")
    }

    /// Decisions 1 i 2: la conversa recordada, si encara és guardada, encara que n'hi hagi una de més recent a la carpeta.
    @Test func reprenLaConversaRecordada() throws {
        let estat = EstatApp(pestanyes: [id(1): vincle(sessioCodex: conv(1))])
        let pla = PlaObertura.calcula(finestra([codex(1)]),
                                      entrada(lectura(), estat: estat, recents: ["/x/c1": [recent(2), recent(1, fa: 5)]],
                                              guardades: [conv(1), conv(2)]))
        let p = try #require(pla.aObrir.first)
        #expect(p.conversa == .repren(conv(1)))
        #expect(p.argv == ["codex", "resume", "--dangerously-bypass-approvals-and-sandbox", conv(1)])
        #expect(p.descripcio == "Codex, reprèn \(conv(1).prefix(8))")
        #expect(pla.avisos.isEmpty)
        #expect(pla.xifres.ambCodex == 1 && pla.xifres.reprenenCodex == 1 && pla.xifres.ambClaude == 0 && pla.xifres.terminal == 0)
    }

    /// Sense la recordada (o si ja no és guardada), la més recent de la carpeta que no sigui viva (la d'un Codex, o una de la
    /// seva carpeta des que va arrencar), ni d'una altra pestanya, ni d'una que arrenca, ni ja represa en aquest llançament.
    @Test func senseLaRecordadaLaMesRecentQueEsPot() throws {
        let recents = ["/x/c1": (1...7).map { recent($0, fa: Double($0)) }]
        let warp = lectura(codex: [viu(50, sessio: conv(1), carpeta: "/x/altra"), viu(51, sessio: conv(9), desDInici: [conv(2)])])
        let estat = EstatApp(pestanyes: [id(1): vincle(sessioCodex: conv(8)), id(9): vincle(sessioCodex: conv(3))])
        let pla = PlaObertura.calcula(finestra([codex(1), codex(2, carpeta: "/x/c1")]),
                                      entrada(warp, estat: estat, recents: recents, guardades: [conv(5)],
                                              enCurs: [conv(4): id(7)]))
        // La 1 és viva, la 2 és d'un Codex des que va arrencar, la 3 és d'una altra pestanya i la 4 arrenca en una altra.
        #expect(pla.aObrir.map(\.conversa) == [.repren(conv(5)), .repren(conv(6))], "la segona no pren la de la primera")
        #expect(tipus(pla).filter { if case .conversaMesRecent = $0 { true } else { false } }.count == 2)
        // Les ja represes d'altres finestres que s'obren alhora («Obre-ho tot»), tampoc.
        var amb = entrada(warp, estat: estat, recents: recents, enCurs: [conv(4): id(7)])
        amb.jaRepreses = [conv(5)]
        #expect(PlaObertura.calcula(finestra([codex(1)]), amb).aObrir.map(\.conversa) == [.repren(conv(6))])
    }

    /// Amb un Codex viu a la carpeta del qual no se sap la conversa, la més recent podria ser la seva: en comença una de nova.
    @Test func unaCarpetaDubtosaComencaUnaConversaNova() throws {
        let warp = lectura(codex: [viu(50, sessio: nil, carpeta: "/x/c1")])
        let pla = PlaObertura.calcula(finestra([codex(1)]), entrada(warp, recents: ["/x/c1": [recent(1)]]))
        let p = try #require(pla.aObrir.first)
        #expect(p.conversa == .nova(.carpetaDubtosa))
        #expect(p.argv == ["codex", "--dangerously-bypass-approvals-and-sandbox"])
        #expect(tipus(pla) == [.codexDubtos])
        #expect(pla.avisos[0].description
            == "C1: a la seva carpeta hi ha un Codex obert i no se sap quina conversa té: en començarà una de nova")
        // En una altra carpeta, no.
        let altra = PlaObertura.calcula(finestra([codex(2)]), entrada(warp, recents: ["/x/c2": [recent(1)]]))
        #expect(altra.aObrir.map(\.conversa) == [.repren(conv(1))])
    }

    /// La recordada no es reprèn si a la carpeta hi corre un Codex del qual no se sap la conversa (1.1.9, R9): un `codex resume
    /// --last`, amb un nom o amb el selector la pot tenir oberta, encara que hagi començat fa dies.
    @Test func laRecordadaNoEsReprenAmbUnaCarpetaDubtosa() throws {
        let estat = EstatApp(pestanyes: [id(1): vincle(sessioCodex: conv(1))])
        let warp = lectura(codex: [viu(50, sessio: nil, carpeta: "/x/c1", iniciada: t0.addingTimeInterval(-60))])
        let pla = PlaObertura.calcula(finestra([codex(1)]),
                                      entrada(warp, estat: estat, recents: ["/x/c1": [recent(1, fa: 72)]], guardades: [conv(1)]))
        #expect(pla.obertes.isEmpty)
        let p = try #require(pla.aObrir.first)
        #expect(p.conversa == .nova(.carpetaDubtosa))
        #expect(p.argv == ["codex", "--dangerously-bypass-approvals-and-sandbox"])
        #expect(tipus(pla) == [.codexDubtos])
        // Sense el Codex dubtós, la reprèn.
        let sense = PlaObertura.calcula(finestra([codex(1)]), entrada(lectura(), estat: estat, guardades: [conv(1)]))
        #expect(sense.aObrir.map(\.conversa) == [.repren(conv(1))])
    }

    /// Les pestanyes A i B són de la mateixa carpeta. El Codex d'A (conversa coneguda) va arrencar abans que el de B, que ja ha
    /// acabat: la conversa de B surt a les de la carpeta des que va arrencar el d'A, però B no és oberta (1.1.9). Tampoc no la
    /// reprèn (el Codex d'A la podria haver represa): la més recent que es pot o, si no n'hi ha, una de nova.
    @Test func unaConversaDUnAltreCodexQueJaHaAcabatNoEsOberta() throws {
        let estat = EstatApp(pestanyes: [id(2): vincle(sessioCodex: conv(2))])
        let warp = lectura(codex: [viu(51, sessio: conv(1), carpeta: "/x/c1", desDInici: [conv(1), conv(2)])])
        let pla = PlaObertura.calcula(finestra([codex(2, carpeta: "/x/c1")]),
                                      entrada(warp, estat: estat, recents: ["/x/c1": [recent(2), recent(1)]],
                                              guardades: [conv(1), conv(2)]))
        #expect(pla.obertes.isEmpty)
        let p = try #require(pla.aObrir.first)
        #expect(p.conversa == .nova(.carpetaDubtosa))
        #expect(tipus(pla) == [.codexDubtos])
        #expect(warp.conversesCodexIncertes == [conv(2)])
        // Amb una conversa més recent que no és viva, aquella.
        let ambAltra = PlaObertura.calcula(finestra([codex(2, carpeta: "/x/c1")]),
                                           entrada(warp, estat: estat, recents: ["/x/c1": [recent(2), recent(3, fa: 2)]],
                                                   guardades: [conv(2), conv(3)]))
        #expect(ambAltra.aObrir.map(\.conversa) == [.repren(conv(3))])
        // Un Codex del qual no se sap la conversa sí que la pot tenir: oberta, com abans.
        let dubtos = lectura(codex: [viu(51, sessio: nil, carpeta: "/x/c1", desDInici: [conv(1), conv(2)])])
        #expect(PlaObertura.calcula(finestra([codex(2, carpeta: "/x/c1")]), entrada(dubtos, estat: estat)).obertes.map(\.on)
            == [.conversaAWarp])
    }

    /// Sense `continua`, sempre nova; sense cap conversa, nova i ho diu; amb la recordada que ja no és guardada, també.
    @Test func lesConversesNoves() {
        let estat = EstatApp(pestanyes: [id(3): vincle(sessioCodex: conv(1))])
        let pla = PlaObertura.calcula(finestra([codex(1, continua: false), codex(2), codex(3)]),
                                      entrada(lectura(), estat: estat, recents: ["/x/c1": [recent(9)]]))
        #expect(pla.aObrir.map(\.conversa) == [.nova(.noContinua), .nova(.senseConversa), .nova(.senseTranscripcio)])
        #expect(tipus(pla) == [.senseConversa, .senseTranscripcio])
        #expect(pla.xifres.ambCodex == 3 && pla.xifres.reprenenCodex == 0 && pla.xifres.novesCodex == 3)
    }

    /// Ja oberta: un Codex amb la marca de la pestanya (amb el pane a Warp, o un pane que ja no hi és: tancada fa poc), i la
    /// conversa recordada viva en un altre Codex: la seva, o una de la seva carpeta des que va arrencar si no se sap quina té
    /// (1.1.9; amb una conversa coneguda, `unaConversaDUnAltreCodexQueJaHaAcabatNoEsOberta`).
    @Test func lesPestanyesDeCodexJaObertes() {
        let llegida = FinestraLlegida(numero: 1, pestanyaActiva: 0, pestanyes: [
            PestanyaLlegida(posicio: 0, titol: "Feina", color: nil, panes: [
                PaneLlegit(uuid: pane("a"), carpeta: "/x/c1", origenCarpeta: .pane, carpetaExisteix: true),
            ]),
        ])
        let warp = lectura(codex: [viu(50, pane: pane("a"), marca: id(1)), viu(51, sessio: conv(2), dinsDeWarp: false),
                                   viu(52, sessio: nil, desDInici: [conv(3)])],
                           finestres: [llegida])
        let estat = EstatApp(pestanyes: [id(2): vincle(sessioCodex: conv(2)), id(3): vincle(sessioCodex: conv(3))])
        let pla = PlaObertura.calcula(finestra([codex(1), codex(2), codex(3), codex(4)]), entrada(warp, estat: estat))
        #expect(pla.obertes.map(\.on) == [.marca(lloc: "finestra 1 › Feina", agent: .codex), .conversaForaDeWarp, .conversaAWarp])
        #expect(pla.obertes[0].on.description == "oberta a Warp, amb Codex (finestra 1 › Feina)")
        #expect(pla.aObrir.map(\.pestanya.id) == [id(4)])
        // El pane de la marca ja no hi és: tancada fa poc.
        let tancada = lectura(codex: [viu(50, pane: pane("z"), marca: id(1))], desaFinestres: true)
        #expect(PlaObertura.calcula(finestra([codex(1)]), entrada(tancada)).obertes.map(\.on) == [.tancadaFaPoc])
        // Sense la base, pels processos: oberta, sense saber on.
        let sense = lectura(codex: [viu(50, pane: pane("z"), marca: id(1))], desaFinestres: false)
        #expect(PlaObertura.calcula(finestra([codex(1)]), entrada(sense)).obertes.map(\.on) == [.marca(lloc: nil, agent: .codex)])
    }

    /// Sense la base: el terminal amb la marca i un Codex que encara no s'ha llegit, el pane recordat viu i el shell recordat
    /// viu compten com a «amb agent».
    @Test func elsTerminalsAmbCodex() {
        let shell = ShellRecordat(pid: 30, inici: IniciProces(segons: 1, microsegons: 0))
        let warp = lectura(terminals: [
            TerminalViu(pid: 10, carpeta: "/x/c1", pane: pane("a"), marca: id(1), codex: true),
            TerminalViu(pid: 20, carpeta: "/x/c2", pane: pane("b"), codex: true),
            TerminalViu(pid: 30, carpeta: "/x/c3", inici: IniciProces(segons: 1, microsegons: 0), codex: true),
        ], desaFinestres: false)
        let estat = EstatApp(pestanyes: [id(2): vincle(pane: pane("b")), id(3): vincle(shell: shell)])
        let pla = PlaObertura.calcula(finestra([codex(1), codex(2), codex(3)]), entrada(warp, estat: estat))
        #expect(pla.obertes.map(\.on) == [.marca(lloc: nil, agent: .codex), .paneViu(ambClaude: true), .shellViu(ambClaude: true)])
        #expect(pla.obertes[1].on.description == "oberta a Warp")
    }

    /// Un Codex sense marca a la carpeta d'una pestanya és un terminal que potser ja és el seu; un amb la marca d'una altra
    /// pestanya, no.
    @Test func unCodexDUnaAltraPestanyaNoFaDubtar() {
        let ambMarca = lectura(terminals: [TerminalViu(pid: 10, carpeta: "/x/t1", pane: pane("a"), marca: id(9), codex: true)],
                               desaFinestres: false)
        #expect(!tipus(PlaObertura.calcula(finestra([claude(1)]), entrada(ambMarca))).contains(.terminalALaCarpeta(ambClaude: false)))
        let senseMarca = lectura(terminals: [TerminalViu(pid: 10, carpeta: "/x/t1", pane: pane("a"), codex: true)],
                                 desaFinestres: false)
        // 1.1.11: l'avís diu que és un Codex (abans, «un terminal a la seva carpeta, sense Claude»).
        let pla = PlaObertura.calcula(finestra([claude(1)]), entrada(senseMarca))
        #expect(tipus(pla).contains(.codexALaCarpeta))
        #expect(!tipus(pla).contains(.terminalALaCarpeta(ambClaude: false)))
        #expect(pla.avisos.first { $0.tipus == .codexALaCarpeta }?.description
            == "T1: potser ja és oberta a Warp: hi ha un Codex a la seva carpeta, que no és de cap pestanya de la configuració")
        // Un terminal sense cap agent continua sent «sense Claude», i un Claude, «un Claude».
        let senseAgent = lectura(terminals: [TerminalViu(pid: 10, carpeta: "/x/t1", pane: pane("a"))], desaFinestres: false)
        #expect(tipus(PlaObertura.calcula(finestra([claude(1)]), entrada(senseAgent))).contains(.terminalALaCarpeta(ambClaude: false)))
        let ambClaude = lectura(terminals: [TerminalViu(pid: 10, carpeta: "/x/t1", pane: pane("a"), claude: true)], desaFinestres: false)
        #expect(tipus(PlaObertura.calcula(finestra([claude(1)]), entrada(ambClaude))).contains(.terminalALaCarpeta(ambClaude: true)))
    }

    /// 1.1.11: la conversa recordada de Codex vista en una altra carpeta (la pestanya l'ha canviada després) es reprèn, com la
    /// de Claude d'un sol projecte, i se n'avisa; a la mateixa carpeta, no. Si una altra pestanya ja la reprèn, l'avís se'n va.
    @Test func laRecordadaDUnaAltraCarpetaAvisa() throws {
        func vincle(_ carpeta: String?) -> VincleEstat {
            VincleEstat(origen: .marca, vista: t0, sessioCodex: conv(1), carpetaSessioCodex: carpeta)
        }
        let altra = EstatApp(pestanyes: [id(1): vincle("/x/altra")])
        let pla = PlaObertura.calcula(finestra([codex(1)]), entrada(lectura(), estat: altra, guardades: [conv(1)]))
        #expect(pla.aObrir.first?.conversa == .repren(conv(1)))
        #expect(tipus(pla) == [.conversaCodexDUnaAltraCarpeta(carpeta: "/x/altra")])
        #expect(pla.avisos.first?.description == "C1: la conversa és d'una altra carpeta (/x/altra); Codex la reprendrà igualment")
        for carpeta in ["/x/c1", nil] {
            let mateixa = EstatApp(pestanyes: [id(1): vincle(carpeta)])
            #expect(tipus(PlaObertura.calcula(finestra([codex(1)]), entrada(lectura(), estat: mateixa, guardades: [conv(1)]))).isEmpty)
        }
        var amb = entrada(lectura(), estat: altra, guardades: [conv(1)])
        amb.jaRepreses = [conv(1)]
        let repetida = PlaObertura.calcula(finestra([codex(1)]), amb)
        #expect(repetida.aObrir.first?.conversa == .nova(.repetida))
        #expect(tipus(repetida) == [.conversaRepetida])
    }

    /// 1.1.11: una pestanya de Codex oberta sense el seu Codex diu «sense Codex», i la que espera la conversa que una altra
    /// acaba de reprendre, «el Codex encara no s'ha vist». Les de Claude no canvien.
    @Test func laDescripcioDiuLAgentDeLaPestanya() {
        let llegida = FinestraLlegida(numero: 1, pestanyaActiva: 0, pestanyes: [
            PestanyaLlegida(posicio: 0, titol: "Feina", color: nil, panes: [
                PaneLlegit(uuid: pane("a"), carpeta: "/x/c1", origenCarpeta: .pane, carpetaExisteix: true),
            ]),
            PestanyaLlegida(posicio: 1, titol: "Altra", color: nil, panes: [
                PaneLlegit(uuid: pane("b"), carpeta: "/x/t2", origenCarpeta: .pane, carpetaExisteix: true),
            ]),
        ])
        let estat = EstatApp(pestanyes: [id(1): vincle(pane: pane("a")), id(2): vincle(pane: pane("b")),
                                         id(3): vincle(sessioCodex: conv(3))])
        let pla = PlaObertura.calcula(finestra([codex(1), claude(2), codex(3)]),
                                      entrada(lectura(finestres: [llegida]), estat: estat, enCurs: [conv(3): id(9)]))
        #expect(pla.obertes.map(\.descripcio) == [
            "oberta a Warp, sense Codex (finestra 1 › Feina)", "oberta a Warp, sense Claude (finestra 1 › Altra)",
            "una altra pestanya acaba de reprendre la seva conversa (el Codex encara no s'ha vist)",
        ])
        // Sense la base, pels processos.
        let sense = lectura(terminals: [TerminalViu(pid: 10, carpeta: "/x/c1", pane: pane("a"))], desaFinestres: false)
        let perProcessos = PlaObertura.calcula(finestra([codex(1)]), entrada(sense, estat: estat))
        #expect(perProcessos.obertes.map(\.descripcio) == ["oberta a Warp, sense Codex"])
        // L'informe del CLI diu el mateix.
        let informe = InformeObertura.text(InformeObertura.Dades(pla: pla, numero: 1, finestres: 1,
                                                                configuracio: URL(filePath: "/Users/prova/config"),
                                                                warpObert: true, inici: inici))
        #expect(informe.contains("C1 · /x/c1 · oberta a Warp, sense Codex (finestra 1 › Feina)"), "\(informe)")
    }

    /// Cada agent mira la seva conversa: una de Claude viva no fa oberta una pestanya de Codex, i una de Codex viva no fa
    /// oberta una de Claude.
    @Test func cadaAgentMiraLaSevaConversa() {
        var warp = lectura(codex: [viu(50, sessio: conv(1), dinsDeWarp: false)])
        warp.sessionsSensePestanya = [SessioClaude(pid: 60, sessionId: "s1", carpeta: "/x", iniciada: t0, ordre: ["claude"],
                                                   opcions: OpcionsClaude(), paneUUID: nil, dinsDeWarp: false)]
        let estat = EstatApp(pestanyes: [id(1): vincle(sessio: "s1"), id(2): vincle(sessioCodex: conv(1))])
        let pla = PlaObertura.calcula(finestra([codex(1), claude(2)]), entrada(warp, estat: estat))
        #expect(pla.obertes.isEmpty)
        #expect(pla.aObrir.map(\.agent) == [.codex, .claude])
    }

    /// Les xifres i el text del full, amb Claude, Codex i terminal: Codex no compta a la memòria (no s'ha mesurat).
    @Test func lesXifresAmbCodex() {
        var terminal = claude(3)
        terminal.claude.activat = false
        let estat = EstatApp(pestanyes: [id(1): vincle(sessioCodex: conv(1))])
        let pla = PlaObertura.calcula(finestra([codex(1), claude(2), terminal, codex(4)]),
                                      entrada(lectura(), estat: estat, guardades: [conv(1)]))
        let x = pla.xifres
        #expect((x.pestanyes, x.ambClaude, x.ambCodex, x.reprenenCodex, x.terminal) == (4, 1, 2, 1, 1))
        #expect(x.memoriaGB == PlaObertura.memoriaPerSessioGB)
        #expect(x.text.contains("2 amb Codex (1 reprèn la seva conversa, 1 en comença una de nova)"), "\(x.text)")
        #expect(x.text.contains("1 amb Claude") && x.text.contains("1 només terminal"))
    }

    // MARK: La confirmació

    private static let pestanyes = PlaObertura.calcula(finestra([codex(1), claude(2, carpeta: "/x/c2")]),
                                                       entrada(lectura())).aObrir

    /// Un Codex amb la marca, començat després d'obrir: la pestanya ja té el seu Codex. Surt dels processos: també amb la
    /// restauració activada, on el seu pane ancora la finestra nova.
    @Test func unCodexAmbLaMarcaConfirmaLaPestanya() throws {
        let nova = FinestraLlegida(numero: 3, pestanyaActiva: 0, pestanyes: [
            PestanyaLlegida(posicio: 0, titol: nil, color: nil, panes: [
                PaneLlegit(uuid: pane("n"), carpeta: "/x/c1", origenCarpeta: .pane, carpetaExisteix: true),
            ]),
            PestanyaLlegida(posicio: 1, titol: nil, color: nil, panes: [
                PaneLlegit(uuid: pane("m"), carpeta: "/x/c2", origenCarpeta: .pane, carpetaExisteix: true,
                           claude: SessioClaude(pid: 60, sessionId: "s2", carpeta: "/x/c2", iniciada: t0, ordre: ["claude"],
                                                opcions: OpcionsClaude(), paneUUID: pane("m"), dinsDeWarp: true, marca: id(2))),
            ]),
        ])
        let warp = lectura(codex: [viu(50, sessio: nil, pane: pane("n"), marca: id(1), iniciada: t0.addingTimeInterval(2))],
                           desaFinestres: true, finestres: [nova])
        let vist = try #require(ConfirmacioObertura.busca(warp, obertes: Self.pestanyes, panesAbans: [], terminalsAbans: [],
                                                          desDe: t0, inici: inici))
        #expect(vist.codex == [id(1)])
        #expect(vist.finestra == 3)
        #expect(vist.panes == [id(1): pane("n"), id(2): pane("m")])
        #expect(vist.sessions == [id(2): "s2"], "Codex no hi posa cap conversa: la posa després ActualitzaEstat")
        #expect(vist.completa(Self.pestanyes) && vist.segura)
        #expect(vist.senseCodex(Self.pestanyes).isEmpty && vist.senseClaude(Self.pestanyes).isEmpty)
    }

    /// Un Codex amb la marca d'abans d'obrir (fora del marge), o d'una pestanya d'un altre fitxer, no compta; sense el Codex, la
    /// pestanya no és completa, i no es pren per Claude.
    @Test func unCodexDAbansNoCompta() throws {
        let vell = lectura(codex: [viu(50, marca: id(1), iniciada: t0.addingTimeInterval(-60)), viu(51, marca: id(9))])
        #expect(ConfirmacioObertura.busca(vell, obertes: Self.pestanyes, panesAbans: [], terminalsAbans: [], desDe: t0,
                                          inici: inici) == nil)
        let vist = Confirmacio(finestra: 3, panes: [:], sessions: [id(2): "s2"])
        #expect(!vist.completa(Self.pestanyes))
        #expect(vist.senseCodex(Self.pestanyes).map(\.pestanya.id) == [id(1)])
        #expect(vist.senseClaude(Self.pestanyes).isEmpty)
    }

    /// Sense la base, un terminal nou amb la marca i un Codex també confirma el Codex (encara que no se'n sàpiga l'hora); i un
    /// terminal nou amb un Codex sense marca no és el shell de cap pestanya de terminal.
    @Test func elsTerminalsNousAmbCodex() throws {
        var terminal = claude(3, carpeta: "/x/c3")
        terminal.claude.activat = false
        let obertes = PlaObertura.calcula(finestra([codex(1), terminal]), entrada(lectura())).aObrir
        let warp = lectura(terminals: [
            TerminalViu(pid: 10, carpeta: "/x/c1", pane: pane("a"), marca: id(1), codex: true),
            TerminalViu(pid: 11, carpeta: "/x/c3", inici: IniciProces(segons: 1, microsegons: 0), codex: true),
        ], desaFinestres: false)
        let vist = try #require(ConfirmacioObertura.busca(warp, obertes: obertes, panesAbans: [], terminalsAbans: [], desDe: t0,
                                                          inici: inici))
        #expect(vist.codex == [id(1)] && vist.marcats == [id(1)])
        #expect(vist.shells.isEmpty, "el shell de la 3 seria el d'un Codex")
        // Amb el shell sol, sí: la pestanya de Codex porta la marca.
        let bo = lectura(terminals: [
            TerminalViu(pid: 10, carpeta: "/x/c1", pane: pane("a"), marca: id(1), codex: true),
            TerminalViu(pid: 11, carpeta: "/x/c3", inici: IniciProces(segons: 1, microsegons: 0)),
        ], desaFinestres: false)
        let ambShell = try #require(ConfirmacioObertura.busca(bo, obertes: obertes, panesAbans: [], terminalsAbans: [], desDe: t0,
                                                              inici: inici))
        #expect(ambShell.shells.keys.sorted { $0.uuidString < $1.uuidString } == [id(3)])
        #expect(ambShell.completa(obertes))
    }

    /// `afegeix` conserva els Codex vistos abans.
    @Test func afegeixConservaElsCodex() {
        var vist = Confirmacio(finestra: nil, panes: [:], sessions: [:], codex: [id(1)])
        vist.afegeix(Confirmacio(finestra: 2, panes: [:], sessions: [:], codex: [id(2)]))
        #expect(vist.codex == [id(1), id(2)])
    }

    // MARK: El resultat

    @MainActor
    private func executa(_ lectura: LecturaWarp, carpeta: URL, pestanyes: [Pestanya] = [codex(1)]) async -> ExecucioObertura.Resultat {
        let pla = PlaObertura.calcula(finestra(pestanyes), entrada(LecturaBuida.buida))
        let fitxer = try! pla.fitxer(llancament: id(500))
        final class Rellotge: @unchecked Sendable { var ara = t0 }
        let rellotge = Rellotge()
        let entorn = ExecucioObertura.Entorn(
            llegeix: { lectura }, obre: { _ in }, fitxers: FitxersLaunchWarp(carpeta: carpeta), inici: inici,
            rellotge: { rellotge.ara }, espera: { rellotge.ara = rellotge.ara.addingTimeInterval(Double($0.components.seconds) + 0.5) },
            desaLlancament: { _ in nil }, lligaPestanyes: { _, _ in }, desaEntornClaude: { Issue.record("Codex no fa servir EntornClaude") })
        return await ExecucioObertura.executa(ExecucioObertura.Peticio(pla: pla, fitxer: fitxer, panesAbans: [],
                                                                       terminalsAbans: [], warpDesaFinestres: false), entorn: entorn)
    }

    /// 1.1.11: si la finestra no es reconeix, el resultat diu l'agent de les pestanyes: «s'ha vist Codex a 1 de 2» en una
    /// finestra només de Codex (abans, «s'ha vist Claude a 0 de 0 pestanyes»), i tots dos si n'hi ha de tots dos.
    @Test @MainActor func siNoEsReconeixDiuLAgentQueToca() async throws {
        let tmp = try CarpetaTemporal()
        let carpeta = URL(filePath: try tmp.carpeta("warp"))
        let warp = lectura(terminals: [TerminalViu(pid: 10, carpeta: "/x/c1", pane: pane("a"), marca: id(1), codex: true)],
                           desaFinestres: false)
        guard case let .acabat(fet) = await executa(warp, carpeta: carpeta, pestanyes: [codex(1), codex(2)])
        else { Issue.record("no s'ha obert"); return }
        #expect(!fet.finestra && fet.vist != nil)
        #expect(fet.text == "No s'ha pogut reconèixer la finestra nova de «feina» (s'ha vist Codex a 1 de 2 pestanyes): "
            + "mira-la a Warp abans de tornar-la a obrir.")
        guard case let .acabat(tots) = await executa(warp, carpeta: carpeta, pestanyes: [codex(1), Pestanya(id: id(2), titol: "T2", carpeta: "/x/t2", claude: ClaudePestanya()), codex(3)])
        else { Issue.record("no s'ha obert"); return }
        #expect(tots.text == "No s'ha pogut reconèixer la finestra nova de «feina» (s'ha vist Claude a 0 de 1 pestanya i Codex "
            + "a 1 de 2): mira-la a Warp abans de tornar-la a obrir.")
    }

    /// El resultat diu les pestanyes amb Codex, i les que encara no l'han arrencat; correcte, només amb tots els Codex.
    @Test @MainActor func elResultatParlaDeCodex() async throws {
        let tmp = try CarpetaTemporal()
        let carpeta = URL(filePath: try tmp.carpeta("warp"))
        let amb = lectura(terminals: [TerminalViu(pid: 10, carpeta: "/x/c1", pane: pane("a"), marca: id(1), codex: true)],
                          desaFinestres: false)
        guard case let .acabat(fet) = await executa(amb, carpeta: carpeta) else { Issue.record("no s'ha obert"); return }
        #expect(fet.correcte && fet.senseCodex.isEmpty)
        #expect(fet.text == "S'ha obert «feina» a Warp: 1 pestanya, 0 amb Claude i 1 amb Codex.")
        // El terminal sense Codex: Warp l'ha obert, però Codex encara no ha arrencat.
        let sense = lectura(terminals: [TerminalViu(pid: 10, carpeta: "/x/c1", pane: pane("a"), marca: id(1))],
                            desaFinestres: false)
        guard case let .acabat(fet) = await executa(sense, carpeta: carpeta) else { Issue.record("no s'ha obert"); return }
        #expect(!fet.correcte && fet.finestra)
        #expect(fet.senseCodex.map(\.pestanya.id) == [id(1)])
        #expect(fet.text.hasSuffix("Codex encara no ha arrencat a «C1»: mira-ho a Warp."), "\(fet.text)")
    }
}

/// Una lectura buida, per calcular el pla abans d'obrir.
private enum LecturaBuida {
    static let buida = LecturaWarp(finestres: [], sessionsSensePestanya: [], avisos: [], warpObert: true)
}

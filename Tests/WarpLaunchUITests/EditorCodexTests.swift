import Foundation
import Testing
@testable import WarpLaunchCore
@testable import WarpLaunchUI

// Pestanyes de Codex a l'editor (1.1.6): el desplegable «Obre-hi», el bloc de Codex, els menús, l'ordre i els resums. Sempre
// amb una carpeta temporal i sense desat automàtic; les converses de Codex, fitxers falsos en una carpeta temporal.

private let inici = "/Users/prova"

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }

private final class Temporal {
    let url: URL
    init() throws {
        url = FileManager.default.temporaryDirectory.appending(path: "warp-launch-codex-ui-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: url) }

    var magatzem: MagatzemConfiguracio { MagatzemConfiguracio(carpeta: url.appending(path: "config"), inici: inici) }
    var codex: URL { url.appending(path: "codex-sessions") }
}

/// Una conversa guardada de Codex (només la primera línia, `session_meta`), al dia d'avui en UTC.
@discardableResult
private func escriuConversaCodex(a sessions: URL, id conversa: String, cwd: String, originator: String = "codex-tui") throws -> URL {
    var calendari = Calendar(identifier: .gregorian)
    calendari.timeZone = TimeZone(identifier: "UTC")!
    let ara = Date()
    let c = calendari.dateComponents([.year, .month, .day], from: ara)
    let carpeta = sessions.appending(path: String(format: "%04d/%02d/%02d", c.year!, c.month!, c.day!))
    try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
    let hora = ara.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    let meta: [String: Any] = [
        "timestamp": hora, "type": "session_meta",
        "payload": ["id": conversa, "timestamp": hora, "cwd": cwd, "originator": originator, "cli_version": "0.177.3"] as [String: Any],
    ]
    let fitxer = carpeta.appending(path: "rollout-\(c.year!)-01-01T00-00-00-\(conversa).jsonl")
    try Data((String(decoding: try JSONSerialization.data(withJSONObject: meta), as: UTF8.self) + "\n").utf8).write(to: fitxer)
    return fitxer
}

/// «a»: p11 i p12 amb Claude, p13 només terminal i p14 de Codex.
@MainActor
private func editorAmbCodex(_ tmp: Temporal) throws -> Editor {
    try tmp.magatzem.desa(Configuracio(plantilla: .habituals, finestres: [
        Finestra(id: id(1), nom: "a", pestanyes: [
            Pestanya(id: id(11), titol: "p11", carpeta: "\(inici)/GitHub/p11", claude: .habituals),
            Pestanya(id: id(12), titol: "p12", carpeta: "\(inici)/GitHub/p12", claude: .habituals),
            Pestanya(id: id(13), titol: "p13", carpeta: "\(inici)/GitHub/p13", claude: .nomesTerminal),
            Pestanya(id: id(14), titol: "p14", carpeta: "\(inici)/GitHub/p14", claude: .nomesTerminal, codex: CodexPestanya()),
        ]),
    ]), sobre: nil)
    let editor = Editor(magatzem: tmp.magatzem, retardDesat: nil, carpetaExisteix: { !$0.hasPrefix("/no/") })
    editor.carrega()
    editor.finestraSeleccionada = id(1)
    return editor
}

@MainActor
@Suite struct EditorCodexTests {
    /// El desplegable mostra l'agent de les triades, i «Valors diversos» si no coincideixen.
    @Test func elDesplegableMostraLAgent() throws {
        let tmp = try Temporal()
        let editor = try editorAmbCodex(tmp)
        editor.pestanyesSeleccionades = [id(14)]
        #expect(editor.triaAgent == .agent(.codex))
        #expect(editor.opcionsAgent.map(\.text) == ["Claude Code", "Codex", "Només terminal"])
        #expect(editor.totesDeCodex && editor.algunaDeCodex)
        editor.pestanyesSeleccionades = [id(13)]
        #expect(editor.triaAgent == .agent(nil))
        editor.pestanyesSeleccionades = [id(11), id(12)]
        #expect(editor.triaAgent == .agent(.claude) && !editor.algunaDeCodex)
        editor.pestanyesSeleccionades = [id(11), id(14)]
        #expect(editor.triaAgent == .diversos)
        #expect(editor.opcionsAgent.map(\.text) == ["Valors diversos", "Claude Code", "Codex", "Només terminal"])
        #expect(!editor.totesDeCodex && editor.algunaDeCodex)
    }

    /// Triar un agent el posa a totes les triades en un sol pas de Desfés; desfer ho torna tot. Les opcions de Claude no es
    /// perden en passar a Codex i tornar: en tornar a Claude, hi són.
    @Test func posarLAgentEsUnSolPasDeDesfes() throws {
        let tmp = try Temporal()
        let editor = try editorAmbCodex(tmp)
        let abans = editor.configuracio
        editor.pestanyesSeleccionades = [id(11), id(13)]
        editor.posaAgent(.agent(.codex))
        #expect(editor.undoManager.undoActionName == "Obre-hi Codex")
        for n in [11, 13] {
            let p = try #require(editor.configuracio.pestanya(id(n)))
            #expect(p.agent == .codex && !p.claude.activat && p.codex == CodexPestanya())
        }
        #expect(editor.configuracio.pestanya(id(11))?.claude.saltaPermisos == true, "les opcions de Claude es conserven")
        // Al fitxer, la versió 2 (decisió 4).
        #expect(editor.configuracio.versioNecessaria == 2)

        editor.undoManager.undo()
        #expect(editor.configuracio == abans)
        editor.undoManager.redo()
        editor.posaAgent(.agent(.claude))
        #expect(editor.undoManager.undoActionName == "Obre-hi Claude Code")
        #expect(editor.configuracio.pestanya(id(11))?.claude == abans.pestanya(id(11))?.claude)
        #expect(editor.configuracio.pestanya(id(13))?.agent == .claude)

        editor.posaAgent(.agent(nil))
        #expect(editor.undoManager.undoActionName == "Obre-hi només el terminal")
        #expect(editor.pestanyes.allSatisfy { $0.esNomesTerminal })

        // «Valors diversos» i l'agent que ja tenen totes no fan res ni deixen cap pas.
        let passos = editor.configuracio
        editor.undoManager.removeAllActions()
        editor.posaAgent(.diversos)
        editor.posaAgent(.agent(nil))
        #expect(editor.configuracio == passos && !editor.undoManager.canUndo)
    }

    /// Esborrar l'última pestanya de Codex, o passar-la a una altra cosa, torna el fitxer a la versió 1 (decisió 4).
    @Test func senseCodexElFitxerTornaALaVersio1() throws {
        let tmp = try Temporal()
        let editor = try editorAmbCodex(tmp)
        #expect(editor.configuracio.versioNecessaria == 2)
        editor.posaAgent([id(14)], .claude)
        #expect(editor.configuracio.versioNecessaria == 1)
        #expect(editor.desaSiCal())
        let json = try String(contentsOf: tmp.magatzem.fitxer, encoding: .utf8)
        #expect(json.contains(#""versio" : 1"#) && !json.contains(#""codex""#))
    }

    /// La casella antiga (`posa(.activat, true)`) i «Activa Claude» passen una pestanya de Codex a Claude: mai totes dues
    /// actives. «Desactiva Claude» no toca les de Codex.
    @Test func activarClaudeTreuCodex() throws {
        let tmp = try Temporal()
        let editor = try editorAmbCodex(tmp)
        editor.pestanyesSeleccionades = [id(14)]
        #expect(editor.potActivarClaude && !editor.potDesactivarClaude)
        editor.activaClaude([id(14)], false)
        #expect(editor.configuracio.pestanya(id(14))?.agent == .codex)
        editor.posa(.activat, true)
        #expect(editor.configuracio.pestanya(id(14))?.agent == .claude)
        #expect(editor.configuracio.pestanya(id(14))?.codex == nil)
        editor.undoManager.undo()
        #expect(editor.configuracio.pestanya(id(14))?.agent == .codex)
        editor.activaClaudeTriades(true)
        #expect(editor.undoManager.undoActionName == "Activa Claude")
        #expect(editor.configuracio.pestanya(id(14))?.agent == .claude && editor.configuracio.pestanya(id(14))?.codex == nil)
    }

    /// Les opcions de Claude (model, esforç…) en una pestanya de Codex no la passen a Claude.
    @Test func lesOpcionsDeClaudeNoCanvienLAgent() throws {
        let tmp = try Temporal()
        let editor = try editorAmbCodex(tmp)
        editor.pestanyesSeleccionades = [id(14)]
        editor.tria(.model, a: .valor("opus"))
        let p = try #require(editor.configuracio.pestanya(id(14)))
        #expect(p.agent == .codex && p.claude.model == "opus")
    }

    /// Menú «Obre-hi ▸»: cada agent, només si alguna de les triades no el té; amb un full obert, cap.
    @Test func elMenuObreHi() throws {
        let tmp = try Temporal()
        let editor = try editorAmbCodex(tmp)
        editor.pestanyesSeleccionades = [id(14)]
        #expect(editor.potPosarAgent(.claude) && !editor.potPosarAgent(.codex) && editor.potPosarAgent(nil))
        editor.posaAgentTriades(.codex)
        #expect(!editor.undoManager.canUndo)
        editor.posaAgentTriades(nil)
        #expect(editor.configuracio.pestanya(id(14))?.esNomesTerminal == true)
        #expect(editor.undoManager.undoActionName == "Obre-hi només el terminal")
        editor.demanaImportacio = true
        #expect(!editor.potPosarAgent(.claude) && !editor.potPosarAgent(.codex))
        editor.posaAgentTriades(.claude)
        #expect(editor.configuracio.pestanya(id(14))?.esNomesTerminal == true)
    }

    /// «Continua la conversa» de Codex: un pas de Desfés amb el nom de la de Claude, i només a les pestanyes de Codex.
    @Test func continuaLaConversaDeCodex() throws {
        let tmp = try Temporal()
        let editor = try editorAmbCodex(tmp)
        editor.pestanyesSeleccionades = [id(13), id(14)]
        #expect(editor.continuaCodex == .un(true))
        editor.posaContinuaCodex(false)
        #expect(editor.undoManager.undoActionName == "Desactiva «Continua la conversa»")
        #expect(editor.configuracio.pestanya(id(14))?.codex?.continua == false)
        #expect(editor.configuracio.pestanya(id(13))?.codex == nil, "la de terminal no passa a Codex")
        #expect(editor.continuaCodex == .un(false))
        editor.pestanyesSeleccionades = [id(11)]
        #expect(editor.continuaCodex == .cap)
    }

    /// «Copia l'ordre» i l'ordre de l'inspector: la de Codex, amb la conversa que reprendria (decisions 1 i 3).
    @Test func lOrdreDeCodex() throws {
        let tmp = try Temporal()
        let editor = try editorAmbCodex(tmp)
        #expect(editor.ordres([id(14)]) == "codex --dangerously-bypass-approvals-and-sandbox")
        let conversa = "019b1c2d-3e4f-7a5b-8c6d-7e8f9a0b1c2d"
        editor.conversaDe = { $0.id == id(14) ? conversa : nil }
        #expect(editor.ordres([id(14)]) == "codex resume --dangerously-bypass-approvals-and-sandbox \(conversa)")
        #expect(editor.ordres([id(13), id(14)]) == "codex resume --dangerously-bypass-approvals-and-sandbox \(conversa)",
                "la de terminal no en té cap")
        editor.posaAgent([id(14)], nil)
        #expect(editor.ordres([id(14)]).isEmpty)
        // Sense «Continua la conversa», una de nova.
        editor.posaAgent([id(14)], .codex)
        editor.canviaCodex([id(14)], nom: "x") { $0.continua = false }
        #expect(editor.ordres([id(14)]) == "codex --dangerously-bypass-approvals-and-sandbox")
    }

    /// El subtítol i el resum de la finestra diuen quantes són de Codex, i el de la fila, «Codex».
    @Test func elsResumsDiuenCodex() throws {
        let tmp = try Temporal()
        let editor = try editorAmbCodex(tmp)
        let finestra = try #require(editor.finestra)
        #expect(finestra.ambClaude == 2 && finestra.ambCodex == 1)
        #expect(finestra.resum == "4 pestanyes · 2 amb Claude · 1 amb Codex")
        #expect(editor.subtitol == "4 pestanyes · 2 amb Claude · 1 amb Codex")
        #expect(editor.configuracio.pestanya(id(14))?.resum == "Codex")
        #expect(editor.configuracio.pestanya(id(13))?.resum == "Només terminal")
        // Amb un avís (una carpeta que no existeix), també.
        editor.canviaCarpeta([id(14)], a: "/no/hi/es")
        #expect(editor.subtitol == "4 pestanyes · 2 amb Claude · 1 amb Codex · 1 avís")
    }

    /// La conversa de Codex que l'inspector diu que reprendria (`EstatSessions.conversaCodexAReprendre`): la recordada si encara
    /// és guardada; si no, la més recent de la carpeta que no sigui viva ni d'una altra pestanya; cap si no continua.
    @Test func laConversaDeCodexAReprendre() throws {
        let tmp = try Temporal()
        let lector = LectorCodex(sessions: tmp.codex)
        let carpeta = "/x/codex"
        let recent = "019b1c2d-3e4f-7a5b-8c6d-000000000001"
        let altra = "019b1c2d-3e4f-7a5b-8c6d-000000000002"
        try escriuConversaCodex(a: tmp.codex, id: recent, cwd: carpeta)
        // D'un altre origen (no del terminal) o d'una altra carpeta: no compten.
        try escriuConversaCodex(a: tmp.codex, id: "019b1c2d-3e4f-7a5b-8c6d-000000000003", cwd: carpeta, originator: "codex_exec")
        try escriuConversaCodex(a: tmp.codex, id: "019b1c2d-3e4f-7a5b-8c6d-000000000004", cwd: "/x/altra")
        let sessions = EstatSessions(magatzem: MagatzemEstat(carpeta: tmp.url))
        sessions.carrega()
        let transcripcions = LectorTranscripcions(carpeta: tmp.url.appending(path: "projects"))
        var pestanya = Pestanya(id: id(1), titol: "C", carpeta: carpeta, claude: .nomesTerminal, codex: CodexPestanya())
        #expect(sessions.conversaAReprendre(pestanya, transcripcions: transcripcions, codex: lector) == recent)
        pestanya.codex?.continua = false
        #expect(sessions.conversaAReprendre(pestanya, transcripcions: transcripcions, codex: lector) == nil)
        pestanya.codex?.continua = true

        // La recordada (d'una importació), si encara és guardada, mana.
        try escriuConversaCodex(a: tmp.codex, id: altra, cwd: "/x/altra")
        sessions.vincula([id(1): VincleImportat(pane: String(repeating: "a", count: 32), sessioCodex: altra)])
        #expect(sessions.estat.conversaCodex(de: id(1)) == altra)
        sessions.actualitza(amb: LecturaWarp(finestres: [], sessionsSensePestanya: [], avisos: []), configuracio: Configuracio())
        #expect(sessions.conversaCodexAReprendre(pestanya, codex: lector) == altra)

        // Una pestanya de Claude no en fa cas.
        let deClaude = Pestanya(id: id(1), titol: "C", carpeta: carpeta, claude: .habituals)
        #expect(sessions.conversaAReprendre(deClaude, transcripcions: transcripcions, codex: lector) == nil)
    }

    /// Amb un Codex viu a la carpeta del qual no se sap la conversa, cap de recent (com el pla d'obrir); i una de viva no
    /// s'ofereix.
    @Test func ambUnCodexDubtosCapConversa() throws {
        let tmp = try Temporal()
        let lector = LectorCodex(sessions: tmp.codex)
        let carpeta = "/x/codex"
        let recent = "019b1c2d-3e4f-7a5b-8c6d-000000000001"
        try escriuConversaCodex(a: tmp.codex, id: recent, cwd: carpeta)
        let sessions = EstatSessions(magatzem: MagatzemEstat(carpeta: tmp.url))
        sessions.carrega()
        let pestanya = Pestanya(id: id(1), titol: "C", carpeta: carpeta, claude: .nomesTerminal, codex: CodexPestanya())
        #expect(sessions.conversaCodexAReprendre(pestanya, codex: lector) == recent)

        func codex(sessio: String?) -> SessioCodex {
            SessioCodex(pid: 77, sessionId: sessio, carpeta: carpeta, iniciada: Date(), ordre: ["codex"], paneUUID: nil,
                        dinsDeWarp: true)
        }
        var lectura = LecturaWarp(finestres: [], sessionsSensePestanya: [], avisos: [])
        lectura.sessionsCodex = [codex(sessio: recent)]
        sessions.actualitza(amb: lectura, configuracio: Configuracio())
        #expect(sessions.conversaCodexAReprendre(pestanya, codex: lector) == nil, "és viva")

        lectura.sessionsCodex = [codex(sessio: nil)]
        sessions.actualitza(amb: lectura, configuracio: Configuracio())
        #expect(lectura.carpetesCodexDubtoses.contains(carpeta))
        #expect(sessions.conversaCodexAReprendre(pestanya, codex: lector) == nil, "carpeta dubtosa")
    }
}

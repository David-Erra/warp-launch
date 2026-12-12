import Foundation
import Testing
@testable import WarpLaunchCore

/// 1.1.3: la lectura dels Codex vius (`SessioCodex`): el procés, la seva conversa (`LectorCodex.lliga`), el pane i les
/// converses vives. Tot amb processos inventats i converses guardades a una carpeta temporal.
@Suite struct LecturaCodexTests {
    let tmp: CarpetaTemporal
    let inici: String
    let projecte: String
    let altre: String
    let codex: URL
    let base: BaseWarpDeProva
    /// L'hora d'inici dels Codex de la prova.
    let hora = Date(timeIntervalSince1970: 1_797_000_000)

    init() throws {
        tmp = try CarpetaTemporal()
        inici = try tmp.carpeta("inici")
        projecte = try tmp.carpeta("inici/GitHub/projecte")
        altre = try tmp.carpeta("inici/GitHub/altre")
        codex = tmp.url("codex")
        base = try BaseWarpDeProva(a: tmp.url("warp.sqlite"))
        try base.finestra(1)
        try base.pestanya(1, finestra: 1, titol: "Projecte")
        try base.pestanya(2, finestra: 1, titol: "Altre")
        try base.paneTerminal(10, pestanya: 1, uuid: uuidDeProva("a"), cwd: projecte)
        try base.paneTerminal(20, pestanya: 2, uuid: uuidDeProva("b"), cwd: altre)
    }

    func id(_ n: Int) -> String { String(format: "019b0000-0000-7000-8000-%012d", n) }

    func iniciProces(_ data: Date) -> IniciProces {
        let segons = data.timeIntervalSince1970
        return IniciProces(segons: Int64(segons), microsegons: Int32((segons - segons.rounded(.down)) * 1_000_000))
    }

    /// Un Codex a la carpeta i l'hora donades.
    func afegeixCodex(_ processos: inout ProcessosFalsos, _ pid: Int32, argv: [String] = ["codex", "--yolo"],
                      uuid: String?, carpeta: String, inici: Date?, dinsDeWarp: Bool = true,
                      entorn: [String: String] = [:]) {
        processos.codex(pid, argv: argv, uuid: uuid, dinsDeWarp: dinsDeWarp, entorn: entorn)
        processos.carpetes[pid] = carpeta
        processos.carpetes[pid + 1000] = carpeta
        if let inici { processos.inicis[pid] = iniciProces(inici) }
    }

    func lector(_ processos: ProcessosFalsos) -> Lector {
        Lector(rutaWarp: base.url, rutaAjustos: tmp.url("settings.toml"), carpetaSessions: tmp.url("sessions"),
               processos: processos, warp: { .perOmissio }, lectorCodex: LectorCodex(sessions: codex), inici: inici)
    }

    /// Un Codex a la pestanya: el pane el porta, amb la conversa que va començar alhora a la seva carpeta, i és a
    /// `sessionsCodex`. La conversa és viva (R9) i la carpeta no és dubtosa.
    @Test func unCodexAUnPane() throws {
        var processos = ProcessosFalsos.ambWarp()
        let marca = UUID()
        afegeixCodex(&processos, 201, uuid: uuidDeProva("A"), carpeta: projecte, inici: hora,
                     entorn: [OrdreClaude.variableMarca: marca.uuidString])
        try escriuRollout(a: codex, id: id(1), cwd: projecte, timestamp: hora.addingTimeInterval(1))
        // Una d'abans, a la mateixa carpeta: no és seva ni és viva.
        try escriuRollout(a: codex, id: id(2), cwd: projecte, timestamp: hora.addingTimeInterval(-3600))

        let lectura = try lector(processos).llegeix()
        let pane = lectura.finestres[0].pestanyes[0].panes[0]
        let sessio = try #require(pane.codex)
        #expect(sessio.pid == 201 && sessio.sessionId == id(1) && sessio.carpeta == projecte)
        #expect(sessio.paneUUID == uuidDeProva("a") && sessio.dinsDeWarp && sessio.marca == marca)
        #expect(sessio.ordre == ["codex", "--yolo"] && sessio.conversesDesDInici == [id(1)])
        #expect(sessio.iniciada == hora)
        #expect(pane.claude == nil && pane.carpetaCodexExisteix == true)
        #expect(lectura.finestres[0].pestanyes[1].panes[0].codex == nil)
        #expect(lectura.finestres[0].pestanyes[1].panes[0].carpetaCodexExisteix == nil)
        #expect(lectura.sessionsCodex == [sessio])
        #expect(lectura.sessionsSensePestanya.isEmpty)
        #expect(lectura.conversesVives.contains(id(1)) && !lectura.conversesVives.contains(id(2)))
        #expect(lectura.carpetesCodexDubtoses.isEmpty)
        #expect(lectura.terminals.first { $0.pidCodex == 201 }?.codex == true)
    }

    /// `codex resume <id>`: mana l'id, també per a les converses que arrenquen amb la marca (com Claude amb `--resume`).
    @Test func resumeDonaLaConversa() throws {
        var processos = ProcessosFalsos.ambWarp()
        let marca = UUID()
        afegeixCodex(&processos, 201, argv: ["codex", "resume", "--dangerously-bypass-approvals-and-sandbox", id(7).uppercased()],
                     uuid: uuidDeProva("a"), carpeta: projecte, inici: hora,
                     entorn: [OrdreClaude.variableMarca: marca.uuidString])
        let lectura = try lector(processos).llegeix()
        #expect(lectura.finestres[0].pestanyes[0].panes[0].codex?.sessionId == id(7))
        #expect(lectura.conversesVives.contains(id(7)))
        #expect(lectura.conversesArrencant[id(7)] == marca)
        #expect(lectura.carpetesCodexDubtoses.isEmpty)
    }

    /// Sense saber-ne la conversa (cap a la seva hora, o un `resume` amb el selector), la carpeta és dubtosa, i les converses
    /// començades des que va arrencar són vives igualment.
    @Test func unaConversaDesconeguda() throws {
        var processos = ProcessosFalsos.ambWarp()
        afegeixCodex(&processos, 201, uuid: uuidDeProva("a"), carpeta: projecte, inici: hora)
        // Començada 1 minut després (un `/new`): no és a l'hora del procés, però és viva.
        try escriuRollout(a: codex, id: id(3), cwd: projecte, timestamp: hora.addingTimeInterval(60))
        afegeixCodex(&processos, 202, argv: ["codex", "resume"], uuid: uuidDeProva("b"), carpeta: altre, inici: hora)

        let lectura = try lector(processos).llegeix()
        let panes = lectura.finestres[0].pestanyes.map { $0.panes[0] }
        #expect(panes.map { $0.codex?.sessionId } == [nil, nil])
        #expect(panes[0].codex?.conversesDesDInici == [id(3)])
        #expect(lectura.conversesVives.contains(id(3)))
        #expect(lectura.carpetesCodexDubtoses == [projecte, altre])
    }

    /// Un Codex fora de Warp (Terminal) no és a cap pane, però és a `sessionsCodex` i la seva conversa és viva. Els processos de
    /// Codex que no són cap conversa (`app-server`, `exec`, `codex-code-mode-host`) no hi surten.
    @Test func foraDeWarpINoInteractius() throws {
        var processos = ProcessosFalsos.ambWarp()
        afegeixCodex(&processos, 301, uuid: nil, carpeta: altre, inici: hora, dinsDeWarp: false)
        try escriuRollout(a: codex, id: id(4), cwd: altre, timestamp: hora)
        let binari = "/Users/prova/.local/share/codex/packages/standalone/current/bin/"
        processos.processos[400] = (InfoProces(executable: binari + "codex", argv: ["codex", "app-server"]), 1)
        processos.processos[401] = (InfoProces(executable: binari + "codex", argv: ["codex", "exec", "hola"]), 1)
        processos.processos[402] = (InfoProces(executable: binari + "codex-code-mode-host", argv: ["codex-code-mode-host"]), 1)

        let lectura = try lector(processos).llegeix()
        #expect(lectura.sessionsCodex.map(\.pid) == [301])
        let sessio = try #require(lectura.sessionsCodex.first)
        #expect(!sessio.dinsDeWarp && sessio.sessionId == id(4) && sessio.paneUUID == nil)
        #expect(lectura.finestres[0].pestanyes.allSatisfy { $0.panes[0].codex == nil })
        #expect(lectura.conversesVives.contains(id(4)))
    }

    /// Amb npm, el shell obre `node` i aquest el binari `codex`: el pane el porta igualment (el del seu terminal).
    @Test func ambNpm() throws {
        var processos = ProcessosFalsos.ambWarp()
        processos.processos[1201] = (InfoProces(executable: "/bin/zsh", argv: ["-zsh"]), 50)
        let entorn = ["WARP_TERMINAL_SESSION_UUID": uuidDeProva("a")]
        processos.processos[1202] = (InfoProces(executable: "/opt/homebrew/bin/node",
                                                argv: ["node", "/opt/homebrew/bin/codex"], entorn: entorn), 1201)
        processos.processos[201] = (InfoProces(executable: "/opt/homebrew/lib/node_modules/@openai/codex/vendor/codex/codex",
                                               argv: ["/opt/homebrew/lib/node_modules/@openai/codex/vendor/codex/codex"],
                                               entorn: entorn), 1202)
        processos.carpetes[201] = projecte
        processos.inicis[201] = iniciProces(hora)
        try escriuRollout(a: codex, id: id(5), cwd: projecte, timestamp: hora)
        let lectura = try lector(processos).llegeix()
        #expect(lectura.finestres[0].pestanyes[0].panes[0].codex?.sessionId == id(5))
        #expect(lectura.sessionsCodex.map(\.pid) == [201])
    }

    /// Sense l'hora d'inici del procés, no es lliga per l'hora ni compta cap conversa des de l'inici (serien totes): la carpeta
    /// és dubtosa. Amb `resume <id>`, la conversa és aquella.
    @Test func senseLHoraDInici() throws {
        var processos = ProcessosFalsos.ambWarp()
        afegeixCodex(&processos, 201, uuid: uuidDeProva("a"), carpeta: projecte, inici: nil)
        afegeixCodex(&processos, 202, argv: ["codex", "resume", id(8)], uuid: uuidDeProva("b"), carpeta: altre, inici: nil)
        try escriuRollout(a: codex, id: id(6), cwd: projecte, timestamp: hora)
        let lectura = try lector(processos).llegeix()
        let sessions = lectura.sessionsCodex
        #expect(sessions.map(\.sessionId) == [nil, id(8)])
        #expect(sessions.map(\.conversesDesDInici) == [[], []])
        #expect(sessions.map(\.iniciada) == [nil, nil])
        #expect(lectura.carpetesCodexDubtoses == [projecte])
        #expect(!lectura.conversesVives.contains(id(6)))
    }

    /// Dos Codex amb el mateix pane: es queda el més recent, i ho avisa.
    @Test func dosCodexAlMateixPane() throws {
        var processos = ProcessosFalsos.ambWarp()
        afegeixCodex(&processos, 201, uuid: uuidDeProva("a"), carpeta: projecte, inici: hora)
        afegeixCodex(&processos, 202, uuid: uuidDeProva("a"), carpeta: projecte, inici: hora.addingTimeInterval(600))
        let lectura = try lector(processos).llegeix()
        #expect(lectura.finestres[0].pestanyes[0].panes[0].codex?.pid == 202)
        #expect(lectura.sessionsCodex.map(\.pid) == [201, 202])
        #expect(lectura.avisos.contains { $0.contains("es mostra la del pid 202, no la del 201") })
    }

    /// Sense cap Codex, no es llegeix cap conversa guardada, i el JSON (`warp-launch llegeix --json`) és el d'abans: ni
    /// `sessionsCodex`, ni `codex` ni `carpetaCodexExisteix` als panes. Un JSON d'abans es llegeix, sense Codex.
    @Test func senseCodexElJSONEsElDAbans() throws {
        var processos = ProcessosFalsos.ambWarp()
        processos.claude(101, argv: ["claude"], uuid: uuidDeProva("a"))
        // Una conversa guardada a la carpeta de la pestanya: sense cap Codex viu, no és de ningú.
        try escriuRollout(a: codex, id: id(1), cwd: projecte, timestamp: hora)
        let lectura = try lector(processos).llegeix()
        #expect(lectura.sessionsCodex.isEmpty)
        let json = String(decoding: try JSONEncoder().encode(lectura), as: UTF8.self)
        for camp in ["sessionsCodex", "\"codex\"", "carpetaCodexExisteix", "conversaCodex", "pidCodex"] {
            #expect(!json.contains(camp), "\(camp)")
        }
        #expect(try JSONDecoder().decode(LecturaWarp.self, from: Data(json.utf8)) == lectura)
    }

    /// Amb Codex, el JSON el porta, i es torna a llegir igual.
    @Test func ambCodexElJSONVaIVe() throws {
        var processos = ProcessosFalsos.ambWarp()
        afegeixCodex(&processos, 201, uuid: uuidDeProva("a"), carpeta: projecte, inici: hora)
        afegeixCodex(&processos, 301, uuid: nil, carpeta: altre, inici: hora, dinsDeWarp: false)
        try escriuRollout(a: codex, id: id(1), cwd: projecte, timestamp: hora)
        let lectura = try lector(processos).llegeix()
        let codificador = JSONEncoder()
        codificador.dateEncodingStrategy = .iso8601
        codificador.outputFormatting = [.sortedKeys]
        let json = try codificador.encode(lectura)
        let text = String(decoding: json, as: UTF8.self)
        #expect(text.contains(#""sessionsCodex":["#) && text.contains(#""carpetaCodexExisteix":true"#))
        let descodificador = JSONDecoder()
        descodificador.dateDecodingStrategy = .iso8601
        #expect(try descodificador.decode(LecturaWarp.self, from: json) == lectura)
    }

    /// `warp-launch llegeix`: el Codex del pane, amb la seva ordre i la conversa, i els que no són a cap pestanya.
    @Test func lInforme() throws {
        var processos = ProcessosFalsos.ambWarp()
        afegeixCodex(&processos, 201, uuid: uuidDeProva("a"), carpeta: projecte, inici: hora)
        afegeixCodex(&processos, 301, uuid: nil, carpeta: altre, inici: hora, dinsDeWarp: false)
        try escriuRollout(a: codex, id: id(1), cwd: projecte, timestamp: hora)
        let text = Informe.text(try lector(processos).llegeix(), inici: inici)
        #expect(text.contains("Sessions de Codex: 2, 1 fora de Warp."), "\(text)")
        #expect(text.contains("       codex --yolo  [\(id(1)) · pid 201]"), "\(text)")
        #expect(text.contains("Sessions de Codex que no són a cap pestanya de Warp:\n  · codex --yolo · ~/GitHub/altre  [conversa desconeguda · pid 301 · fora de Warp]"),
                "\(text)")
    }

    /// Amb la restauració desactivada (sense la base), els terminals diuen «Codex», i els Codex de Warp surten a la llista.
    @Test func lInformeSenseLaBase() throws {
        try Data("[general]\nrestore_session = false\n".utf8).write(to: tmp.url("settings.toml"))
        var processos = ProcessosFalsos.ambWarp()
        afegeixCodex(&processos, 201, uuid: uuidDeProva("a"), carpeta: projecte, inici: hora)
        let text = Informe.text(try lector(processos).llegeix(), inici: inici)
        #expect(text.contains("  · ~/GitHub/projecte · pid 1201 · Codex · pane aaaaaaaa"), "\(text)")
        #expect(text.contains("Sessions de Codex:\n  · codex --yolo · ~/GitHub/projecte  [conversa desconeguda · pid 201 · a Warp]"),
                "\(text)")
    }
}

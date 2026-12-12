import Foundation
import Testing
@testable import WarpLaunchCore

/// `LectorCodex` (1.1.2): les converses guardades de Codex, sempre en una carpeta temporal amb converses inventades.
struct LectorCodexTests {
    let tmp: CarpetaTemporal
    let sessions: URL
    let lector: LectorCodex
    let repo: String
    let altre: String
    /// 12/12/2026 15:54:53 UTC.
    let hora = Date(timeIntervalSince1970: 1_797_090_893)

    init() throws {
        tmp = try CarpetaTemporal()
        sessions = tmp.url("sessions")
        lector = LectorCodex(sessions: sessions)
        repo = try tmp.carpeta("repo")
        altre = try tmp.carpeta("altre")
    }

    func id(_ n: Int) -> String { String(format: "019b0000-0000-7000-8000-%012d", n) }
    func proces(_ pid: Int32, _ carpeta: String?, _ inici: Date, repren: String? = nil) -> LectorCodex.Proces {
        LectorCodex.Proces(pid: pid, carpeta: carpeta, inici: inici, repren: repren)
    }

    // MARK: - La primera línia

    @Test func llegeixNomesLaPrimeraLinia() throws {
        let fitxer = try escriuRollout(a: sessions, id: id(1).uppercased(), cwd: repo + "/./", timestamp: hora)
        let meta = try #require(LectorCodex.meta(fitxer))
        #expect(meta.id == id(1))
        #expect(meta.carpeta == repo)
        #expect(meta.iniciada == hora)
        #expect(meta.origen == "codex-tui" && meta.esDelTerminal)
        #expect(meta.versio == "0.177.3")
        #expect(meta.fitxer == fitxer)
    }

    @Test func unaPrimeraLiniaQueNoEsSessionMetaNoCompta() throws {
        let hora = hora.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        let dolentes = [
            #"{"type":"session_meta","payload":{"id":"019b0000-0000-7000-8000-0000000000"#,  // trencada
            #"{"type":"turn_context","payload":{"id":"\#(id(2))","cwd":"\#(repo)","timestamp":"\#(hora)"}}"#,
            #"{"type":"session_meta","payload":{"id":"no-es-uuid","cwd":"\#(repo)","timestamp":"\#(hora)"}}"#,
            #"{"type":"session_meta","payload":{"id":"\#(id(2))","cwd":"repo","timestamp":"\#(hora)"}}"#,
            #"{"type":"session_meta","payload":{"id":"\#(id(2))","cwd":"\#(repo)","timestamp":"ahir"}}"#,
            #"{"type":"session_meta","payload":{"id":"\#(id(2))","timestamp":"\#(hora)"}}"#,
            "",
        ]
        for (n, linia) in dolentes.enumerated() {
            let fitxer = try escriuRollout(a: sessions, id: id(10 + n), cwd: repo, timestamp: self.hora, primeraLinia: linia)
            #expect(LectorCodex.meta(fitxer) == nil, "\(linia)")
        }
        // Sense fraccions de segon, i l'hora de fora si el payload no en té: sí.
        let bona = try escriuRollout(a: sessions, id: id(3), cwd: repo, timestamp: self.hora, primeraLinia:
            #"{"timestamp":"2026-12-12T15:54:53Z","type":"session_meta","payload":{"id":"\#(id(3))","cwd":"\#(repo)","originator":"codex-tui"}}"#)
        #expect(LectorCodex.meta(bona)?.iniciada == self.hora)
    }

    // MARK: - Lligar el procés amb la conversa

    @Test func lligaPerLaCarpetaILHora() throws {
        try escriuRollout(a: sessions, id: id(1), cwd: repo, timestamp: hora.addingTimeInterval(1))
        try escriuRollout(a: sessions, id: id(2), cwd: altre, timestamp: hora.addingTimeInterval(1))
        try escriuRollout(a: sessions, id: id(3), cwd: repo, timestamp: hora.addingTimeInterval(-60))
        let lligams = lector.lliga([
            proces(101, repo, hora),
            proces(102, repo, hora.addingTimeInterval(-3)),     // a 4 s: massa lluny
            proces(103, try tmp.carpeta("buida"), hora),
            proces(104, nil, hora),
        ])
        #expect(lligams.map(\.pid) == [101, 102, 103, 104])
        // 101 i 102 comparteixen carpeta, però només 101 és a 3 s de la conversa.
        #expect(lligams.map(\.sessionId) == [id(1), nil, nil, nil])
    }

    @Test func elMargeEsDeTresSegonsALesDuesBandes() throws {
        try escriuRollout(a: sessions, id: id(1), cwd: repo, timestamp: hora.addingTimeInterval(3))
        try escriuRollout(a: sessions, id: id(2), cwd: altre, timestamp: hora.addingTimeInterval(-3))
        #expect(lector.lliga([proces(1, repo, hora), proces(2, altre, hora)]).map(\.sessionId) == [id(1), id(2)])
        #expect(lector.lliga([proces(1, repo, hora.addingTimeInterval(-3.5))]).map(\.sessionId) == [nil])
    }

    @Test func duesConversesAlMateixTempsNoLliguenCap() throws {
        try escriuRollout(a: sessions, id: id(1), cwd: repo, timestamp: hora.addingTimeInterval(1))
        try escriuRollout(a: sessions, id: id(2), cwd: repo, timestamp: hora.addingTimeInterval(2))
        #expect(lector.lliga([proces(101, repo, hora)]).map(\.sessionId) == [nil])
    }

    @Test func unaConversaDeDosProcessosNoEsDeCap() throws {
        try escriuRollout(a: sessions, id: id(1), cwd: repo, timestamp: hora.addingTimeInterval(1))
        let lligams = lector.lliga([proces(101, repo, hora), proces(102, repo, hora.addingTimeInterval(2))])
        #expect(lligams.map(\.sessionId) == [nil, nil])
    }

    @Test func nomesLesDelTerminal() throws {
        try escriuRollout(a: sessions, id: id(1), cwd: repo, timestamp: hora.addingTimeInterval(1), originator: "codex_exec")
        #expect(lector.lliga([proces(101, repo, hora)]).map(\.sessionId) == [nil])
        #expect(lector.recents(carpeta: repo).isEmpty)
        // I una d'`exec` al mateix temps no fa dubtar.
        try escriuRollout(a: sessions, id: id(2), cwd: repo, timestamp: hora.addingTimeInterval(1))
        #expect(lector.lliga([proces(101, repo, hora)]).map(\.sessionId) == [id(2)])
    }

    @Test func unaConversaDelDiaAnterior() throws {
        // El procés arrenca a les 00:00:01 UTC; la conversa, a les 23:59:59 del dia abans, a la carpeta d'aquell dia.
        let mitjanit = Date(timeIntervalSince1970: 1_797_120_000)  // 13/12/2026 00:00:00 UTC
        try escriuRollout(a: sessions, id: id(1), cwd: repo, timestamp: mitjanit.addingTimeInterval(-1))
        #expect(FileManager.default.fileExists(atPath: sessions.appending(path: "2026/12/12").path))
        #expect(lector.lliga([proces(101, repo, mitjanit.addingTimeInterval(1))]).map(\.sessionId) == [id(1)])
        // I a la carpeta de l'endemà (un altre fus).
        try FileManager.default.removeItem(at: sessions)
        try escriuRollout(a: sessions, id: id(2), cwd: repo, timestamp: mitjanit.addingTimeInterval(2), dia: "2026/12/14")
        #expect(lector.lliga([proces(101, repo, mitjanit.addingTimeInterval(1))]).map(\.sessionId) == [id(2)])
        // Dos dies abans, ja no es mira.
        try FileManager.default.removeItem(at: sessions)
        try escriuRollout(a: sessions, id: id(3), cwd: repo, timestamp: mitjanit.addingTimeInterval(2), dia: "2026/12/10")
        #expect(lector.lliga([proces(101, repo, mitjanit.addingTimeInterval(1))]).map(\.sessionId) == [nil])
    }

    @Test func elsDiesAlVoltantEnUTCIEnLHoraLocal() {
        let dies = LectorCodex.diesAlVoltant(hora)
        #expect(dies.isSuperset(of: ["2026/12/11", "2026/12/12", "2026/12/13"]))
        #expect(dies.count >= 3 && dies.count <= 5)
    }

    @Test func resumeAmbUnIdMana() throws {
        try escriuRollout(a: sessions, id: id(1), cwd: repo, timestamp: hora.addingTimeInterval(1))
        try escriuRollout(a: sessions, id: id(2), cwd: repo, timestamp: hora.addingTimeInterval(-86_400))
        let lligams = lector.lliga([
            proces(101, repo, hora, repren: id(2).uppercased()),
            proces(102, repo, hora.addingTimeInterval(1), repren: "la-meva-conversa"),
            proces(103, altre, hora, repren: id(9)),  // encara no és enlloc: l'argv mana igualment
        ])
        // La conversa nova de la carpeta, al mateix temps, no és de cap: la 101 en reprèn una altra i la 102, un nom.
        #expect(lligams.map(\.sessionId) == [id(2), nil, id(9)])
    }

    @Test func unaConversaRepresaPerUnAltreNoEsLligaPerLHora() throws {
        try escriuRollout(a: sessions, id: id(1), cwd: repo, timestamp: hora.addingTimeInterval(1))
        let lligams = lector.lliga([proces(101, repo, hora), proces(102, altre, hora, repren: id(1))])
        #expect(lligams.map(\.sessionId) == [nil, id(1)])
    }

    @Test func lesConversesDesDeLInici() throws {
        try escriuRollout(a: sessions, id: id(1), cwd: repo, timestamp: hora.addingTimeInterval(1))
        try escriuRollout(a: sessions, id: id(2), cwd: repo, timestamp: hora.addingTimeInterval(3_600))  // un `/new`
        try escriuRollout(a: sessions, id: id(3), cwd: repo, timestamp: hora.addingTimeInterval(-60))    // d'abans
        try escriuRollout(a: sessions, id: id(4), cwd: altre, timestamp: hora.addingTimeInterval(60))    // una altra carpeta
        try escriuRollout(a: sessions, id: id(5), cwd: repo, timestamp: hora.addingTimeInterval(60), originator: "codex_exec")
        try escriuRollout(a: sessions, id: id(6), cwd: repo, timestamp: hora.addingTimeInterval(3 * 86_400))  // dies després
        let lligam = try #require(lector.lliga([proces(101, repo, hora)]).first)
        #expect(lligam.sessionId == id(1))
        #expect(lligam.conversesDesDInici == [id(1), id(2), id(6)])
        // Sense carpeta, cap.
        #expect(lector.lliga([proces(101, nil, hora)]).first?.conversesDesDInici == [])
    }

    // MARK: - Les recents i on és

    @Test func lesRecentsDUnaCarpeta() throws {
        let fa = { (s: TimeInterval) in self.hora.addingTimeInterval(-s) }
        try escriuRollout(a: sessions, id: id(1), cwd: repo, timestamp: fa(5 * 86_400), modificat: fa(10))
        try escriuRollout(a: sessions, id: id(2), cwd: repo, timestamp: fa(3_600), modificat: fa(3_000))
        try escriuRollout(a: sessions, id: id(3), cwd: repo, timestamp: fa(7_200), modificat: fa(5))
        try escriuRollout(a: sessions, id: id(4), cwd: altre, timestamp: fa(60), modificat: fa(1))
        try escriuRollout(a: sessions, id: id(5), cwd: repo, timestamp: fa(60), originator: "codex_exec", modificat: fa(1))
        try escriuRollout(a: sessions, id: id(6), cwd: repo, timestamp: fa(60), modificat: fa(2),
                          primeraLinia: #"{"type":"session_meta""#)
        // La mateixa conversa en un altre fitxer, més antic: un sol cop, amb la data del més recent.
        try escriuRollout(a: sessions, id: id(3), cwd: repo, timestamp: fa(10 * 86_400), modificat: fa(9_000))
        #expect(lector.recents(carpeta: repo) == [
            LectorTranscripcions.Recent(id: id(3), darrerMissatge: fa(5)),
            LectorTranscripcions.Recent(id: id(1), darrerMissatge: fa(10)),
            LectorTranscripcions.Recent(id: id(2), darrerMissatge: fa(3_000)),
        ])
        #expect(lector.recents(carpeta: repo, maxim: 2).map(\.id) == [id(3), id(1)])
        #expect(lector.recents(carpeta: altre).map(\.id) == [id(4)])
        #expect(lector.recents(carpeta: try tmp.carpeta("buida")).isEmpty)
    }

    @Test func onEsUnaConversa() throws {
        let fitxer = try escriuRollout(a: sessions, id: id(1), cwd: repo, timestamp: hora)
        #expect(lector.on(sessio: id(1))?.path == fitxer.path)
        #expect(lector.on(sessio: id(1).uppercased())?.path == fitxer.path)
        #expect(lector.on(sessio: id(2)) == nil)
        #expect(lector.on(sessio: "la-meva-conversa") == nil)
    }

    @Test func nomesLesCarpetesDelsDies() throws {
        try escriuRollout(a: sessions, id: id(1), cwd: repo, timestamp: hora, dia: "arxiu/12/12")
        try escriuRollout(a: sessions, id: id(2), cwd: repo, timestamp: hora, dia: "2026/12/1")
        try escriuRollout(a: sessions, id: id(3), cwd: repo, timestamp: hora)
        // Un fitxer que no és `rollout-*.jsonl`, i un enllaç a un dia, no compten.
        try Data("{}".utf8).write(to: sessions.appending(path: "2026/12/12/altre.jsonl"))
        try FileManager.default.createSymbolicLink(at: sessions.appending(path: "2026/12/13"),
                                                   withDestinationURL: sessions.appending(path: "2026/12/12"))
        #expect(lector.dies() == ["2026/12/12"])
        #expect(lector.recents(carpeta: repo).map(\.id) == [id(3)])
        #expect(lector.on(sessio: id(1)) == nil)
    }

    @Test func senseLaCarpetaDeConverses() {
        let lector = LectorCodex(sessions: tmp.url("no-hi-es"))
        #expect(lector.dies().isEmpty)
        #expect(lector.recents(carpeta: repo).isEmpty)
        #expect(lector.on(sessio: id(1)) == nil)
        #expect(lector.lliga([proces(101, repo, hora)]) == [
            LectorCodex.Lligam(pid: 101, sessionId: nil, conversesDesDInici: []),
        ])
        #expect(lector.lliga([]).isEmpty)
    }
}

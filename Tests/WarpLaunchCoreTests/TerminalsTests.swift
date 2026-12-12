import Foundation
import Testing
@testable import WarpLaunchCore

// Saber què hi ha obert a Warp sense la seva base: l'ajust de la restauració de sessió i els terminals vius (0.22.0). Tot amb
// processos inventats i carpetes temporals.

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }

@Suite struct LectorAjustosWarpTests {
    @Test(arguments: [
        ("[general]\nrestore_session = false\n", false),
        ("[general]\nrestore_session = true\n", true),
        ("[general]\nlogin_item = false\n", true),
        ("", true),
        ("[altra]\nrestore_session = false\n", true),
        ("restore_session = false\n", true),
        ("# [general]\n# restore_session = false\n", true),
        ("[general]\n  restore_session=false  # un comentari\n", false),
        ("general.restore_session = false\n", false),
        ("[appearance.tema]\nx = 1\n\n[general]\nrestore_session = false\n[terminal]\ny = 2\n", false),
        ("[general]\nrestore_session = false\n[terminal]\nrestore_session = true\n", false),
    ])
    func llegeixLaClau(toml: String, desa: Bool) {
        #expect(LectorAjustosWarp.desaFinestres(toml: toml) == desa)
    }

    @Test func senseFitxerEsElValorPerDefecteDeWarp() throws {
        let tmp = try CarpetaTemporal()
        #expect(LectorAjustosWarp(ruta: tmp.url("no-hi-es.toml")).desaFinestres())
        try Data("[general]\nrestore_session = false\n".utf8).write(to: tmp.url("settings.toml"))
        #expect(!LectorAjustosWarp(ruta: tmp.url("settings.toml")).desaFinestres())
    }
}

@Suite struct TerminalsDeWarpTests {
    /// La forma real (05/11/2026, `ps` i `KERN_PROCARGS2`): els shells pengen del `terminal-server`, sense entorn, i el pane i
    /// la marca surten dels seus fills.
    @Test func elsFillsDelTerminalServer() {
        var p = ProcessosFalsos.ambWarp()
        p.claude(101, argv: ["claude", "--resume", "x"], uuid: uuidDeProva("A"),
                 entorn: [OrdreClaude.variableMarca: id(1).uuidString])
        p.carpetes[1101] = "/x/t1"
        // Un shell sense fills: se'n sap la carpeta, i prou.
        p.processos[200] = (InfoProces(executable: "/bin/zsh", argv: ["-zsh"]), 50)
        p.carpetes[200] = "/x/t2"
        // Un shell amb un altre programa, que porta el pane.
        p.processos[300] = (InfoProces(executable: "/bin/zsh", argv: ["-zsh"]), 50)
        p.processos[301] = (InfoProces(executable: "/usr/bin/vim", argv: ["vim"],
                                       entorn: ["WARP_TERMINAL_SESSION_UUID": uuidDeProva("b")]), 300)
        // Un Claude de Terminal, i un net del shell amb una marca: no són de Warp, o no diuen res d'aquest terminal.
        p.claude(102, argv: ["claude"], uuid: nil, dinsDeWarp: false, entorn: [OrdreClaude.variableMarca: id(2).uuidString])
        p.processos[302] = (InfoProces(executable: "/bin/sh", argv: ["sh"], entorn: [OrdreClaude.variableMarca: id(3).uuidString]), 301)

        #expect(p.terminalsDeWarp(executable: ProcessosFalsos.executableWarp) == [
            TerminalViu(pid: 200, carpeta: "/x/t2"),
            TerminalViu(pid: 300, pane: uuidDeProva("b")),
            TerminalViu(pid: 1101, carpeta: "/x/t1", pane: uuidDeProva("a"), marca: id(1), claude: true, conversa: "x"),
        ])
    }

    /// Sense Warp no n'hi ha cap; ni són de Warp els d'un altre programa que es digui igual.
    @Test func nomesElsDelTerminalServerDeWarp() {
        #expect(ProcessosFalsos().terminalsDeWarp(executable: ProcessosFalsos.executableWarp).isEmpty)
        var p = ProcessosFalsos()
        p.processos[50] = (InfoProces(executable: "/tmp/stable", argv: ["/tmp/stable", "terminal-server"]), 1)
        p.processos[51] = (InfoProces(executable: "/bin/zsh", argv: ["-zsh"]), 50)
        #expect(p.terminalsDeWarp(executable: ProcessosFalsos.executableWarp).isEmpty)
        // L'app de Warp no és el seu `terminal-server`: un procés que pengi de l'app no és cap terminal.
        var q = ProcessosFalsos.ambWarp()
        q.processos[41] = (InfoProces(executable: "/bin/zsh", argv: ["-zsh"]), 40)
        #expect(q.terminalsDeWarp(executable: ProcessosFalsos.executableWarp).isEmpty)
    }

    /// 0.34.0: de cada shell, l'hora d'inici, que amb el pid el reconeix encara que no tingui cap fill. Si no s'ha pogut llegir,
    /// el shell no es pot recordar: el pid sol no val, perquè es reutilitza.
    @Test func lHoraDIniciDelShell() {
        var p = ProcessosFalsos.ambWarp()
        let hora = IniciProces(segons: 1_793_750_400, microsegons: 123_456)
        p.processos[200] = (InfoProces(executable: "/bin/zsh", argv: ["-zsh"]), 50)
        p.carpetes[200] = "/x/t2"
        p.inicis[200] = hora
        p.processos[201] = (InfoProces(executable: "/bin/zsh", argv: ["-zsh"]), 50)
        let terminals = p.terminalsDeWarp(executable: ProcessosFalsos.executableWarp)
        #expect(terminals == [TerminalViu(pid: 200, carpeta: "/x/t2", inici: hora), TerminalViu(pid: 201)])
        #expect(terminals.first?.shell == ShellRecordat(pid: 200, inici: hora))
        #expect(terminals.last?.shell == nil)
    }

    /// 1.1.0: un Codex interactiu fill del shell (la forma real, 12/12/2026: `codex --yolo`, fill directe de `-zsh`), amb la
    /// conversa de `resume <id>` i el seu pid. La marca i el pane, com amb Claude, del fill directe.
    @Test func unCodexFillDelShell() {
        var p = ProcessosFalsos.ambWarp()
        p.codex(101, argv: ["codex", "--yolo"], uuid: uuidDeProva("a"), entorn: [OrdreClaude.variableMarca: id(1).uuidString])
        p.carpetes[1101] = "/x/t1"
        p.codex(102, argv: ["codex", "resume", "--dangerously-bypass-approvals-and-sandbox", "conv-1"], uuid: uuidDeProva("b"))
        #expect(p.terminalsDeWarp(executable: ProcessosFalsos.executableWarp) == [
            TerminalViu(pid: 1101, carpeta: "/x/t1", pane: uuidDeProva("a"), marca: id(1), codex: true, pidCodex: 101),
            TerminalViu(pid: 1102, pane: uuidDeProva("b"), codex: true, conversaCodex: "conv-1", pidCodex: 102),
        ])
    }

    /// Instal·lat amb npm: el shell obre `node`, i `node`, el binari `codex` (2 nivells). El `node` no és Codex, encara que
    /// porti la ruta de `codex` com a argument.
    @Test func unCodexDeNpm() {
        var p = ProcessosFalsos.ambWarp()
        p.processos[1101] = (InfoProces(executable: "/bin/zsh", argv: ["-zsh"]), 50)
        p.processos[101] = (InfoProces(executable: "/usr/local/bin/node", argv: ["node", "/usr/local/bin/codex", "resume", "c-2"],
                                       entorn: ["WARP_TERMINAL_SESSION_UUID": uuidDeProva("a")]), 1101)
        p.processos[201] = (InfoProces(executable: "/usr/local/lib/node_modules/@openai/codex/vendor/codex/codex",
                                       argv: ["/usr/local/lib/node_modules/@openai/codex/vendor/codex/codex", "resume", "c-2"]), 101)
        #expect(p.terminalsDeWarp(executable: ProcessosFalsos.executableWarp) == [
            TerminalViu(pid: 1101, pane: uuidDeProva("a"), codex: true, conversaCodex: "c-2", pidCodex: 201),
        ])
    }

    /// Fins a 3 nivells per sota del shell, i no més avall.
    @Test func fins3Nivells() {
        func cadena(_ nivells: Int) -> ProcessosFalsos {
            var p = ProcessosFalsos.ambWarp()
            p.processos[1101] = (InfoProces(executable: "/bin/zsh", argv: ["-zsh"]), 50)
            var pare: Int32 = 1101
            for n in 1..<nivells {
                p.processos[Int32(200 + n)] = (InfoProces(executable: "/bin/sh", argv: ["sh"]), pare)
                pare = Int32(200 + n)
            }
            p.processos[300] = (InfoProces(executable: "/x/bin/codex", argv: ["codex"]), pare)
            return p
        }
        #expect(cadena(3).terminalsDeWarp(executable: ProcessosFalsos.executableWarp).map(\.pidCodex) == [300])
        #expect(cadena(4).terminalsDeWarp(executable: ProcessosFalsos.executableWarp).map(\.codex) == [false])
    }

    /// No són cap pestanya de Codex: les subordres que no obren cap conversa (`app-server`, `exec`), un procés que no es diu
    /// exactament `codex` (`codex-code-mode-host`, a `…/bin/`), i un Codex que penja d'un Claude o d'un altre Codex (és seu).
    @Test func elsQueNoSonCodex() {
        var p = ProcessosFalsos.ambWarp()
        p.codex(101, argv: ["codex", "app-server"], uuid: nil)
        p.codex(102, argv: ["codex", "exec", "fes-ho"], uuid: nil)
        p.processos[1103] = (InfoProces(executable: "/bin/zsh", argv: ["-zsh"]), 50)
        p.processos[103] = (InfoProces(executable: "/Users/prova/.local/share/codex/packages/standalone/current/bin/codex-code-mode-host",
                                       argv: ["/Users/prova/.local/share/codex/packages/standalone/current/bin/codex-code-mode-host"]), 1103)
        p.claude(104, argv: ["claude"], uuid: nil)
        p.processos[204] = (InfoProces(executable: "/bin/zsh", argv: ["zsh", "-c", "codex"]), 104)
        p.processos[304] = (InfoProces(executable: "/x/bin/codex", argv: ["codex"]), 204)
        // Un Codex que no és interactiu (un `exec`) tampoc no és pare de cap pestanya de Codex.
        p.codex(105, argv: ["codex", "exec", "fes-ho"], uuid: nil)
        p.processos[205] = (InfoProces(executable: "/x/bin/codex", argv: ["codex"]), 105)
        let terminals = p.terminalsDeWarp(executable: ProcessosFalsos.executableWarp)
        #expect(terminals.map(\.pid) == [1101, 1102, 1103, 1104, 1105])
        #expect(terminals.allSatisfy { !$0.codex && $0.pidCodex == nil && $0.conversaCodex == nil })
        #expect(terminals.map(\.claude) == [false, false, false, true, false])
    }

    /// L'executable compta pel seu nom exacte, tant a l'`argv[0]` com a la ruta (un enllaç com `~/.local/bin/codex`).
    @Test func elNomExacte() {
        #expect(InfoProces(executable: "/x/standalone/current/bin/codex", argv: ["codex", "--yolo"]).esCodex)
        #expect(InfoProces(executable: "/x/bin/codex", argv: ["/x/bin/codex"]).esCodex)
        #expect(InfoProces(executable: "/x/bin/alguna-cosa", argv: ["/Users/prova/.local/bin/codex"]).esCodex)
        #expect(!InfoProces(executable: "/x/bin/codex-code-mode-host", argv: ["codex-code-mode-host"]).esCodex)
        #expect(!InfoProces(executable: "/x/codex/bin/zsh", argv: ["-zsh"]).esCodex)
        #expect(!InfoProces(executable: "/usr/local/bin/node", argv: ["node", "/usr/local/bin/codex"]).esCodex)
        #expect(!InfoProces(executable: "/x/bin/codex", argv: ["codex", "app-server"]).esCodex)
    }

    /// El JSON de `llegeix --json`: sense Codex, igual que abans de la 1.1.0, i un d'abans es llegeix.
    @Test func elJSONSenseCodexNoCanvia() throws {
        let codificador = JSONEncoder()
        codificador.outputFormatting = [.sortedKeys]
        let sense = TerminalViu(pid: 7, carpeta: "/x", claude: true)
        #expect(String(decoding: try codificador.encode(sense), as: UTF8.self) == #"{"carpeta":"\/x","claude":true,"pid":7}"#)
        #expect(try JSONDecoder().decode(TerminalViu.self, from: Data(#"{"pid":7,"claude":false}"#.utf8)) == TerminalViu(pid: 7))
        let amb = TerminalViu(pid: 8, codex: true, conversaCodex: "c", pidCodex: 9)
        #expect(try JSONDecoder().decode(TerminalViu.self, from: codificador.encode(amb)) == amb)
    }

    /// Una marca que no és un UUID no és cap marca.
    @Test func unaMarcaEstranyaNoCompta() {
        var p = ProcessosFalsos.ambWarp()
        p.claude(101, argv: ["claude"], uuid: nil, entorn: [OrdreClaude.variableMarca: "no-es-un-uuid"])
        #expect(p.terminalsDeWarp(executable: ProcessosFalsos.executableWarp) == [TerminalViu(pid: 1101, claude: true)])
    }
}

@Suite("La lectura amb la restauració de sessió desactivada")
struct LecturaSenseFinestresTests {
    private struct Escenari {
        let tmp: CarpetaTemporal
        let lector: Lector
        let sessions: URL

        init(ajustos: String?, base: Bool = true) throws {
            tmp = try CarpetaTemporal()
            let inici = try tmp.carpeta("inici")
            let a = try tmp.carpeta("inici/a")
            if base {
                let warp = try BaseWarpDeProva(a: tmp.url("warp.sqlite"))
                try warp.finestra(1)
                try warp.pestanya(1, finestra: 1, titol: "D'abans")
                try warp.paneTerminal(10, pestanya: 1, uuid: uuidDeProva("c"), cwd: a)
            }
            if let ajustos { try Data(ajustos.utf8).write(to: tmp.url("settings.toml")) }
            sessions = tmp.url("sessions")
            var processos = ProcessosFalsos.ambWarp()
            try escriuSessio(a: sessions, pid: 101, sessionId: "s-101", cwd: a)
            processos.claude(101, argv: ["claude"], uuid: uuidDeProva("c"), entorn: [OrdreClaude.variableMarca: id(1).uuidString])
            processos.carpetes[1101] = a
            lector = Lector(rutaWarp: tmp.url("warp.sqlite"), rutaAjustos: tmp.url("settings.toml"), carpetaSessions: sessions,
                            processos: processos, warp: { .perOmissio }, lectorCodex: LectorCodex(sessions: tmp.url("codex")), inici: inici)
        }
    }

    /// El que hi ha a la base és d'abans: no surt, encara que un pane coincideixi, i les sessions queden sense pestanya.
    @Test func noEsFiaDeLaBase() throws {
        let e = try Escenari(ajustos: "[general]\nrestore_session = false\n")
        let lectura = try e.lector.llegeix()
        #expect(lectura.warpDesaFinestres == false)
        #expect(lectura.finestres.isEmpty)
        #expect(lectura.sessionsSensePestanya.map(\.sessionId) == ["s-101"])
        #expect(lectura.terminals.map(\.pane) == [uuidDeProva("c")])
        #expect(lectura.terminals.map(\.marca) == [id(1)])
        #expect(ResumWarp(lectura).descripcio == "Warp: 1 terminal · 1 sessió de Claude")
    }

    /// D19: `.sempre` llegeix la foto encara que l'ajust digui que no desa, i `.mai` no se'n fia encara que digui que sí.
    @Test func elModeDeLaBaseManaSobreLAjust() throws {
        let desactivat = try Escenari(ajustos: "[general]\nrestore_session = false\n")
        let foto = try desactivat.lector.llegeix(base: .sempre)
        #expect(foto.warpDesaFinestres == true)
        #expect(foto.finestres.count == 1)

        let activat = try Escenari(ajustos: "[general]\nrestore_session = true\n")
        let enRefresc = try activat.lector.llegeix(base: .mai)
        #expect(enRefresc.warpDesaFinestres == false)
        #expect(enRefresc.finestres.isEmpty)
    }

    /// Ni tan sols la fa servir: sense la base (o sense permís per llegir-la), es pot llegir igualment.
    @Test func noNecessitaLaBase() throws {
        let e = try Escenari(ajustos: "[general]\nrestore_session = false\n", base: false)
        #expect(try e.lector.llegeix().terminals.count == 1)
    }

    /// Amb la restauració activada, o sense ajust, tot és com abans, i també hi ha els terminals.
    @Test(arguments: ["[general]\nrestore_session = true\n", nil] as [String?])
    func ambLaRestauracioActivadaEsLlegeixLaBase(ajustos: String?) throws {
        let e = try Escenari(ajustos: ajustos)
        let lectura = try e.lector.llegeix()
        #expect(lectura.warpDesaFinestres == true)
        #expect(lectura.finestres.count == 1)
        #expect(lectura.sessionsSensePestanya.isEmpty)
        #expect(lectura.terminals.count == 1)
        #expect(ResumWarp(lectura).descripcio == "Warp: 1 finestra · 1 pestanya · 1 sessió de Claude")
    }

    /// `warp-launch llegeix` ho explica, i llista els terminals.
    @Test func lInformeHoDiu() throws {
        let e = try Escenari(ajustos: "[general]\nrestore_session = false\n")
        let text = Informe.text(try e.lector.llegeix(), inici: e.tmp.url("inici").path)
        #expect(text.contains("Warp: 1 terminal viu, 1 amb Claude."))
        #expect(text.contains("Warp no desa les finestres"))
        #expect(text.contains("Terminals:"))
        #expect(!text.contains("base de Warp"), "no ha de dir que la pestanya no és a la base")
    }
}

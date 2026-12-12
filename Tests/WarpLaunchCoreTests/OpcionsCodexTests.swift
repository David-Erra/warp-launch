import Foundation
import Testing
@testable import WarpLaunchCore

// L'`argv` d'un procés `codex` (1.1.0): si és la interfície interactiva d'una conversa i quina conversa reprèn. Les formes
// surten de l'ajuda de Codex CLI 0.177.3 (`codex --help` i `codex resume --help`, docs/fets-verificats.md, «Codex»).

@Suite struct OpcionsCodexTests {
    private let id = "019b1c2d-3e4f-7a5b-8c6d-0e1f2a3b4c5d"

    /// La forma real (12/12/2026, `ps`): `codex --yolo`, sense subordre.
    @Test func elCodexDeLaPestanyaDeLAutor() {
        let o = OpcionsCodex.analitza(["codex", "--yolo"])
        #expect(o.interactiu)
        #expect(o.saltaPermisos)
        #expect(o.repren == nil)
        #expect(o.altres.isEmpty && o.prompt.isEmpty && o.desconegudes.isEmpty)
    }

    /// `codex resume <id>`, amb les opcions abans o després de la subordre.
    @Test(arguments: [
        ["codex", "resume", "019b1c2d-3e4f-7a5b-8c6d-0e1f2a3b4c5d"],
        ["codex", "resume", "--dangerously-bypass-approvals-and-sandbox", "019b1c2d-3e4f-7a5b-8c6d-0e1f2a3b4c5d"],
        ["codex", "-m", "gpt-5", "resume", "019b1c2d-3e4f-7a5b-8c6d-0e1f2a3b4c5d", "i ara què"],
        ["/x/bin/codex", "--profile=feina", "resume", "-C", "/x/repo", "019b1c2d-3e4f-7a5b-8c6d-0e1f2a3b4c5d"],
    ])
    func repren(argv: [String]) {
        let o = OpcionsCodex.analitza(argv)
        #expect(o.subordre == "resume")
        #expect(o.interactiu)
        #expect(o.repren == id)
    }

    /// El primer missatge després de la conversa, i les opcions que l'app no fa servir, amb els seus valors.
    @Test func elPrimerMissatgeILesAltres() {
        let o = OpcionsCodex.analitza(["codex", "-m", "gpt-5", "-c", "model_reasoning_effort=high", "resume",
                                       "--dangerously-bypass-approvals-and-sandbox", id, "continua"])
        #expect(o.saltaPermisos)
        #expect(o.altres == ["-m", "gpt-5", "-c", "model_reasoning_effort=high"])
        #expect(o.prompt == ["continua"])
        #expect(o.repren == id)
    }

    /// `--last` i `resume` sense res no diuen cap conversa: la tria Codex (o el selector).
    @Test func senseConversa() {
        let ultima = OpcionsCodex.analitza(["codex", "resume", "--last"])
        #expect(ultima.interactiu && ultima.ultima && ultima.repren == nil)
        let ambMissatge = OpcionsCodex.analitza(["codex", "resume", "--last", "fes-ho"])
        #expect(ambMissatge.repren == nil && ambMissatge.prompt == ["fes-ho"])
        let selector = OpcionsCodex.analitza(["codex", "resume"])
        #expect(selector.interactiu && selector.repren == nil)
    }

    /// `fork` obre la interfície, però en una conversa nova: no en reprèn cap.
    @Test func forkNoReprenCap() {
        let o = OpcionsCodex.analitza(["codex", "fork", id])
        #expect(o.interactiu)
        #expect(o.sessio == id)
        #expect(o.repren == nil)
    }

    /// Un primer missatge que no és cap subordre, també amb una imatge (que en pren tants valors com hi hagi).
    @Test func unPrimerMissatge() {
        let o = OpcionsCodex.analitza(["codex", "arregla els tests"])
        #expect(o.interactiu && o.subordre == nil && o.prompt == ["arregla els tests"])
        // Després d'un primer missatge, «resume» és part del missatge, no la subordre.
        let missatge = OpcionsCodex.analitza(["codex", "hola", "resume"])
        #expect(missatge.subordre == nil && missatge.prompt == ["hola", "resume"])
        let imatge = OpcionsCodex.analitza(["codex", "-i", "a.png", "b.png", "--search", "--", "mira-ho"])
        #expect(imatge.altres == ["-i", "a.png", "b.png", "--search"])
        #expect(imatge.prompt == ["mira-ho"])
        let enganxat = OpcionsCodex.analitza(["codex", "-mgpt-5", "--model=gpt-5", "hola"])
        #expect(enganxat.altres == ["-mgpt-5", "--model=gpt-5"] && enganxat.prompt == ["hola"])
    }

    /// Les subordres que no obren cap conversa a la pestanya, l'ajuda i la versió.
    @Test(arguments: [
        ["codex", "app-server"], ["codex", "exec", "fes-ho"], ["codex", "e", "fes-ho"], ["codex", "mcp", "list"],
        ["codex", "mcp-server"], ["codex", "login"], ["codex", "logout"], ["codex", "apply"], ["codex", "a"],
        ["codex", "sandbox", "macos", "ls"], ["codex", "debug"], ["codex", "completion", "zsh"], ["codex", "cloud"],
        ["codex", "features", "list"], ["codex", "help"], ["codex", "agents"], ["codex", "--yolo", "exec-server"],
        ["codex", "--help"], ["codex", "-V"], ["codex", "resume", "--help"], ["codex", "-m", "o3", "review"],
    ])
    func noSonInteractius(argv: [String]) {
        #expect(!OpcionsCodex.analitza(argv).interactiu)
    }

    /// Una opció que no surt a l'ajuda: no se sap si pren cap valor, i el que la segueix compta com a missatge.
    @Test func unaOpcioDesconeguda() {
        let o = OpcionsCodex.analitza(["codex", "--nova", "resume", id])
        #expect(o.desconegudes == ["--nova"])
        #expect(o.altres == ["--nova"])
        #expect(o.repren == id)
    }
}

import Foundation

/// Opcions d'arrencada de Codex (OpenAI) que interessen a Warp Launch, extretes de l'`argv` d'un procés `codex` (1.1.0).
///
/// `analitza` llegeix l'`argv` com l'ajuda de Codex CLI 0.177.3 (`codex --help` i `codex resume --help`, 12/12/2026;
/// docs/fets-verificats.md, «Codex»): `codex [opcions] [PROMPT]` o `codex [opcions] <subordre> [arguments]`. Només la
/// interfície interactiva (sense subordre, `resume` o `fork`) és la d'una pestanya: la resta (`exec`, `app-server`, `mcp`,
/// `login`…) no obre cap conversa a la pestanya (`interactiu`). De `resume <id>` en treu la conversa (`repren`); amb `--last`,
/// cap, perquè la tria Codex.
///
/// Les opcions que l'app no fa servir van a `altres`, en ordre i amb els seus valors; les que no són a l'ajuda, també a
/// `desconegudes`, sense cap valor (no se sap si en prenen).
public struct OpcionsCodex: Codable, Sendable, Equatable {
    /// La subordre (`resume`, `exec`…), o `nil` si no n'hi ha: la interfície interactiva directa.
    public var subordre: String?
    /// La conversa (un UUID o un nom) del primer argument de `resume` o de `fork`, tal com s'ha escrit.
    public var sessio: String?
    /// `--last`: Codex tria la conversa més recent.
    public var ultima: Bool
    /// `--dangerously-bypass-approvals-and-sandbox` o `--yolo` (un àlies amagat, que no surt a l'ajuda).
    public var saltaPermisos: Bool
    /// `-h`, `--help`, `-V` o `--version`: Codex només escriu un text i acaba.
    public var ajuda: Bool
    /// Les opcions que l'app no fa servir, amb els seus valors, en ordre i tal com s'han escrit.
    public var altres: [String]
    /// El primer missatge: els arguments que no són de cap opció ni la conversa, i tot el que va després de `--`.
    public var prompt: [String]
    /// Opcions que no surten a l'ajuda de Codex: són a `altres`, sense cap valor.
    public var desconegudes: [String]

    public init(subordre: String? = nil, sessio: String? = nil, ultima: Bool = false, saltaPermisos: Bool = false,
                ajuda: Bool = false, altres: [String] = [], prompt: [String] = [], desconegudes: [String] = []) {
        self.subordre = subordre
        self.sessio = sessio
        self.ultima = ultima
        self.saltaPermisos = saltaPermisos
        self.ajuda = ajuda
        self.altres = altres
        self.prompt = prompt
        self.desconegudes = desconegudes
    }

    /// Les subordres que obren la interfície interactiva d'una conversa, com sense cap subordre.
    static let subordresInteractives: Set<String> = ["resume", "fork"]

    /// Totes les subordres de Codex CLI 0.177.3 (i les d'abans que diu el pla: `apply`, `a`, `mcp-server`, `cloud`), amb els
    /// àlies. Un argument que no hi és, sense subordre, és el primer missatge. `agents` també és interactiva, però no és cap
    /// conversa: tria entre les que ja hi ha, i l'app no la sabria tornar a obrir.
    static let subordres: Set<String> = [
        "agents", "exec", "e", "review", "login", "logout", "mcp", "mcp-server", "plugin", "app-server", "remote-control",
        "app", "completion", "update", "doctor", "sandbox", "debug", "resume", "queue", "archive", "delete",
        "migrate-rollouts", "migrate-nfs-db", "unarchive", "fork", "exec-server", "features", "help", "apply", "a", "cloud",
    ]

    /// Les opcions que prenen un valor (el següent argument, `--opcio=valor` o, les curtes, `-mvalor`).
    static let ambValor: Set<String> = [
        "-c", "--config", "--enable", "--disable", "--remote", "--remote-auth-token-env", "--env", "-m", "--model",
        "--local-provider", "-p", "--profile", "-s", "--sandbox", "-C", "--cd", "--add-dir", "-a", "--ask-for-approval",
    ]
    /// Les que en prenen un o més: tots els arguments següents que no són opcions (`-i, --image <FILE>...`).
    static let ambValors: Set<String> = ["-i", "--image"]
    /// Les que no en prenen cap.
    static let senseValor: Set<String> = [
        "--strict-config", "--cloud", "--oss", "--approve-for-me", "--dangerously-bypass-hook-trust", "--worktree",
        "--search", "--no-alt-screen", "--no-daemon", "--all", "--include-non-interactive",
    ]
    static let saltaPermisosNoms: Set<String> = ["--dangerously-bypass-approvals-and-sandbox", "--yolo"]
    static let ajudaNoms: Set<String> = ["-h", "--help", "-V", "--version"]

    /// Si és la interfície interactiva d'una conversa: sense subordre, `resume` o `fork`, i no l'ajuda ni la versió.
    public var interactiu: Bool {
        !ajuda && (subordre.map(Self.subordresInteractives.contains) ?? true)
    }

    /// La conversa que Codex reprèn: el primer argument de `resume`, si no hi ha `--last`. `fork` en fa una de nova.
    public var repren: String? {
        subordre == "resume" && !ultima ? sessio : nil
    }

    /// Analitza l'`argv` complet d'un procés `codex` (el primer element és l'executable). Després d'una subordre que no és
    /// `resume` ni `fork`, no mira res més.
    public static func analitza(_ argv: [String]) -> OpcionsCodex {
        var o = OpcionsCodex()
        var pila = Array(argv.dropFirst().reversed())

        while let arg = pila.popLast() {
            if arg == "--" {
                o.prompt += pila.reversed()
                break
            }
            if esOpcio(arg) {
                o.opcio(arg, pila: &pila)
                continue
            }
            // Un argument que no és cap opció.
            if o.subordre == nil, o.prompt.isEmpty, subordres.contains(arg) {
                o.subordre = arg
                if !subordresInteractives.contains(arg) { break }
            } else if subordresInteractives.contains(o.subordre ?? ""), o.sessio == nil, o.prompt.isEmpty {
                o.sessio = arg
            } else {
                o.prompt.append(arg)
            }
        }

        // Amb `--last`, el primer argument de `resume` és el primer missatge (no hi ha cap conversa per triar).
        if o.ultima, let sessio = o.sessio {
            o.prompt.insert(sessio, at: 0)
            o.sessio = nil
        }
        return o
    }

    /// Més d'un caràcter i comença per «-».
    private static func esOpcio(_ arg: String) -> Bool {
        arg.count > 1 && arg.hasPrefix("-")
    }

    private mutating func opcio(_ arg: String, pila: inout [String]) {
        if Self.saltaPermisosNoms.contains(arg) { saltaPermisos = true; return }
        if Self.ajudaNoms.contains(arg) { ajuda = true; return }
        if arg == "--last" { ultima = true; return }
        if Self.senseValor.contains(arg) { altres.append(arg); return }
        if Self.ambValor.contains(arg) {
            altres.append(arg)
            if let valor = pila.popLast() { altres.append(valor) }  // si no n'hi ha, Codex s'atura amb un error
            return
        }
        if Self.ambValors.contains(arg) {
            altres.append(arg)
            while let seguent = pila.last, !Self.esOpcio(seguent) { altres.append(seguent); pila.removeLast() }
            return
        }
        // `--opcio=valor`.
        if arg.hasPrefix("--"), let igual = arg.firstIndex(of: "=") {
            let nom = String(arg[..<igual])
            if Self.ambValor.contains(nom) || Self.ambValors.contains(nom) { altres.append(arg); return }
        }
        // `-mvalor` (o `-m=valor`): una curta amb el valor enganxat.
        if !arg.hasPrefix("--"), arg.count > 2, Self.ambValor.contains(String(arg.prefix(2)))
            || Self.ambValors.contains(String(arg.prefix(2))) {
            altres.append(arg)
            return
        }
        desconegudes.append(arg)
        altres.append(arg)
    }
}

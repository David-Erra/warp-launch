import Foundation

/// L'ordre que obre Codex (OpenAI) en una pestanya (1.1.5): de `CodexPestanya` a l'`argv`. **No executa res.** La línia
/// que Warp escriu és la de Claude (`OrdreClaude.liniaExec`), amb la marca de la pestanya i sense `EntornClaude`.
///
/// - **Sempre sense permisos ni sandbox** (decisió 3 de l'autor, 12/12/2026): `--dangerously-bypass-approvals-and-sandbox`,
///   sense cap opció per pestanya.
/// - **Conversa nova:** `codex --dangerously-bypass-approvals-and-sandbox`.
/// - **Represa** (decisions 1 i 2): `codex resume --dangerously-bypass-approvals-and-sandbox <id>`. **Mai `--last` ni
///   `resume` sense id**, que obriria el selector de converses o en triaria una sense mirar si és viva o d'una altra pestanya
///   (com D15 amb Claude). L'id ha de ser un UUID: `codex resume` també accepta el nom d'una conversa, i un text que comencés
///   per `-` es llegiria com una opció.
/// - **Sense `-C`:** la carpeta ja la posa el fitxer de Warp.
///
/// No s'ha provat de debò (regla 1): que `resume` accepti l'opció en aquest ordre, i si continua a la mateixa conversa
/// guardada (docs/fets-verificats.md, «Codex»).
public enum OrdreCodex {
    public static let executable = "codex"
    /// L'única opció de les pestanyes de Codex (decisió 3).
    public static let sensePermisos = "--dangerously-bypass-approvals-and-sandbox"

    /// L'`argv`, o `nil` si la pestanya no és de Codex.
    ///
    /// - Parameter repren: la conversa que s'ha de reprendre, si n'hi ha (la tria el pla, `PlaObertura`). Només compta si la
    ///   pestanya diu `continua`. Buida dona `sessioBuida`, i si no és un UUID, `sessioCodexNoValida`.
    public static func argv(_ codex: CodexPestanya?, repren: String?) throws(OrdreClaude.ErrorOrdre) -> [String]? {
        guard let codex else { return nil }
        guard codex.continua, let sessio = repren else { return [executable, sensePermisos] }
        let id = sessio.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { throw .sessioBuida }
        guard let uuid = LectorCodex.uuid(id), id == sessio else { throw .sessioCodexNoValida(sessio) }
        return [executable, "resume", sensePermisos, uuid]
    }

    /// L'ordre de l'agent de la pestanya: la de Claude, la de Codex o `nil` (només terminal).
    public static func argv(de pestanya: Pestanya, repren: String?) throws(OrdreClaude.ErrorOrdre) -> [String]? {
        switch pestanya.agent {
        case .codex: try argv(pestanya.codex, repren: repren)
        case .claude: try OrdreClaude.argv(pestanya.claude, repren: repren)
        case nil: nil
        }
    }

    /// El text de l'ordre de l'agent de la pestanya, per mostrar-lo i copiar-lo (l'inspector i «Copia l'ordre», 1.1.6):
    /// `nil` si només és un terminal, o l'error si no se'n pot fer cap.
    public static func text(de pestanya: Pestanya, repren: String?) -> Result<String?, OrdreClaude.ErrorOrdre> {
        do {
            return .success(try argv(de: pestanya, repren: repren).map(OrdreClaude.text))
        } catch {
            return .failure(error)
        }
    }
}

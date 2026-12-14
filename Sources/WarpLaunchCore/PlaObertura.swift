import Foundation

/// El que fa falta per calcular el pla: la lectura de Warp i de Claude, l'estat de l'app i el disc. L'app i el CLI hi
/// posen els valors reals; les proves, fixtures.
public struct EntradaObertura {
    public var lectura: LecturaWarp
    public var estat: EstatApp
    /// Carpeta d'inici canònica.
    public var inici: String
    public var ara: Date
    public var carpetaExisteix: (String) -> Bool
    /// On és la transcripció d'una conversa (`LectorTranscripcions.on`): (sessió, carpeta de la pestanya).
    public var transcripcio: (String, String) -> LectorTranscripcions.On
    /// Les converses d'una carpeta canònica, de la més recent a la més antiga (`LectorTranscripcions.recents`).
    public var conversesRecents: (String) -> [LectorTranscripcions.Recent]
    /// `nil` si no se sap (llavors no s'avisa).
    public var confianca: Confianca?
    /// Converses que reprèn una pestanya oberta fa poc (la del valor), on encara no s'ha vist el seu Claude (l'app ho
    /// recorda en memòria). Una altra pestanya amb la mateixa conversa compta com a oberta, perquè no hi hagi dues
    /// sessions sobre la mateixa conversa (R9).
    public var conversesEnCurs: [String: UUID]
    /// La ruta de `EntornClaude`, per a les pestanyes en bypass. `nil`: les línies no el porten.
    public var entornClaude: String?
    /// Converses que ja reprenen pestanyes d'altres finestres que s'obriran alhora («Obre-ho tot»): es tracten com les
    /// represes abans dins la mateixa finestra, perquè dues pestanyes no reprenguin mai la mateixa (R9).
    public var jaRepreses: Set<String> = []
    /// Les converses de Codex del terminal d'una carpeta canònica, de la més recent a la més antiga (`LectorCodex.recents`,
    /// 1.1.5). Sense, cap: les pestanyes de Codex sense conversa recordada en comencen una de nova.
    public var conversesRecentsCodex: (String) -> [LectorTranscripcions.Recent]
    /// Si la conversa de Codex encara és guardada (`LectorCodex.on`, 1.1.5): si no, `codex resume` sortiria amb un error.
    public var transcripcioCodex: (String) -> Bool

    public init(lectura: LecturaWarp, estat: EstatApp, inici: String, ara: Date,
                carpetaExisteix: @escaping (String) -> Bool,
                transcripcio: @escaping (String, String) -> LectorTranscripcions.On,
                conversesRecents: @escaping (String) -> [LectorTranscripcions.Recent] = { _ in [] }, confianca: Confianca?,
                conversesEnCurs: [String: UUID] = [:], entornClaude: String? = nil,
                conversesRecentsCodex: @escaping (String) -> [LectorTranscripcions.Recent] = { _ in [] },
                transcripcioCodex: @escaping (String) -> Bool = { _ in false }) {
        self.conversesRecentsCodex = conversesRecentsCodex
        self.transcripcioCodex = transcripcioCodex
        self.lectura = lectura
        self.estat = estat
        self.inici = inici
        self.ara = ara
        self.carpetaExisteix = carpetaExisteix
        self.transcripcio = transcripcio
        self.conversesRecents = conversesRecents
        self.confianca = confianca
        self.conversesEnCurs = conversesEnCurs
        self.entornClaude = entornClaude
    }
}

/// On és oberta una pestanya que no s'obrirà (D13, R9).
public enum OnOberta: Sendable, Equatable, CustomStringConvertible {
    /// Un Claude viu (o un Codex, 1.1.5: `agent`) porta la marca de la pestanya. `lloc`: la finestra i la pestanya de Warp,
    /// si se sap.
    case marca(lloc: String?, agent: Pestanya.Agent = .claude)
    /// El pane recordat és a Warp. `ambClaude` (com a `paneViu` i `shellViu`): hi corre un agent, Claude o Codex (1.1.5).
    case pane(lloc: String, ambClaude: Bool)
    /// El pane recordat és viu: hi corre un procés que el porta. Sense la base de Warp, no se sap en quina finestra.
    case paneViu(ambClaude: Bool)
    /// El shell que va obrir un llançament per a la pestanya de terminal és viu (el mateix pid i la mateixa hora d'inici,
    /// 0.34.0): un shell sense fills no porta ni la marca ni el pane. Sense la base de Warp, no se sap en quina finestra.
    case shellViu(ambClaude: Bool)
    /// La seva conversa és viva en una pestanya de Warp.
    case conversa(lloc: String)
    case conversaForaDeWarp
    /// La seva conversa és viva dins de Warp, però no se sap en quin pane.
    case conversaAWarp
    case conversaEnSegonPla(String)
    /// Una altra pestanya l'acaba de reprendre, i el seu Claude encara no s'ha vist (`EntradaObertura.conversesEnCurs`).
    case conversaEnCurs
    /// El seu Claude és viu dins de Warp, però el pane ja no hi és: s'acaba de tancar (Warp ho deixa desfer 60 s). La
    /// finestra no s'obre fins que passi (`Pla.motiuEspera`), perquè no quedi partida.
    case tancadaFaPoc

    /// És una pestanya de Warp (si Warp és tancat, de la sessió que restauraria), i no una conversa fora de Warp o en segon pla.
    public var esAWarp: Bool {
        switch self {
        case .marca, .pane, .paneViu, .shellViu, .conversa, .conversaAWarp, .tancadaFaPoc: true
        case .conversaForaDeWarp, .conversaEnSegonPla, .conversaEnCurs: false
        }
    }

    public var description: String {
        switch self {
        case let .marca(lloc, .claude): lloc.map { t("oberta a Warp, amb Claude (\($0))") } ?? t("oberta a Warp, amb Claude")
        case let .marca(lloc, .codex): lloc.map { t("oberta a Warp, amb Codex (\($0))") } ?? t("oberta a Warp, amb Codex")
        case let .pane(lloc, ambClaude): ambClaude ? t("oberta a Warp (\(lloc))") : t("oberta a Warp, sense Claude (\(lloc))")
        case let .paneViu(ambClaude), let .shellViu(ambClaude): ambClaude ? t("oberta a Warp") : t("oberta a Warp, sense Claude")
        case let .conversa(lloc): t("la seva conversa és oberta a Warp (\(lloc))")
        case .conversaForaDeWarp: t("la seva conversa és oberta fora de Warp")
        case .conversaAWarp: t("la seva conversa és oberta a Warp")
        case .conversaEnCurs: t("una altra pestanya acaba de reprendre la seva conversa (el Claude encara no s'ha vist)")
        case let .conversaEnSegonPla(tipus): t("la seva conversa és oberta en segon pla (\(tipus))")
        case .tancadaFaPoc: t("tancada fa menys d'1 minut: espera i torna-ho a provar")
        }
    }
}

/// Per què una pestanya no es pot obrir.
public enum MotiuExclusio: Sendable, Equatable, CustomStringConvertible {
    /// Warp l'obriria a la seva carpeta per defecte i hi executaria Claude igualment.
    case carpetaNoExisteix
    /// Un error de la validació (el text de l'avís).
    case validacio(String)
    case ordre(OrdreClaude.ErrorOrdre)
    case fitxer(LaunchConfigWarp.ErrorPestanya)

    public var description: String {
        switch self {
        case .carpetaNoExisteix: t("la carpeta no existeix")
        case let .validacio(text): text
        case let .ordre(error): t("no es pot generar l'ordre: \(error.description)")
        case let .fitxer(error): t("no es pot escriure per a Warp: \(error.description)")
        }
    }
}

/// Com s'obrirà Claude en una pestanya (D7).
public enum ConversaObertura: Sendable, Equatable {
    case terminal
    case repren(String)
    case nova(MotiuNova)

    public enum MotiuNova: Sendable, Equatable {
        /// La pestanya no continua la conversa.
        case noContinua
        /// No se'n sap la conversa.
        case senseConversa
        /// La conversa no té transcripció: `--resume` sortiria amb un error.
        case senseTranscripcio
        /// La transcripció és en més d'un projecte, cap del qual és el de la pestanya.
        case enDiversosProjectes
        /// Una altra pestanya del mateix llançament ja la reprèn.
        case repetida
        /// Codex (1.1.5): a la carpeta hi corre un Codex del qual no se sap la conversa
        /// (`LecturaWarp.carpetesCodexDubtoses`), i la més recent o la recordada podrien ser la seva; o (1.1.9) un Codex viu
        /// podria tenir la recordada (`LecturaWarp.conversesCodexIncertes`).
        case carpetaDubtosa
    }

    /// La conversa que es reprèn, si n'hi ha.
    public var repren: String? {
        if case let .repren(id) = self { id } else { nil }
    }

    /// «només terminal», «Claude, reprèn 1b2c3d4e» o «Claude, conversa nova» (el motiu és als avisos). Per a una pestanya de
    /// Codex, `descripcio(agent:)`.
    public var descripcio: String { descripcio(agent: .claude) }

    /// Com `descripcio`, amb l'agent de la pestanya (1.1.5): «Codex, reprèn 1b2c3d4e» o «Codex, conversa nova».
    public func descripcio(agent: Pestanya.Agent) -> String {
        switch (self, agent) {
        case (.terminal, _): t("només terminal")
        case let (.repren(id), .claude): t("Claude, reprèn \(String(id.prefix(8)))")
        case (.nova, .claude): t("Claude, conversa nova")
        case let (.repren(id), .codex): t("Codex, reprèn \(String(id.prefix(8)))")
        case (.nova, .codex): t("Codex, conversa nova")
        }
    }
}

public struct PestanyaOberta: Sendable, Equatable {
    public var pestanya: Pestanya
    public var on: OnOberta

    /// On és oberta, per al full i el CLI: `on.description`, amb l'agent de la pestanya (1.1.11). En una de Codex, «sense
    /// Codex» en lloc de «sense Claude», i «el Codex encara no s'ha vist».
    public var descripcio: String {
        guard pestanya.agent == .codex else { return on.description }
        switch on {
        case let .pane(lloc, false): return t("oberta a Warp, sense Codex (\(lloc))")
        case .paneViu(false), .shellViu(false): return t("oberta a Warp, sense Codex")
        case .conversaEnCurs: return t("una altra pestanya acaba de reprendre la seva conversa (el Codex encara no s'ha vist)")
        default: return on.description
        }
    }
}

public struct PestanyaExclosa: Sendable, Equatable {
    public var pestanya: Pestanya
    public var motiu: MotiuExclusio
}

public struct PestanyaAObrir: Sendable, Equatable {
    public var pestanya: Pestanya
    public var conversa: ConversaObertura
    /// L'ordre de l'agent (Claude o Codex), o `nil` si només és un terminal.
    public var argv: [String]?
    public var yaml: PestanyaYAML

    /// L'agent que s'hi obre (1.1.5): el de la pestanya, si té ordre; `nil` si només és un terminal. Abans de Codex, «amb
    /// Claude» era `argv != nil`; ara, `agent == .claude`.
    public var agent: Pestanya.Agent? { argv == nil ? nil : pestanya.agent }

    /// «només terminal», «Claude, reprèn 1b2c3d4e», «Codex, conversa nova»…
    public var descripcio: String { agent.map { conversa.descripcio(agent: $0) } ?? conversa.descripcio }
}

/// Un avís del full de confirmació. Cap no impedeix obrir.
public struct AvisObertura: Sendable, Equatable, CustomStringConvertible {
    public enum Tipus: Sendable, Equatable {
        /// Una pestanya sense lligam és a la mateixa carpeta que una d'oberta.
        case potserJaOberta(lloc: String)
        /// Warp no desa les finestres, i a la carpeta de la pestanya hi ha un terminal sense Claude, o un Claude que no és de
        /// cap pestanya de la configuració: potser és aquesta, si Claude n'ha sortit o l'has obert a mà, però no se'n pot
        /// saber el títol. No impedeix obrir: una pestanya de més es veu i es tanca; una que no s'obre perquè «ja és oberta»
        /// no es trobaria enlloc.
        case terminalALaCarpeta(ambClaude: Bool)
        /// Com `terminalALaCarpeta`, amb un Codex que no és de cap pestanya de la configuració (1.1.11): abans deia «un terminal
        /// a la seva carpeta, sense Claude».
        case codexALaCarpeta
        /// Warp no desa les finestres, i les pestanyes vives poden ser d'una finestra acabada de tancar: Warp les manté
        /// 60 s per poder-la desfer, i els processos no ho distingeixen. `partiria`: se n'obririen les altres, i la finestra
        /// quedaria en dues.
        case potserTancadaFaPoc(partiria: Bool)
        /// La conversa és d'un altre projecte: Claude la reprendrà igualment, a la carpeta de la pestanya.
        case conversaDUnaAltraCarpeta(projecte: String)
        /// La conversa de Codex recordada es va veure en una altra carpeta (`VincleEstat.carpetaSessioCodex`, 1.1.11): Codex la
        /// reprendrà igualment.
        case conversaCodexDUnaAltraCarpeta(carpeta: String)
        case conversaEnDiversosProjectes([String])
        case conversaRepetida
        /// Informació: reprèn la conversa més recent de la carpeta, que no és la darrera vista a la pestanya.
        case conversaMesRecent(fa: TimeInterval)
        /// Informació: no se'n sap la conversa, o no té transcripció.
        case senseConversa
        case senseTranscripcio
        /// Codex (1.1.5): a la carpeta hi corre un Codex del qual no se sap la conversa (`ConversaObertura.MotiuNova.carpetaDubtosa`).
        case codexDubtos
        /// Claude preguntarà si confies en la carpeta: la pestanya esperarà una tecla.
        case confianca
        /// `--fork-session` a les altres opcions: cada obertura en farà una còpia.
        case forkSession
        case moltesSessions(Int)
        /// Un avís de la validació (el text): la pestanya s'obrirà, però potser no com s'espera.
        case validacio(String)
        /// L'últim llançament d'aquesta finestra no es va confirmar.
        case darrerSenseConfirmar(minuts: Int)
        /// L'últim llançament d'aquesta finestra va fallar (potser abans d'arribar a Warp).
        case darrerAmbError(minuts: Int)
    }

    /// La pestanya, si és d'una.
    public var pestanya: Pestanya?
    public var tipus: Tipus

    /// Si només és informació.
    public var esInfo: Bool {
        switch tipus {
        case .conversaMesRecent, .senseConversa, .senseTranscripcio: true
        default: false
        }
    }

    public var description: String {
        let text: String = switch tipus {
        case let .potserJaOberta(lloc): t("potser ja és oberta a Warp (\(lloc)): és a la mateixa carpeta")
        case let .terminalALaCarpeta(ambClaude):
            ambClaude ? t("potser ja és oberta a Warp: hi ha un Claude a la seva carpeta, que no és de cap pestanya de la configuració")
                : t("potser ja és oberta a Warp: hi ha un terminal a la seva carpeta, sense Claude")
        case .codexALaCarpeta:
            t("potser ja és oberta a Warp: hi ha un Codex a la seva carpeta, que no és de cap pestanya de la configuració")
        case let .potserTancadaFaPoc(partiria):
            partiria ? t("si les acabes de tancar, espera 1 minut i torna-ho a provar: Warp les manté vives per poder-les desfer; si obres ara, la finestra quedarà partida")
                : t("si les acabes de tancar, espera 1 minut i torna-ho a provar: Warp les manté vives per poder-les desfer")
        case let .conversaDUnaAltraCarpeta(projecte):
            t("la conversa és d'una altra carpeta (\(projecte)); Claude la reprendrà en aquesta")
        case let .conversaCodexDUnaAltraCarpeta(carpeta):
            t("la conversa és d'una altra carpeta (\(carpeta)); Codex la reprendrà igualment")
        case let .conversaEnDiversosProjectes(projectes):
            t("la conversa és en \(projectes.count) projectes de Claude i cap no és el d'aquesta carpeta: en començarà una de nova")
        case .conversaRepetida: t("una altra pestanya ja reprèn la mateixa conversa: aquesta en començarà una de nova")
        case let .conversaMesRecent(fa): t("reprèn la conversa més recent de la carpeta (\(Self.fa(fa)))")
        case .senseConversa: t("no se'n sap la conversa: en començarà una de nova")
        case .senseTranscripcio: t("la conversa no té cap missatge desat: en començarà una de nova")
        case .codexDubtos: t("a la seva carpeta hi ha un Codex obert i no se sap quina conversa té: en començarà una de nova")
        case .confianca: t("Claude preguntarà si confies en la carpeta: la pestanya esperarà una tecla")
        case .forkSession: t("porta «--fork-session»: cada obertura farà una còpia de la conversa")
        case let .moltesSessions(n): t("s'engegaran \(n) sessions de Claude alhora")
        case let .validacio(text): text
        case let .darrerSenseConfirmar(minuts):
            t("l'últim cop que es va obrir aquesta finestra (fa \(minuts) min) no es va poder confirmar: mira Warp abans")
        case let .darrerAmbError(minuts):
            t("l'últim intent d'obrir aquesta finestra (fa \(minuts) min) va fallar: si Warp n'ha obert res, mira-ho abans")
        }
        return pestanya.map { t("\($0.nomAlFull): \(text)") } ?? text
    }

    /// «fa menys d'1 h», «fa 5 h» o «fa 3 dies».
    private static func fa(_ segons: TimeInterval) -> String {
        let hores = Int(segons / 3600)
        if hores < 1 { return t("fa menys d'1 h") }
        if hores < 24 { return t("fa \(hores) h") }
        return t("fa \(hores / 24) dies")
    }
}

/// Les xifres del full de confirmació.
public struct XifresObertura: Sendable, Equatable {
    public var pestanyes: Int
    public var ambClaude: Int
    /// De les pestanyes amb Claude, les que reprenen la seva conversa.
    public var reprenen: Int
    public var terminal: Int
    public var jaObertes: Int
    public var excloses: Int
    /// Les pestanyes amb Codex (1.1.5), i les que en reprenen la conversa. No compten a `memoriaGB`: no se n'ha mesurat la
    /// memòria.
    public var ambCodex: Int = 0
    public var reprenenCodex: Int = 0

    public var noves: Int { ambClaude - reprenen }
    public var novesCodex: Int { ambCodex - reprenenCodex }
    public var memoriaGB: Double { Double(ambClaude) * PlaObertura.memoriaPerSessioGB }

    /// «S'obrirà 1 finestra nova de Warp amb 9 pestanyes: 6 amb Claude (4 reprenen la seva conversa, 2 en comencen una
    /// de nova) i 3 només terminal · unes 3 GB · ja obertes: 14 · no s'obriran: 1».
    public var text: String {
        guard pestanyes > 0 else { return t("No s'obrirà res.") + resta }
        var parts: [String] = []
        // Les dues xifres, en una frase sencera: la coma és la de la llengua («、» en japonès, «，» en xinès).
        func detall(_ reprenen: Int, _ noves: Int) -> String {
            switch (reprenen > 0, noves > 0) {
            case (true, true): t("\(reprenen) reprenen la seva conversa, \(noves) en comencen una de nova")
            case (true, false): t("\(reprenen) reprenen la seva conversa")
            default: t("\(noves) en comencen una de nova")
            }
        }
        if ambClaude > 0 { parts.append(t("\(ambClaude) amb Claude (\(detall(reprenen, noves)))")) }
        if ambCodex > 0 { parts.append(t("\(ambCodex) amb Codex (\(detall(reprenenCodex, novesCodex)))")) }
        if terminal > 0 { parts.append(t("\(terminal) només terminal")) }
        let memoria = ambClaude > 0 ? " · " + t("unes \(Self.gb(memoriaGB)) GB") : ""
        return t("S'obrirà 1 finestra nova de Warp amb \(pestanyes) pestanyes: \(Idioma.llista(parts))") + memoria + resta
    }

    private var resta: String {
        (jaObertes > 0 ? " · " + t("ja obertes: \(jaObertes)") : "") + (excloses > 0 ? " · " + t("no s'obriran: \(excloses)") : "")
    }

    /// «3» o «2,5» (amb el separador decimal de la llengua).
    private static func gb(_ valor: Double) -> String {
        valor == valor.rounded() ? String(Int(valor)) : String(format: "%.1f", locale: Idioma.locale, valor)
    }
}

/// El pla d'obrir una finestra.
public struct Pla: Sendable, Equatable {
    public var finestra: Finestra
    public var obertes: [PestanyaOberta]
    public var excloses: [PestanyaExclosa]
    public var aObrir: [PestanyaAObrir]
    public var avisos: [AvisObertura]

    /// Per què no s'ha d'obrir encara: alguna pestanya s'acaba de tancar, i el seu Claude encara és viu. Si s'obrissin
    /// les altres, la finestra quedaria partida en dues.
    public var motiuEspera: String? {
        guard !aObrir.isEmpty, obertes.contains(where: { $0.on == .tancadaFaPoc }) else { return nil }
        return t("Alguna pestanya d'aquesta finestra s'ha tancat fa menys d'1 minut i el seu Claude encara és viu: espera 1 minut i torna-ho a provar.")
    }

    /// Pestanyes sense lligam a la mateixa carpeta que una d'oberta («potser ja és oberta»): el full d'obrir proposa
    /// «Lliga amb Warp…».
    public var potserObertes: Int {
        avisos.filter { if case .potserJaOberta = $0.tipus { true } else { false } }.count
    }

    /// Si alguna línia porta `EntornClaude`: llavors el fitxer s'ha d'escriure abans d'obrir. Només les de Claude: Codex no
    /// el fa servir.
    public var necessitaEntornClaude: Bool {
        aObrir.contains { $0.agent == .claude && $0.pestanya.claude.enBypass }
    }

    public var xifres: XifresObertura {
        let ambClaude = aObrir.filter { $0.agent == .claude }
        let ambCodex = aObrir.filter { $0.agent == .codex }
        return XifresObertura(pestanyes: aObrir.count, ambClaude: ambClaude.count,
                              reprenen: ambClaude.filter { $0.conversa.repren != nil }.count,
                              terminal: aObrir.count - ambClaude.count - ambCodex.count, jaObertes: obertes.count,
                              excloses: excloses.count, ambCodex: ambCodex.count,
                              reprenenCodex: ambCodex.filter { $0.conversa.repren != nil }.count)
    }

    /// El fitxer temporal per obrir les pestanyes que falten. Error si no n'hi ha cap.
    public func fitxer(llancament: UUID) throws(LaunchConfigWarp.ErrorLaunch) -> FitxerLaunch {
        try LaunchConfigWarp.genera(pestanyes: aObrir.map(\.yaml), llancament: llancament)
    }
}

/// Què passaria si s'obrís una finestra de la configuració a Warp (fase 3.1, R12; docs/disseny.md, secció 7): quines
/// pestanyes ja són obertes (D13, R9), quines no es poden obrir, i com s'obriria cadascuna de les altres (D7). No
/// escriu res; del disc només mira el que li diu l'entrada i la ruta canònica de les carpetes.
public enum PlaObertura {
    public static let memoriaPerSessioGB = 0.5
    /// A partir de quantes sessions s'avisa que s'engegaran alhora.
    public static let moltesSessions = 10
    /// Fins quan s'avisa que l'últim llançament no es va confirmar.
    public static let tempsDarrerLlancament: TimeInterval = 10 * 60

    public static func calcula(_ finestra: Finestra, _ entrada: EntradaObertura) -> Pla {
        let lectura = entrada.lectura
        // Amb la restauració de sessió desactivada, Warp no desa les finestres i no hi ha `panes`: que un pane no hi sigui
        // no vol dir res, i el que hi ha obert ho diuen els processos.
        let desaFinestres = lectura.warpDesaFinestres != false
        // Els panes de Warp, amb on són («finestra 2 › Botiga»).
        var panes: [String: (pane: PaneLlegit, lloc: String)] = [:]
        for f in lectura.finestres {
            for p in f.pestanyes {
                for pane in p.panes {
                    let titol = p.titol.flatMap { $0.isEmpty ? nil : $0 } ?? (pane.carpeta as NSString).lastPathComponent
                    panes[pane.uuid] = (pane, t("finestra \(String(f.numero)) › \(titol)"))
                }
            }
        }
        let interactives = lectura.sessionsInteractives
        let perMarca = Dictionary(interactives.compactMap { s in s.marca.map { ($0, s) } }, uniquingKeysWith: { a, _ in a })
        let perSessio = Dictionary(interactives.map { ($0.sessionId, $0) }, uniquingKeysWith: { a, _ in a })
        let segonPla = Dictionary(lectura.sessionsNoInteractives.map { ($0.sessionId, $0) }, uniquingKeysWith: { a, _ in a })
        let terminalPerMarca = Dictionary(lectura.terminals.compactMap { terminal in terminal.marca.map { ($0, terminal) } },
                                          uniquingKeysWith: { a, _ in a })
        let terminalPerPane = Dictionary(lectura.terminals.compactMap { terminal in terminal.pane.map { ($0, terminal) } },
                                         uniquingKeysWith: { a, _ in a })
        // Pel pid i l'hora d'inici (0.34.0): el pid sol no val, perquè es reutilitza.
        let terminalPerShell = Dictionary(lectura.terminals.compactMap { terminal in terminal.shell.map { ($0, terminal) } },
                                          uniquingKeysWith: { a, _ in a })
        let panesRecordats = Set(entrada.estat.pestanyes.values.compactMap(\.pane))
        let shellsRecordats = Set(entrada.estat.pestanyes.values.compactMap(\.shell))
        let carpetaClaudePerPane = Dictionary(interactives.compactMap { s in s.paneUUID.map { ($0, s.carpeta) } },
                                              uniquingKeysWith: { a, _ in a })
        // També les dels Claude que encara no han escrit la sessió: no surten a `perSessio` (R9).
        let enCurs = entrada.conversesEnCurs.merging(lectura.conversesArrencant) { _, viu in viu }
        // Els Codex vius (1.1.5): per la marca, i les converses vives (la seva, les de la seva carpeta des que va arrencar i
        // les de `codex resume <id>` dels terminals).
        let codexVius = lectura.totsElsCodex
        let codexPerMarca = Dictionary(codexVius.compactMap { s in s.marca.map { ($0, s) } }, uniquingKeysWith: { a, _ in a })
        let vives = lectura.conversesVives
        let carpetesDubtoses = lectura.carpetesCodexDubtoses
        let incertes = lectura.conversesCodexIncertes

        /// La conversa de Codex més recent de la carpeta (decisió 2 de l'autor, com D7) que no sigui viva, ni d'una altra
        /// pestanya, ni ja represa en aquest llançament (R9). Cap si a la carpeta hi corre un Codex del qual no se sap la
        /// conversa: la més recent podria ser la seva.
        func mesRecentCodex(_ pestanya: Pestanya, represes: Set<String>) -> LectorTranscripcions.Recent? {
            let carpeta = Rutes.canonica(pestanya.carpeta)
            guard !carpetesDubtoses.contains(carpeta) else { return nil }
            return entrada.conversesRecentsCodex(carpeta).first { conversa in
                guard !represes.contains(conversa.id), !vives.contains(conversa.id) else { return false }
                if let altra = enCurs[conversa.id], altra != pestanya.id { return false }
                return !entrada.estat.recordadaPerUnaAltraCodex(conversa.id, pestanya: pestanya.id)
            }
        }

        func lloc(_ codex: SessioCodex) -> String? {
            guard codex.dinsDeWarp, let pane = codex.paneUUID else { return nil }
            return panes[pane]?.lloc
        }

        /// La conversa més recent de la carpeta (D7) que no sigui viva, ni d'una altra pestanya, ni ja represa en aquest
        /// llançament (R9). `represes` és el que porta el càlcul fins ara.
        func mesRecent(_ pestanya: Pestanya, represes: Set<String>) -> LectorTranscripcions.Recent? {
            entrada.conversesRecents(Rutes.canonica(pestanya.carpeta)).first { conversa in
                guard !represes.contains(conversa.id), perSessio[conversa.id] == nil, segonPla[conversa.id] == nil else { return false }
                if let altra = enCurs[conversa.id], altra != pestanya.id { return false }
                return !entrada.estat.recordadaPerUnaAltra(conversa.id, pestanya: pestanya.id)
            }
        }

        func lloc(_ sessio: SessioClaude) -> String? {
            guard sessio.dinsDeWarp, let pane = sessio.paneUUID else { return nil }
            return panes[pane]?.lloc
        }

        func oberta(_ pestanya: Pestanya) -> OnOberta? {
            if let sessio = perMarca[pestanya.id] {
                // Dins de Warp, amb un pane que ja no hi és: s'acaba de tancar.
                if desaFinestres, sessio.dinsDeWarp, sessio.paneUUID != nil, lloc(sessio) == nil { return .tancadaFaPoc }
                return .marca(lloc: lloc(sessio))
            }
            // Un Codex amb la marca (1.1.5), com un Claude.
            if let codex = codexPerMarca[pestanya.id] {
                if desaFinestres, codex.dinsDeWarp, codex.paneUUID != nil, lloc(codex) == nil { return .tancadaFaPoc }
                return .marca(lloc: lloc(codex), agent: .codex)
            }
            // Un Claude amb la marca que encara no ha escrit la sessió: acaba d'arrencar o s'ha aturat a preguntar.
            if let terminal = terminalPerMarca[pestanya.id] {
                let pane = terminal.pane.flatMap { panes[$0] }
                if desaFinestres, terminal.pane != nil, pane == nil { return .tancadaFaPoc }
                return .marca(lloc: pane?.lloc, agent: terminal.codex ? .codex : terminal.claude ? .claude : pestanya.agent ?? .claude)
            }
            let vincle = entrada.estat.pestanyes[pestanya.id]
            // «amb Claude»: amb un agent, Claude o Codex (1.1.5).
            if let pane = vincle?.pane {
                if let (llegit, lloc) = panes[pane] {
                    return .pane(lloc: lloc, ambClaude: llegit.claude != nil || llegit.codex != nil)
                }
                if !desaFinestres, let terminal = terminalPerPane[pane] {
                    return .paneViu(ambClaude: terminal.claude || terminal.codex)
                }
            }
            // El shell d'una pestanya de terminal, viu: com el pane, només sense la base (amb la base, mana el pane).
            if !desaFinestres, let shell = vincle?.shell, let terminal = terminalPerShell[shell] {
                return .shellViu(ambClaude: terminal.claude || terminal.codex)
            }
            // La conversa de Codex recordada, viva (1.1.5): la d'un Codex, una de la seva carpeta des que va arrencar en un Codex
            // del qual no se sap la conversa (podria ser la seva) o la d'un `codex resume <id>` que encara arrenca. Un Codex amb
            // una conversa coneguda que no és aquesta no la té (1.1.9): la recordada la va començar un altre procés, que ja ha
            // acabat, i la pestanya no és oberta; tampoc no la reprendrà (`conversesCodexIncertes`).
            if pestanya.agent == .codex, let id = vincle?.sessioCodex {
                if let viu = codexVius.first(where: { $0.sessionId == id }) {
                    if let lloc = lloc(viu) { return .conversa(lloc: lloc) }
                    guard viu.dinsDeWarp else { return .conversaForaDeWarp }
                    return viu.paneUUID == nil || !desaFinestres ? .conversaAWarp : .tancadaFaPoc
                }
                if let viu = codexVius.first(where: { $0.sessionId == nil && $0.conversesDesDInici.contains(id) }) {
                    return viu.dinsDeWarp ? .conversaAWarp : .conversaForaDeWarp
                }
                if let altra = enCurs[id], altra != pestanya.id { return .conversaEnCurs }
                if lectura.terminals.contains(where: { $0.conversaCodex.flatMap(LectorCodex.uuid) == id }) { return .conversaAWarp }
            }
            // La de Claude, només a les pestanyes que no són de Codex.
            if pestanya.agent != .codex, let id = vincle?.sessio {
                if let sessio = perSessio[id] {
                    if let lloc = lloc(sessio) { return .conversa(lloc: lloc) }
                    guard sessio.dinsDeWarp else { return .conversaForaDeWarp }
                    // Amb un pane que ja no hi és, s'acaba de tancar; sense pane conegut, no se sap on és.
                    return sessio.paneUUID == nil || !desaFinestres ? .conversaAWarp : .tancadaFaPoc
                }
                if let viva = segonPla[id] { return .conversaEnSegonPla(viva.tipus) }
                if let altra = enCurs[id], altra != pestanya.id { return .conversaEnCurs }
            }
            return nil
        }

        var obertes: [PestanyaOberta] = []
        var excloses: [PestanyaExclosa] = []
        var aObrir: [PestanyaAObrir] = []
        var avisos: [AvisObertura] = []
        var represes = entrada.jaRepreses

        for pestanya in finestra.pestanyes {
            if let on = oberta(pestanya) {
                obertes.append(PestanyaOberta(pestanya: pestanya, on: on))
                continue
            }
            func exclou(_ motiu: MotiuExclusio) { excloses.append(PestanyaExclosa(pestanya: pestanya, motiu: motiu)) }
            if pestanya.carpeta.hasPrefix("/"), !entrada.carpetaExisteix(pestanya.carpeta) {
                exclou(.carpetaNoExisteix)
                continue
            }
            let validacio = Validacio.avisos(pestanya, inici: entrada.inici, carpetaExisteix: entrada.carpetaExisteix)
            if let error = validacio.first(where: { $0.gravetat == .error }) {
                exclou(.validacio(error.description))
                continue
            }

            var avisosPestanya = validacio.filter { $0.gravetat == .avis }.map { AvisObertura.Tipus.validacio($0.description) }
            let claude = pestanya.claude.normalitzada()
            let agent = pestanya.agent
            var conversa = ConversaObertura.terminal
            if agent == .codex, let codex = pestanya.codex {
                // Decisions 1 i 2 de l'autor (12/12/2026): la conversa recordada, si encara és guardada i és segura; si no, la
                // més recent de la carpeta que no sigui viva ni d'una altra pestanya; si no, una de nova. La recordada no és
                // segura (1.1.9, R9) si a la carpeta hi corre un Codex del qual no se sap la conversa (un `codex resume --last`
                // o amb el selector la pot tenir oberta), o si un Codex viu la podria tenir (`conversesCodexIncertes`).
                let recordada = entrada.estat.conversaCodex(de: pestanya.id)
                let carpeta = Rutes.canonica(pestanya.carpeta)
                let recordadaIncerta = recordada.map(incertes.contains) ?? false
                if !codex.continua {
                    conversa = .nova(.noContinua)
                } else if let id = recordada, !carpetesDubtoses.contains(carpeta), !recordadaIncerta,
                          entrada.transcripcioCodex(id) {
                    conversa = .repren(id)
                    // Vista en una altra carpeta (1.1.11): com Claude amb un sol projecte, es reprèn i se n'avisa.
                    if let altra = entrada.estat.pestanyes[pestanya.id]?.carpetaSessioCodex, altra != carpeta {
                        avisosPestanya.append(.conversaCodexDUnaAltraCarpeta(carpeta: altra))
                    }
                } else if let recent = mesRecentCodex(pestanya, represes: represes) {
                    conversa = .repren(recent.id)
                    avisosPestanya.append(.conversaMesRecent(fa: entrada.ara.timeIntervalSince(recent.darrerMissatge)))
                } else if carpetesDubtoses.contains(carpeta) || recordadaIncerta {
                    conversa = .nova(.carpetaDubtosa)
                    avisosPestanya.append(.codexDubtos)
                } else if recordada != nil {
                    conversa = .nova(.senseTranscripcio)
                    avisosPestanya.append(.senseTranscripcio)
                } else {
                    conversa = .nova(.senseConversa)
                    avisosPestanya.append(.senseConversa)
                }
                if let id = conversa.repren, represes.contains(id) {
                    conversa = .nova(.repetida)
                    avisosPestanya.removeAll {
                        switch $0 {
                        case .conversaMesRecent, .conversaCodexDUnaAltraCarpeta: true
                        default: false
                        }
                    }
                    avisosPestanya.append(.conversaRepetida)
                }
            } else if claude.activat {
                let recordada = entrada.estat.conversa(de: pestanya.id)
                if !claude.continua {
                    conversa = .nova(.noContinua)
                } else if let recent = mesRecent(pestanya, represes: represes) {
                    conversa = .repren(recent.id)
                    if recent.id != recordada {
                        avisosPestanya.append(.conversaMesRecent(fa: entrada.ara.timeIntervalSince(recent.darrerMissatge)))
                    }
                } else if let id = recordada {
                    switch entrada.transcripcio(id, Rutes.canonica(pestanya.carpeta)) {
                    case .aLaCarpeta:
                        conversa = .repren(id)
                    case let .altres(projectes) where projectes.count == 1:
                        conversa = .repren(id)
                        avisosPestanya.append(.conversaDUnaAltraCarpeta(projecte: projectes[0]))
                    case let .altres(projectes):
                        conversa = .nova(.enDiversosProjectes)
                        avisosPestanya.append(.conversaEnDiversosProjectes(projectes))
                    case .enlloc:
                        conversa = .nova(.senseTranscripcio)
                        avisosPestanya.append(.senseTranscripcio)
                    }
                } else {
                    conversa = .nova(.senseConversa)
                    avisosPestanya.append(.senseConversa)
                }
                if let id = conversa.repren, represes.contains(id) {
                    conversa = .nova(.repetida)
                    avisosPestanya.removeAll { if case .conversaDUnaAltraCarpeta = $0 { true } else { false } }
                    avisosPestanya.append(.conversaRepetida)
                }
            }

            let argv: [String]?
            do {
                argv = agent == .codex ? try OrdreCodex.argv(pestanya.codex, repren: conversa.repren)
                    : try OrdreClaude.argv(claude, repren: conversa.repren)
            } catch {
                exclou(.ordre(error))
                continue
            }
            // La marca, també per a Codex; `EntornClaude`, només per a Claude en bypass.
            let yaml = PestanyaYAML(titol: pestanya.titol, carpeta: pestanya.carpeta,
                                    exec: argv.map {
                                        OrdreClaude.liniaExec($0, pestanya: pestanya.id,
                                                              entorn: agent == .claude && claude.enBypass ? entrada.entornClaude : nil)
                                    })
            do {
                try LaunchConfigWarp.comprova(yaml)
            } catch {
                exclou(.fitxer(error))
                continue
            }

            if let id = conversa.repren { represes.insert(id) }
            // La confiança i `--fork-session` són de Claude: no s'apliquen a Codex.
            if argv != nil, agent == .claude {
                if entrada.confianca?.confiada(pestanya.carpeta) == false { avisosPestanya.append(.confianca) }
                if OpcionsClaude.analitzaAmbNoms(["claude"] + claude.altres).noms.contains("--fork-session") {
                    avisosPestanya.append(.forkSession)
                }
            }
            let carpeta = Rutes.canonica(pestanya.carpeta)
            if entrada.estat.pestanyes[pestanya.id] == nil, carpeta != entrada.inici {
                // També amb la carpeta del Claude del pane: si no coincideixen, la pestanya hi pot ser per Claude (09/11/2026).
                if let (_, lloc) = panes.values.filter({ $0.pane.carpeta == carpeta || $0.pane.claude?.carpeta == carpeta })
                    .min(by: { $0.lloc < $1.lloc }) {
                    avisosPestanya.append(.potserJaOberta(lloc: lloc))
                }
            }
            if !desaFinestres, carpeta != entrada.inici, let viu = lectura.terminals.first(where: { terminal in
                // Un Claude o un Codex (1.1.5) amb marca, o en un pane recordat, és d'una altra pestanya; i el shell recordat
                // d'una pestanya de terminal (0.34.0), també.
                // Si Warp i Claude no coincideixen, la pestanya hi pot ser per Claude (09/11/2026), com a `potserJaOberta`.
                (terminal.carpeta == carpeta || terminal.pane.flatMap { carpetaClaudePerPane[$0] } == carpeta)
                    && (!(terminal.claude || terminal.codex)
                        || (terminal.marca == nil && !panesRecordats.contains(terminal.pane ?? "")))
                    && !(terminal.shell.map(shellsRecordats.contains) ?? false)
            }) {
                avisosPestanya.append(!viu.claude && viu.codex ? .codexALaCarpeta : .terminalALaCarpeta(ambClaude: viu.claude))
            }
            aObrir.append(PestanyaAObrir(pestanya: pestanya, conversa: conversa, argv: argv, yaml: yaml))
            avisos += avisosPestanya.map { AvisObertura(pestanya: pestanya, tipus: $0) }
        }

        if !desaFinestres, obertes.contains(where: {
            switch $0.on {
            case .marca, .paneViu, .shellViu, .conversaAWarp: true
            default: false
            }
        }) {
            avisos.append(AvisObertura(tipus: .potserTancadaFaPoc(partiria: !aObrir.isEmpty)))
        }
        let sessions = aObrir.filter { $0.agent == .claude }.count
        if sessions > moltesSessions { avisos.append(AvisObertura(tipus: .moltesSessions(sessions))) }
        if let darrer = entrada.estat.llancaments.last(where: { $0.finestra == finestra.id }),
           darrer.estat != .confirmat,
           entrada.ara.timeIntervalSince(darrer.creat) < tempsDarrerLlancament {
            let minuts = max(0, Int(entrada.ara.timeIntervalSince(darrer.creat) / 60))
            avisos.append(AvisObertura(tipus: darrer.estat == .error ? .darrerAmbError(minuts: minuts)
                                                                     : .darrerSenseConfirmar(minuts: minuts)))
        }
        return Pla(finestra: finestra, obertes: obertes, excloses: excloses, aObrir: aObrir, avisos: avisos)
    }
}

extension Pestanya {
    /// El nom que es veu al full: el títol o, si és buit, el nom de la carpeta (com a Warp).
    var nomAlFull: String {
        titol.trimmingCharacters(in: .whitespaces).isEmpty ? URL(filePath: carpeta).lastPathComponent : titol
    }
}

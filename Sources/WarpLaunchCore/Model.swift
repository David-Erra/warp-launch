import Foundation

// Model de la lectura (fase 1): què hi ha obert a Warp i quina sessió de Claude corre a cada pestanya.
// És una fotografia: no es desa enlloc i no és encara la configuració de l'app (fase 2).

/// Estat de Warp i de les sessions de Claude en el moment de la lectura.
public struct LecturaWarp: Codable, Sendable, Equatable {
    public var finestres: [FinestraLlegida]
    /// Sessions interactives de Claude vives que no s'han pogut lligar amb cap pestanya de Warp:
    /// corren fora de Warp, o la seva pestanya encara no és (o ja no és) a la base de Warp.
    public var sessionsSensePestanya: [SessioClaude]
    public var avisos: [String]
    /// Sessions de Claude vives que no són interactives (`bg`, `daemon-worker`…). No es lliguen a cap pane: hereten
    /// l'UUID del pane on es va engegar el dimoni. La seva conversa no es pot reprendre en una pestanya (R9).
    public var sessionsNoInteractives: [SessioViva] = []
    /// Si l'app de Warp és oberta (`FontProcessos.warpObert`). Si no ho és, les finestres són les que Warp restaurarà
    /// en obrir-se. `nil`: no s'ha mirat.
    public var warpObert: Bool? = nil
    /// Els terminals vius de Warp (`FontProcessos.terminalsDeWarp`): el que hi ha obert ara, llegit dels processos.
    public var terminals: [TerminalViu] = []
    /// Si Warp desa les finestres a `warp.sqlite` (`LectorAjustosWarp`). `false`: la restauració de sessió és desactivada,
    /// i `finestres` és buit, perquè el que hi ha a la base no diu què hi ha obert. `nil`: no s'ha mirat.
    public var warpDesaFinestres: Bool? = nil
    /// Si `finestres` és una foto que pot no ser el que hi ha obert (`RefrescWarp`), per què.
    public var avisFoto: String? = nil
    /// Per què no es pot obrir res a Warp Stable (`InstallacioWarp.preview`): no hi ha cap Warp (0.31.1), només hi ha Warp
    /// Preview, o Warp Preview és obert i Warp Stable no (D-P12, 0.29.2). `nil`: no hi ha res a dir, o no s'ha mirat.
    public var warpPreview: WarpPreview? = nil
    /// Warp Stable hi és, però la seva base (`warp.sqlite`) no: Warp encara no hi ha desat res, com en un usuari de macOS on
    /// no s'ha obert mai (`Lector.llegeixDeLApp`). Llavors `finestres` és buit i `warpDesaFinestres` és `false`: el que hi ha
    /// obert ho diuen els processos, com amb la configuració de debò. `nil`: la base hi és, no s'ha mirat o no hi ha cap Warp
    /// Stable (ho diu `warpPreview`).
    public var warpSenseBase: Bool? = nil
    /// El refresc (`RefrescWarp`) no ha pogut demanar a Warp que desés les finestres (`settings.toml` acabava de canviar,
    /// l'ajust no s'ha pogut activar o l'app sortia): és la foto d'abans, que pot no dir l'ordre ni la finestra d'ara de cada
    /// pestanya encara que quadri amb els terminals vius. «Actualitza l'estat de Warp» no hi posa al dia la configuració
    /// (1.0.5, `PosadaAlDiaWarp`). `nil`: s'ha refrescat, o no hi ha hagut cap refresc (el CLI, una carpeta de prova).
    public var fotoSenseRefrescar: Bool? = nil
    /// Si Warp ha desat les finestres durant el refresc (`RefrescWarp`, 1.0.8). Warp només desa quan hi passa alguna cosa
    /// (passar-hi des d'una altra app, canviar-hi de finestra…), no quan canvia l'ajust (docs/fets-verificats.md, 07/12/2026).
    /// `true`: l'app ha activat l'ajust i ha esperat, la foto no ha canviat gens en tota l'espera i tampoc no havia canviat en
    /// un refresc de fa poc que acabés sense quadrar (`RefrescWarp.segonsDesatRecent`): Warp no ha desat. `false`: la foto ha
    /// canviat, ara o en un refresc de fa poc que va acabar sense quadrar amb els terminals vius; si encara no quadra, sol
    /// ser que sobren terminals (una pestanya acabada de tancar). Un refresc que acaba quadrant no es recorda: si després
    /// s'obre una pestanya i es torna a llegir sense tocar Warp, és `true` (Warp no ha desat), no `false`.
    /// `nil`: no se sap. El refresc no ha pogut activar l'ajust (`fotoSenseRefrescar`), Warp és tancat o no té la base, el
    /// refresc s'ha tallat (també si el tall arriba quan l'espera ja s'ha acabat, abans de la lectura final), o no hi ha
    /// hagut cap refresc (el CLI, una carpeta de prova). Només a la memòria: no es desa enlloc.
    public var fotoSenseCanvis: Bool? = nil
    /// Tots els Codex interactius vius de l'usuari (1.1.3), a Warp o fora, ordenats per pid: també els que són a `PaneLlegit.codex`
    /// (a diferència de `sessionsSensePestanya`). Al JSON (`warp-launch llegeix --json`) només hi surt si n'hi ha cap: sense
    /// Codex, el JSON és el d'abans, i un d'abans es llegeix.
    public var sessionsCodex: [SessioCodex] = []

    /// Per què no es pot importar ni lligar res amb la restauració de sessió desactivada.
    public static var senseFinestres: String {
        t("Warp no desa les finestres mentre la restauració de sessió està desactivada («general.restore_session»): l'app no pot saber quines pestanyes hi ha ni com es diuen.")
    }

    /// Per què no es pot importar ni lligar res sense la base de Warp (`warpSenseBase`). L'app i el CLI (`llegeix`, `importa`
    /// i `obre`) diuen el mateix. No parla de la restauració de sessió: de sèrie és activada, i qui no ha obert mai Warp no
    /// l'ha desactivada. Amb Warp obert, potser encara arrenca (no s'ha vist quan crea la base): esperar només serveix si
    /// s'acaba d'obrir (decisió 4 d'en David, 08/11/2026). Amb Warp tancat, que s'obri.
    public static func senseBase(warpObert: Bool) -> String {
        warpObert ? t("Warp encara no ha desat cap finestra en aquest usuari: si Warp s'acaba d'obrir, torna-ho a provar d'aquí a uns segons.")
            : t("Warp encara no ha desat cap finestra en aquest usuari: obre'l un cop i torna-ho a provar.")
    }

    /// Les sessions interactives de Claude vives, lligades o no a una pestanya de Warp.
    public var sessionsInteractives: [SessioClaude] {
        finestres.flatMap(\.pestanyes).flatMap(\.panes).compactMap(\.claude) + sessionsSensePestanya
    }

    /// La conversa de cada Claude obert per l'app que encara no ha escrit la seva sessió (acaba d'arrencar, o s'ha aturat a
    /// preguntar si confies en la carpeta), amb la pestanya. Si ja l'ha escrita, mana la sessió: després d'un `/clear`, els
    /// arguments del procés continuen dient la conversa d'abans.
    ///
    /// També la de cada Codex obert per l'app amb `codex resume <id>` (1.1.3): Codex no escriu cap sessió, i la conversa de
    /// l'`argv` és la seva (`SessioCodex.sessionId`).
    public var conversesArrencant: [String: UUID] {
        let ambSessio = Set(sessionsInteractives.compactMap(\.marca))
        var converses: [String: UUID] = [:]
        for terminal in terminals {
            if let conversa = terminal.conversa, let marca = terminal.marca, !ambSessio.contains(marca) {
                converses[conversa] = marca
            }
            if let conversa = terminal.conversaCodex.flatMap(LectorCodex.uuid), let marca = terminal.marca,
               converses[conversa] == nil {
                converses[conversa] = marca
            }
        }
        return converses
    }

    /// Les converses amb un Claude o un Codex viu, en una pestanya, fora de Warp o en segon pla (R9). De Codex (1.1.3): la de
    /// cada procés, totes les de la seva carpeta començades des que va arrencar (`SessioCodex.conversesDesDInici`) i la de
    /// `codex resume <id>` dels terminals (en minúscules, com les converses guardades).
    public var conversesVives: Set<String> {
        Set(sessionsInteractives.map(\.sessionId)).union(sessionsNoInteractives.map(\.sessionId)).union(conversesArrencant.keys)
            .union(totsElsCodex.compactMap(\.sessionId)).union(totsElsCodex.flatMap(\.conversesDesDInici))
            .union(terminals.compactMap { $0.conversaCodex.flatMap(LectorCodex.uuid) })
    }

    /// Les converses de Codex que un Codex viu podria tenir obertes sense que se sàpiga (1.1.9): les de la carpeta d'un Codex des
    /// que va arrencar (`SessioCodex.conversesDesDInici`) que no són la conversa coneguda de cap Codex ni la d'un `codex resume
    /// <id>` dels terminals. Una conversa recordada que hi és no es reprèn (R9): pot ser d'un altre procés que ja ha acabat, o
    /// la que un Codex viu ha represa amb el selector.
    public var conversesCodexIncertes: Set<String> {
        let conegudes = Set(totsElsCodex.compactMap(\.sessionId))
            .union(terminals.compactMap { $0.conversaCodex.flatMap(LectorCodex.uuid) })
        return Set(totsElsCodex.flatMap(\.conversesDesDInici)).subtracting(conegudes)
    }

    /// Els Codex vius, els de `sessionsCodex` i els dels panes, sense repetir-ne cap pid.
    public var totsElsCodex: [SessioCodex] {
        var vistos = Set<Int32>()
        return (sessionsCodex + finestres.flatMap(\.pestanyes).flatMap(\.panes).compactMap(\.codex))
            .filter { vistos.insert($0.pid).inserted }
    }

    /// Les carpetes (canòniques) amb un Codex viu del qual no se sap la conversa (1.1.3, `SessioCodex.sessionId` a `nil`): la
    /// conversa més recent d'aquesta carpeta pot ser la seva, i l'app no la reprendrà en una altra pestanya (D7, R9).
    public var carpetesCodexDubtoses: Set<String> {
        Set(totsElsCodex.filter { $0.sessionId == nil }.compactMap(\.carpeta))
    }
}

/// `sessionsCodex` (1.1.3) és opcional al JSON: només hi surt si n'hi ha cap, i sense, es llegeix buit. La resta, com el
/// `Codable` de sèrie (en una extensió, perquè es conservi l'`init` de sèrie amb tots els camps).
extension LecturaWarp {
    private enum CodingKeys: String, CodingKey {
        case finestres, sessionsSensePestanya, avisos, sessionsNoInteractives, warpObert, terminals, warpDesaFinestres,
             avisFoto, warpPreview, warpSenseBase, fotoSenseRefrescar, fotoSenseCanvis, sessionsCodex
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(finestres: try c.decode([FinestraLlegida].self, forKey: .finestres),
                  sessionsSensePestanya: try c.decode([SessioClaude].self, forKey: .sessionsSensePestanya),
                  avisos: try c.decode([String].self, forKey: .avisos),
                  sessionsNoInteractives: try c.decode([SessioViva].self, forKey: .sessionsNoInteractives),
                  warpObert: try c.decodeIfPresent(Bool.self, forKey: .warpObert),
                  terminals: try c.decode([TerminalViu].self, forKey: .terminals),
                  warpDesaFinestres: try c.decodeIfPresent(Bool.self, forKey: .warpDesaFinestres),
                  avisFoto: try c.decodeIfPresent(String.self, forKey: .avisFoto),
                  warpPreview: try c.decodeIfPresent(WarpPreview.self, forKey: .warpPreview),
                  warpSenseBase: try c.decodeIfPresent(Bool.self, forKey: .warpSenseBase),
                  fotoSenseRefrescar: try c.decodeIfPresent(Bool.self, forKey: .fotoSenseRefrescar),
                  fotoSenseCanvis: try c.decodeIfPresent(Bool.self, forKey: .fotoSenseCanvis),
                  sessionsCodex: try c.decodeIfPresent([SessioCodex].self, forKey: .sessionsCodex) ?? [])
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(finestres, forKey: .finestres)
        try c.encode(sessionsSensePestanya, forKey: .sessionsSensePestanya)
        try c.encode(avisos, forKey: .avisos)
        try c.encode(sessionsNoInteractives, forKey: .sessionsNoInteractives)
        try c.encodeIfPresent(warpObert, forKey: .warpObert)
        try c.encode(terminals, forKey: .terminals)
        try c.encodeIfPresent(warpDesaFinestres, forKey: .warpDesaFinestres)
        try c.encodeIfPresent(avisFoto, forKey: .avisFoto)
        try c.encodeIfPresent(warpPreview, forKey: .warpPreview)
        try c.encodeIfPresent(warpSenseBase, forKey: .warpSenseBase)
        try c.encodeIfPresent(fotoSenseRefrescar, forKey: .fotoSenseRefrescar)
        try c.encodeIfPresent(fotoSenseCanvis, forKey: .fotoSenseCanvis)
        if !sessionsCodex.isEmpty { try c.encode(sessionsCodex, forKey: .sessionsCodex) }
    }
}

/// Un terminal viu de Warp: un fill del seu `terminal-server`, normalment una pestanya (o un dels panes d'una pestanya).
public struct TerminalViu: Codable, Sendable, Equatable {
    /// El pid del shell.
    public var pid: Int32
    /// La carpeta de treball del shell, canònica.
    public var carpeta: String?
    /// `WARP_TERMINAL_SESSION_UUID`, en minúscula: surt d'un fill del shell, perquè el shell no el mostra. Sense cap
    /// fill, no se sap.
    public var pane: String?
    /// La pestanya de la configuració que el va obrir (`WARP_LAUNCH_PESTANYA` d'un fill), si en té.
    public var marca: UUID?
    /// Hi corre un `claude`, tant si ja ha escrit la seva sessió com si s'ha aturat a preguntar si confies en la carpeta.
    public var claude: Bool
    /// La conversa que li han dit que reprengui (`--resume`, als arguments del `claude`). Pot ser vella: mana la seva sessió,
    /// si l'ha escrit (`LecturaWarp.conversesArrencant`).
    public var conversa: String?
    /// L'hora d'inici del shell (0.34.0), si s'ha pogut llegir: amb el pid, el reconeix encara que no tingui cap fill.
    public var inici: IniciProces?
    /// Hi corre un Codex interactiu (1.1.0, `InfoProces.esCodex`), fill del shell o fins a 3 nivells per sota
    /// (`FontProcessos.codexDelTerminal`).
    public var codex: Bool
    /// La conversa que li han dit que reprengui (`codex resume <id>`, `OpcionsCodex.repren`), si n'hi ha cap.
    public var conversaCodex: String?
    /// El pid del Codex.
    public var pidCodex: Int32?

    public init(pid: Int32, carpeta: String? = nil, pane: String? = nil, marca: UUID? = nil, claude: Bool = false,
                conversa: String? = nil, inici: IniciProces? = nil, codex: Bool = false, conversaCodex: String? = nil,
                pidCodex: Int32? = nil) {
        self.pid = pid
        self.carpeta = carpeta
        self.pane = pane
        self.marca = marca
        self.claude = claude
        self.conversa = conversa
        self.inici = inici
        self.codex = codex
        self.conversaCodex = conversaCodex
        self.pidCodex = pidCodex
    }

    private enum CodingKeys: String, CodingKey {
        case pid, carpeta, pane, marca, claude, conversa, inici, codex, conversaCodex, pidCodex
    }

    /// Els camps de Codex són opcionals al JSON (`warp-launch llegeix --json`): un JSON d'abans de la 1.1.0 es llegeix, i
    /// sense Codex s'escriu igual que abans.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pid = try c.decode(Int32.self, forKey: .pid)
        carpeta = try c.decodeIfPresent(String.self, forKey: .carpeta)
        pane = try c.decodeIfPresent(String.self, forKey: .pane)
        marca = try c.decodeIfPresent(UUID.self, forKey: .marca)
        claude = try c.decode(Bool.self, forKey: .claude)
        conversa = try c.decodeIfPresent(String.self, forKey: .conversa)
        inici = try c.decodeIfPresent(IniciProces.self, forKey: .inici)
        codex = try c.decodeIfPresent(Bool.self, forKey: .codex) ?? false
        conversaCodex = try c.decodeIfPresent(String.self, forKey: .conversaCodex)
        pidCodex = try c.decodeIfPresent(Int32.self, forKey: .pidCodex)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(pid, forKey: .pid)
        try c.encodeIfPresent(carpeta, forKey: .carpeta)
        try c.encodeIfPresent(pane, forKey: .pane)
        try c.encodeIfPresent(marca, forKey: .marca)
        try c.encode(claude, forKey: .claude)
        try c.encodeIfPresent(conversa, forKey: .conversa)
        try c.encodeIfPresent(inici, forKey: .inici)
        if codex { try c.encode(codex, forKey: .codex) }
        try c.encodeIfPresent(conversaCodex, forKey: .conversaCodex)
        try c.encodeIfPresent(pidCodex, forKey: .pidCodex)
    }

    /// El pid i l'hora d'inici del shell, com es desen a `estat.json` (`VincleEstat.shell`); `nil` sense l'hora.
    public var shell: ShellRecordat? { inici.map { ShellRecordat(pid: pid, inici: $0) } }
}

/// Una sessió de Claude viva que no és interactiva.
public struct SessioViva: Codable, Sendable, Equatable {
    public var pid: Int32
    public var sessionId: String
    /// `kind` del fitxer de sessió: `bg`, `daemon-worker`…
    public var tipus: String
    /// Carpeta canònica de la sessió.
    public var carpeta: String

    public init(pid: Int32, sessionId: String, tipus: String, carpeta: String) {
        self.pid = pid
        self.sessionId = sessionId
        self.tipus = tipus
        self.carpeta = carpeta
    }
}

public struct FinestraLlegida: Codable, Sendable, Equatable {
    /// Número de la finestra a la base de Warp (1…N). **No és estable:** Warp el renumera cada vegada que desa.
    public var numero: Int
    /// Posició (des de 0) de la pestanya activa, comptant totes les pestanyes de la finestra.
    public var pestanyaActiva: Int
    /// Només les pestanyes de terminal (les de Settings i similars no hi són).
    public var pestanyes: [PestanyaLlegida]
}

public struct PestanyaLlegida: Codable, Sendable, Equatable {
    /// Posició (des de 0) entre totes les pestanyes de la finestra, incloses les que no són de terminal.
    public var posicio: Int
    /// Títol posat a mà a Warp (`tabs.custom_title`).
    public var titol: String?
    /// Color de la pestanya, tal com el desa Warp (text YAML, per exemple `---\nColor: blue\n`).
    public var color: String?
    /// Panes de terminal, en ordre. Si la pestanya no està dividida, n'hi ha un.
    public var panes: [PaneLlegit]
}

/// D'on surt la carpeta d'un pane.
public enum OrigenCarpeta: String, Codable, Sendable {
    /// `terminal_panes.cwd`, la carpeta actual del shell segons Warp.
    case pane
    /// El `cwd` del pane era la carpeta d'inici i s'ha agafat la de l'última comanda de l'historial (`blocks.pwd`).
    case historial
}

public struct PaneLlegit: Codable, Sendable, Equatable {
    /// `WARP_TERMINAL_SESSION_UUID` del shell (32 xifres hexadecimals en minúscula).
    /// Identifica el pane encara que Warp renumeri finestres i pestanyes.
    public var uuid: String
    /// Carpeta canònica (sense symlinks i amb les majúscules del disc).
    public var carpeta: String
    public var origenCarpeta: OrigenCarpeta
    /// La carpeta encara existeix. L'historial pot apuntar a un repo que s'ha mogut.
    public var carpetaExisteix: Bool
    /// Sessió de Claude interactiva que corre en aquest pane, si n'hi ha.
    public var claude: SessioClaude?
    /// La carpeta de la sessió de Claude encara existeix. Sense sessió, `true`.
    public var carpetaClaudeExisteix: Bool = true
    /// El Codex interactiu que corre en aquest pane, si n'hi ha (1.1.3): el del seu terminal (`TerminalViu.pidCodex`).
    public var codex: SessioCodex? = nil
    /// La carpeta del Codex encara existeix (1.1.3). Sense Codex, o sense saber-ne la carpeta, `nil`: al JSON no hi surt.
    public var carpetaCodexExisteix: Bool? = nil
}

public struct SessioClaude: Codable, Sendable, Equatable {
    public var pid: Int32
    public var sessionId: String
    /// Nom de la sessió (`name` del fitxer de sessió).
    public var nom: String?
    /// D'on surt el nom (`nameSource`): `derived` vol dir que l'ha posat Claude.
    public var origenNom: String?
    /// Carpeta canònica de la sessió (`cwd` del fitxer de sessió).
    public var carpeta: String
    /// `idle`, `busy`…, tal com el desa Claude.
    public var estat: String?
    public var iniciada: Date?
    /// Arguments exactes del procés (`argv`), llegits del sistema.
    public var ordre: [String]
    public var opcions: OpcionsClaude
    /// `WARP_TERMINAL_SESSION_UUID` de l'entorn del procés, en minúscula.
    public var paneUUID: String?
    /// El procés penja de `stable terminal-server`, és a dir, d'un shell de Warp.
    public var dinsDeWarp: Bool
    /// La pestanya de la configuració que el va obrir (`WARP_LAUNCH_PESTANYA` de l'entorn del procés, fase 3.1), si
    /// és un UUID. Les sessions que no ha obert l'app no en tenen.
    public var marca: UUID? = nil
}

/// Un Codex (OpenAI) interactiu viu (1.1.3, `InfoProces.esCodex`). Codex no escriu cap fitxer per procés: tot surt del procés
/// (l'`argv`, l'entorn, la carpeta i l'hora d'inici), i la conversa, de `codex resume <id>` o de les converses guardades de la seva
/// carpeta que van començar alhora (`LectorCodex.lliga`).
public struct SessioCodex: Codable, Sendable, Equatable {
    public var pid: Int32
    /// La conversa (un UUID, en minúscules): la de `resume <id>` o, si no, l'única de la seva carpeta que va començar a
    /// `LectorCodex.margeLligam` de l'hora d'inici del procés. `nil`: no se sap quina és (cap, diverses, o un `resume` amb nom
    /// o amb el selector). Llavors la seva carpeta és dubtosa (`LecturaWarp.carpetesCodexDubtoses`).
    public var sessionId: String?
    /// La carpeta de treball del procés, canònica; `nil` si no es pot saber.
    public var carpeta: String?
    /// L'hora d'inici del procés; `nil` si no es pot saber (llavors no es lliga per l'hora).
    public var iniciada: Date?
    /// Arguments exactes del procés (`argv`), llegits del sistema.
    public var ordre: [String]
    /// `WARP_TERMINAL_SESSION_UUID` de l'entorn del procés, en minúscula.
    public var paneUUID: String?
    /// El procés penja de `stable terminal-server`, és a dir, d'un shell de Warp.
    public var dinsDeWarp: Bool
    /// La pestanya de la configuració que el va obrir (`WARP_LAUNCH_PESTANYA` de l'entorn del procés), si és un UUID.
    public var marca: UUID?
    /// Les converses del terminal de la seva carpeta començades des que va arrencar (`LectorCodex.Lligam`): qualsevol pot ser
    /// la que té oberta ara (un `/new` en comença una altra), i cap no es pot reprendre en una altra pestanya (R9).
    public var conversesDesDInici: [String]

    public init(pid: Int32, sessionId: String? = nil, carpeta: String? = nil, iniciada: Date? = nil, ordre: [String],
                paneUUID: String? = nil, dinsDeWarp: Bool, marca: UUID? = nil, conversesDesDInici: [String] = []) {
        self.pid = pid
        self.sessionId = sessionId
        self.carpeta = carpeta
        self.iniciada = iniciada
        self.ordre = ordre
        self.paneUUID = paneUUID
        self.dinsDeWarp = dinsDeWarp
        self.marca = marca
        self.conversesDesDInici = conversesDesDInici
    }
}

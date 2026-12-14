import Foundation

/// De la lectura de Warp a una configuració nova (R2, docs/disseny.md, «Importació»). És una funció pura: no toca el
/// disc, i els id surten de `nouId`. La `inici` ha de ser canònica, com les carpetes de la lectura.
public enum Importador {
    /// Les pestanyes on no hi corria Claude queden només terminal, sempre (D-P5a; en tornar a importar, decisió d'en David
    /// del 09/11/2026, que revisa D11): si s'hi activa Claude, ja té les opcions de la plantilla. On hi corria Codex (1.1.7),
    /// la pestanya és de Codex.
    public static func importa(_ lectura: LecturaWarp, inici: String, plantilla: ClaudePestanya,
                               nouId: () -> UUID) -> Importacio {
        let plantilla = plantilla.normalitzada()
        // La de cada pestanya, sense nom fix de sessió (decisió d'en David, 04/11/2026): si no, totes les pestanyes
        // importades sense sessió s'obririen amb el mateix nom. La de la configuració es queda tal com és.
        let perPestanya = plantilla.perAPestanyaNova()
        var finestres: [Finestra] = []
        var origens: [UUID: OrigenClaude] = [:]
        var vincles: [UUID: VincleImportat] = [:]
        var notes: [NotaImportacio] = []
        var nomsUsats = Set<String>()

        for (f, llegida) in lectura.finestres.enumerated() {
            var pestanyes: [Pestanya] = []
            var notesFinestra: [(pestanya: Int, nota: (Lloc) -> NotaImportacio)] = []

            for (p, pestanyaWarp) in llegida.pestanyes.enumerated() {
                guard let importada = pestanya(pestanyaWarp, numero: p + 1, inici: inici, perPestanya: perPestanya, nouId: nouId)
                else { continue }
                let n = pestanyes.count
                notesFinestra += importada.notes.map { (n, $0) }
                origens[importada.pestanya.id] = importada.origen
                vincles[importada.pestanya.id] = importada.vincle
                pestanyes.append(importada.pestanya)
            }

            // Una finestra només amb pestanyes que no són de terminal (Settings…) no té res per tornar a obrir.
            guard !pestanyes.isEmpty else {
                notes.append(.finestraSensePestanyes(numero: f + 1))
                continue
            }
            let nom = unic(nomDeFinestra(pestanyes.map(\.carpeta), inici: inici) ?? t("Finestra \(String(f + 1))"), usats: &nomsUsats)
            let finestra = Finestra(id: nouId(), nom: nom, pestanyes: pestanyes)
            for (p, nota) in notesFinestra {
                notes.append(nota(Lloc(pestanya: pestanyes[p].id, text: "\(nom) › \(pestanyes[p].titol)")))
            }
            finestres.append(finestra)
        }

        // Una sessió que no s'ha pogut lligar (dins de tmux, o una pestanya que Warp encara no ha desat) pot ser d'una
        // pestanya que s'ha importat només terminal (D-P5a): es diu quina és a la mateixa carpeta. Si en tenia un de viu, no és la seva.
        for sessio in lectura.sessionsSensePestanya {
            let mateixaCarpeta = finestres.flatMap { f in
                f.pestanyes.filter { $0.carpeta == sessio.carpeta && vincles[$0.id]?.sessio == nil }.map { "\(f.nom) › \($0.titol)" }
            }
            notes.append(.sessioSensePestanya(carpeta: sessio.carpeta, nom: sessio.nom, dinsDeWarp: sessio.dinsDeWarp,
                                              terminals: mateixaCarpeta))
        }
        // El mateix amb els Codex vius (1.1.7) que no són al pane de cap pestanya de la foto. Sense saber-ne la carpeta, no se'n
        // pot dir res útil, i no hi surten.
        for sessio in sessionsCodexSensePestanya(lectura) {
            guard let carpeta = sessio.carpeta else { continue }
            let mateixaCarpeta = finestres.flatMap { f in
                f.pestanyes.filter { $0.carpeta == carpeta && $0.esNomesTerminal }.map { "\(f.nom) › \($0.titol)" }
            }
            notes.append(.sessioCodexSensePestanya(carpeta: carpeta, dinsDeWarp: sessio.dinsDeWarp, terminals: mateixaCarpeta))
        }
        // Les pestanyes de les finestres descartades no hi són.
        let ids = Set(finestres.flatMap(\.pestanyes).map(\.id))
        return Importacio(configuracio: Configuracio(plantilla: plantilla, finestres: finestres), origens: origens,
                          notes: notes, vincles: vincles.filter { ids.contains($0.key) })
    }

    /// Una pestanya de Warp, importada: la de la configuració (amb un id nou), d'on surt el seu Claude, el lligam per a
    /// `estat.json` i les notes, que esperen el lloc («finestra › pestanya»).
    struct PestanyaImportada {
        var pestanya: Pestanya
        var origen: OrigenClaude
        var vincle: VincleImportat
        var notes: [(Lloc) -> NotaImportacio]
    }

    /// Els Codex vius que no són al pane de cap pestanya de la foto (1.1.7): fora de Warp, o en una pestanya que Warp encara no
    /// ha desat.
    static func sessionsCodexSensePestanya(_ lectura: LecturaWarp) -> [SessioCodex] {
        let alsPanes = Set(lectura.finestres.flatMap(\.pestanyes).flatMap(\.panes).compactMap(\.codex?.pid))
        return lectura.sessionsCodex.filter { !alsPanes.contains($0.pid) }
    }

    /// El pane principal d'una pestanya de Warp: el primer amb un agent viu (Claude o Codex, 1.1.7), o el primer. Amb un pane de
    /// Claude i un de Codex, mana el primer (D23, b, provisional: la nota `panesDescartats` diu que es perd l'altre). També el
    /// fan servir `PosadaAlDiaWarp` i `LligamWarp`.
    static func principal(_ pestanyaWarp: PestanyaLlegida) -> PaneLlegit? {
        pestanyaWarp.panes.first { $0.claude != nil || $0.codex != nil } ?? pestanyaWarp.panes.first
    }

    /// Com s'importa una pestanya de Warp (la fan servir `importa` i «Actualitza l'estat de Warp», `PosadaAlDiaWarp`): el pane
    /// principal (`principal`), la seva carpeta i el seu Claude o el seu Codex, o només terminal. `numero`: la posició a
    /// la finestra de Warp, des d'1 («Pestanya N» si no té títol ni carpeta). `perPestanya`: la plantilla per a una pestanya nova
    /// (`perAPestanyaNova`). `nil` sense cap pane, i llavors no es demana cap id.
    static func pestanya(_ pestanyaWarp: PestanyaLlegida, numero: Int, inici: String, perPestanya: ClaudePestanya,
                         nouId: () -> UUID) -> PestanyaImportada? {
        guard let principal = principal(pestanyaWarp) else { return nil }
        var carpeta = principal.carpeta
        let claude: ClaudePestanya
        var codex: CodexPestanya? = nil
        let origen: OrigenClaude
        var notes: [(Lloc) -> NotaImportacio] = []

        if principal.claude == nil, let sessio = principal.codex {
            // Codex (1.1.7): les mateixes regles de carpeta que Claude, amb la del procés. Claude hi queda desactivat amb les
            // opcions de la plantilla, per si la pestanya hi torna. Sense opcions de Codex: s'obre sempre sense permisos ni
            // sandbox (decisió 3), i continuant la conversa (decisió 1).
            let carpetaCodex = sessio.carpeta ?? principal.carpeta
            let existeix = principal.carpetaCodexExisteix ?? true
            let senseCarpetaBona = principal.carpeta == inici && carpetaCodex != inici && !existeix
            claude = desactivada(perPestanya)
            if !senseCarpetaBona { codex = CodexPestanya(continua: true) }
            origen = senseCarpetaBona ? .carpetaInici : .codex
            if senseCarpetaBona {
                notes.append { .codexSenseCarpeta($0, pestanya: principal.carpeta, sessio: carpetaCodex) }
            } else if carpetaCodex != principal.carpeta {
                let sessioAInici = carpetaCodex == inici
                if sessioAInici || !existeix {
                    notes.append { .carpetaDeCodexNoServeix($0, pestanya: principal.carpeta, sessio: carpetaCodex,
                                                             sessioAInici: sessioAInici) }
                } else {
                    carpeta = carpetaCodex
                    notes.append(principal.carpeta == inici
                        ? { .carpetaDeLaSessioCodex($0, pestanya: principal.carpeta, sessio: carpetaCodex) }
                        : { .carpetesDiferentsCodex($0, pestanya: principal.carpeta, sessio: carpetaCodex) })
                }
            }
            let opcions = OpcionsCodex.analitza(sessio.ordre)
            if !opcions.prompt.isEmpty {
                let missatge = opcions.prompt.joined(separator: " ")
                notes.append { .primerMissatgeDescartat($0, missatge: missatge) }
            }
            if opcions.repren != nil {
                notes.append { .sessioConcreta($0, opcio: "resume") }
            } else if opcions.subordre == "fork" {
                notes.append { .sessioConcreta($0, opcio: "fork") }
            }
            if !opcions.altres.isEmpty {
                let altres = opcions.altres
                notes.append { .opcionsCodexDescartades($0, opcions: altres) }
            }
            if !opcions.saltaPermisos, !senseCarpetaBona {
                notes.append { .codexAmbPermisos($0) }
            }
            if sessio.sessionId == nil, !senseCarpetaBona {
                notes.append { .codexConversaDesconeguda($0) }
            }
        } else if let sessio = principal.claude {
            // Warp a `~` i Claude en una carpeta que no existeix (decisió del 09/11/2026): no hi ha cap
            // carpeta bona, i Claude s'engegaria a `~`. Es queda a `~` sense Claude, com les altres de `~`, però amb
            // les opcions de la seva ordre.
            let senseCarpetaBona = principal.carpeta == inici && sessio.carpeta != inici && !principal.carpetaClaudeExisteix
            var c = ClaudePestanya(sessio.opcions)
            c.continua = true  // R4: les sessions vives es tornen a obrir continuant
            c.activat = !senseCarpetaBona
            claude = c
            origen = senseCarpetaBona ? .carpetaInici : .sessio
            // Si Warp i Claude no coincideixen, mana la de Claude, excepte si és `~` o no existeix (decisió d'en
            // David del 09/11/2026): els `cd` que Claude fa amb l'eina Bash no mouen el `cwd` de la sessió
            // (docs/fets-verificats.md), i és la carpeta de la conversa viva. Es diu, i queda un avís
            // (`Validacio.avisCarpetaDeClaude`).
            if senseCarpetaBona {
                notes.append { .claudeSenseCarpeta($0, pestanya: principal.carpeta, sessio: sessio.carpeta) }
            } else if sessio.carpeta != principal.carpeta {
                let sessioAInici = sessio.carpeta == inici
                if sessioAInici || !principal.carpetaClaudeExisteix {
                    notes.append { .carpetaDeClaudeNoServeix($0, pestanya: principal.carpeta, sessio: sessio.carpeta,
                                                              sessioAInici: sessioAInici) }
                } else {
                    carpeta = sessio.carpeta
                    notes.append(principal.carpeta == inici
                        ? { .carpetaDeLaSessio($0, pestanya: principal.carpeta, sessio: sessio.carpeta) }
                        : { .carpetesDiferents($0, pestanya: principal.carpeta, sessio: sessio.carpeta) })
                }
            }
            if !sessio.opcions.prompt.isEmpty {
                let missatge = sessio.opcions.prompt.joined(separator: " ")
                notes.append { .primerMissatgeDescartat($0, missatge: missatge) }
            }
            if let repren = sessio.opcions.repren, !repren.isEmpty {
                notes.append { .sessioConcreta($0, opcio: "--resume") }
            } else if sessio.opcions.idSessio != nil {
                notes.append { .sessioConcreta($0, opcio: "--session-id") }
            }
        } else if carpeta == inici {
            claude = desactivada(perPestanya)
            origen = .carpetaInici
        } else if !principal.carpetaExisteix {
            claude = desactivada(perPestanya)
            origen = .carpetaNoExisteix
        } else {
            claude = desactivada(perPestanya)
            origen = .nomesTerminal
        }

        if pestanyaWarp.panes.count > 1 {
            // Els agents dels altres panes es perden: un Claude i, des de la 1.1.7, també un Codex.
            let ambClaude = pestanyaWarp.panes.filter { $0.claude != nil }.count
            let ambCodex = pestanyaWarp.panes.filter { $0.claude == nil && $0.codex != nil }.count
            let perduts = ambClaude - (principal.claude == nil ? 0 : 1)
            let perdutsCodex = ambCodex - (principal.claude == nil && principal.codex != nil ? 1 : 0)
            notes.append(perdutsCodex == 0
                ? { .panesDescartats($0, panes: pestanyaWarp.panes.count, sessions: perduts) }
                : { .panesDescartatsAmbCodex($0, panes: pestanyaWarp.panes.count, sessions: perduts + perdutsCodex) })
        }

        let id = nouId()
        let vincle = VincleImportat(pane: principal.uuid, sessio: principal.claude?.sessionId,
                                    carpetaSessio: principal.claude?.carpeta,
                                    carpetaWarp: Self.carpetaWarpDiferent(principal, inici: inici),
                                    sessioCodex: principal.claude == nil ? principal.codex?.sessionId : nil,
                                    carpetaSessioCodex: principal.claude == nil ? principal.codex?.carpeta : nil)
        return PestanyaImportada(pestanya: Pestanya(id: id, titol: titol(pestanyaWarp.titol, carpeta: carpeta, inici: inici,
                                                                         numero: numero),
                                                    carpeta: carpeta, claude: claude, codex: codex),
                                 origen: origen, vincle: vincle, notes: notes)
    }

    /// La carpeta de Warp, si no coincideix amb la del Claude viu del pane (o, sense Claude, la del Codex, 1.1.7) i no és `~`
    /// (si és `~`, Warp l'ha perduda, i la nota `carpetaDeLaSessio` ja n'hi ha prou): la que ha d'avisar
    /// `Validacio.avisCarpetaDeClaude` o `avisCarpetaDeCodex`.
    private static func carpetaWarpDiferent(_ pane: PaneLlegit, inici: String) -> String? {
        guard let agent = pane.claude?.carpeta ?? pane.codex?.carpeta, agent != pane.carpeta, pane.carpeta != inici
        else { return nil }
        return pane.carpeta
    }

    /// La plantilla, però sense Claude: a `~` o a una carpeta que no existeix (sense sessió viva), Claude no s'obre fins que se n'arregli la
    /// carpeta (D11); i on no hi corria (D-P5a). En activar-lo, ja té les opcions de la plantilla.
    private static func desactivada(_ plantilla: ClaudePestanya) -> ClaudePestanya {
        var c = plantilla
        c.activat = false
        return c
    }

    /// El títol de Warp; si no n'hi ha, l'últim component de la carpeta; i si la carpeta és `~` o `/`, «Pestanya N».
    static func titol(_ deWarp: String?, carpeta: String, inici: String, numero: Int) -> String {
        if let deWarp, !deWarp.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return deWarp }
        let darrer = (carpeta as NSString).lastPathComponent
        if carpeta == inici || darrer.isEmpty || darrer == "/" { return t("Pestanya \(String(numero))") }
        return darrer
    }

    /// La carpeta pare que reuneix més de la meitat de les pestanyes, sense comptar les de `~`. La carpeta d'inici i
    /// l'arrel no serveixen de nom (no agrupen res).
    static func nomDeFinestra(_ carpetes: [String], inici: String) -> String? {
        let compten = carpetes.filter { $0 != inici }
        guard !compten.isEmpty else { return nil }
        var perPare: [String: Int] = [:]
        for carpeta in compten { perPare[(carpeta as NSString).deletingLastPathComponent, default: 0] += 1 }
        guard let (pare, quantes) = perPare.max(by: { $0.value < $1.value }), quantes * 2 > compten.count,
              pare != inici, pare != "/", !pare.isEmpty
        else { return nil }
        return (pare as NSString).lastPathComponent
    }

    /// `nom`, o `nom 2`, `nom 3`… si ja s'ha fet servir (sense distingir majúscules, com la validació).
    static func unic(_ nom: String, usats: inout Set<String>) -> String {
        var candidat = nom
        var n = 2
        while usats.contains(Validacio.clauDeNom(candidat)) {
            candidat = "\(nom) \(n)"
            n += 1
        }
        usats.insert(Validacio.clauDeNom(candidat))
        return candidat
    }
}

/// La configuració que surt d'importar, i el que se n'ha de dir abans de desar-la.
public struct Importacio: Sendable, Equatable {
    public var configuracio: Configuracio
    /// D'on surt el Claude de cada pestanya (per id).
    public var origens: [UUID: OrigenClaude]
    public var notes: [NotaImportacio]
    /// El pane de cada pestanya, i la seva conversa si hi corria Claude: per a `estat.json` (fase 3.1).
    public var vincles: [UUID: VincleImportat] = [:]

    public var resum: ResumImportacio {
        let pestanyes = configuracio.finestres.flatMap(\.pestanyes)
        let ambClaude = pestanyes.filter { $0.agent == .claude }
        return ResumImportacio(
            finestres: configuracio.finestres.count, pestanyes: pestanyes.count,
            ambSessio: ambClaude.filter { origens[$0.id] == .sessio }.count,
            senseClaude: pestanyes.filter(\.esNomesTerminal).count,
            senseClaudeObert: pestanyes.filter { origens[$0.id] == .nomesTerminal }.count,
            saltenPermisos: ambClaude.filter(\.claude.saltaPermisos).count,
            ambCodex: pestanyes.filter { $0.agent == .codex }.count)
    }
}

/// D'on surten les opcions de Claude d'una pestanya importada.
public enum OrigenClaude: String, Sendable, Equatable {
    /// Hi corria una sessió: les opcions de la seva ordre.
    case sessio
    /// No hi corria Claude: només terminal (D-P5a; també en tornar a importar, 09/11/2026).
    case nomesTerminal
    /// A `~`: sense Claude (probablement Warp ha perdut la carpeta). També si hi corria Claude en una carpeta que no existeix.
    case carpetaInici
    /// La carpeta ja no existeix: sense Claude.
    case carpetaNoExisteix
    /// Hi corria Codex (1.1.7): la pestanya és de Codex.
    case codex
}

/// On és una pestanya importada: el seu id i «finestra › pestanya», per dir-ho.
public struct Lloc: Sendable, Equatable {
    public var pestanya: UUID
    public var text: String
}

/// Coses de la importació que en David ha de saber abans de desar-la.
public enum NotaImportacio: Sendable, Equatable, CustomStringConvertible {
    /// La sessió es va obrir amb un primer missatge. No es desa: s'enviaria a cada obertura.
    case primerMissatgeDescartat(Lloc, missatge: String)
    /// La sessió reprenia una conversa concreta (`--resume <id>`) o tenia `--session-id`. Només es desa que continua.
    case sessioConcreta(Lloc, opcio: String)
    /// La pestanya és a `~` i la sessió en una altra carpeta: es fa servir la de la sessió.
    case carpetaDeLaSessio(Lloc, pestanya: String, sessio: String)
    /// La sessió diu una carpeta diferent de la de la pestanya (que no és `~`): es fa servir la de Claude.
    case carpetesDiferents(Lloc, pestanya: String, sessio: String)
    /// La sessió diu una carpeta diferent de la de la pestanya, però és `~` o no existeix: es queda la de Warp.
    case carpetaDeClaudeNoServeix(Lloc, pestanya: String, sessio: String, sessioAInici: Bool)
    /// La pestanya és a `~` i la sessió en una carpeta que no existeix: es queda a `~`, sense Claude i amb les seves opcions.
    case claudeSenseCarpeta(Lloc, pestanya: String, sessio: String)
    /// Pestanya dividida: només s'importa el pane principal (el primer amb Claude, o el primer).
    case panesDescartats(Lloc, panes: Int, sessions: Int)
    /// Una sessió de Claude que no és a cap pestanya de Warp. No s'importa. `terminals`: les pestanyes de la mateixa carpeta
    /// («finestra › pestanya») que queden només terminal (a `~`, o on no hi corria, D-P5a).
    case sessioSensePestanya(carpeta: String, nom: String?, dinsDeWarp: Bool, terminals: [String])
    /// Una finestra de Warp sense pestanyes de terminal (la `numero`-èsima de la lectura). No s'importa.
    case finestraSensePestanyes(numero: Int)
    // Codex (1.1.7). El primer missatge i `resume <id>` fan servir `primerMissatgeDescartat` i `sessioConcreta`, que no
    // diuen l'agent.
    /// Com `carpetaDeLaSessio`, amb Codex.
    case carpetaDeLaSessioCodex(Lloc, pestanya: String, sessio: String)
    /// Com `carpetesDiferents`, amb Codex.
    case carpetesDiferentsCodex(Lloc, pestanya: String, sessio: String)
    /// Com `carpetaDeClaudeNoServeix`, amb Codex.
    case carpetaDeCodexNoServeix(Lloc, pestanya: String, sessio: String, sessioAInici: Bool)
    /// La pestanya és a `~` i Codex en una carpeta que no existeix: es queda a `~`, només terminal.
    case codexSenseCarpeta(Lloc, pestanya: String, sessio: String)
    /// El Codex viu tenia opcions (`-m`, `-c`, `--profile`…): no es desen, perquè les pestanyes de Codex no en tenen
    /// (decisió 3).
    case opcionsCodexDescartades(Lloc, opcions: [String])
    /// El Codex viu no anava sense permisos: la pestanya s'obrirà sense permisos ni sandbox, com totes les de Codex (decisió 3).
    case codexAmbPermisos(Lloc)
    /// Hi corre Codex, però no se sap quina conversa té (`SessioCodex.sessionId` a `nil`): no se'n desa cap.
    case codexConversaDesconeguda(Lloc)
    /// Com `panesDescartats`, quan es perd algun Codex: `sessions` compta els Claude i els Codex dels altres panes.
    case panesDescartatsAmbCodex(Lloc, panes: Int, sessions: Int)
    /// Com `sessioSensePestanya`, amb un Codex viu.
    case sessioCodexSensePestanya(carpeta: String, dinsDeWarp: Bool, terminals: [String])
    /// «Actualitza l'estat de Warp» (1.1.10, D23, a, revisada): una pestanya que ja era de la configuració passa a l'agent que
    /// hi corre, Codex (`aCodex`) o Claude.
    case passaDAgent(Lloc, aCodex: Bool)

    public var lloc: Lloc? {
        switch self {
        case let .primerMissatgeDescartat(lloc, _), let .sessioConcreta(lloc, _), let .carpetaDeLaSessio(lloc, _, _),
             let .carpetesDiferents(lloc, _, _), let .carpetaDeClaudeNoServeix(lloc, _, _, _), let .claudeSenseCarpeta(lloc, _, _),
             let .panesDescartats(lloc, _, _), let .carpetaDeLaSessioCodex(lloc, _, _), let .carpetesDiferentsCodex(lloc, _, _),
             let .carpetaDeCodexNoServeix(lloc, _, _, _), let .codexSenseCarpeta(lloc, _, _), let .opcionsCodexDescartades(lloc, _),
             let .codexAmbPermisos(lloc), let .codexConversaDesconeguda(lloc), let .panesDescartatsAmbCodex(lloc, _, _),
             let .passaDAgent(lloc, _):
            lloc
        case .sessioSensePestanya, .finestraSensePestanyes, .sessioCodexSensePestanya: nil
        }
    }

    public var description: String {
        switch self {
        case let .primerMissatgeDescartat(lloc, missatge):
            let curt = missatge.count > 60 ? String(missatge.prefix(59)) + "…" : missatge
            return t("\(lloc.text): la sessió es va obrir amb el missatge «\(curt)»; no es desa (s'enviaria a cada obertura)")
        case let .sessioConcreta(lloc, opcio):
            return t("\(lloc.text): la sessió es va obrir amb «\(opcio)» (una conversa concreta); es desa només que continua")
        case let .carpetaDeLaSessio(lloc, pestanya, sessio):
            return t("\(lloc.text): Warp diu «\(pestanya)», però Claude corre a «\(sessio)»; es fa servir la de Claude")
        case let .carpetesDiferents(lloc, pestanya, sessio):
            return t("\(lloc.text): Warp diu «\(pestanya)» i Claude «\(sessio)»; es fa servir la de Claude (comprova-ho)")
        case let .carpetaDeClaudeNoServeix(lloc, pestanya, sessio, sessioAInici):
            return sessioAInici
                ? t("\(lloc.text): Warp diu «\(pestanya)» i Claude «\(sessio)», que és la carpeta d'inici; es queda la de Warp (comprova-ho)")
                : t("\(lloc.text): Warp diu «\(pestanya)» i Claude «\(sessio)», que no existeix; es queda la de Warp (comprova-ho)")
        case let .claudeSenseCarpeta(lloc, pestanya, sessio):
            return t("\(lloc.text): Warp diu «\(pestanya)» i Claude «\(sessio)», que no existeix; es queda a la carpeta d'inici, sense Claude i amb les seves opcions (comprova-ho)")
        case let .panesDescartats(lloc, panes, sessions):
            return sessions == 0 ? t("\(lloc.text): pestanya dividida en \(panes) panes; només s'importa el principal")
                : t("\(lloc.text): pestanya dividida en \(panes) panes; només s'importa el principal, i es perd \(sessions) sessions de Claude")
        case let .sessioSensePestanya(carpeta, nom, dinsDeWarp, terminals):
            let on = dinsDeWarp ? t("la seva pestanya no és a la base de Warp") : t("corre fora de Warp, o dins de tmux")
            let principal = nom.map { t("sessió de Claude «\($0)» a «\(carpeta)»: no s'importa (\(on))") }
                ?? t("sessió de Claude a «\(carpeta)»: no s'importa (\(on))")
            guard !terminals.isEmpty else { return principal }
            // El nombre de pestanyes no surt al text: decideix la concordança («queda», «queden»). F6: la llista i el «;», de
            // la llengua (en francès, amb l'espai no separable; en japonès, «。»).
            let llista = Idioma.llista(terminals.map { t("«\($0)»") })
            return terminals.count == 1 ? t("\(principal); a la mateixa carpeta hi ha \(llista), que queda només terminal")
                : t("\(principal); a la mateixa carpeta hi ha \(llista), que queden només terminal")
        case let .finestraSensePestanyes(numero):
            return t("la finestra \(String(numero)) de Warp no té cap pestanya de terminal: no s'importa")
        case let .carpetaDeLaSessioCodex(lloc, pestanya, sessio):
            return t("\(lloc.text): Warp diu «\(pestanya)», però Codex corre a «\(sessio)»; es fa servir la de Codex")
        case let .carpetesDiferentsCodex(lloc, pestanya, sessio):
            return t("\(lloc.text): Warp diu «\(pestanya)» i Codex «\(sessio)»; es fa servir la de Codex (comprova-ho)")
        case let .carpetaDeCodexNoServeix(lloc, pestanya, sessio, sessioAInici):
            return sessioAInici
                ? t("\(lloc.text): Warp diu «\(pestanya)» i Codex «\(sessio)», que és la carpeta d'inici; es queda la de Warp (comprova-ho)")
                : t("\(lloc.text): Warp diu «\(pestanya)» i Codex «\(sessio)», que no existeix; es queda la de Warp (comprova-ho)")
        case let .codexSenseCarpeta(lloc, pestanya, sessio):
            return t("\(lloc.text): Warp diu «\(pestanya)» i Codex «\(sessio)», que no existeix; es queda a la carpeta d'inici, només terminal (comprova-ho)")
        case let .opcionsCodexDescartades(lloc, opcions):
            let text = opcions.joined(separator: " ")
            return t("\(lloc.text): Codex es va obrir amb «\(text)»; no es desa (les pestanyes de Codex s'obren sempre sense opcions, sense permisos ni sandbox)")
        case let .codexAmbPermisos(lloc):
            return t("\(lloc.text): Codex no anava sense permisos; la pestanya s'obrirà sense permisos ni sandbox, com totes les de Codex")
        case let .codexConversaDesconeguda(lloc):
            return t("\(lloc.text): hi corre Codex, però no se sap quina conversa té; en tornar-la a obrir, es reprendrà la més recent de la carpeta")
        case let .panesDescartatsAmbCodex(lloc, panes, sessions):
            return t("\(lloc.text): pestanya dividida en \(panes) panes; només s'importa el principal, i es perd \(sessions) sessions de Claude o de Codex")
        case let .sessioCodexSensePestanya(carpeta, dinsDeWarp, terminals):
            let on = dinsDeWarp ? t("la seva pestanya no és a la base de Warp") : t("corre fora de Warp, o dins de tmux")
            let principal = t("sessió de Codex a «\(carpeta)»: no s'importa (\(on))")
            guard !terminals.isEmpty else { return principal }
            let llista = Idioma.llista(terminals.map { t("«\($0)»") })
            return terminals.count == 1 ? t("\(principal); a la mateixa carpeta hi ha \(llista), que queda només terminal")
                : t("\(principal); a la mateixa carpeta hi ha \(llista), que queden només terminal")
        case let .passaDAgent(lloc, aCodex):
            return aCodex
                ? t("\(lloc.text): hi corre Codex; passa de Claude Code a Codex (les opcions de Claude es conserven, desactivades)")
                : t("\(lloc.text): hi corre Claude Code; passa de Codex a Claude Code")
        }
    }
}

/// Xifres de la importació, per al full de previsualització i el CLI.
public struct ResumImportacio: Sendable, Equatable {
    public var finestres: Int
    public var pestanyes: Int
    /// Pestanyes amb Claude que surten de la seva ordre.
    public var ambSessio: Int
    /// Pestanyes només terminal: les de `~`, les d'una carpeta que no existeix i les de `senseClaudeObert`.
    public var senseClaude: Int
    /// D'aquestes, les que no tenien Claude obert (D-P5a).
    public var senseClaudeObert: Int
    /// Pestanyes amb Claude que salten els permisos (`--dangerously-skip-permissions`).
    public var saltenPermisos: Int
    /// Pestanyes de Codex (1.1.7): totes s'obren sense permisos ni sandbox (decisió 3).
    public var ambCodex: Int

    public init(finestres: Int, pestanyes: Int, ambSessio: Int, senseClaude: Int,
                senseClaudeObert: Int, saltenPermisos: Int, ambCodex: Int = 0) {
        self.finestres = finestres
        self.pestanyes = pestanyes
        self.ambSessio = ambSessio
        self.senseClaude = senseClaude
        self.senseClaudeObert = senseClaudeObert
        self.saltenPermisos = saltenPermisos
        self.ambCodex = ambCodex
    }

    /// «4 finestres · 30 pestanyes · 6 amb Claude, amb la seva ordre · 24 només terminal (18 sense Claude obert)» (D-P5a). Amb
    /// Codex (1.1.7), « · 2 amb Codex» després de Claude.
    public var descripcio: String {
        let finestresIPestanyes = t("\(finestres) finestres · \(pestanyes) pestanyes")
        return finestresIPestanyes + " · " + (ambSessio == 0 ? t("0 amb Claude") : t("\(ambSessio) amb Claude, amb la seva ordre"))
            + (ambCodex == 0 ? "" : " · " + t("\(ambCodex) amb Codex"))
            + " · " + (senseClaudeObert > 0 ? t("\(senseClaude) només terminal (\(senseClaudeObert) sense Claude obert)")
                : t("\(senseClaude) només terminal"))
    }
}

import Foundation

/// De la lectura de Warp a una configuració nova (R2, docs/disseny.md, «Importació»). És una funció pura: no toca el
/// disc, i els id surten de `nouId`. La `inici` ha de ser canònica, com les carpetes de la lectura.
public enum Importador {
    /// Les pestanyes on no hi corria Claude queden només terminal, sempre (D-P5a; en tornar a importar, decisió d'en David
    /// del 09/11/2026, que revisa D11): si s'hi activa Claude, ja té les opcions de la plantilla.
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

    /// Com s'importa una pestanya de Warp (la fan servir `importa` i «Actualitza l'estat de Warp», `PosadaAlDiaWarp`): el pane
    /// principal (el primer amb Claude, o el primer), la seva carpeta i el seu Claude, o només terminal. `numero`: la posició a
    /// la finestra de Warp, des d'1 («Pestanya N» si no té títol ni carpeta). `perPestanya`: la plantilla per a una pestanya nova
    /// (`perAPestanyaNova`). `nil` sense cap pane, i llavors no es demana cap id.
    static func pestanya(_ pestanyaWarp: PestanyaLlegida, numero: Int, inici: String, perPestanya: ClaudePestanya,
                         nouId: () -> UUID) -> PestanyaImportada? {
        guard let principal = pestanyaWarp.panes.first(where: { $0.claude != nil }) ?? pestanyaWarp.panes.first
        else { return nil }
        var carpeta = principal.carpeta
        let claude: ClaudePestanya
        let origen: OrigenClaude
        var notes: [(Lloc) -> NotaImportacio] = []

        if let sessio = principal.claude {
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
            let ambClaude = pestanyaWarp.panes.filter { $0.claude != nil }.count
            let perduts = ambClaude - (principal.claude == nil ? 0 : 1)
            notes.append { .panesDescartats($0, panes: pestanyaWarp.panes.count, sessions: perduts) }
        }

        let id = nouId()
        let vincle = VincleImportat(pane: principal.uuid, sessio: principal.claude?.sessionId,
                                    carpetaSessio: principal.claude?.carpeta,
                                    carpetaWarp: Self.carpetaWarpDiferent(principal, inici: inici))
        return PestanyaImportada(pestanya: Pestanya(id: id, titol: titol(pestanyaWarp.titol, carpeta: carpeta, inici: inici,
                                                                         numero: numero),
                                                    carpeta: carpeta, claude: claude),
                                 origen: origen, vincle: vincle, notes: notes)
    }

    /// La carpeta de Warp, si no coincideix amb la del Claude viu del pane i no és `~` (si és `~`, Warp l'ha perduda, i la nota
    /// `carpetaDeLaSessio` ja n'hi ha prou): la que ha d'avisar `Validacio.avisCarpetaDeClaude`.
    private static func carpetaWarpDiferent(_ pane: PaneLlegit, inici: String) -> String? {
        guard let claude = pane.claude, claude.carpeta != pane.carpeta, pane.carpeta != inici else { return nil }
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
        let ambClaude = pestanyes.filter(\.claude.activat)
        return ResumImportacio(
            finestres: configuracio.finestres.count, pestanyes: pestanyes.count,
            ambSessio: ambClaude.filter { origens[$0.id] == .sessio }.count,
            senseClaude: pestanyes.count - ambClaude.count,
            senseClaudeObert: pestanyes.filter { origens[$0.id] == .nomesTerminal }.count,
            saltenPermisos: ambClaude.filter(\.claude.saltaPermisos).count)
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

    public var lloc: Lloc? {
        switch self {
        case let .primerMissatgeDescartat(lloc, _), let .sessioConcreta(lloc, _), let .carpetaDeLaSessio(lloc, _, _),
             let .carpetesDiferents(lloc, _, _), let .carpetaDeClaudeNoServeix(lloc, _, _, _), let .claudeSenseCarpeta(lloc, _, _),
             let .panesDescartats(lloc, _, _):
            lloc
        case .sessioSensePestanya, .finestraSensePestanyes: nil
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

    public init(finestres: Int, pestanyes: Int, ambSessio: Int, senseClaude: Int,
                senseClaudeObert: Int, saltenPermisos: Int) {
        self.finestres = finestres
        self.pestanyes = pestanyes
        self.ambSessio = ambSessio
        self.senseClaude = senseClaude
        self.senseClaudeObert = senseClaudeObert
        self.saltenPermisos = saltenPermisos
    }

    /// «4 finestres · 30 pestanyes · 6 amb Claude, amb la seva ordre · 24 només terminal (18 sense Claude obert)» (D-P5a).
    public var descripcio: String {
        let finestresIPestanyes = t("\(finestres) finestres · \(pestanyes) pestanyes")
        return finestresIPestanyes + " · " + (ambSessio == 0 ? t("0 amb Claude") : t("\(ambSessio) amb Claude, amb la seva ordre"))
            + " · " + (senseClaudeObert > 0 ? t("\(senseClaude) només terminal (\(senseClaudeObert) sense Claude obert)")
                : t("\(senseClaude) només terminal"))
    }
}

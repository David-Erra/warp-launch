import Foundation

/// El que l'app recorda de cada pestanya entre lectures (fase 3.1): el pane de Warp on és oberta i la conversa de
/// Claude que hi té, per reprendre-la (D7) i per no tornar a obrir el que ja és obert (D13, R9). També els darrers
/// llançaments.
///
/// És de l'app, no d'en David: `estat.json`, al costat de la configuració. No és a la configuració perquè canvia sol
/// (cada `/clear` dona una conversa nova) i perquè el Desfés de l'editor no l'ha de tocar.
public struct EstatApp: Sendable, Equatable {
    public static let versioActual = 1
    public static let nomFitxer = "estat.json"
    /// Llançaments que es guarden.
    public static let maxLlancaments = 20
    /// Quant es guarda l'entrada d'una pestanya que ja no és a la configuració (pel Desfés).
    public static let tempsForaDeLaConfiguracio: TimeInterval = 30 * 24 * 3600

    public var versio: Int
    public var pestanyes: [UUID: VincleEstat]
    /// Els darrers llançaments, el més antic primer.
    public var llancaments: [Llancament]

    public init(versio: Int = EstatApp.versioActual, pestanyes: [UUID: VincleEstat] = [:], llancaments: [Llancament] = []) {
        self.versio = versio
        self.pestanyes = pestanyes
        self.llancaments = llancaments
    }

    /// La conversa que reprendria la pestanya, si se sap.
    public func conversa(de pestanya: UUID) -> String? {
        pestanyes[pestanya]?.sessio
    }

    /// És la darrera conversa vista en una altra pestanya de la configuració: no es pot agafar com a «la més recent».
    public func recordadaPerUnaAltra(_ conversa: String, pestanya: UUID) -> Bool {
        pestanyes.contains { $0.key != pestanya && $0.value.sessio == conversa && $0.value.foraDesDe == nil }
    }

    /// La conversa de Codex que reprendria la pestanya, si se sap (1.1.4).
    public func conversaCodex(de pestanya: UUID) -> String? {
        pestanyes[pestanya]?.sessioCodex
    }

    /// És la darrera conversa de Codex vista en una altra pestanya de la configuració: no es pot agafar com a «la més
    /// recent» (com `recordadaPerUnaAltra`, amb `sessioCodex`).
    public func recordadaPerUnaAltraCodex(_ conversa: String, pestanya: UUID) -> Bool {
        pestanyes.contains { $0.key != pestanya && $0.value.sessioCodex == conversa && $0.value.foraDesDe == nil }
    }

    /// La conversa que reprendria la pestanya, per a l'inspector i «Copia l'ordre»: la més recent de `recents`, llevat de les
    /// vives (`vives`) i de les d'altres pestanyes, o, si no n'hi ha, la darrera vista. La seva pròpia compta encara que sigui
    /// viva: la pestanya és oberta. Qui mana en obrir és el pla (`PlaObertura`), amb una lectura d'aquell moment.
    public func conversaAReprendre(de pestanya: UUID, recents: [LectorTranscripcions.Recent], vives: Set<String>) -> String? {
        let propia = conversa(de: pestanya)
        let recent = recents.first { $0.id == propia || (!vives.contains($0.id) && !recordadaPerUnaAltra($0.id, pestanya: pestanya)) }
        return recent?.id ?? propia
    }

    /// Afegeix un llançament (o en posa al dia un amb el mateix id), i en guarda els darrers `maxLlancaments`.
    public mutating func desa(_ llancament: Llancament) {
        if let i = llancaments.firstIndex(where: { $0.id == llancament.id }) {
            llancaments[i] = llancament
        } else {
            llancaments.append(llancament)
        }
        if llancaments.count > Self.maxLlancaments { llancaments.removeFirst(llancaments.count - Self.maxLlancaments) }
    }
}

/// D'on surt el lligam d'una pestanya.
public enum OrigenVincle: String, Codable, Sendable {
    /// De la importació: el pane, i la sessió si n'hi havia una de viva.
    case importacio
    /// D'un llançament confirmat: el pane de la finestra nova.
    case llancament
    /// D'una sessió de Claude, o d'un Codex (1.1.4), amb la marca de la pestanya.
    case marca
    /// D'una sessió de Claude o d'un Codex vist al pane de la pestanya (un `/clear` o un `/resume` fets a mà).
    case pane
    // Cap `case` nou per a Codex (1.1.4): la 1.0.8 no llegiria tot el fitxer amb un valor que no coneix, i no podria obrir
    // res. Un Codex fa servir `marca` i `pane`, com Claude.
}

/// El pane i la conversa d'una pestanya.
public struct VincleEstat: Codable, Sendable, Equatable {
    /// `WARP_TERMINAL_SESSION_UUID` del pane (32 xifres hexadecimals en minúscula).
    public var pane: String?
    /// La darrera conversa de Claude vista a la pestanya. Es manté quan Claude surt.
    public var sessio: String?
    /// La carpeta de la sessió quan es va veure (canònica).
    public var carpetaSessio: String?
    public var origen: OrigenVincle
    /// Quan va canviar per última vegada (a segons sencers).
    public var vista: Date
    /// Des de quan la pestanya no és a la configuració; si torna (Desfés), es treu.
    public var foraDesDe: Date?
    /// El shell que va obrir un llançament per a la pestanya, si era només de terminal (0.34.0, aprovat per en David
    /// l'11/11/2026). Un shell sense fills no porta ni la marca ni el pane: mentre aquest shell sigui viu, amb el mateix pid i
    /// la mateixa hora d'inici, la pestanya és oberta (`OnOberta.shellViu`).
    ///
    /// **Format:** és opcional, i la versió del fitxer continua sent 1 (regla 11). La 0.33.0 el llegeix sense error, perquè
    /// `JSONDecoder` no mira les claus que no coneix (`EstatAppTests`, amb una còpia de les seves estructures); però si hi torna
    /// a escriure, el perd, i la pestanya torna a ser com abans de la 0.34.0: es tornaria a obrir.
    public var shell: ShellRecordat?
    /// La darrera conversa de Codex vista a la pestanya (1.1.4), per reprendre-la (`codex resume <id>`). Es manté quan Codex
    /// surt, i també quan un Codex viu no diu quina conversa té (`SessioCodex.sessionId` a `nil`). És a part de `sessio`: una
    /// pestanya que torna de Codex a Claude, o al revés, no perd la conversa de l'altre.
    ///
    /// **Format:** com `shell`, és opcional i la versió del fitxer continua sent 1 (regla 11). La 1.0.8 el llegeix sense error
    /// (`CodexDeLEstatTests`, amb una còpia de les seves estructures); si hi torna a escriure, el perd. No hi pot escriure
    /// mentre la configuració tingui pestanyes de Codex: és de la versió 2, i la 1.0.8 no la llegeix ni posa al dia l'estat.
    public var sessioCodex: String?
    /// La carpeta (canònica) d'aquell Codex quan es va veure.
    public var carpetaSessioCodex: String?

    public init(pane: String? = nil, sessio: String? = nil, carpetaSessio: String? = nil, origen: OrigenVincle,
                vista: Date, foraDesDe: Date? = nil, shell: ShellRecordat? = nil, sessioCodex: String? = nil,
                carpetaSessioCodex: String? = nil) {
        self.pane = pane
        self.sessio = sessio
        self.carpetaSessio = carpetaSessio
        self.origen = origen
        self.vista = ActualitzaEstat.segons(vista)
        self.foraDesDe = foraDesDe.map(ActualitzaEstat.segons)
        self.shell = shell
        self.sessioCodex = sessioCodex
        self.carpetaSessioCodex = carpetaSessioCodex
    }
}

/// Un shell de Warp, pel pid i l'hora d'inici: el pid sol no val, perquè es reutilitza quan el procés acaba.
public struct ShellRecordat: Codable, Sendable, Hashable {
    public var pid: Int32
    public var inici: IniciProces

    public init(pid: Int32, inici: IniciProces) {
        self.pid = pid
        self.inici = inici
    }
}

/// Un llançament: un fitxer temporal escrit perquè Warp obrís una finestra.
public struct Llancament: Codable, Sendable, Equatable {
    public enum Estat: String, Codable, Sendable {
        /// Escrit i demanat a Warp; encara no s'ha vist la finestra.
        case pendent
        case confirmat
        /// Als 30 s no s'havia vist la finestra.
        case senseConfirmar
        /// No s'ha pogut demanar a Warp.
        case error
    }

    public var id: UUID
    public var fitxer: String
    public var mida: Int
    public var creat: Date
    public var finestra: UUID
    public var pestanyes: [UUID]
    public var estat: Estat
    /// El fitxer temporal ja s'ha esborrat.
    public var esborrat: Bool
    /// Segons fins a la confirmació.
    public var segons: Double?

    public init(id: UUID, fitxer: String, mida: Int, creat: Date, finestra: UUID, pestanyes: [UUID], estat: Estat,
                esborrat: Bool = false, segons: Double? = nil) {
        self.id = id
        self.fitxer = fitxer
        self.mida = mida
        self.creat = ActualitzaEstat.segons(creat)
        self.finestra = finestra
        self.pestanyes = pestanyes
        self.estat = estat
        self.esborrat = esborrat
        self.segons = segons
    }
}

/// El lligam d'una pestanya importada (sense data: la posa qui la desa).
public struct VincleImportat: Sendable, Equatable {
    public var pane: String
    public var sessio: String?
    public var carpetaSessio: String?
    /// La carpeta de Warp, si no coincideix amb la de Claude (l'avís de «Per revisar»). No es desa a `estat.json`: el seu
    /// format no canvia.
    public var carpetaWarp: String?
    /// La conversa del Codex viu del pane, si se sap (1.1.4), i la seva carpeta.
    public var sessioCodex: String?
    public var carpetaSessioCodex: String?

    public init(pane: String, sessio: String? = nil, carpetaSessio: String? = nil, carpetaWarp: String? = nil,
                sessioCodex: String? = nil, carpetaSessioCodex: String? = nil) {
        self.pane = pane
        self.sessio = sessio
        self.carpetaSessio = carpetaSessio
        self.carpetaWarp = carpetaWarp
        self.sessioCodex = sessioCodex
        self.carpetaSessioCodex = carpetaSessioCodex
    }
}

// MARK: - JSON

extension EstatApp {
    public enum ErrorEstat: Error, Equatable, CustomStringConvertible {
        /// L'ha escrit una versió més nova de l'app: no es toca, i no s'obre res.
        case versioMesNova(Int)
        case format(String)
        case lectura(String)
        case escriptura(String)

        public var description: String {
            switch self {
            case let .versioMesNova(versio):
                t("«\(EstatApp.nomFitxer)» és de la versió \(String(versio)), més nova que aquesta app (\(String(EstatApp.versioActual)))")
            case let .format(motiu): t("«\(EstatApp.nomFitxer)» no es pot llegir: \(motiu)")
            case let .lectura(motiu): t("no s'ha pogut llegir «\(EstatApp.nomFitxer)»: \(motiu)")
            case let .escriptura(motiu): t("no s'ha pogut desar «\(EstatApp.nomFitxer)»: \(motiu)")
            }
        }
    }

    /// La forma del fitxer: les pestanyes per id (en majúscules).
    private struct Fitxer: Codable {
        var versio: Int
        var generador: String?
        var pestanyes: [String: VincleEstat]
        var llancaments: [Llancament]
    }

    /// Llegeix el fitxer, sense escriure res: si no hi és, l'estat buit. El CLI només fa servir això.
    public static func llegeix(fitxer: URL) throws(ErrorEstat) -> EstatApp {
        let dades: Data
        do {
            dades = try Data(contentsOf: fitxer)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return EstatApp()
        } catch {
            throw .lectura(error.localizedDescription)
        }
        return try llegeix(dades)
    }

    /// Llegeix el JSON. Una versió més nova dona `versioMesNova` abans de mirar res més.
    public static func llegeix(_ dades: Data) throws(ErrorEstat) -> EstatApp {
        struct NomesVersio: Decodable { var versio: Int }
        let descodificador = JSONDecoder()
        descodificador.dateDecodingStrategy = .iso8601
        guard let versio = try? descodificador.decode(NomesVersio.self, from: dades).versio else {
            throw .format(t("no és JSON o no té «versio»"))
        }
        guard versio <= versioActual else { throw .versioMesNova(versio) }
        let fitxer: Fitxer
        do {
            fitxer = try descodificador.decode(Fitxer.self, from: dades)
        } catch {
            throw .format(String(describing: error))
        }
        var pestanyes: [UUID: VincleEstat] = [:]
        for (clau, vincle) in fitxer.pestanyes {
            guard let id = UUID(uuidString: clau) else { throw .format(t("«\(clau)» no és l'id d'una pestanya")) }
            pestanyes[id] = vincle
        }
        return EstatApp(versio: versio, pestanyes: pestanyes, llancaments: fitxer.llancaments)
    }

    /// El JSON, amb les claus ordenades: el mateix estat dona sempre els mateixos bytes.
    public func json(generador: String = "\(WarpLaunch.nom) \(WarpLaunch.versio)") throws -> Data {
        let fitxer = Fitxer(versio: versio, generador: generador,
                            pestanyes: Dictionary(uniqueKeysWithValues: pestanyes.map { ($0.key.uuidString, $0.value) }),
                            llancaments: llancaments)
        let codificador = JSONEncoder()
        codificador.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        codificador.dateEncodingStrategy = .iso8601
        return try codificador.encode(fitxer) + Data("\n".utf8)
    }
}

// MARK: - Posar-lo al dia

/// Les regles que posen al dia els lligams amb una lectura de Warp (docs/disseny.md, secció 7, «`estat.json`»). Pura:
/// no llegeix ni escriu res.
public enum ActualitzaEstat {
    /// Les dates de l'estat, a segons sencers: així el JSON (ISO 8601, sense fraccions) torna el mateix estat.
    public static func segons(_ data: Date) -> Date {
        Date(timeIntervalSince1970: data.timeIntervalSince1970.rounded(.down))
    }

    /// - Una sessió viva amb la marca M dona a la pestanya M la seva sessió, i el pane si és dins de Warp.
    /// - Una sessió interactiva al pane P sense marca d'una pestanya de la configuració dona la seva sessió a la pestanya
    ///   que té el pane P: així es recullen el `/clear` i el `/resume` fets a mà. Si la marca és d'una entrada que ja no
    ///   és a la configuració (s'ha tornat a importar), es posen al dia totes dues.
    /// - Els Codex vius (1.1.4, `LecturaWarp.totsElsCodex`) segueixen les mateixes regles amb `sessioCodex`: la marca, i si
    ///   no, el pane. Un Codex que no diu quina conversa té (`sessionId` a `nil`) dona el pane, però no toca `sessioCodex`.
    /// - Si Claude o Codex surten, la sessió es manté.
    /// - Dues pestanyes de la configuració amb el mateix pane: el conserva la que ha canviat més tard.
    /// - L'entrada d'una pestanya que no és a la configuració es guarda 30 dies (`foraDesDe`), pel Desfés.
    ///
    /// Si no hi ha res nou, torna el mateix estat (i no cal desar-lo).
    public static func amb(_ lectura: LecturaWarp, configuracio: Configuracio, estat: EstatApp, ara: Date) -> EstatApp {
        let ara = segons(ara)
        var nou = estat
        let ids = Set(configuracio.finestres.flatMap(\.pestanyes).map(\.id))
        /// Un agent viu: un Claude o un Codex (1.1.4). Tots dos, per ordre d'inici, en una sola llista.
        enum Viu {
            case claude(SessioClaude)
            case codex(SessioCodex)

            var iniciada: Date? { switch self { case let .claude(s): s.iniciada; case let .codex(s): s.iniciada } }
            var pid: Int32 { switch self { case let .claude(s): s.pid; case let .codex(s): s.pid } }
            var marca: UUID? { switch self { case let .claude(s): s.marca; case let .codex(s): s.marca } }
            var pane: String? {
                switch self {
                case let .claude(s): s.dinsDeWarp ? s.paneUUID : nil
                case let .codex(s): s.dinsDeWarp ? s.paneUUID : nil
                }
            }
        }
        let claudes = (lectura.finestres.flatMap(\.pestanyes).flatMap(\.panes).compactMap(\.claude)
            + lectura.sessionsSensePestanya).map(Viu.claude)
        let sessions = (claudes + lectura.totsElsCodex.map(Viu.codex))
            .sorted { ($0.iniciada ?? .distantPast, $0.pid) < ($1.iniciada ?? .distantPast, $1.pid) }

        func posa(_ id: UUID, pane: String?, sessio: Viu, origen: OrigenVincle) {
            var vincle = nou.pestanyes[id] ?? VincleEstat(origen: origen, vista: ara)
            let abans = vincle
            vincle.pane = pane
            switch sessio {
            case let .claude(claude):
                vincle.sessio = claude.sessionId
                vincle.carpetaSessio = claude.carpeta
            case let .codex(codex):
                // Si no se sap quina conversa té, es manté la que es recordava.
                if let conversa = codex.sessionId {
                    vincle.sessioCodex = conversa
                    vincle.carpetaSessioCodex = codex.carpeta
                }
            }
            if vincle != abans || nou.pestanyes[id] == nil {
                vincle.origen = origen
                vincle.vista = ara
            }
            nou.pestanyes[id] = vincle
        }

        for sessio in sessions {
            let pane = sessio.pane
            if let marca = sessio.marca, ids.contains(marca) {
                posa(marca, pane: pane ?? nou.pestanyes[marca]?.pane, sessio: sessio, origen: .marca)
                continue
            }
            // Una entrada de fora de la configuració (pel Desfés) segueix la seva marca.
            if let marca = sessio.marca, nou.pestanyes[marca] != nil {
                posa(marca, pane: pane ?? nou.pestanyes[marca]?.pane, sessio: sessio, origen: .marca)
            }
            if let pane,
               let id = nou.pestanyes.filter({ ids.contains($0.key) && $0.value.pane == pane })
                   .max(by: { ($0.value.vista, $0.key.uuidString) < ($1.value.vista, $1.key.uuidString) })?.key {
                posa(id, pane: pane, sessio: sessio, origen: .pane)
            }
        }

        // Un pane, una pestanya (de la configuració): el conserva la que ha canviat més tard; si és alhora, la de la
        // marca.
        let perPane = Dictionary(grouping: nou.pestanyes.filter { ids.contains($0.key) && $0.value.pane != nil },
                                 by: { $0.value.pane! })
        func ordre(_ e: (key: UUID, value: VincleEstat)) -> (Date, Int, String) {
            (e.value.vista, e.value.origen == .marca ? 1 : 0, e.key.uuidString)
        }
        for (_, entrades) in perPane where entrades.count > 1 {
            let guanyadora = entrades.max { ordre($0) < ordre($1) }!.key
            for (id, _) in entrades where id != guanyadora {
                nou.pestanyes[id]?.pane = nil
                nou.pestanyes[id]?.vista = ara
            }
        }

        // Fora de la configuració: es compta el temps, i als 30 dies es treu.
        for (id, vincle) in nou.pestanyes {
            if ids.contains(id) {
                if vincle.foraDesDe != nil { nou.pestanyes[id]?.foraDesDe = nil }
            } else if let desDe = vincle.foraDesDe {
                if ara.timeIntervalSince(desDe) > EstatApp.tempsForaDeLaConfiguracio { nou.pestanyes[id] = nil }
            } else {
                nou.pestanyes[id]?.foraDesDe = ara
            }
        }
        return nou
    }

    /// Els lligams d'una importació (en crear la configuració o tornar a importar). Una pestanya sense sessió viva
    /// hereta la de l'entrada que tenia el mateix pane, si n'hi havia. El shell de la pestanya (0.34.0), si en tenia, es manté.
    /// La conversa de Codex (1.1.4), igual: la del Codex viu o, si no, la de l'entrada amb el mateix pane.
    public static func vincula(_ vincles: [UUID: VincleImportat], estat: EstatApp, ara: Date) -> EstatApp {
        let ara = segons(ara)
        var nou = estat
        for (id, vincle) in vincles {
            let anterior = estat.pestanyes.values
                .filter { $0.pane == vincle.pane && $0.sessio != nil }
                .max { $0.vista < $1.vista }
            let anteriorCodex = estat.pestanyes.values
                .filter { $0.pane == vincle.pane && $0.sessioCodex != nil }
                .max { $0.vista < $1.vista }
            nou.pestanyes[id] = VincleEstat(
                pane: vincle.pane, sessio: vincle.sessio ?? anterior?.sessio,
                carpetaSessio: vincle.sessio != nil ? vincle.carpetaSessio : anterior?.carpetaSessio,
                origen: .importacio, vista: ara, shell: estat.pestanyes[id]?.shell,
                sessioCodex: vincle.sessioCodex ?? anteriorCodex?.sessioCodex,
                carpetaSessioCodex: vincle.sessioCodex != nil ? vincle.carpetaSessioCodex : anteriorCodex?.carpetaSessioCodex)
        }
        return nou
    }

    /// Després d'obrir una finestra: el pane de cada pestanya a la finestra nova (`Confirmacio.panes`) i el shell de cada
    /// pestanya de terminal (`Confirmacio.shells`, 0.34.0). La conversa es manté (la de la marca ja la posa `amb`, a cada
    /// lectura), i el shell també, si no n'hi ha cap de nou. Un pane, una pestanya, i un shell, una pestanya: si una altra el
    /// tenia, el perd. La conversa de Codex (1.1.4) també es manté.
    public static func ambPanes(_ panes: [UUID: String], shells: [UUID: ShellRecordat], estat: EstatApp,
                                ara: Date) -> EstatApp {
        let ara = segons(ara)
        var nou = estat
        for (id, pane) in panes.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            for (altra, vincle) in nou.pestanyes where altra != id && vincle.pane == pane {
                nou.pestanyes[altra]?.pane = nil
                nou.pestanyes[altra]?.vista = ara
            }
            guard nou.pestanyes[id]?.pane != pane else { continue }
            let abans = nou.pestanyes[id]
            nou.pestanyes[id] = VincleEstat(pane: pane, sessio: abans?.sessio, carpetaSessio: abans?.carpetaSessio,
                                            origen: .llancament, vista: ara, shell: abans?.shell,
                                            sessioCodex: abans?.sessioCodex, carpetaSessioCodex: abans?.carpetaSessioCodex)
        }
        for (id, shell) in shells.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            for (altra, vincle) in nou.pestanyes where altra != id && vincle.shell == shell {
                nou.pestanyes[altra]?.shell = nil
                nou.pestanyes[altra]?.vista = ara
            }
            guard nou.pestanyes[id]?.shell != shell else { continue }
            var vincle = nou.pestanyes[id] ?? VincleEstat(origen: .llancament, vista: ara)
            vincle.shell = shell
            vincle.origen = .llancament
            vincle.vista = ara
            nou.pestanyes[id] = vincle
        }
        return nou
    }
}

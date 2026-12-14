import Foundation

/// «Actualitza l'estat de Warp» posa al dia la configuració amb el que hi ha obert a Warp (1.0.5, decisions de l'autor del
/// 29/11/2026; docs/disseny.md, secció 7, «Posar al dia amb Warp»). Fa sol el que abans es feia a mà: afegir a cada finestra
/// les pestanyes noves de la seva finestra de Warp i lligar-les («Lliga amb Warp…»).
///
/// - **Les finestres obertes** (les que tenen finestra de Warp) passen a tenir les pestanyes de Warp, en l'ordre de Warp. Una
///   pestanya de Warp que ja és de la configuració hi queda tal com és (l'id, el títol, la carpeta i les opcions de Claude),
///   excepte l'agent: si al seu pane principal hi corre l'altre agent, hi passa (D23, a, revisada per l'autor el 14/12/2026,
///   1.1.10; `ambAgentViu`). Una de nova es fa com a la importació (`Importador.pestanya`). Les que ja no hi són, fora (decisió 1). El nom i l'id de la
///   finestra no canvien.
/// - **Les finestres tancades** queden igual, excepte una pestanya seva que segur que és en una altra finestra de Warp (la
///   marca del seu Claude, el pane o el shell d'`estat.json`), que hi passa: una pestanya no pot ser a dues finestres. És una
///   proposta, pendent de l'autor (docs/especificacio.md, «Decisions obertes»).
/// - **Les finestres de Warp que no són de cap de la configuració** s'hi afegeixen al final, amb el nom de la carpeta comuna,
///   com a la importació, i únic (decisió 2). Si només tenen pestanyes a la carpeta d'inici i sense Claude (com la que Warp obre
///   en arrencar), no.
///
/// **Quina pestanya és cadascuna:** primer el que se'n sap segur (un Claude viu o un terminal amb la seva marca, si és a la
/// carpeta de la pestanya o en una pestanya de Warp amb el seu títol; el pane i el shell d'`estat.json`), i després la conversa
/// recordada i el títol i la carpeta (`LligamWarp.proposa`, que només aparella el que és inequívoc). Per decidir quina finestra
/// de Warp és cada finestra de la configuració, compta el que és segur, la conversa i el títol amb la carpeta si la pestanya de
/// Warp té títol propi (el que hi posa l'app en obrir-la): el títol sol o la carpeta sola només valen dins de la seva finestra, i
/// una pestanya d'una finestra tancada només en surt amb una prova segura.
///
/// **Salvaguarda:** si la foto no quadra amb el que hi ha viu (una pestanya oberta segons els processos, també pel shell que en
/// recorda `estat.json`, no hi surt o no s'hi reconeix), no es canvia res. Tampoc amb Warp tancat ni amb una foto que pot ser
/// antiga. Pura: no llegeix ni escriu res (del disc, només la ruta canònica de les carpetes, com `LligamWarp`), i els id nous
/// surten de `nouId`.
public enum PosadaAlDiaWarp {
    /// Per què no s'ha tocat res.
    public enum Motiu: Sendable, Equatable {
        /// La lectura no té les finestres de Warp (`LecturaWarp.warpDesaFinestres` a `false`).
        case senseFinestres
        /// Warp és tancat: la foto és la de l'última vegada que va desar, i no diu què hi ha obert.
        case warpTancat
        /// L'app no ha pogut demanar a Warp que desés les finestres (`LecturaWarp.fotoSenseRefrescar`): la foto és la d'abans.
        /// Va abans que la foto vella: si l'app no ha pogut demanar el desat, no es pot dir que Warp no hagi desat.
        case senseRefrescar
        /// La foto no quadra amb els terminals vius, i Warp no ha desat res en tot el refresc (`LecturaWarp.fotoSenseCanvis`,
        /// 1.0.8): Warp només desa quan hi passa alguna cosa, i no quan l'app activa l'ajust (docs/fets-verificats.md,
        /// 07/12/2026). Cal tornar-ho a provar i, mentre l'app llegeix, passar a Warp o canviar-hi de finestra.
        case warpNoHaDesat
        /// La foto no quadra amb els terminals vius, i Warp sí que ha desat, ara o en un refresc de fa poc
        /// (`LecturaWarp.fotoSenseCanvis` a `false`, 1.0.8): la foto és fresca, i el text no pot dir que Warp no ha desat (ho
        /// diria al revés que l'avís del menú, `LecturaWarp.avisFinestresAntigues`). `tancadaFaPoc`: hi ha més terminals vius que
        /// panes a la foto, com quan s'acaba de tancar una pestanya o una finestra a Warp, que en manté el shell 1 minut per si
        /// es vol recuperar (docs/fets-verificats.md, «Processos»): llavors el text diu que cal esperar.
        case fotoDesadaNoQuadra(tancadaFaPoc: Bool)
        /// La foto pot ser antiga (`LecturaWarp.avisFoto`) o no quadra amb els terminals vius, i no se sap si Warp ha desat
        /// (`LecturaWarp.fotoSenseCanvis` a `nil`: l'espera s'ha tallat, o la lectura no ve d'un refresc). Si se sap, el motiu és
        /// `warpNoHaDesat` o `fotoDesadaNoQuadra`. `tancadaFaPoc`, com a `fotoDesadaNoQuadra`.
        case fotoVella(tancadaFaPoc: Bool)
        /// Una pestanya oberta, segons els processos (un Claude dins de Warp, un terminal que en diu el pane o el shell viu que
        /// en recorda `estat.json`), no surt a la foto o no s'hi reconeix: «finestra › pestanya», si és de la configuració.
        /// No es treu cap pestanya oberta per una foto incompleta.
        case fotoIncompleta(lloc: String?)
    }

    /// El que ha canviat en una finestra.
    public struct Canvi: Sendable, Equatable {
        public var finestra: UUID
        public var nom: String
        /// Una finestra de Warp que no era de cap de la configuració: s'ha afegit al final.
        public var nova: Bool
        /// Pestanyes de Warp que no eren de la configuració.
        public var noves: Int
        /// Pestanyes que ja no són a la seva finestra de Warp, ni a cap altra: fora.
        public var tancades: Int
        /// Pestanyes de la configuració que eren en una altra finestra.
        public var arribades: Int
        /// Pestanyes d'aquesta finestra que ara són en una altra.
        public var sortides: Int
        /// Les que es queden han canviat d'ordre.
        public var reordenada: Bool
        /// Pestanyes que ja eren de la configuració i passen a l'agent que hi corre (1.1.10, D23, a, revisada): de Claude a
        /// Codex o de Codex a Claude.
        public var agents: Int

        public init(finestra: UUID, nom: String, nova: Bool = false, noves: Int = 0, tancades: Int = 0, arribades: Int = 0,
                    sortides: Int = 0, reordenada: Bool = false, agents: Int = 0) {
            self.finestra = finestra
            self.nom = nom
            self.nova = nova
            self.noves = noves
            self.tancades = tancades
            self.arribades = arribades
            self.sortides = sortides
            self.reordenada = reordenada
            self.agents = agents
        }
    }

    public struct Resultat: Sendable, Equatable {
        /// La configuració posada al dia. La plantilla no canvia.
        public var configuracio: Configuracio
        /// Els lligams per desar a `estat.json` (`ActualitzaEstat.lliga`): els de les pestanyes noves i els de les que s'han
        /// reconegut pel títol, la carpeta, el terminal o el shell. També si la configuració no canvia.
        public var vincles: [UUID: VincleImportat]
        /// Les finestres que han canviat, en l'ordre de la configuració; les noves, al final.
        public var canvis: [Canvi]
        /// D'on surt el Claude de cada pestanya nova.
        public var origens: [UUID: OrigenClaude]
        /// Les notes de les pestanyes noves, com a la importació, i la de cada pestanya que passa a un altre agent (1.1.10):
        /// l'editor les mostra al bàner.
        public var notes: [NotaImportacio]
        /// Les opcions de Codex de les pestanyes que han passat de Codex a Claude (1.1.12): el format no les pot desar (una
        /// pestanya amb el bloc `codex` és de Codex), i l'editor les recorda a la memòria (`Editor.codexRecordats`), com quan el
        /// canvi el fa l'usuari, perquè la pestanya les recuperi si torna a Codex.
        public var codexDeixats: [UUID: CodexPestanya] = [:]

        /// La configuració ja era com Warp.
        public var esIgual: Bool { canvis.isEmpty }
    }

    public enum Sortida: Sendable, Equatable {
        case posada(Resultat)
        case noEsToca(Motiu)
    }

    /// Com se sap que una pestanya de Warp és una de la configuració.
    enum Prova: Sendable, Equatable {
        /// Un Claude viu o un terminal amb la seva marca (a la carpeta de la pestanya, o en una pestanya de Warp amb el seu
        /// títol), el pane o el shell d'`estat.json`. També una coincidència qualsevol d'una pestanya amb el shell viu.
        case segura
        /// La conversa que recorda la pestanya, viva al pane (`LligamWarp.Criteri.conversa`): pot ser un `claude --continue`
        /// fet a mà en una pestanya nova, i no treu cap pestanya d'una finestra tancada.
        case conversa
        /// El títol i la carpeta (`LligamWarp.Criteri.titolICarpeta`).
        case titolICarpeta
        /// Només el títol o només la carpeta.
        case feble
    }

    /// - Parameters:
    ///   - estat: el d'`estat.json`, ja posat al dia amb aquesta lectura (`ActualitzaEstat.amb`).
    ///   - inici: la carpeta d'inici, canònica.
    ///   - codexRecordats: les opcions de Codex que l'editor recorda de les pestanyes que n'han deixat de ser (1.1.12): si una
    ///     torna a Codex, les recupera.
    public static func calcula(_ configuracio: Configuracio, lectura: LecturaWarp, estat: EstatApp, inici: String,
                               codexRecordats: [UUID: CodexPestanya] = [:], nouId: () -> UUID) -> Sortida {
        guard lectura.warpDesaFinestres != false else { return .noEsToca(.senseFinestres) }
        guard lectura.warpObert == true else { return .noEsToca(.warpTancat) }
        // Abans que la foto vella (1.0.8): si l'app no ha pogut demanar a Warp que desés, el motiu és aquest, quadri o no.
        guard lectura.fotoSenseRefrescar != true else { return .noEsToca(.senseRefrescar) }
        // Si la foto no quadra amb el que hi ha viu, el motiu surt del que el refresc sap del desat (1.0.8,
        // `fotoSenseCanvis`): Warp no ha desat res en tota l'espera; Warp ha desat i encara no quadra; o no se sap. En aquests
        // dos últims, si hi ha més terminals vius que panes a la foto, potser s'acaba de tancar una pestanya o una finestra, que
        // Warp manté 1 minut. Només canvia el motiu: no s'accepta cap foto que no quadri.
        let panesALaFoto = Set(lectura.finestres.flatMap(\.pestanyes).flatMap(\.panes).map { net($0.uuid) })
        let tancadaFaPoc = lectura.terminals.count > panesALaFoto.count
        let noQuadra: Motiu = switch lectura.fotoSenseCanvis {
        case true?: .warpNoHaDesat
        case false?: .fotoDesadaNoQuadra(tancadaFaPoc: tancadaFaPoc)
        case nil: .fotoVella(tancadaFaPoc: tancadaFaPoc)
        }
        guard lectura.avisFoto == nil else { return .noEsToca(noQuadra) }

        // Les pestanyes de Warp, en pla, i la pestanya de cada pane.
        struct DeWarp {
            var finestra: Int
            var llegida: PestanyaLlegida
            /// La posició a la finestra de Warp, des d'1.
            var numero: Int
            var principal: PaneLlegit
        }
        var warp: [DeWarp] = []
        var perPane: [String: Int] = [:]
        for (f, finestra) in lectura.finestres.enumerated() {
            for (p, llegida) in finestra.pestanyes.enumerated() {
                guard let principal = Importador.principal(llegida) else { continue }
                for pane in llegida.panes { perPane[net(pane.uuid)] = warp.count }
                warp.append(DeWarp(finestra: f, llegida: llegida, numero: p + 1, principal: principal))
            }
        }
        func deWarp(_ pane: String?) -> Int? { pane.flatMap { perPane[net($0)] } }
        /// El títol propi d'una pestanya de Warp (`tabs.custom_title`: el que l'app hi posa en obrir-la, o un d'escrit a mà),
        /// per comparar. Les pestanyes fetes a mà no en tenen, i llavors el títol és el nom de la carpeta.
        func titolPropi(_ i: Int) -> String? {
            guard let titol = warp[i].llegida.titol?.trimmingCharacters(in: .whitespaces).lowercased(), !titol.isEmpty
            else { return nil }
            return titol
        }

        // La finestra de cada pestanya de la configuració.
        var finestraDe: [UUID: Int] = [:]
        for (f, finestra) in configuracio.finestres.enumerated() {
            for pestanya in finestra.pestanyes { finestraDe[pestanya.id] = f }
        }
        let pestanyes = configuracio.finestres.flatMap(\.pestanyes)
        let perId = Dictionary(pestanyes.map { ($0.id, $0) }, uniquingKeysWith: { primera, _ in primera })
        func lloc(_ id: UUID) -> String? {
            guard let f = finestraDe[id], let pestanya = perId[id] else { return nil }
            return "\(configuracio.finestres[f].nom) › \(pestanya.titol)"
        }

        let sessions = (lectura.finestres.flatMap(\.pestanyes).flatMap(\.panes).compactMap(\.claude) + lectura.sessionsSensePestanya)
            .sorted { ($0.iniciada ?? .distantPast, $0.pid) > ($1.iniciada ?? .distantPast, $1.pid) }
        // Els Codex vius (1.1.7), com les sessions de Claude: el més recent primer.
        let codexs = lectura.totsElsCodex
            .sorted { ($0.iniciada ?? .distantPast, $0.pid) > ($1.iniciada ?? .distantPast, $1.pid) }
        let terminals = lectura.terminals.sorted { $0.pid < $1.pid }
        // El shell que recorda `estat.json` (0.34.0), viu: el mateix pid i la mateixa hora d'inici, com `OnOberta.shellViu`.
        // La pestanya és oberta segur, tant si el seu terminal en diu el pane com si no (un shell sense fills no el diu).
        let perShell = Dictionary(terminals.compactMap { terminal in terminal.shell.map { ($0, terminal) } },
                                  uniquingKeysWith: { primer, _ in primer })
        var shellsVius: [UUID: TerminalViu] = [:]
        for pestanya in pestanyes {
            if let shell = estat.pestanyes[pestanya.id]?.shell, let terminal = perShell[shell] { shellsVius[pestanya.id] = terminal }
        }

        // La salvaguarda: el que és obert segons els processos (un Claude dins de Warp, un terminal que en diu el pane) ha de
        // sortir a la foto, i la foto ha de quadrar amb els terminals vius. Si no, es diu quina pestanya de la configuració hi
        // falta, si se sap (la seva marca, el pane que en recorda `estat.json` o el del seu shell viu).
        var falten: [(pane: String, marca: UUID?)] = sessions.filter(\.dinsDeWarp).compactMap { s in s.paneUUID.map { (net($0), s.marca) } }
            + codexs.filter(\.dinsDeWarp).compactMap { s in s.paneUUID.map { (net($0), s.marca) } }
            + terminals.compactMap { t in t.pane.map { (net($0), t.marca) } }
        falten.removeAll { perPane[$0.pane] != nil }
        if !falten.isEmpty {
            let panes = Set(falten.map(\.pane))
            let deLaConfiguracio = falten.compactMap(\.marca).first { finestraDe[$0] != nil }
                ?? pestanyes.first { estat.pestanyes[$0.id]?.pane.map { panes.contains(net($0)) } == true }?.id
                ?? pestanyes.first { shellsVius[$0.id]?.pane.map { panes.contains(net($0)) } == true }?.id
            return .noEsToca(.fotoIncompleta(lloc: deLaConfiguracio.flatMap(lloc)))
        }
        guard lectura.finestresQuadrenAmbTerminals else { return .noEsToca(noQuadra) }

        // 1. Quina pestanya de la configuració és cada pestanya de Warp. Primer el que és segur.
        var mapa: [UUID: (warp: Int, prova: Prova, vincle: VincleImportat?)] = [:]
        var presa: [Int: UUID] = [:]
        func pren(_ id: UUID, _ i: Int, _ prova: Prova, vincle: VincleImportat? = nil) {
            guard finestraDe[id] != nil, mapa[id] == nil, presa[i] == nil else { return }
            mapa[id] = (i, prova, vincle)
            presa[i] = id
        }
        /// Una marca només val si el procés que la porta és de la pestanya: a la seva carpeta, o en una pestanya de Warp amb el
        /// seu títol. Una línia de llançament tornada a executar des de l'historial (D16 desmentit) porta la marca d'una altra
        /// pestanya a la carpeta on s'executa.
        func marcaVal(_ marca: UUID, carpeta: String?, a i: Int) -> Bool {
            guard let pestanya = perId[marca] else { return false }
            if let carpeta, Rutes.canonica(carpeta) == Rutes.canonica(pestanya.carpeta) { return true }
            return titolPropi(i).map { $0 == LligamWarp.clauTitol(pestanya) } ?? false
        }
        /// Els panes amb una marca que no val, i de quina pestanya és la marca. `ActualitzaEstat.amb` ja n'ha donat el pane a
        /// la pestanya de la marca: aquell lligam tampoc no val.
        var marquesDubtoses: [String: UUID] = [:]
        // a. Un Claude viu amb la marca de la pestanya, dins de Warp (el més recent primer). El seu pane ja el desa
        //    `ActualitzaEstat.amb`, a cada lectura.
        for sessio in sessions where sessio.dinsDeWarp {
            guard let marca = sessio.marca, let pane = sessio.paneUUID, let i = deWarp(pane), perId[marca] != nil else { continue }
            if marcaVal(marca, carpeta: sessio.carpeta, a: i) {
                pren(marca, i, .segura)
            } else {
                marquesDubtoses[net(pane)] = marca
            }
        }
        //    El mateix amb un Codex viu amb la marca (1.1.7), a la carpeta del procés.
        for codex in codexs where codex.dinsDeWarp {
            guard let marca = codex.marca, let pane = codex.paneUUID, let i = deWarp(pane), perId[marca] != nil else { continue }
            if marcaVal(marca, carpeta: codex.carpeta, a: i) {
                pren(marca, i, .segura)
            } else if marquesDubtoses[net(pane)] == nil {
                marquesDubtoses[net(pane)] = marca
            }
        }
        // b. Un terminal amb la marca (la d'un fill del shell).
        for terminal in terminals {
            guard let marca = terminal.marca, let pane = terminal.pane, let i = deWarp(pane), perId[marca] != nil else { continue }
            guard marquesDubtoses[net(pane)] == nil, marcaVal(marca, carpeta: terminal.carpeta, a: i) else {
                marquesDubtoses[net(pane)] = marca
                continue
            }
            pren(marca, i, .segura, vincle: estat.pestanyes[marca]?.pane == pane ? nil : VincleImportat(pane: pane))
        }
        // c. El pane que recorda `estat.json`, si no surt d'una marca que no val.
        for pestanya in pestanyes {
            guard let pane = estat.pestanyes[pestanya.id]?.pane, let i = deWarp(pane), marquesDubtoses[net(pane)] != pestanya.id
            else { continue }
            pren(pestanya.id, i, .segura)
        }
        // d. El shell viu, si el seu terminal en diu el pane.
        for pestanya in pestanyes {
            guard let pane = shellsVius[pestanya.id]?.pane, let i = deWarp(pane) else { continue }
            pren(pestanya.id, i, .segura, vincle: VincleImportat(pane: pane))
        }
        //    Si no en diu el pane (sense fills): el pane de la foto que cap terminal no diu, a la carpeta del shell, si només n'hi
        //    ha un i el shell és l'únic sense pane d'aquella carpeta. Si no, el títol i la carpeta (e), i si tampoc, no es toca res.
        let panesDeTerminals = Set(terminals.compactMap(\.pane).map(net))
        var lliuresPerCarpeta: [String: [(i: Int, pane: String)]] = [:]
        for i in warp.indices where presa[i] == nil {
            for pane in warp[i].llegida.panes where !panesDeTerminals.contains(net(pane.uuid)) {
                lliuresPerCarpeta[pane.carpeta, default: []].append((i, pane.uuid))
            }
        }
        for pestanya in pestanyes where mapa[pestanya.id] == nil {
            guard let terminal = shellsVius[pestanya.id], terminal.pane == nil, let carpeta = terminal.carpeta,
                  terminals.filter({ $0.pane == nil && $0.carpeta == carpeta }).count == 1,
                  let lliures = lliuresPerCarpeta[carpeta], lliures.count == 1 else { continue }
            pren(pestanya.id, lliures[0].i, .segura, vincle: VincleImportat(pane: lliures[0].pane))
        }

        // e. La resta, com «Lliga amb Warp…»: les ja trobades, amb el seu pane, perquè no les torni a buscar ni en doni la
        //    pestanya de Warp a cap altra; i cap pane d'una altra al lligam de les que no s'han trobat. Sense les marques que no
        //    valen: «Lliga» les donaria per lligades.
        var perProposar = estat
        for pestanya in pestanyes {
            if let (i, _, _) = mapa[pestanya.id] {
                var vincle = perProposar.pestanyes[pestanya.id] ?? VincleEstat(origen: .importacio, vista: .distantPast)
                vincle.pane = warp[i].principal.uuid
                perProposar.pestanyes[pestanya.id] = vincle
            } else if deWarp(perProposar.pestanyes[pestanya.id]?.pane) != nil {
                perProposar.pestanyes[pestanya.id]?.pane = nil
            }
        }
        // `ActualitzaEstat.amb` també ha donat la conversa d'aquell Claude a la pestanya de la marca: «Lliga» la hi trobaria.
        var perLligar = lectura
        if !marquesDubtoses.isEmpty {
            for f in perLligar.finestres.indices {
                for p in perLligar.finestres[f].pestanyes.indices {
                    for q in perLligar.finestres[f].pestanyes[p].panes.indices {
                        let pane = perLligar.finestres[f].pestanyes[p].panes[q]
                        guard let marca = marquesDubtoses[net(pane.uuid)] else { continue }
                        perLligar.finestres[f].pestanyes[p].panes[q].claude?.marca = nil
                        perLligar.finestres[f].pestanyes[p].panes[q].codex?.marca = nil
                        if let sessio = pane.claude?.sessionId, perProposar.pestanyes[marca]?.sessio == sessio {
                            perProposar.pestanyes[marca]?.sessio = nil
                        }
                        if let sessio = pane.codex?.sessionId, perProposar.pestanyes[marca]?.sessioCodex == sessio {
                            perProposar.pestanyes[marca]?.sessioCodex = nil
                        }
                    }
                }
            }
        }
        for parella in LligamWarp.proposa(configuracio, lectura: perLligar, estat: perProposar, inici: inici).parelles {
            guard let i = deWarp(parella.pane) else { continue }
            let prova: Prova = switch parella.criteri {
            case .conversa: .conversa
            case .titolICarpeta: .titolICarpeta
            case .titol, .carpeta: .feble
            }
            pren(parella.pestanya.id, i, prova,
                 vincle: VincleImportat(pane: parella.pane, sessio: parella.claude?.sessionId, carpetaSessio: parella.claude?.carpeta,
                                        sessioCodex: parella.codex?.sessionId, carpetaSessioCodex: parella.codex?.carpeta))
        }
        // Amb el shell viu, la pestanya és oberta: la seva coincidència, sigui quina sigui, és segura. Si no n'hi ha cap, la foto
        // no la porta (és antiga) o no s'hi reconeix, i no es toca res: si no, es trauria una pestanya oberta, o se'n faria una
        // còpia.
        for pestanya in pestanyes where shellsVius[pestanya.id] != nil {
            guard mapa[pestanya.id] != nil else { return .noEsToca(.fotoIncompleta(lloc: lloc(pestanya.id))) }
            mapa[pestanya.id]?.prova = .segura
        }

        // 2. Quina finestra de Warp és cada finestra de la configuració: la que en té més pestanyes, comptant el que és segur,
        //    la conversa i el títol amb la carpeta si la pestanya de Warp té títol propi (el que l'app hi posa en obrir-la; les
        //    fetes a mà no en tenen, i llavors el títol és el nom de la carpeta). Sense cap prova segura, n'hi ha d'haver més de
        //    la meitat de les seves: una pestanya que hi coincideix per casualitat no ha de canviar una finestra tancada. Cada
        //    finestra, com a molt una; amb un empat, primer la que en té més de segures, i després l'ordre de la configuració i
        //    el de Warp.
        var compte: [Int: [Int: (fortes: Int, segures: Int)]] = [:]
        for (id, m) in mapa {
            let forta = switch m.prova {
            case .segura, .conversa: true
            case .titolICarpeta: titolPropi(m.warp) != nil
            case .feble: false
            }
            guard forta else { continue }
            let f = finestraDe[id]!, w = warp[m.warp].finestra
            var c = compte[f, default: [:]][w, default: (0, 0)]
            c.fortes += 1
            if m.prova == .segura { c.segures += 1 }
            compte[f, default: [:]][w] = c
        }
        var candidates: [(f: Int, w: Int, n: Int, segures: Int)] = []
        for (f, perFinestra) in compte {
            for (w, c) in perFinestra where c.segures > 0 || 2 * c.fortes > configuracio.finestres[f].pestanyes.count {
                candidates.append((f, w, c.fortes, c.segures))
            }
        }
        candidates.sort { ($0.n, $0.segures, -$0.f, -$0.w) > ($1.n, $1.segures, -$1.f, -$1.w) }
        var warpDe: [Int: Int] = [:]
        var configuracioDe: [Int: Int] = [:]
        for c in candidates where warpDe[c.f] == nil && configuracioDe[c.w] == nil {
            warpDe[c.f] = c.w
            configuracioDe[c.w] = c.f
        }

        // 3. La conversa i el títol amb la carpeta no treuen una pestanya d'una finestra tancada; el títol sol o la carpeta
        //    sola, només valen dins de la seva finestra. Si no, la pestanya de Warp és nova, i la de la configuració, on era.
        for (id, m) in mapa {
            let f = finestraDe[id]!, w = warp[m.warp].finestra
            let val = switch m.prova {
            case .segura: true
            case .conversa, .titolICarpeta: configuracioDe[w] == f || warpDe[f] != nil
            case .feble: configuracioDe[w] == f
            }
            if !val {
                mapa[id] = nil
                presa[m.warp] = nil
            }
        }

        // 4. Les finestres.
        let plantilla = configuracio.plantilla.normalitzada().perAPestanyaNova()
        var vincles: [UUID: VincleImportat] = [:]
        var codexDeixats: [UUID: CodexPestanya] = [:]
        var origens: [UUID: OrigenClaude] = [:]
        var notes: [NotaImportacio] = []
        for (id, m) in mapa { if let vincle = m.vincle { vincles[id] = vincle } }
        // Les pestanyes de la configuració que van a una altra finestra: la de la seva finestra de Warp, o una de nova.
        let sortides = Set(mapa.compactMap { id, m in configuracioDe[warp[m.warp].finestra] == finestraDe[id] ? nil : id })

        /// Les pestanyes d'una finestra de Warp: la de la configuració, si n'és una, o una de nova; i les notes de les noves.
        /// Amb `agents`, les de la configuració que passen a l'agent que hi corre (1.1.10).
        func pestanyesDeWarp(_ w: Int) -> (pestanyes: [Pestanya], noves: Set<UUID>, agents: Int,
                                           notes: [(Int, (Lloc) -> NotaImportacio)]) {
            var resultat: [Pestanya] = []
            var noves = Set<UUID>()
            var agents = 0
            var pendents: [(Int, (Lloc) -> NotaImportacio)] = []
            for i in warp.indices where warp[i].finestra == w {
                if let id = presa[i], let pestanya = perId[id] {
                    let principal = warp[i].principal
                    if let canviada = ambAgentViu(pestanya, principal, codexRecordat: codexRecordats[id]) {
                        if canviada.codex == nil, let codex = pestanya.codex { codexDeixats[id] = codex }
                        // El lligam porta la conversa de l'agent nou, perquè l'inspector i «Obre» la reprenguin; la de l'altre
                        // es queda a `estat.json` (`ActualitzaEstat.lliga`), per si la pestanya hi torna.
                        let aCodex = canviada.agent == .codex
                        vincles[id] = VincleImportat(
                            pane: principal.uuid,
                            sessio: aCodex ? nil : principal.claude?.sessionId,
                            carpetaSessio: aCodex ? nil : principal.claude?.carpeta,
                            carpetaWarp: vincles[id]?.carpetaWarp,
                            sessioCodex: aCodex ? principal.codex?.sessionId : nil,
                            carpetaSessioCodex: aCodex ? principal.codex?.carpeta : nil)
                        pendents.append((resultat.count, { .passaDAgent($0, aCodex: aCodex) }))
                        agents += 1
                        resultat.append(canviada)
                    } else {
                        resultat.append(pestanya)
                    }
                } else if let importada = Importador.pestanya(warp[i].llegida, numero: warp[i].numero, inici: inici,
                                                             perPestanya: plantilla, nouId: nouId) {
                    pendents += importada.notes.map { (resultat.count, $0) }
                    noves.insert(importada.pestanya.id)
                    origens[importada.pestanya.id] = importada.origen
                    vincles[importada.pestanya.id] = importada.vincle
                    resultat.append(importada.pestanya)
                }
            }
            return (resultat, noves, agents, pendents)
        }
        func anota(_ pendents: [(Int, (Lloc) -> NotaImportacio)], _ finestra: Finestra) {
            for (p, nota) in pendents {
                let pestanya = finestra.pestanyes[p]
                notes.append(nota(Lloc(pestanya: pestanya.id, text: "\(finestra.nom) › \(pestanya.titol)")))
            }
        }

        var finestres: [Finestra] = []
        var canvis: [Canvi] = []
        for (f, finestra) in configuracio.finestres.enumerated() {
            var nova = finestra
            var canvi = Canvi(finestra: finestra.id, nom: finestra.nom)
            if let w = warpDe[f] {
                let (ara, noves, agents, pendents) = pestanyesDeWarp(w)
                nova.pestanyes = ara
                anota(pendents, nova)
                let idsAra = Set(ara.map(\.id))
                canvi.noves = noves.count
                canvi.agents = agents
                canvi.arribades = ara.filter { !noves.contains($0.id) && finestraDe[$0.id] != f }.count
                canvi.sortides = finestra.pestanyes.filter { sortides.contains($0.id) }.count
                canvi.tancades = finestra.pestanyes.filter { !idsAra.contains($0.id) && !sortides.contains($0.id) }.count
                let quedenAbans = finestra.pestanyes.map(\.id).filter(idsAra.contains)
                let quedenAra = ara.map(\.id).filter { finestraDe[$0] == f }
                canvi.reordenada = quedenAbans != quedenAra
            } else {
                nova.pestanyes = finestra.pestanyes.filter { !sortides.contains($0.id) }
                canvi.sortides = finestra.pestanyes.count - nova.pestanyes.count
            }
            finestres.append(nova)
            if canvi.noves + canvi.tancades + canvi.arribades + canvi.sortides + canvi.agents > 0 || canvi.reordenada {
                canvis.append(canvi)
            }
        }

        // 5. Les finestres de Warp que no són de cap de la configuració, al final, com a la importació. No la que només té
        //    pestanyes a la carpeta d'inici i sense cap agent, com la que Warp obre en arrencar. Un Codex a `~` (1.1.7) compta
        //    com un Claude: la finestra no és buida.
        let claudeArrencant = Set(terminals.filter { $0.claude || $0.codex }.compactMap(\.pane).map(net))
        var nomsUsats = Set(configuracio.finestres.map { Validacio.clauDeNom($0.nom) })
        for w in lectura.finestres.indices where configuracioDe[w] == nil {
            let seves = warp.indices.filter { warp[$0].finestra == w }
            let buida = seves.allSatisfy { i in
                presa[i] == nil && warp[i].principal.carpeta == inici
                    && warp[i].llegida.panes.allSatisfy { $0.claude == nil && $0.codex == nil && !claudeArrencant.contains(net($0.uuid)) }
            }
            guard !buida else { continue }
            let (ara, noves, agents, pendents) = pestanyesDeWarp(w)
            guard !ara.isEmpty else { continue }
            let base = Importador.nomDeFinestra(ara.map { Rutes.canonica($0.carpeta) }, inici: inici)
                ?? t("Finestra \(String(finestres.count + 1))")
            let finestra = Finestra(id: nouId(), nom: Importador.unic(base, usats: &nomsUsats), pestanyes: ara)
            anota(pendents, finestra)
            finestres.append(finestra)
            canvis.append(Canvi(finestra: finestra.id, nom: finestra.nom, nova: true, noves: noves.count,
                                arribades: ara.count - noves.count, agents: agents))
        }

        var posada = configuracio
        posada.finestres = finestres
        let ids = Set(finestres.flatMap(\.pestanyes).map(\.id))
        return .posada(Resultat(configuracio: posada, vincles: vincles.filter { ids.contains($0.key) }, canvis: canvis,
                                origens: origens, notes: notes,
                                codexDeixats: codexDeixats.filter { ids.contains($0.key) }))
    }

    /// Una pestanya que ja és de la configuració, amb l'agent que corre al pane principal de la seva pestanya de Warp
    /// (`Importador.principal`: amb un pane de Claude i un de Codex, mana el primer, D23, b), si és l'altre (D23, a, revisada
    /// per l'autor el 14/12/2026, 1.1.10: «la pestanya de JDE CLI es de codex i a warp launch posa Claude després
    /// d'actualitzar»). `nil` si no canvia: cap agent viu al pane principal, el mateix agent, o una pestanya «Només terminal»
    /// (no canvia mai sola; pregunta oberta a l'autor, docs/especificacio.md, D23, a). Al mateix pane, Claude mana sobre Codex,
    /// com a la importació.
    /// - **De Claude a Codex:** el bloc de Claude es queda amb les seves opcions, desactivat, per si la pestanya hi torna; Codex
    ///   continua la conversa (decisió 1), o pren les opcions de Codex que l'editor en recordava (`codexRecordat`, 1.1.12).
    /// - **De Codex a Claude:** Claude s'activa amb les opcions que tenia, mai amb les de la plantilla (1.1.12): un bloc igual
    ///   que `ClaudePestanya.nomesTerminal` pot ser el de les opcions de sèrie desactivades en passar a Codex, i la plantilla hi
    ///   posaria, per exemple, «Salta els permisos» sense que ningú ho hagi triat. Sense el bloc al fitxer (escrit a mà), les de
    ///   sèrie, les segures. Les opcions de Codex se'n van (el format no les pot desar): `calcula` les torna a `codexDeixats`.
    static func ambAgentViu(_ pestanya: Pestanya, _ principal: PaneLlegit, codexRecordat: CodexPestanya? = nil) -> Pestanya? {
        guard let actual = pestanya.agent else { return nil }
        let viu: Pestanya.Agent? = principal.claude != nil ? .claude : principal.codex != nil ? .codex : nil
        guard let viu, viu != actual else { return nil }
        var canviada = pestanya
        switch viu {
        case .codex:
            canviada.claude.activat = false
            canviada.codex = codexRecordat ?? CodexPestanya(continua: true)
        case .claude:
            canviada.claude.activat = true
            canviada.codex = nil
        }
        return canviada
    }

    /// Un pane, en minúscula i sense guions, com el compara `LecturaWarp.finestresQuadrenAmbTerminals`.
    private static func net(_ pane: String) -> String { pane.lowercased().replacingOccurrences(of: "-", with: "") }
}

// MARK: - Els textos

extension PosadaAlDiaWarp.Motiu: CustomStringConvertible {
    public var description: String {
        switch self {
        case .senseFinestres: Idioma.frases(LecturaWarp.senseFinestres, t("La configuració no s'ha canviat."))
        case .warpTancat: t("Warp és tancat: la configuració no s'ha canviat.")
        case .senseRefrescar:
            t("Ara no s'ha pogut demanar a Warp que desi les finestres: la configuració no s'ha canviat. Torna-ho a provar d'aquí a uns segons.")
        // Ni «canvia de pestanya» (pel panell de pestanyes verticals, Warp no desa) ni «fes clic» (amb Warp ja al davant, un
        // clic a la finestra que té el focus tampoc): passar-hi des d'una altra app o canviar-hi de finestra, sí.
        case .warpNoHaDesat:
            Idioma.frases(t("Warp no ha desat les finestres: la configuració no s'ha canviat."),
                          t("Warp només les desa quan hi fas alguna cosa: torna-ho a provar i, mentre l'app llegeix, passa a Warp o canvia-hi de finestra."))
        // Warp sí que ha desat (1.0.8): la primera frase no diu «Warp no ha desat», com tampoc l'avís del menú
        // (`LecturaWarp.avisFinestresAntigues`). És la de `fotoIncompleta(nil)`: la foto no quadra amb el que hi ha obert.
        case let .fotoDesadaNoQuadra(tancadaFaPoc):
            Idioma.frases(t("La foto de Warp no quadra amb el que hi ha obert: la configuració no s'ha canviat."),
                          tancadaFaPoc ? Self.esperaUnMinut : "")
        // Des de la 1.0.8 només surt quan no se sap si Warp ha desat (l'espera s'ha tallat, o la lectura no ve d'un refresc).
        case let .fotoVella(tancadaFaPoc):
            Idioma.frases(t("Warp no ha desat les finestres a temps: la configuració no s'ha canviat."),
                          tancadaFaPoc ? Self.esperaUnMinut : "")
        case let .fotoIncompleta(lloc?):
            t("La foto de Warp no inclou «\(lloc)», que és oberta: la configuració no s'ha canviat.")
        case .fotoIncompleta(nil): t("La foto de Warp no quadra amb el que hi ha obert: la configuració no s'ha canviat.")
        }
    }

    /// La segona frase quan sobren terminals (`tancadaFaPoc`), igual a `fotoDesadaNoQuadra` i a `fotoVella`.
    private static var esperaUnMinut: String {
        t("Si acabes de tancar alguna pestanya o finestra a Warp, espera 1 minut i torna-ho a provar: Warp la manté aquest temps per si la vols recuperar.")
    }
}

extension PosadaAlDiaWarp.Motiu {
    /// El motiu per al registre de l'app (`posada-al-dia`, 1.0.8): un codi fix en ASCII, que no es tradueix i no porta cap nom
    /// (tampoc el de la pestanya que falta a la foto).
    public var codi: String {
        switch self {
        case .senseFinestres: "sense-finestres"
        case .warpTancat: "warp-tancat"
        case .senseRefrescar: "sense-refrescar"
        case .warpNoHaDesat: "warp-no-ha-desat"
        case .fotoDesadaNoQuadra(tancadaFaPoc: true): "foto-desada-no-quadra-tancada-fa-poc"
        case .fotoDesadaNoQuadra(tancadaFaPoc: false): "foto-desada-no-quadra"
        case .fotoVella(tancadaFaPoc: true): "foto-vella-tancada-fa-poc"
        case .fotoVella(tancadaFaPoc: false): "foto-vella"
        case .fotoIncompleta: "foto-incompleta"
        }
    }
}

extension PosadaAlDiaWarp.Resultat {
    /// La línia que diu què ha canviat (decisió 3), per al bàner de l'editor: «Configuració posada al dia amb Warp:
    /// «Principal» (3 pestanyes noves i 1 pestanya tancada); 1 finestra nova, «GitHub-Personal 2».» Si l'ordre ha canviat, al
    /// final, a part («…; ordre canviat»): dins de l'enumeració semblaria que només parla de l'element d'abans. Si no ha canviat
    /// res, també ho diu: l'ordre s'ha demanat, i sense res no se sabria si ha mirat la configuració.
    public var descripcio: String {
        guard !canvis.isEmpty else { return t("La configuració ja és igual que Warp.") }
        var parts: [String] = []
        for canvi in canvis where !canvi.nova {
            var detall: [String] = []
            if canvi.noves > 0 { detall.append(t("\(canvi.noves) pestanyes noves")) }
            if canvi.tancades > 0 { detall.append(t("\(canvi.tancades) pestanyes tancades")) }
            if canvi.arribades > 0 { detall.append(t("\(canvi.arribades) pestanyes vingudes d'una altra finestra")) }
            if canvi.sortides > 0 { detall.append(t("\(canvi.sortides) pestanyes passades a una altra finestra")) }
            if canvi.agents > 0 { detall.append(t("\(canvi.agents) pestanyes passades a un altre agent")) }
            var text = detall.isEmpty ? nil : Idioma.llista(detall)
            if canvi.reordenada { text = text.map { t("\($0); \(t("ordre canviat"))") } ?? t("ordre canviat") }
            let nom = t("«\(canvi.nom)»")
            parts.append(t("\(nom) (\(text ?? ""))"))
        }
        let noves = canvis.filter(\.nova)
        if !noves.isEmpty {
            parts.append(t("\(noves.count) finestres noves, \(Idioma.llista(noves.map { t("«\($0.nom)»") }))"))
        }
        let llista = parts.dropFirst().reduce(parts[0]) { t("\($0); \($1)") }
        return t("Configuració posada al dia amb Warp: \(llista).")
    }

    /// La línia curta del menú de la icona, que obre l'editor (el detall és al bàner): un ítem de menú no es parteix, i amb
    /// moltes finestres `descripcio` seria més ampla que la pantalla.
    public var resum: String {
        canvis.isEmpty ? t("La configuració ja és igual que Warp.") : t("Configuració posada al dia amb Warp: \(canvis.count) finestres canviades.")
    }
}

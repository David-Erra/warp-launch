import Foundation
import Observation
import WarpLaunchCore

/// D19: la restauració de sessió de Warp sempre queda desactivada, perquè Warp no restauri finestres sense Claude en
/// arrencar. Només quan en David ho demana («Actualitza l'estat de Warp», importar i lligar), i amb Warp obert, l'app l'activa uns
/// segons perquè Warp desi les finestres a la seva base («la foto»), i la torna a desactivar. Amb Warp tancat, la llegeixen
/// tal com és.
///
/// **Ja no cada 5 minuts (0.27.3, en David, 06/11/2026):** en un reinici de prova, Warp va restaurar la foto (les
/// pestanyes, sense Claude), perquè la restauració era activada quan Warp va arrencar. Com menys estona és activada, menys risc.
///
/// Obrir finestres no en depèn: es fa pels processos (`Obertura`).
///
/// **Només amb el consentiment de l'usuari (D-P4, 0.29.0):** l'únic que el crea és `ConsentimentRestauracio`, quan s'ha
/// acceptat. **«Deixa de fer servir Warp Launch» (0.31.0) el retira** (`retira`): torna l'ajust com era i, a partir d'aquí,
/// no el toca mai més, tampoc en sortir de l'app.
///
/// **Si `settings.toml` acaba de canviar (0.31.3):** Warp el podria estar escrivint, i l'ajust no hi escriu res
/// (`AjustRestauracio.Escriptura.mesTard`). No és cap error: la vigilància de cada minut ho torna a provar, sense cap avís, i
/// al final d'un refresc es torna a provar cada segon uns quants cops (`segonsTornaAProvar`), perquè l'ajust quedi activat
/// tan poca estona com es pugui. Si fa més de 5 minuts seguits que no es pot desactivar per això, el menú ho diu
/// (`avisNoParaDeCanviar`, decisió 3 d'en David, 08/11/2026).
///
/// **Sense `settings.toml`, i amb Warp tancat o encara arrencant (ronda 5):** l'ajust no el crea
/// (`AjustRestauracio.Escriptura.quanSObriWarp`), perquè Warp no se salti la migració d'arrencada. Tampoc no és cap error:
/// no hi ha cap avís, el menú ho diu (`nota`), i la vigilància de cada minut el crea quan Warp és obert amb algun terminal
/// (`Lector.warpHaAcabatDArrencar`).
///
/// **El refresc sap si Warp ha desat (1.0.8).** Warp només desa quan hi passa alguna cosa (passar-hi des d'una altra app,
/// canviar-hi de finestra, prémer sola una tecla modificadora), no quan canvia l'ajust (docs/fets-verificats.md, 07/12/2026):
/// si l'usuari es queda a l'editor, la foto no canvia en tota l'espera. El cicle ho anota (`LecturaWarp.fotoSenseCanvis`)
/// comparant amb la foto d'abans totes les lectures de l'espera, també les que no quadren amb els terminals, i la final; i
/// recorda quan va ser l'últim refresc amb canvi que ha acabat sense quadrar (`segonsDesatRecent`), perquè una ordre
/// repetida de seguida no digui que Warp no desa quan ja ho havia fet. Un refresc que acaba quadrant esborra aquesta memòria:
/// el que no quadri després (una pestanya oberta de nou) ja és un altre cas. L'avís de la foto (`avisant`) i el bàner
/// d'«Actualitza l'estat de Warp» (`PosadaAlDiaWarp.Motiu.warpNoHaDesat` i `fotoDesadaNoQuadra`) en depenen. No canvia quan
/// s'activa ni es desactiva l'ajust, ni quant s'espera.
///
/// **El gest, només quan pot servir (`demanaGest`).** Warp triga fins a 2 s a notar l'ajust (docs/fets-verificats.md,
/// 07/12/2026, «Un temps mort en començar»), i un gest fet abans no desa res: el bàner de progrés i els fulls d'importar i
/// de lligar només demanen el clic quan l'espera ja porta `voltesAbansDelGest` voltes, i deixen de demanar-lo quan s'acaba.
@MainActor
@Observable
public final class RefrescWarp {
    public struct Entorn: Sendable {
        /// El valor de l'ajust, o `nil` si `settings.toml` acaba de canviar (`AjustRestauracio.valor`).
        public var ajust: @Sendable () throws -> Bool?
        /// Amb `.mesTard`, no s'hi ha escrit res, i no és cap error (`AjustRestauracio.posa`).
        public var posa: @Sendable (Bool) throws -> AjustRestauracio.Escriptura
        public var warpObert: @Sendable () -> Bool
        /// La base de Warp, sigui quin sigui l'ajust (`Lector.llegeixDeLApp(base: .sempre)`). Sense la base (cap Warp, o un Warp
        /// que encara no hi ha desat res, `LecturaWarp.warpSenseBase`), els processos, sense finestres (`warpDesaFinestres` a
        /// `false`).
        public var llegeixBase: @Sendable () throws -> LecturaWarp
        public var espera: @Sendable (Duration) async throws -> Void
        /// Els segons que el Mac porta despert, per saber quanta estona fa que l'ajust no es pot desactivar
        /// (`segonsAvisMesTard`). No l'hora del rellotge: amb el Mac adormit, o si l'hora canvia (decisió 2 d'en David,
        /// 08/11/2026), els 5 minuts no serien de debò. Les proves en donen uns de fixos i els mouen, sense esperar; l'app, els
        /// de sèrie.
        public var segonsDespert: @Sendable () -> TimeInterval

        public init(ajust: @escaping @Sendable () throws -> Bool?,
                    posa: @escaping @Sendable (Bool) throws -> AjustRestauracio.Escriptura,
                    warpObert: @escaping @Sendable () -> Bool, llegeixBase: @escaping @Sendable () throws -> LecturaWarp,
                    espera: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
                    segonsDespert: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
            self.ajust = ajust
            self.posa = posa
            self.warpObert = warpObert
            self.llegeixBase = llegeixBase
            self.espera = espera
            self.segonsDespert = segonsDespert
        }
    }

    public typealias Resultat = Result<LecturaWarp, EstatWarp.ErrorLectura>

    /// Com a màxim, les voltes que l'ajust queda activat: cada volta és 1 s d'espera i una lectura de la base. No són 30 s
    /// justos: amb les lectures (i la d'abans i la de després), al Mac de l'autor el refresc sencer en dura 32 o 33.
    public static let segonsMaxim = 30
    /// Si no hi ha cap canvi, l'estona mínima: a la prova, Warp va desar en menys de 5 s.
    public static let segonsMinim = 5
    /// Al final d'un refresc, si `settings.toml` acabava de canviar: quants cops es torna a provar de desactivar l'ajust,
    /// d'un en un segon. Els 2 s d'`AjustRestauracio.segonsRecent`, i un de marge.
    public static let segonsTornaAProvar = 3
    /// Si fa més d'aquesta estona seguida que l'ajust no es pot desactivar perquè `settings.toml` no para de canviar
    /// (`Pendent.acabaDeCanviar`), el menú ho diu (`avisNoParaDeCanviar`, decisió 3 d'en David, 08/11/2026). Abans, res: es
    /// torna a provar sol. Com que la vigilància és de cada minut, l'avís surt entre els 5 i els 6 minuts.
    public static let segonsAvisMesTard: TimeInterval = 5 * 60
    /// Si la foto ha canviat en un refresc de fa menys d'aquesta estona (comptada amb el Mac despert) que ha acabat sense
    /// quadrar amb els terminals, Warp «ha desat fa poc» (1.0.8, `LecturaWarp.fotoSenseCanvis`): un refresc repetit de seguida
    /// que no veu cap canvi no vol dir que Warp no desi, sinó que ja ho havia fet. Warp manté 60 s el shell d'una pestanya
    /// tancada (docs/fets-verificats.md, «Processos»), més el marge d'un refresc. Després d'un refresc que acaba quadrant no
    /// val (`fotoCanviadaA`): no hi quedava cap pestanya tancada per esperar.
    public static let segonsDesatRecent: TimeInterval = 90
    /// Quantes voltes de l'espera (1 s cada una) han de passar abans de demanar el gest que fa desar Warp (`demanaGest`):
    /// Warp triga fins a 2 s a notar l'ajust (docs/fets-verificats.md, 07/12/2026, «Un temps mort en començar»), i un clic fet
    /// abans el fa passar al davant sense desar res. No canvia quan s'activa l'ajust ni quant s'espera.
    public static let voltesAbansDelGest = 2

    /// «Restaura Warp i surt…» no ha pogut posar l'ajust: `settings.toml` acabava de canviar, i no s'hi ha escrit res.
    public struct MesTard: Error, Equatable, CustomStringConvertible {
        public var description: String { t("«settings.toml» de Warp acaba de canviar (torna-ho a provar d'aquí a uns segons)") }
    }

    /// «Restaura Warp i surt…» no ha pogut posar l'ajust: Warp no té `settings.toml`, i Warp Launch només el crea amb Warp
    /// obert i amb algun terminal (ronda 5).
    public struct QuanSObriWarp: Error, Equatable, CustomStringConvertible {
        public var description: String {
            t("""
                Warp no té «settings.toml», i Warp Launch només el crea amb Warp obert i amb alguna pestanya, perquè Warp hi \
                pugui passar abans els seus ajustos antics (obre Warp i torna-ho a provar)
                """)
        }
    }

    /// Per què l'última vegada no s'ha pogut desactivar l'ajust, sense que sigui cap error.
    public enum Pendent: Equatable, Sendable {
        /// `settings.toml` acabava de canviar (`AjustRestauracio.Escriptura.mesTard`, o la vigilància no n'ha pogut saber el
        /// valor): l'ajust pot haver quedat activat. Al final d'un refresc es torna a provar cada segon; si no, amb la
        /// vigilància de cada minut. Si en fa més de 5 minuts seguits, l'avís (`avisNoParaDeCanviar`).
        case acabaDeCanviar
        /// No hi ha `settings.toml`, i Warp és tancat o encara arrenca (`.quanSObriWarp`): l'ajust és activat (el de sèrie
        /// de Warp), i la vigilància de cada minut crearà el fitxer quan Warp sigui obert amb algun terminal. El menú ho diu
        /// (`nota`).
        case quanSObriWarp
        /// No hi ha la carpeta de Warp (`AjustRestauracio.Refusat.warpMaiObert`): Warp no s'ha obert mai en aquest usuari, i no
        /// té cap finestra per restaurar. L'ajust no la crea, i la vigilància de cada minut ho torna a provar. El menú ho diu
        /// com a nota, sense el triangle d'avís (`notaWarpMaiObert`, decisió 5 d'en David, 08/11/2026).
        case warpMaiObert
    }

    /// Per què l'app no pot fer la seva feina amb l'ajust: el menú de la icona ho diu.
    public private(set) var avis: String?
    /// L'última vegada que s'havia de desactivar l'ajust o de saber-ne el valor, no s'ha pogut, i no és cap error: per què
    /// (`Pendent`). Passats 5 minuts seguits sense poder, hi ha també l'`avis` (`avisNoParaDeCanviar`). La vigilància de cada minut ho torna a provar. S'observa: el menú en treu la `nota`.
    public private(set) var pendent: Pendent?
    public var desactivacioPendent: Bool { pendent != nil }
    /// Si ara és el moment de demanar a l'usuari el gest que fa desar Warp («Fes clic a una finestra de Warp.»): l'ajust és
    /// activat, Warp ja l'ha pogut notar (`voltesAbansDelGest` voltes de l'espera, uns 2 s) i el refresc encara espera el desat.
    /// Fals abans (un clic massa ràpid no desa res), en sortir de l'espera, abans de tornar a desactivar l'ajust, i sempre que
    /// el refresc no espera: sense poder activar l'ajust, amb Warp tancat o sense la base, aturat o retirat. S'observa: el
    /// bàner de progrés i els fulls d'importar i de lligar en treuen la línia del gest (`EstatWarp.demanaGest`).
    public private(set) var demanaGest = false
    /// Si Warp, en arrencar ara, faria servir la restauració de sèrie, activada, perquè l'app encara no l'hi ha pogut
    /// desactivar: sense `settings.toml`, i amb Warp tancat o encara arrencant (ronda 5, `Pendent.quanSObriWarp`). Llavors
    /// pot restaurar les finestres d'abans, sense Claude, i no n'obre cap de buida: els fulls d'obrir ho diuen (`Obertura`).
    public var warpRestauraEnArrencar: Bool { pendent == .quanSObriWarp }
    /// Què diu el menú de la icona quan no és cap error, però l'ajust encara no s'ha pogut desactivar: sense `settings.toml`
    /// (ronda 5), `notaSenseFitxer`; sense la carpeta de Warp, `notaWarpMaiObert`. Si `settings.toml` acabava de canviar, res:
    /// es torna a provar d'aquí a pocs segons.
    public var nota: String? {
        switch pendent {
        case .quanSObriWarp?: Self.notaSenseFitxer
        case .warpMaiObert?: Self.notaWarpMaiObert
        case .acabaDeCanviar?, nil: nil
        }
    }
    /// Sense `settings.toml` i amb Warp tancat o encara arrencant (ronda 5). No diu que Warp restaurarà res: Warp pot ser
    /// tancat, i potser no té cap finestra desada. «Quan Warp sigui obert»: també és cert si ja ho és i encara no té cap
    /// pestanya, o encara arrenca. «En menys d'un minut»: la vigilància de cada minut.
    public static var notaSenseFitxer: String {
        t("""
            Warp encara no té fitxer d'ajustos. Quan Warp sigui obert amb alguna pestanya, Warp Launch hi desactivarà la \
            restauració de sessió en menys d'un minut.
            """)
    }
    /// Sense la carpeta de Warp (0.31.2), l'app no la crea (`AjustRestauracio`). No és que Warp hagi de restaurar res: no ha
    /// obert mai cap finestra. Per això és una nota, i no un avís (decisió 5 d'en David, 08/11/2026). Quan Warp creï la
    /// carpeta, la vigilància de cada minut hi crearà el fitxer, amb Warp obert i amb alguna pestanya (ronda 5,
    /// `notaSenseFitxer`). No diu «quan l'obris»: no s'ha vist si Warp la crea en obrir-se per primer cop.
    public static var notaWarpMaiObert: String {
        t("""
            Warp encara no s'ha obert mai en aquest usuari: no té la seva carpeta d'ajustos, ni cap finestra per restaurar. \
            Quan Warp la creï i sigui obert amb alguna pestanya, Warp Launch en desactivarà la restauració de sessió en menys \
            d'un minut.
            """)
    }
    /// Si fa més de 5 minuts seguits que l'ajust no es pot desactivar perquè `settings.toml` no para de canviar (decisió 3).
    /// No diu qui l'escriu (pot ser Warp o un altre programa), ni que Warp restaurarà res: potser l'ajust ja era desactivat,
    /// i l'app no ho pot saber mentre el fitxer canvia. Desapareix quan es pot desactivar.
    public static var avisNoParaDeCanviar: String {
        t("""
            El fitxer d'ajustos de Warp no para de canviar, i Warp Launch no hi pot desactivar la restauració de sessió. Ho \
            continua provant cada minut.
            """)
    }
    @ObservationIgnored private let entorn: Entorn
    /// S'observa: «Actualitza l'estat de Warp» es desactiva mentre dura (`refrescant`, `EstatWarp.llegint`).
    private var enCurs: Task<Resultat, Never>?
    /// Des de quan l'ajust no es pot desactivar perquè `settings.toml` no para de canviar: des que `pendent` ha passat a
    /// `.acabaDeCanviar`, sense haver estat res més entremig. Només val mentre `pendent` és `.acabaDeCanviar`.
    @ObservationIgnored private var mesTardDes: TimeInterval?
    /// Quan ha acabat l'últim refresc en què la foto de Warp ha canviat (Warp ha desat) i que no ha acabat quadrant amb els
    /// terminals, en segons amb el Mac despert (`Entorn.segonsDespert`, no l'hora del rellotge). Només a la memòria. `nil`:
    /// en cap, des que l'app és oberta o des de l'últim refresc que ha acabat quadrant. Un refresc que quadra l'esborra: si
    /// després s'obre una pestanya i l'ordre es repeteix sense tocar Warp, la foto no canvia perquè Warp no ha desat, no
    /// perquè ja ho hagués fet, i dir «espera 1 minut» seria el defecte del 07/12/2026.
    @ObservationIgnored private var fotoCanviadaA: TimeInterval?
    /// L'app està sortint: cap cicle pot tornar a activar l'ajust (`atura`).
    @ObservationIgnored private var aturat = false
    /// «Deixa de fer servir Warp Launch» (`retira`): ni la vigilància de cada minut, ni cap cicle, ni sortir de l'app no
    /// toquen l'ajust. Només `desfesRetirada` el torna a fals.
    @ObservationIgnored private var retirat = false

    /// Hi ha un refresc en curs (l'ajust de Warp pot ser activat).
    public var refrescant: Bool { enCurs != nil }

    public init(entorn: Entorn) {
        self.entorn = entorn
    }

    /// Una lectura de les finestres: amb Warp obert, activa l'ajust i espera que Warp desi; amb Warp tancat, llegeix el que hi
    /// ha. Si ja s'està fent, n'espera el resultat.
    public func refresca() async -> Resultat {
        if let enCurs { return await enCurs.value }
        let tasca = Task { await cicle() }
        enCurs = tasca
        let resultat = await tasca.value
        enCurs = nil
        return resultat
    }

    /// Cada minut i en arrencar: l'ajust ha de ser desactivat si no hi ha cap refresc. Pot ser activat si l'app es va penjar
    /// a mig refresc, si el núvol de Warp hi ha tornat a posar un valor antic o si s'ha activat a mà.
    public func vigila() {
        guard enCurs == nil, !retirat else { return }
        do {
            switch try entorn.ajust() {
            case .some(true):
                Registre.refresc.notice("l'ajust era activat fora d'un refresc: es desactiva")
                desactiva()
            case .some(false):
                pendent = nil
                avis = nil
            case .none:
                // No és cap error: d'aquí a un minut es torna a mirar, sense escriure res ni cap avís. Però sense saber-ne el
                // valor tampoc no es pot desactivar, i pot ser activat: compta per als 5 minuts seguits.
                Registre.refresc.notice("settings.toml acaba de canviar: es torna a mirar d'aquí a un minut")
                noEsPotPerqueAcabaDeCanviar()
            }
        } catch {
            avis = t("No es pot mirar la restauració de sessió de Warp: \(String(describing: error))")
            Registre.refresc.error("\(String(describing: error), privacy: .public)")
        }
    }

    /// Abans de sortir de l'app o d'engegar Warp: desactiva l'ajust ara mateix, sense esperar res. Sincrònic: l'app pot sortir
    /// tot seguit. Si `settings.toml` acabava de canviar, l'ajust pot haver quedat activat: després, `acabaDeDesactivar`.
    public func tanca() {
        enCurs?.cancel()
        // El refresc tallat ja no espera cap desat: el gest tampoc no es demana (`demanaGest`), sense esperar que el cicle surti.
        if demanaGest { demanaGest = false }
        desactiva()
    }

    /// Abans d'engegar Warp: `tanca` i, si `settings.toml` acabava de canviar, uns segons més (`acabaDeDesactivar`). Amb
    /// l'ajust activat, Warp restauraria les seves finestres en arrencar.
    public func tancaEsperant() async {
        tanca()
        await acabaDeDesactivar()
    }

    /// Si l'última desactivació no s'ha pogut fer perquè `settings.toml` acabava de canviar (`Pendent.acabaDeCanviar`): es
    /// torna a provar cada segon, fins a `segonsTornaAProvar` cops, i no d'aquí a un minut. Al final d'un refresc, abans
    /// d'engegar Warp i en sortir de l'app (que, si no, la deixaria activada fins que es tornés a obrir). Sense el fitxer i
    /// amb Warp tancat o encara arrencant (`.quanSObriWarp`), esperar uns segons no serviria.
    public func acabaDeDesactivar() async {
        var intents = 0
        while pendent == .acabaDeCanviar, !retirat, intents < Self.segonsTornaAProvar {
            intents += 1
            do { try await entorn.espera(.seconds(1)) } catch { break }
            desactiva()
        }
    }

    /// En demanar sortir: cap cicle tornarà a activar l'ajust mentre una alerta pugui aturar la sortida.
    public func atura() {
        aturat = true
        tanca()
    }

    /// La sortida s'ha cancel·lat.
    public func repren() {
        aturat = false
    }

    /// «Deixa de fer servir Warp Launch» (0.31.0, decisió 3 d'en David): posa l'ajust a `valor` (el d'abans de l'app, o el
    /// de sèrie de Warp) o, amb `nil`, el deixa com és; i, a partir d'aquí, l'app no el toca mai més: ni la vigilància de
    /// cada minut, ni un refresc (el que estigui en curs s'atura), ni sortir de l'app (`tanca`, `atura`). L'única crida que
    /// el posa a un valor que no és el d'un refresc.
    ///
    /// Si no es pot posar, no ha canviat res: el refresc continua com abans (la vigilància el tornarà a desactivar), i llança
    /// l'error. Sincrònic, al fil principal: cap cicle no pot canviar l'ajust entre la retirada i l'escriptura.
    public func retira(posant valor: Bool?) throws {
        guard !retirat else { return }
        retirat = true
        enCurs?.cancel()
        // Com a `tanca`: el refresc que s'atura ja no demana el gest (`demanaGest`).
        if demanaGest { demanaGest = false }
        guard let valor else { return }
        do {
            switch try entorn.posa(valor) {
            case .mesTard: throw MesTard()
            case .quanSObriWarp: throw QuanSObriWarp()
            case .jaHiEra, .escrit: break
            }
        } catch {
            retirat = false
            throw error
        }
        Registre.refresc.notice("retirat: l'ajust torna a \(valor ? "activat" : "desactivat", privacy: .public)")
    }

    /// Si la retirada no s'ha pogut acabar (el permís no s'ha pogut retirar): el refresc torna a gestionar l'ajust, i el
    /// desactiva de seguida.
    public func desfesRetirada() {
        guard retirat else { return }
        retirat = false
        desactiva()
    }

    private func cicle() async -> Resultat {
        // Retirat: la base tal com és, sense activar res.
        guard !retirat else { return avisant(await base(), warpTancat: !entorn.warpObert()) }
        guard entorn.warpObert() else { return avisant(await base(), warpTancat: true) }
        // Sense poder llegir la base (per exemple, sense permís), activar l'ajust no serviria de res.
        let inicial = await base()
        guard case let .success(lecturaAbans) = inicial else { return inicial }
        // Sense la base de Warp (`LecturaWarp.warpSenseBase`), com quan no es podia llegir: no s'activa. La lectura ho diu.
        guard lecturaAbans.warpSenseBase != true else { return inicial }
        // `tanca` o `retira` poden haver arribat durant la lectura, i Warp pot haver-se tancat.
        guard !aturat, !retirat, !Task.isCancelled, entorn.warpObert() else {
            return senseRefrescar(avisant(inicial, warpTancat: !entorn.warpObert()))
        }
        let abans = lecturaAbans.fotoFinestres
        do {
            // `settings.toml` acaba de canviar: no s'activa, i no és cap error. La lectura d'ara diu si és antiga.
            guard try entorn.posa(true) != .mesTard else {
                Registre.refresc.notice("settings.toml acaba de canviar: aquest refresc no activa l'ajust")
                return senseRefrescar(avisant(inicial, warpTancat: false))
            }
        } catch {
            avis = t("No es pot activar la restauració de sessió de Warp: \(String(describing: error))")
            Registre.refresc.error("\(String(describing: error), privacy: .public)")
            return senseRefrescar(avisant(inicial, warpTancat: false))
        }
        // Si Warp ha desat durant l'espera (1.0.8): alguna lectura, quadri o no amb els terminals, o la final, té una foto
        // diferent de la d'abans. Warp només desa quan hi passa alguna cosa, no quan canvia l'ajust.
        var fotoHaCanviat = false
        var voltes = 0
        // `tanca`, `atura` o `retira` han tallat l'espera, o Warp s'ha tancat: no es pot dir que Warp no hagi desat.
        var tallat = false
        for segon in 1...Self.segonsMaxim {
            do { try await entorn.espera(.seconds(1)) } catch { tallat = true; break }
            guard !Task.isCancelled, entorn.warpObert() else { tallat = true; break }
            voltes = segon
            // Warp ja ha pogut notar l'ajust: ara sí que un clic a Warp el fa desar (`demanaGest`). Abans, no.
            if segon >= Self.voltesAbansDelGest, !demanaGest { demanaGest = true }
            guard case let .success(lectura) = await base() else { continue }
            if lectura.fotoFinestres != abans { fotoHaCanviat = true }
            guard lectura.finestresQuadrenAmbTerminals else { continue }
            if lectura.fotoFinestres != abans || segon >= Self.segonsMinim { break }
        }
        // Surti com surti de l'espera (Warp ha desat, s'han acabat les voltes, s'ha tallat o Warp s'ha tancat), el gest ja no
        // serveix: l'ajust es desactiva tot seguit, i el que queda (tornar-ho a provar si `settings.toml` acaba de canviar i
        // la lectura final) pot durar uns segons més. Per això, abans de `desactiva`.
        if demanaGest { demanaGest = false }
        desactiva()
        // Si `settings.toml` acabava de canviar, d'aquí a un segon i no d'aquí a un minut: com menys estona activat, millor.
        await acabaDeDesactivar()
        var final = await base()
        let warpObert = entorn.warpObert()
        if case let .success(lectura) = final, lectura.fotoFinestres != abans { fotoHaCanviat = true }
        let ara = entorn.segonsDespert()
        if case let .success(lectura) = final, lectura.finestresQuadrenAmbTerminals {
            // La foto final quadra: no hi queda cap pestanya tancada per esperar, i el desat d'ara ja no explica res del que no
            // quadri després (una pestanya oberta de nou sense tornar a tocar Warp). La memòria s'esborra.
            fotoCanviadaA = nil
        } else if fotoHaCanviat {
            // Es recorda encara que la lectura final falli o el refresc s'hagi tallat: Warp ha desat igualment.
            fotoCanviadaA = ara
        }
        if case var .success(lectura) = final {
            // Abans de l'avís (`avisant`), que en depèn. Només si s'ha esperat fins al final amb Warp obert i la foto hi és. Si
            // aquest refresc ha vist el canvi, és fals, quadri o no; si no n'ha vist cap, només compta el desat de fa poc d'un
            // refresc que no va acabar quadrant (`fotoCanviadaA`).
            if !tallat, !Task.isCancelled, warpObert, lectura.warpDesaFinestres != false {
                let desatFaPoc = fotoCanviadaA.map { ara - $0 <= Self.segonsDesatRecent } ?? false
                lectura.fotoSenseCanvis = !fotoHaCanviat && !desatFaPoc
                final = .success(lectura)
            }
            // Només xifres i paraules fixes: cap nom, cap ruta ni cap títol.
            let panes = lectura.finestres.flatMap(\.pestanyes).flatMap(\.panes).count
            Registre.refresc.notice("""
                refresc: \(voltes) voltes, la foto \(fotoHaCanviat ? "ha canviat" : "no ha canviat", privacy: .public), \
                \(panes) panes, \(lectura.terminals.count) terminals, \
                \(lectura.finestresQuadrenAmbTerminals ? "quadra" : "no quadra", privacy: .public)\
                \(tallat ? ", tallat" : "", privacy: .public)
                """)
        } else {
            Registre.refresc.notice("""
                refresc: \(voltes) voltes, la foto \(fotoHaCanviat ? "ha canviat" : "no ha canviat", privacy: .public), \
                sense la lectura final
                """)
        }
        return avisant(final, warpTancat: !warpObert)
    }

    /// Amb Warp obert, l'app no ha pogut demanar a Warp que desés les finestres: la foto és la d'abans
    /// (`LecturaWarp.fotoSenseRefrescar`). Importar i lligar continuen com abans (ho diu `avisFoto` si no quadra); «Actualitza
    /// l'estat de Warp» no hi posa al dia la configuració (1.0.5), perquè l'ordre i les finestres de cada pestanya poden ser vells.
    private func senseRefrescar(_ resultat: Resultat) -> Resultat {
        guard case var .success(lectura) = resultat, entorn.warpObert() else { return resultat }
        lectura.fotoSenseRefrescar = true
        return .success(lectura)
    }

    /// Una foto que pot no ser el que hi ha obert ho ha de dir: a importar i a lligar, i al menú. Sense la base (cap Warp, o
    /// un Warp que encara no hi ha desat res), no hi ha cap foto: res a dir.
    private func avisant(_ resultat: Resultat, warpTancat: Bool) -> Resultat {
        guard case var .success(lectura) = resultat, lectura.warpDesaFinestres != false else { return resultat }
        if warpTancat {
            lectura.avisFoto = LecturaWarp.avisFotoWarpTancat
        } else if !lectura.finestresQuadrenAmbTerminals {
            lectura.avisFoto = lectura.avisFinestresAntigues
        }
        if let avis = lectura.avisFoto { lectura.avisos.append(avis) }
        return .success(lectura)
    }

    /// Si `settings.toml` acaba de canviar, no s'hi escriu res, i no és cap error: tornar-ho a provar de seguida no serviria
    /// (`AjustRestauracio.segonsRecent`), i ho fa la vigilància de cada minut, sense avís fins als 5 minuts seguits
    /// (`noEsPotPerqueAcabaDeCanviar`). Sense el fitxer i amb Warp tancat o encara arrencant, tampoc (`Pendent.quanSObriWarp`,
    /// amb la `nota`): l'avís que hi hagués ja no val (la carpeta de Warp hi és). Sense la carpeta de Warp, tampoc
    /// (`Pendent.warpMaiObert`, amb la `nota`). Un error es torna a provar de seguida, fins a tres cops. Retirat, res.
    private func desactiva() {
        guard !retirat else { return }
        var darrer: (any Error)?
        for _ in 0..<3 {
            do {
                switch try entorn.posa(false) {
                case .mesTard:
                    Registre.refresc.notice("settings.toml acaba de canviar: l'ajust es desactivarà més tard")
                    noEsPotPerqueAcabaDeCanviar()
                    return
                case .quanSObriWarp:
                    pendent = .quanSObriWarp
                    avis = nil
                    Registre.refresc.notice("sense settings.toml, amb Warp tancat o encara arrencant: es crearà més tard")
                    return
                case .jaHiEra, .escrit:
                    darrer = nil
                }
                break
            } catch let refusat as AjustRestauracio.Refusat where refusat.warpMaiObert {
                // No és cap error (decisió 5): Warp no té res per restaurar, i tornar-ho a provar de seguida no serviria.
                pendent = .warpMaiObert
                avis = nil
                Registre.refresc.notice("sense la carpeta de Warp: Warp no s'ha obert mai en aquest usuari")
                return
            } catch {
                darrer = error
            }
        }
        pendent = nil
        if let darrer {
            avis = t("""
                No s'ha pogut desactivar la restauració de sessió de Warp: \(String(describing: darrer)). Si Warp es tanca, \
                restaurarà les finestres sense Claude.
                """)
            Registre.refresc.error("\(String(describing: darrer), privacy: .public)")
        } else {
            avis = nil
        }
    }

    /// `settings.toml` acaba de canviar, i l'ajust no s'ha pogut desactivar ni se n'ha pogut saber el valor. Decisió 3 d'en
    /// David (08/11/2026): si fa més de `segonsAvisMesTard` seguits, l'avís al menú. Quan es pot desactivar (o passa qualsevol
    /// altra cosa), `desactiva` i `vigila` el treuen o el canvien.
    private func noEsPotPerqueAcabaDeCanviar() {
        if pendent != .acabaDeCanviar { mesTardDes = entorn.segonsDespert() }
        pendent = .acabaDeCanviar
        guard let mesTardDes, avis != Self.avisNoParaDeCanviar,
              entorn.segonsDespert() - mesTardDes > Self.segonsAvisMesTard else { return }
        avis = Self.avisNoParaDeCanviar
        Registre.refresc.error("fa més de 5 minuts que settings.toml no para de canviar: l'ajust no es pot desactivar")
    }

    /// Fora del fil principal: la base té un `busy_timeout` de 3 s.
    private func base() async -> Resultat {
        let lector = entorn.llegeixBase
        return await Task.detached { () -> Resultat in
            do {
                return .success(try lector())
            } catch {
                return .failure(EstatWarp.ErrorLectura(error))
            }
        }.value
    }
}

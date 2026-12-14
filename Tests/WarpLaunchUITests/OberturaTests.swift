import Foundation
import Testing
@testable import WarpLaunchCore
@testable import WarpLaunchUI

// Obrir una finestra a Warp (fase 3.1, 0.20.0), amb un obridor fals: no s'obre res. Les lectures de Warp són
// inventades, el rellotge el mou la prova i la «carpeta de Warp» és una de temporal.

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
private let t0 = Date(timeIntervalSince1970: 1_793_750_400)
private func pane(_ lletra: Character) -> String { String(repeating: lletra, count: 32) }

/// «W»: T1 amb Claude (sense conversa coneguda) i T2 només terminal; i «Buida», sense pestanyes.
private let configuracio = Configuracio(plantilla: .habituals, finestres: [
    Finestra(id: id(100), nom: "W", pestanyes: [
        Pestanya(id: id(1), titol: "T1", carpeta: "/x/t1", claude: .habituals),
        Pestanya(id: id(2), titol: "T2", carpeta: "/x/t2", claude: ClaudePestanya(activat: false)),
    ]),
    Finestra(id: id(200), nom: "Buida"),
])

private struct Llegida {
    var titol: String?
    var pane: String
    var carpeta: String
    var claude: SessioClaude?
}

private func lectura(_ finestres: [[Llegida]], warpObert: Bool = true) -> LecturaWarp {
    var lectura = LecturaWarp(finestres: finestres.enumerated().map { n, pestanyes in
        FinestraLlegida(numero: n + 1, pestanyaActiva: 0, pestanyes: pestanyes.enumerated().map { posicio, p in
            PestanyaLlegida(posicio: posicio, titol: p.titol, color: nil, panes: [
                PaneLlegit(uuid: p.pane, carpeta: p.carpeta, origenCarpeta: .pane, carpetaExisteix: true, claude: p.claude),
            ])
        })
    }, sessionsSensePestanya: [], avisos: [])
    lectura.warpObert = warpObert
    return lectura
}

/// Warp abans d'obrir: una finestra que no té res a veure.
private let abans = lectura([[Llegida(titol: "Altra", pane: pane("a"), carpeta: "/x/altra")]])

/// Warp amb la restauració de sessió desactivada: sense finestres, amb els terminals i les sessions.
private func senseBase(_ terminals: [TerminalViu], sessions: [SessioClaude] = [], warpObert: Bool = true) -> LecturaWarp {
    LecturaWarp(finestres: [], sessionsSensePestanya: sessions, avisos: [], warpObert: warpObert, terminals: terminals,
                warpDesaFinestres: false)
}

/// Un Warp Stable que encara no ha desat res (`LecturaWarp.warpSenseBase`, 0.31.2): la lectura de l'app
/// (`Lector.llegeixDeLApp`) és la dels processos, sense finestres, com amb la restauració desactivada.
private func senseLaBaseDeWarp(_ lectura: LecturaWarp) -> LecturaWarp {
    var l = lectura
    l.warpSenseBase = true
    return l
}

/// D-P12: Warp Preview no deixa obrir res (`LecturaWarp.warpPreview`), amb Warp Stable tancat; o no hi ha cap Warp
/// (0.31.1).
private func ambPreview(_ preview: WarpPreview) -> LecturaWarp {
    var lectura = senseBase([], warpObert: false)
    lectura.warpPreview = preview
    return lectura
}

/// Els terminals de la finestra nova: el de T1, amb la marca del seu Claude, i el de T2, només terminal.
private let terminalsNous = [TerminalViu(pid: 601, carpeta: "/x/t1", pane: pane("n"), marca: id(1), claude: true),
                             TerminalViu(pid: 602, carpeta: "/x/t2")]

/// El Claude de T1, amb la seva marca, al pane «n».
private func claudeT1(pane panell: String = pane("n")) -> SessioClaude {
    SessioClaude(pid: 77, sessionId: "s-nova", carpeta: "/x/t1", iniciada: t0 + 1, ordre: ["claude"],
                 opcions: OpcionsClaude(), paneUUID: panell, dinsDeWarp: true, marca: id(1))
}

/// Warp després d'obrir: la finestra nova, amb el Claude de T1 (marca) en marxa.
private let despres = lectura([
    [Llegida(titol: "Altra", pane: pane("a"), carpeta: "/x/altra")],
    [Llegida(titol: "T1", pane: pane("n"), carpeta: "/x/t1", claude: claudeT1()),
     Llegida(titol: "T2", pane: pane("m"), carpeta: "/x/t2")],
])

/// La finestra nova, però el Claude de T1 encara no ha arrencat.
private let despresSenseClaude = lectura([
    [Llegida(titol: "Altra", pane: pane("a"), carpeta: "/x/altra")],
    [Llegida(titol: "T1", pane: pane("n"), carpeta: "/x/t1"), Llegida(titol: "T2", pane: pane("m"), carpeta: "/x/t2")],
])

/// El Claude de T1 ja ha escrit la seva sessió, però Warp encara no ha desat la finestra nova.
private let nomesLaMarca: LecturaWarp = {
    var lectura = abans
    lectura.sessionsSensePestanya = [claudeT1()]
    return lectura
}()

@MainActor
private final class Banc {
    let carpeta: URL
    let warp: FitxersLaunchWarp
    let editor: Editor
    let sessions: EstatSessions
    /// D-P4: amb la configuració ja feta, compta com a acceptat; amb `consentiment: false`, `preferencies.json` diu que no.
    let consentiment: ConsentimentRestauracio
    var obertura: Obertura!
    /// Les lectures que tornarà Warp, en ordre; l'última es repeteix.
    var lectures: [LecturaWarp] = [abans]
    var llegides = 0
    var ara = t0
    var urls: [URLLlancament] = []
    var fallaObrir: (any Error)?
    /// Els ids que dona `nouId`: 500, 501…
    var seguentId = 500
    /// Falla només en obrir l'URL d'aquest llançament.
    var fallaObrirLlancament: UUID?
    /// Quantes vegades s'ha demanat obrir Warp, i si falla.
    var engegades = 0
    var fallaEngegar: (any Error)?
    /// `openApplication` no torna (per exemple, un diàleg del sistema).
    var engegarNoTorna = false
    /// Quantes URL s'havien demanat quan s'ha obert Warp.
    var urlsEnEngegar: Int?
    /// El que hi havia a la «carpeta de Warp» i a `estat.json` quan s'ha demanat obrir.
    var enObrir: (fitxers: [String], llancament: Llancament?)?
    /// Quants fitxers hi havia a la «carpeta de Warp» a cada lectura.
    var fitxersEnLlegir: [Int] = []
    /// Es crida mentre «Warp» obre (per exemple, per sortir de l'app a mig obrir).
    var mentreObre: (() -> Void)?
    /// Es crida abans de cada lectura, amb el seu número (0…).
    var abansDeLlegir: ((Int) -> Void)?
    /// Es crida quan es demana obrir Warp (per exemple, perquè l'app creï `settings.toml` mentre Warp arrenca).
    var enEngegar: (() -> Void)?
    /// 1.0.3: cada vegada que l'app ha demanat tancar la finestra de Warp (cap senyal: és un fals), amb el context i quantes
    /// URL s'havien demanat llavors; i què torna.
    var tancaments: [(context: FinestraDeWarp.Context, urls: Int)] = []
    var resultatTancament: FinestraDeWarp.Resultat = .dubte("prova")

    /// - Parameter refresc: l'ajust de Warp, fals (`AjustSenseFitxer`). Sense, no hi ha refresc, com amb una carpeta de prova.
    init(estat: Data? = nil, configuracio: Configuracio = configuracio, consentiment acceptat: Bool = true,
         refresc: RefrescWarp.Entorn? = nil) throws {
        carpeta = FileManager.default.temporaryDirectory.appending(path: "warp-launch-ui-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta.appending(path: "warp"), withIntermediateDirectories: true)
        let config = carpeta.appending(path: "config")
        try MagatzemConfiguracio(carpeta: config, inici: "/Users/prova").desa(configuracio, sobre: nil)
        if let estat { try estat.write(to: config.appending(path: EstatApp.nomFitxer)) }
        warp = FitxersLaunchWarp(carpeta: carpeta.appending(path: "warp"))
        editor = Editor(magatzem: MagatzemConfiguracio(carpeta: config, inici: "/Users/prova"), retardDesat: nil)
        editor.carrega()
        let rellotge = Rellotge()
        sessions = EstatSessions(magatzem: MagatzemEstat(carpeta: config), rellotge: { rellotge.ara })
        sessions.carrega()
        if !acceptat { try MagatzemPreferencies(carpeta: config).desa(Preferencies(restauracio: .senseTriar)) }
        var creaEntornRefresc: (@MainActor () -> RefrescWarp.Entorn)?
        if let refresc { creaEntornRefresc = { refresc } }
        consentiment = ConsentimentRestauracio(magatzem: MagatzemPreferencies(carpeta: config),
                                               creaEntornRefresc: creaEntornRefresc)
        obertura = Obertura(editor: editor, sessions: sessions, consentiment: consentiment, entorn: Obertura.Entorn(
            llegeix: { [unowned self] in
                abansDeLlegir?(llegides)
                let lectura = lectures[min(llegides, lectures.count - 1)]
                llegides += 1
                fitxersEnLlegir.append(fitxersWarp.count)
                // Com `EstatWarp.enLlegir` a l'app: cada lectura posa al dia els lligams.
                sessions.actualitza(amb: lectura, configuracio: editor.configuracio)
                obertura.enLlegir(lectura)
                return .success(lectura)
            },
            obre: { [unowned self] url in
                let noms = (try? FileManager.default.contentsOfDirectory(atPath: warp.carpeta.path)) ?? []
                enObrir = (noms, sessions.estat.llancaments.last)
                urls.append(url)
                mentreObre?()
                if let fallaObrir { throw fallaObrir }
                if let fallaObrirLlancament, url.url.absoluteString.hasSuffix(fallaObrirLlancament.uuidString.lowercased()) {
                    throw NoObre()
                }
            },
            engegaWarp: { [unowned self] in
                engegades += 1
                urlsEnEngegar = urls.count
                enEngegar?()
                if let fallaEngegar { throw fallaEngegar }
                if engegarNoTorna { try await Task.sleep(for: .seconds(3600)) }
            },
            fitxers: warp,
            transcripcions: LectorTranscripcions(carpeta: carpeta.appending(path: "projects")),
            codex: LectorCodex(sessions: carpeta.appending(path: "codex-sessions")),
            confianca: LectorConfianca(ruta: carpeta.appending(path: "claude.json")),
            versioWarp: { "0.2026.10.21" },
            inici: "/Users/prova",
            carpetaExisteix: { _ in true },
            nouId: { [unowned self] in
                defer { seguentId += 1 }
                return id(seguentId)
            },
            rellotge: { [unowned self] in ara },
            espera: { [unowned self] durada in
                ara += Double(durada.components.seconds) + Double(durada.components.attoseconds) / 1e18
                rellotge.ara = ara
            },
            tancaFinestraDeWarp: { [unowned self] context in
                tancaments.append((context, urls.count))
                return resultatTancament
            }))
        editor.obertura = obertura
    }

    deinit { try? FileManager.default.removeItem(at: carpeta) }

    var fitxersWarp: [String] { (try? FileManager.default.contentsOfDirectory(atPath: warp.carpeta.path)) ?? [] }
    var estatAlDisc: EstatApp { (try? MagatzemEstat(carpeta: carpeta.appending(path: "config")).carrega()) ?? EstatApp() }

    var proposta: Obertura.Proposta? {
        if case let .confirmant(proposta) = obertura.estat { proposta } else { nil }
    }
}

private final class Rellotge: @unchecked Sendable {
    var ara = t0
}

/// L'ajust de Warp, fals, per al refresc del `Banc`. Sense `settings.toml` (`senseFitxer`), és activat, de sèrie, i l'ajust
/// no el crea fins que Warp és obert amb algun terminal (ronda 5, `AjustRestauracio.Escriptura.quanSObriWarp`); llavors el
/// crea desactivat. Amb el fitxer, desactivat.
private final class AjustSenseFitxer: @unchecked Sendable {
    private let pany = NSLock()
    private var estat: (senseFitxer: Bool, warpArrencat: Bool)

    init(senseFitxer: Bool = true) { estat = (senseFitxer, false) }

    var senseFitxer: Bool { pany.withLock { estat.senseFitxer } }
    var warpArrencat: Bool { get { pany.withLock { estat.warpArrencat } } set { pany.withLock { estat.warpArrencat = newValue } } }

    var entorn: RefrescWarp.Entorn {
        RefrescWarp.Entorn(ajust: { [self] in senseFitxer },
                           posa: { [self] nou in
                               pany.withLock {
                                   guard !nou, estat.senseFitxer else { return .jaHiEra }
                                   guard estat.warpArrencat else { return .quanSObriWarp }
                                   estat.senseFitxer = false
                                   return .escrit
                               }
                           },
                           warpObert: { [self] in warpArrencat },
                           llegeixBase: { LecturaWarp(finestres: [], sessionsSensePestanya: [], avisos: []) })
    }
}

/// L'ajust de Warp, fals, quan `settings.toml` no para de canviar: l'app no el pot desactivar ni en sap el valor
/// (`RefrescWarp.Pendent.acabaDeCanviar`). És un dubte: «Obre», amb Warp tancat, l'engega buit, com abans de la 1.0.1.
private let ajustQueCanvia = RefrescWarp.Entorn(ajust: { nil }, posa: { _ in .mesTard }, warpObert: { false },
                                                llegeixBase: { LecturaWarp(finestres: [], sessionsSensePestanya: [], avisos: []) },
                                                espera: { _ in })

private struct NoObre: Error, CustomStringConvertible {
    var description: String { "Warp no respon" }
}

/// Quantes vegades s'ha llegit Warp: el lector d'`EstatWarp` corre fora del fil principal.
private final class ComptaLectures: @unchecked Sendable {
    private let pany = NSLock()
    private var n = 0
    var valor: Int { pany.withLock { n } }
    func suma() { pany.withLock { n += 1 } }
}

@MainActor
@Suite struct OberturaTests {
    /// Les pestanyes en bypass porten l'entorn de Claude, que s'escriu abans d'obrir; un terminal, no.
    @Test func lEntornDeClaudeSEscriuAbansDObrir() async throws {
        let b = try Banc()
        let config = b.carpeta.appending(path: "config")
        let ruta = EntornClaude.ruta(carpeta: config)
        await b.obertura.demana(id(100))
        let proposta = try #require(b.proposta)
        let linies = proposta.pla.aObrir.map(\.yaml.exec)
        #expect(linies[0]?.contains("\(EntornClaude.variable)=\(ruta) ") == true)
        #expect(linies[1] == nil, "T2 només és un terminal")
        #expect(!FileManager.default.fileExists(atPath: ruta), "el full no escriu res")

        var alObrir: Data?
        b.mentreObre = { alObrir = try? Data(contentsOf: URL(filePath: ruta)) }
        b.lectures = [abans, abans, abans, despres]
        await b.obertura.confirmaIObre()
        #expect(alObrir == Data(EntornClaude.text.utf8))
        #expect(b.urls.count == 1)
        #expect(b.tancaments.isEmpty, "Warp ja era obert: cap finestra seva no es toca (1.0.3)")
    }

    /// Sense poder escriure l'entorn, no obre res: quedaria una feina en `auto` sense que ningú ho sabés.
    @Test func siNoPotEscriureLEntornNoObre() async throws {
        let b = try Banc()
        let ruta = EntornClaude.ruta(carpeta: b.carpeta.appending(path: "config"))
        try FileManager.default.createDirectory(atPath: ruta, withIntermediateDirectories: true)
        await b.obertura.demana(id(100))
        b.lectures = [abans, abans, abans, despres]
        await b.obertura.confirmaIObre()
        #expect(b.urls.isEmpty)
        #expect(b.fitxersWarp.isEmpty)
        #expect(b.obertura.resultat?.correcte == false)
        #expect(b.estatAlDisc.llancaments.last?.estat == .error)
    }

    /// Una finestra sense cap pestanya en bypass ni el porta ni l'escriu.
    @Test func senseBypassNoHiHaEntorn() async throws {
        let b = try Banc(configuracio: Configuracio(plantilla: .habituals, finestres: [
            Finestra(id: id(100), nom: "W", pestanyes: [
                Pestanya(id: id(1), titol: "T1", carpeta: "/x/t1", claude: ClaudePestanya(esforc: "high")),
                Pestanya(id: id(2), titol: "T2", carpeta: "/x/t2", claude: ClaudePestanya(activat: false)),
            ]),
        ]))
        let ruta = EntornClaude.ruta(carpeta: b.carpeta.appending(path: "config"))
        await b.obertura.demana(id(100))
        let proposta = try #require(b.proposta)
        #expect(!proposta.pla.necessitaEntornClaude)
        #expect(proposta.pla.aObrir[0].yaml.exec?.contains(EntornClaude.variable) == false)
        b.lectures = [abans, abans, abans, despres]
        await b.obertura.confirmaIObre()
        #expect(b.urls.count == 1)
        #expect(!FileManager.default.fileExists(atPath: ruta))
    }

    /// El camí bo: el full, el fitxer escrit abans d'obrir i amb el llançament ja desat, la finestra nova vista, el
    /// fitxer esborrat, i el pane i la conversa de cada pestanya a `estat.json`.
    /// Decisió d'en David del 09/11/2026: fet observat una vegada, per això «pot».
    @Test func lAvisDeLesFeinesEnSegonPlaDiuPot() {
        #expect(Obertura.textFeinesEnSegonPla == "Tancar Warp pot deixar a mitges les feines en segon pla de Claude, i "
            + "reobrir les pestanyes no les fa continuar.")
    }

    /// Decisió d'en David del 09/11/2026 (regla 7): si la carpeta de launch configurations no hi és, «Obre» la crea, però només amb la
    /// carpeta de debò i el permís (hi ha refresc). Sense, com fins ara: no la crea i no obre res.
    @Test(arguments: [true, false])
    func laCarpetaDeWarpNomesEsCreaAmbElPermis(ambPermis: Bool) async throws {
        let ajust = AjustSenseFitxer(senseFitxer: false)
        let b = try Banc(refresc: ambPermis ? ajust.entorn : nil)
        #expect((b.consentiment.refresc != nil) == ambPermis)
        try FileManager.default.removeItem(at: b.warp.carpeta)
        b.lectures = [abans]
        await b.obertura.demana(id(100))
        await b.obertura.confirmaIObre()
        #expect(FileManager.default.fileExists(atPath: b.warp.carpeta.path) == ambPermis)
        #expect(b.urls.count == (ambPermis ? 1 : 0))
        if !ambPermis {
            #expect(b.obertura.resultat?.text.contains("Warp no té la carpeta de launch configurations") == true)
        }
    }

    @Test func obreIConfirma() async throws {
        let b = try Banc()
        #expect(b.obertura.potObrir(id(100)))
        #expect(!b.obertura.potObrir(id(200)), "sense pestanyes")
        #expect(!b.obertura.potObrir(nil))

        await b.obertura.demana(id(100))
        let proposta = try #require(b.proposta)
        #expect(proposta.pla.aObrir.map(\.pestanya.id) == [id(1), id(2)])
        #expect(proposta.versioWarp == "0.2026.10.21")
        let fitxer = try #require(try proposta.fitxer?.get())
        #expect(fitxer.nomFitxer == "warp-launch-00000000-0000-0000-0000-000000000500.yaml")
        #expect(b.fitxersWarp.isEmpty && b.urls.isEmpty, "el full no escriu ni obre res")
        #expect(!b.obertura.potObrir(id(100)), "una sola alhora")

        // La comprovació i la primera espera encara veuen el Warp d'abans; la segona, la finestra nova.
        b.lectures = [abans, abans, abans, despres]
        await b.obertura.confirmaIObre()
        #expect(b.urls.map(\.url.absoluteString) == ["warp://launch/warp-launch-00000000-0000-0000-0000-000000000500"])
        #expect(b.enObrir?.fitxers == [fitxer.nomFitxer])
        #expect(b.enObrir?.llancament?.estat == .pendent)
        #expect(b.fitxersWarp.isEmpty, "esborrat en confirmar")
        #expect(b.obertura.estat == .cap)
        #expect(b.obertura.resultat == Obertura.Resultat(correcte: true, text: "S'ha obert «W» a Warp: 2 pestanyes, 1 amb Claude."))

        let estat = b.estatAlDisc
        let llancament = try #require(estat.llancaments.last)
        #expect(llancament.id == id(500) && llancament.estat == .confirmat && llancament.esborrat)
        #expect(llancament.segons == 1.0 && llancament.mida == fitxer.mida && llancament.pestanyes == [id(1), id(2)])
        #expect(estat.pestanyes[id(1)]?.pane == pane("n") && estat.pestanyes[id(1)]?.sessio == "s-nova")
        #expect(estat.pestanyes[id(2)]?.pane == pane("m") && estat.pestanyes[id(2)]?.origen == .llancament)

        // Tornar-la a obrir: ja és oberta.
        b.obertura.descartaResultat()
        await b.obertura.demana(id(100))
        #expect(b.proposta?.pla.aObrir.isEmpty == true)
        #expect(b.proposta?.pla.obertes.count == 2)
        await b.obertura.confirmaIObre()
        #expect(b.urls.count == 1, "no hi ha res per obrir")
    }

    // MARK: Warp tancat (0.22.0)

    /// Warp és tancat: el full ho diu, i només el botó l'obre. Demanar el full no obre res, tampoc Warp.
    @Test func ambWarpTancatElFullHoDiu() async throws {
        let b = try Banc()
        b.lectures = [senseBase([], warpObert: false)]
        await b.obertura.demana(id(100))
        let proposta = try #require(b.proposta)
        #expect(proposta.warpTancat && !proposta.warpDesaFinestres)
        #expect(proposta.pla.aObrir.count == 2)
        #expect(b.engegades == 0 && b.urls.isEmpty && b.fitxersWarp.isEmpty && b.estatAlDisc.llancaments.isEmpty)
        b.obertura.cancela()
        #expect(b.obertura.estat == .cap && b.engegades == 0)
    }

    /// «Obre» amb Warp tancat i un dubte sobre la restauració (`settings.toml` no para de canviar): primer obre Warp, n'espera
    /// l'arrencada, ho torna a comprovar i després obre la finestra, un sol cop. El bàner avisa de la finestra buida que obre
    /// Warp en arrencar.
    @Test func ambWarpTancatLObreIDespresObreLaFinestra() async throws {
        let b = try Banc(refresc: ajustQueCanvia)
        b.lectures = [senseBase([], warpObert: false)]
        await b.obertura.demana(id(100))
        b.llegides = 0
        // La comprovació i la primera espera: encara tancat. Després, obert, amb el terminal de la finestra buida (a l'inici),
        // i finalment, els dos terminals de la finestra.
        let buida = TerminalViu(pid: 500, carpeta: "/Users/prova")
        b.lectures = [senseBase([], warpObert: false), senseBase([], warpObert: false), senseBase([buida]), senseBase([buida]),
                      senseBase([buida] + terminalsNous, sessions: [claudeT1()])]
        await b.obertura.confirmaIObre()
        #expect(b.engegades == 1)
        #expect(b.urlsEnEngegar == 0, "primer Warp, i després la finestra")
        #expect(b.urls.count == 1)
        #expect(b.tancaments.isEmpty, "pel camí d'abans (Warp engegat buit), la finestra buida no es toca (1.0.3)")
        #expect(b.estatAlDisc.llancaments.last?.estat == .confirmat)
        let resultat = try #require(b.obertura.resultat)
        #expect(resultat.correcte)
        #expect(resultat.text == "S'ha obert «W» a Warp: 2 pestanyes, 1 amb Claude. "
            + "En arrencar, Warp ha obert també una finestra buida: la pots tancar.")
    }

    /// 1.0.1 (decisió d'en David, 14/11/2026, opció A): amb Warp tancat i la restauració desactivada sense cap dubte, «Obre»
    /// no engega Warp buit: la primera crida és obrir l'URL de la finestra, amb el fitxer ja escrit, i Warp arrenca amb ella.
    /// El full diu que l'app tancarà la finestra que Warp obre en arrencar, si la reconeix; el bàner, si no l'ha tancada
    /// (aquí, el fals torna un dubte), que Warp n'ha obert una de seva (1.0.3).
    @Test func ambWarpTancatISenseRestauracioLEngegaLURL() async throws {
        let b = try Banc()
        b.lectures = [senseBase([], warpObert: false)]
        await b.obertura.demana(id(100))
        let proposta = try #require(b.proposta)
        #expect(proposta.warpTancat && !proposta.warpDesaFinestres && proposta.arrencaAmbFitxer)
        #expect(Obertura.textWarpTancat(restaura: false, arrencaAmbFitxer: true)
            == "Warp és tancat: l'app l'obrirà directament amb les pestanyes, i tancarà la finestra buida que Warp obre en arrencar, si la reconeix.")
        b.llegides = 0
        var lecturesEnObrir: Int?
        b.mentreObre = { lecturesEnObrir = b.llegides }
        // La comprovació, i després Warp arrenca amb la finestra: primer sense res, i després els dos terminals.
        b.lectures = [senseBase([], warpObert: false), senseBase([], warpObert: false), senseBase([]),
                      senseBase(terminalsNous, sessions: [claudeT1()])]
        await b.obertura.confirmaIObre()
        #expect(b.engegades == 0 && b.urlsEnEngegar == nil, "Warp no s'engega buit")
        #expect(b.urls.count == 1 && lecturesEnObrir == 1, "només la comprovació abans d'obrir l'URL")
        #expect(b.enObrir?.fitxers.count == 1 && b.enObrir?.llancament?.estat == .pendent)
        #expect(b.estatAlDisc.llancaments.last?.estat == .confirmat)
        #expect(b.obertura.resultat == Obertura.Resultat(correcte: true, text: "S'ha obert «W» a Warp: 2 pestanyes, 1 amb Claude. "
            + "Warp ha obert també una finestra seva, que pots tancar."))
        // 1.0.3: un sol cop, després de confirmar la finestra, amb les seves dues pestanyes. El fals torna un dubte.
        #expect(b.tancaments.count == 1 && b.tancaments.first?.urls == 1)
        let context = try #require(b.tancaments.first?.context)
        #expect(context.pestanyes == 2 && context.dubte == nil && context.inici == "/Users/prova")
        #expect(context.nostres == [602] && context.confirmada != nil)
    }

    /// 1.0.3 (decisió d'en David, 14/11/2026): si l'app ha tancat la finestra de Warp, el resultat no en parla.
    @Test func siHaTancatLaFinestraDeWarpNoEnParla() async throws {
        let b = try Banc()
        b.resultatTancament = .tancada(500)
        b.lectures = [senseBase([], warpObert: false)]
        await b.obertura.demana(id(100))
        b.llegides = 0
        b.lectures = [senseBase([], warpObert: false), senseBase([], warpObert: false), senseBase([]),
                      senseBase(terminalsNous, sessions: [claudeT1()])]
        await b.obertura.confirmaIObre()
        #expect(b.tancaments.count == 1)
        #expect(b.obertura.resultat == Obertura.Resultat(correcte: true, text: "S'ha obert «W» a Warp: 2 pestanyes, 1 amb Claude."))
    }

    /// Si la finestra que engega Warp no es confirma, el resultat ho diu com qualsevol altra, després de l'espera de Warp
    /// (30 s més 2 s) i de la finestra (30 s), i no es torna a provar: seria duplicar-la.
    @Test func siLaFinestraQueEngegaWarpNoEsConfirmaNoEsTornaAProvar() async throws {
        let b = try Banc()
        b.lectures = [senseBase([], warpObert: false)]
        await b.obertura.demana(id(100))
        let inici = b.ara
        await b.obertura.confirmaIObre()
        #expect(b.ara >= inici + 62 && b.ara < inici + 64)
        #expect(b.engegades == 0 && b.urls.count == 1)
        #expect(b.estatAlDisc.llancaments.last?.estat == .senseConfirmar)
        #expect(b.obertura.resultat == Obertura.Resultat(correcte: false, text: "No s'ha pogut confirmar que s'hagi obert «W»: "
            + "mira si hi ha una finestra nova a Warp. Warp ha obert també una finestra seva, que pots tancar."))
    }

    /// Amb el refresc de l'app, la restauració només és segura si l'ajust s'ha pogut desactivar: si `settings.toml` no para
    /// de canviar, és un dubte, i Warp s'engega buit, com abans. Si es pot, l'URL.
    @Test(arguments: [true, false])
    func ambElRefrescNomesSenseDubte(canvia: Bool) async throws {
        let b = try Banc(refresc: canvia ? ajustQueCanvia : AjustSenseFitxer(senseFitxer: false).entorn)
        b.lectures = [senseBase([], warpObert: false)]
        await b.obertura.demana(id(100))
        #expect(b.proposta?.arrencaAmbFitxer == true, "el full encara no ho sap: no hi ha cap desactivació pendent")
        await b.obertura.confirmaIObre()
        #expect(b.engegades == (canvia ? 1 : 0))
        #expect(b.consentiment.refresc?.pendent == (canvia ? .acabaDeCanviar : nil))
    }

    /// Si Warp restaura la sessió, no hi ha finestra buida, i no se'n parla.
    @Test func siWarpRestauraNoParlaDeLaFinestraBuida() async throws {
        let b = try Banc()
        b.lectures = [lectura([], warpObert: false)]
        await b.obertura.demana(id(100))
        #expect(b.proposta?.warpDesaFinestres == true)
        b.llegides = 0
        b.lectures = [lectura([], warpObert: false), lectura([]), lectura([]), despres]
        await b.obertura.confirmaIObre()
        #expect(b.engegades == 1 && b.urls.count == 1, "amb la restauració activada, Warp s'engega buit, com abans")
        #expect(b.proposta == nil && b.obertura.resultat?.text == "S'ha obert «W» a Warp: 2 pestanyes, 1 amb Claude.")
    }

    /// Ronda 5: sense `settings.toml` i amb Warp tancat, l'app encara no hi ha pogut desactivar la restauració, i Warp
    /// arrencarà amb la de sèrie, activada. El full diu que Warp restaurarà les finestres d'abans, i no que n'obrirà una de
    /// buida; el bàner tampoc no en parla, encara que l'app creï el fitxer mentre Warp arrenca. Amb el fitxer, com sempre.
    @Test(arguments: [true, false])
    func senseFitxerDAjustosWarpRestauraraEnArrencar(senseFitxer: Bool) async throws {
        let ajust = AjustSenseFitxer(senseFitxer: senseFitxer)
        let b = try Banc(refresc: ajust.entorn)
        let refresc = try #require(b.consentiment.refresc)
        refresc.vigila()
        #expect(refresc.pendent == (senseFitxer ? .quanSObriWarp : nil))
        b.lectures = [senseBase([], warpObert: false)]
        await b.obertura.demana(id(100))
        let proposta = try #require(b.proposta)
        #expect(proposta.warpTancat && proposta.warpDesaFinestres == senseFitxer)
        // Decisió 1 (08/11/2026): el full ho diu, i no demana d'obrir Warp primer. «Obre» continua obrint-lo.
        #expect(proposta.arrencaAmbFitxer == !senseFitxer)
        #expect(Obertura.textWarpTancat(restaura: proposta.warpDesaFinestres, arrencaAmbFitxer: proposta.arrencaAmbFitxer)
            == (senseFitxer ? "Warp és tancat: l'app l'obrirà abans. Warp també restaurarà les finestres d'abans, sense Claude."
                : "Warp és tancat: l'app l'obrirà directament amb les pestanyes, i tancarà la finestra buida que Warp obre en arrencar, si la reconeix."))
        b.llegides = 0
        // Mentre Warp arrenca, la vigilància de cada minut el veu obert amb un terminal, i crea el fitxer.
        b.enEngegar = {
            ajust.warpArrencat = true
            refresc.vigila()
        }
        let restaurat = TerminalViu(pid: 500, carpeta: "/Users/prova")
        b.lectures = [senseBase([], warpObert: false), senseBase([], warpObert: false), senseBase([restaurat]),
                      senseBase([restaurat]), senseBase([restaurat] + terminalsNous, sessions: [claudeT1()])]
        await b.obertura.confirmaIObre()
        // Amb el fitxer (la restauració desactivada, sense dubte), Warp l'engega l'URL de la finestra (1.0.1).
        #expect(b.engegades == (senseFitxer ? 1 : 0) && b.urls.count == 1)
        #expect(!ajust.senseFitxer && refresc.pendent == nil, "l'app ha creat el fitxer mentre Warp arrencava")
        #expect(b.obertura.resultat?.text == "S'ha obert «W» a Warp: 2 pestanyes, 1 amb Claude."
            + (senseFitxer ? "" : " Warp ha obert també una finestra seva, que pots tancar."))
    }

    /// Si en arrencar Warp ha restaurat alguna pestanya, el pla canvia: no s'obre res, i es torna al full. El segon «Obre» ja
    /// no obre Warp.
    @Test func siWarpRestauraPestanyesEsTornaAConfirmar() async throws {
        let b = try Banc()
        b.lectures = [lectura([], warpObert: false)]
        await b.obertura.demana(id(100))
        b.llegides = 0
        let ambT1 = lectura([[Llegida(titol: "T1", pane: pane("n"), carpeta: "/x/t1", claude: claudeT1())]])
        b.lectures = [lectura([], warpObert: false), ambT1]
        await b.obertura.confirmaIObre()
        let proposta = try #require(b.proposta)
        #expect(proposta.haCanviat && !proposta.warpTancat)
        #expect(proposta.pla.aObrir.map(\.pestanya.id) == [id(2)])
        #expect(b.engegades == 1 && b.urls.isEmpty && b.fitxersWarp.isEmpty)
    }

    /// El full reprèn la conversa més recent de la carpeta, llegida del disc (D7).
    @Test func elFullRepenLaConversaMesRecent() async throws {
        let b = try Banc()
        let projecte = b.carpeta.appending(path: "projects/-x-t1")
        try FileManager.default.createDirectory(at: projecte, withIntermediateDirectories: true)
        let conversa = "1b2c3d4e-5f60-4a7b-8c9d-0e1f2a3b4c5d"
        try Data((#"{"type":"user","entrypoint":"cli","message":{}}"# + "\n" + #"{"type":"assistant","message":{}}"#).utf8).write(to: projecte.appending(path: conversa + ".jsonl"))
        await b.obertura.demana(id(100))
        let pla = try #require(b.proposta?.pla)
        #expect(pla.aObrir.first?.conversa == .repren(conversa))
        #expect(pla.xifres.reprenen == 1)
    }

    /// Warp es tanca amb el full obert: no s'obre res, i el full torna dient-ho. El segon «Obre» sí que l'obre: amb la
    /// restauració desactivada, amb l'URL de la finestra (1.0.1).
    @Test func siWarpEsTancaAmbElFullObertEsTornaAConfirmar() async throws {
        let b = try Banc()
        b.lectures = [senseBase([])]
        await b.obertura.demana(id(100))
        #expect(b.proposta?.warpTancat == false)
        b.llegides = 0
        b.lectures = [senseBase([], warpObert: false)]
        await b.obertura.confirmaIObre()
        let proposta = try #require(b.proposta)
        #expect(proposta.haCanviat && proposta.warpTancat)
        #expect(b.engegades == 0 && b.urls.isEmpty && b.fitxersWarp.isEmpty)
        await b.obertura.confirmaIObre()
        #expect(b.engegades == 0 && b.urls.count == 1)
    }

    /// Warp és tancat, restaura la sessió i totes les pestanyes hi són: no són «ja obertes». Ho diu, i no obre res.
    @Test func siWarpTancatLesRestauraraNoDiuQueSonObertes() async throws {
        let b = try Banc()
        b.sessions.lliga(panes: [id(1): pane("a"), id(2): pane("b")], shells: [:])
        b.lectures = [lectura([[Llegida(titol: "T1", pane: pane("a"), carpeta: "/x/t1"),
                                Llegida(titol: "T2", pane: pane("b"), carpeta: "/x/t2")]], warpObert: false)]
        await b.obertura.demana(id(100))
        #expect(b.obertura.estat == .noEsPot("Warp és tancat, i en obrir-se restaurarà aquestes pestanyes, sense Claude. "
            + "Obre'l i torna-ho a provar."))
        #expect(b.engegades == 0 && b.urls.isEmpty)
    }

    /// Si `openApplication` no torna (amb un dubte sobre la restauració, l'únic cas en què s'engega Warp buit), el full no es
    /// queda blocat: el límit és el dels 30 s.
    @Test func siObrirWarpNoTornaElFullNoEsQueda() async throws {
        let b = try Banc(refresc: ajustQueCanvia)
        b.lectures = [senseBase([], warpObert: false)]
        b.engegarNoTorna = true
        await b.obertura.demana(id(100))
        await b.obertura.confirmaIObre()
        #expect(b.engegades == 1)
        #expect(b.obertura.estat == .noEsPot("Warp no ha arrencat en 30 s: mira'l i torna-ho a provar."))
        #expect(b.urls.isEmpty && b.fitxersWarp.isEmpty)
    }

    /// Amb la restauració activada, els terminals no acaben l'espera: cal la finestra, que dona el pane de T2, sense Claude.
    /// Sense el pane, el pròxim «Obre» la tornaria a obrir.
    @Test func ambLaRestauracioActivadaEsperaLaFinestra() async throws {
        let b = try Banc()
        var senseFinestra = nomesLaMarca
        senseFinestra.terminals = terminalsNous
        b.lectures = [abans, abans, senseFinestra, despres]
        await b.obertura.demana(id(100))
        await b.obertura.confirmaIObre()
        #expect(b.estatAlDisc.llancaments.last?.estat == .confirmat)
        #expect(b.estatAlDisc.pestanyes[id(2)]?.pane == pane("m"))
    }

    /// Una pestanya de terminal a la carpeta d'inici: amb Warp obert, el seu terminal la confirma, sense els 30 s i el bàner
    /// d'error. Si l'app acaba d'engegar Warp, aquest terminal podria ser el de la finestra buida, i no es confirma.
    @Test func unaPestanyaALaCarpetaDInici() async throws {
        let aInici = Configuracio(plantilla: .habituals, finestres: [
            Finestra(id: id(100), nom: "W", pestanyes: [
                Pestanya(id: id(1), titol: "T", carpeta: "/Users/prova", claude: ClaudePestanya(activat: false)),
            ]),
        ])
        let shell = TerminalViu(pid: 9, carpeta: "/Users/prova")

        let obert = try Banc(configuracio: aInici)
        obert.lectures = [senseBase([]), senseBase([]), senseBase([shell])]
        await obert.obertura.demana(id(100))
        await obert.obertura.confirmaIObre()
        #expect(obert.estatAlDisc.llancaments.last?.estat == .confirmat)
        #expect(obert.obertura.resultat?.correcte == true)

        let tancat = try Banc(configuracio: aInici)
        tancat.lectures = [senseBase([], warpObert: false)]
        await tancat.obertura.demana(id(100))
        tancat.llegides = 0
        tancat.lectures = [senseBase([], warpObert: false), senseBase([], warpObert: false), senseBase([]), senseBase([]),
                           senseBase([shell])]
        await tancat.obertura.confirmaIObre()
        #expect(tancat.urls.count == 1)
        #expect(tancat.estatAlDisc.llancaments.last?.estat == .senseConfirmar)
    }

    /// Si no es pot obrir Warp, o no arrenca en 30 s, no s'escriu cap fitxer ni es demana res (amb un dubte sobre la
    /// restauració, l'únic cas en què s'engega Warp buit).
    @Test func siWarpNoSObreNoObreRes() async throws {
        let b = try Banc(refresc: ajustQueCanvia)
        b.lectures = [senseBase([], warpObert: false)]
        b.fallaEngegar = NoObre()
        await b.obertura.demana(id(100))
        await b.obertura.confirmaIObre()
        #expect(b.obertura.estat == .noEsPot("No s'ha pogut obrir Warp: Warp no respon"))
        #expect(b.urls.isEmpty && b.fitxersWarp.isEmpty && b.estatAlDisc.llancaments.isEmpty)
    }

    @Test func siWarpNoArrencaNoObreRes() async throws {
        let b = try Banc(refresc: ajustQueCanvia)
        b.lectures = [senseBase([], warpObert: false)]
        await b.obertura.demana(id(100))
        let inici = b.ara
        await b.obertura.confirmaIObre()
        #expect(b.obertura.estat == .noEsPot("Warp no ha arrencat en 30 s: mira'l i torna-ho a provar."))
        #expect(b.ara >= inici + 30)
        #expect(b.engegades == 1 && b.urls.isEmpty && b.fitxersWarp.isEmpty && b.estatAlDisc.llancaments.isEmpty)
    }

    /// Warp obert: «Obre» no el torna a obrir.
    @Test func ambWarpObertNoLObre() async throws {
        let b = try Banc()
        await b.obertura.demana(id(100))
        b.llegides = 0
        b.lectures = [abans, despres]
        await b.obertura.confirmaIObre()
        #expect(b.engegades == 0 && b.urls.count == 1)
    }

    // MARK: La restauració de sessió desactivada (0.22.0)

    /// El cas real (05/11/2026): Warp no desa les finestres, però cada pestanya té el seu terminal nou. Es
    /// confirma de seguida, i no als 30 s amb «No s'ha pogut reconèixer la finestra nova».
    @Test func senseFinestresEsConfirmaPelsTerminals() async throws {
        let b = try Banc()
        b.lectures = [senseBase([])]
        await b.obertura.demana(id(100))
        #expect(b.proposta?.warpDesaFinestres == false && b.proposta?.warpTancat == false)
        b.llegides = 0
        let inici = b.ara
        b.lectures = [senseBase([]), senseBase(terminalsNous, sessions: [claudeT1()])]
        await b.obertura.confirmaIObre()
        #expect(b.ara < inici + 2)
        let llancament = try #require(b.estatAlDisc.llancaments.last)
        #expect(llancament.estat == .confirmat && llancament.esborrat)
        #expect(b.fitxersWarp.isEmpty)
        #expect(b.estatAlDisc.pestanyes[id(1)]?.pane == pane("n"))
        #expect(b.estatAlDisc.pestanyes[id(1)]?.sessio == "s-nova")
        #expect(b.obertura.resultat == Obertura.Resultat(correcte: true, text: "S'ha obert «W» a Warp: 2 pestanyes, 1 amb Claude."))
    }

    /// Decisió 6 d'en David (08/11/2026): amb una carpeta de prova (sense refresc) i un Warp Stable que encara no ha desat res
    /// (`warpSenseBase`), «Obre a Warp…» obre pels processos, com amb la restauració desactivada, en lloc de fallar. Amb Warp
    /// obert, i amb Warp tancat (l'engega l'URL de la finestra, 1.0.1).
    @Test(arguments: [true, false])
    func ambUnaCarpetaDeProvaISenseLaBaseObrePelsProcessos(warpObert: Bool) async throws {
        let b = try Banc()
        #expect(b.consentiment.refresc == nil && b.consentiment.potContinuar, "com amb una carpeta de prova")
        b.lectures = [senseLaBaseDeWarp(senseBase([], warpObert: warpObert))]
        await b.obertura.demana(id(100))
        let proposta = try #require(b.proposta)
        #expect(proposta.pla.aObrir.count == 2 && proposta.warpTancat == !warpObert && !proposta.warpDesaFinestres)
        b.llegides = 0
        let buida = TerminalViu(pid: 500, carpeta: "/Users/prova")
        b.lectures = (warpObert ? [senseBase([]), senseBase(terminalsNous, sessions: [claudeT1()])]
            : [senseBase([], warpObert: false), senseBase([], warpObert: false), senseBase([buida]), senseBase([buida]),
               senseBase([buida] + terminalsNous, sessions: [claudeT1()])]).map(senseLaBaseDeWarp)
        await b.obertura.confirmaIObre()
        #expect(b.engegades == 0 && b.urls.count == 1)
        #expect(b.estatAlDisc.llancaments.last?.estat == .confirmat)
        #expect(b.estatAlDisc.pestanyes[id(1)]?.pane == pane("n"))
        #expect(b.obertura.resultat?.correcte == true, "\(b.obertura.resultat?.text ?? "")")
    }

    /// 0.34.0: la pestanya de terminal (T2) desa el seu shell en obrir-se, i a la vegada següent és oberta: no se n'obre cap
    /// més. Les lectures de cada minut no el perden. Si Warp es reinicia, el shell nou no és el mateix (encara que tingués el
    /// mateix pid), i es torna a obrir.
    @Test func laPestanyaDeTerminalNoEsTornaAObrir() async throws {
        let b = try Banc()
        let hora = IniciProces(segons: 1_793_750_000, microsegons: 7)
        let ambShell = [terminalsNous[0], TerminalViu(pid: 602, carpeta: "/x/t2", inici: hora)]
        b.lectures = [senseBase([])]
        await b.obertura.demana(id(100))
        b.llegides = 0
        b.lectures = [senseBase([]), senseBase(ambShell, sessions: [claudeT1()])]
        await b.obertura.confirmaIObre()
        #expect(b.obertura.resultat?.correcte == true)
        #expect(b.estatAlDisc.pestanyes[id(2)]?.shell == ShellRecordat(pid: 602, inici: hora))
        #expect(b.estatAlDisc.pestanyes[id(1)]?.shell == nil, "una pestanya amb Claude es reconeix per la marca")

        // Una lectura de cada minut, i tornar a obrir: totes dues pestanyes ja són obertes.
        b.sessions.actualitza(amb: senseBase(ambShell, sessions: [claudeT1()]), configuracio: b.editor.configuracio)
        b.llegides = 0
        b.lectures = [senseBase(ambShell, sessions: [claudeT1()])]
        await b.obertura.demana(id(100))
        let proposta = try #require(b.proposta)
        #expect(proposta.pla.aObrir.isEmpty)
        #expect(proposta.pla.obertes.map(\.on) == [.marca(lloc: nil), .shellViu(ambClaude: false)])
        b.obertura.cancela()

        // Warp reiniciat: un shell amb el mateix pid, però començat més tard, no és el de T2.
        let reiniciat = TerminalViu(pid: 602, carpeta: "/x/t2", inici: IniciProces(segons: hora.segons + 3600, microsegons: 7))
        b.lectures = [senseBase([reiniciat])]
        await b.obertura.demana(id(100))
        #expect(b.proposta?.pla.aObrir.map(\.pestanya.id) == [id(1), id(2)])
    }

    /// Sortir de l'app a mig obrir també desa el shell que ja s'ha vist.
    @Test func enSortirDesaElShell() async throws {
        let b = try Banc()
        let hora = IniciProces(segons: 1_793_750_000, microsegons: 7)
        b.lectures = [senseBase([])]
        await b.obertura.demana(id(100))
        b.llegides = 0
        // El Claude de T1 encara no ha arrencat: s'espera, i mentrestant l'app surt.
        b.lectures = [senseBase([]), senseBase([TerminalViu(pid: 601, carpeta: "/x/t1"),
                                                TerminalViu(pid: 602, carpeta: "/x/t2", inici: hora)])]
        var desat: EstatApp?
        b.abansDeLlegir = { [unowned b] n in
            guard n == 3, desat == nil else { return }
            b.obertura.enSortir()
            desat = b.estatAlDisc
        }
        await b.obertura.confirmaIObre()
        #expect(desat?.pestanyes[id(2)]?.shell == ShellRecordat(pid: 602, inici: hora))
    }

    /// Els terminals que ja hi eren no confirmen res, encara que siguin a la mateixa carpeta.
    @Test func elsTerminalsDAbansNoConfirmen() async throws {
        let b = try Banc()
        let vells = [TerminalViu(pid: 1, carpeta: "/x/t1"), TerminalViu(pid: 2, carpeta: "/x/t2")]
        b.lectures = [senseBase(vells)]
        await b.obertura.demana(id(100))
        await b.obertura.confirmaIObre()
        #expect(b.estatAlDisc.llancaments.last?.estat == .senseConfirmar)
        #expect(b.obertura.resultat?.correcte == false)
    }

    /// Un Claude que s'atura a preguntar: la finestra es confirma, i el bàner diu quin no ha arrencat.
    @Test func unClaudeAturatEsConfirmaIHoDiu() async throws {
        let b = try Banc()
        b.lectures = [senseBase([])]
        await b.obertura.demana(id(100))
        b.llegides = 0
        b.lectures = [senseBase([]), senseBase(terminalsNous)]
        await b.obertura.confirmaIObre()
        #expect(b.estatAlDisc.llancaments.last?.estat == .confirmat)
        #expect(b.estatAlDisc.pestanyes[id(1)]?.pane == pane("n"), "el pane surt del procés, sense la sessió")
        #expect(b.obertura.resultat == Obertura.Resultat(
            correcte: false, text: "S'ha obert «W» a Warp: 2 pestanyes, 1 amb Claude. Claude encara no ha arrencat a «T1»: mira-ho a Warp."))
    }

    /// Si entre el full i «Obre» Warp canvia el que s'obriria, no s'obre: es torna a mostrar el full.
    @Test func siWarpCanviaEsTornaAConfirmar() async throws {
        let b = try Banc()
        await b.obertura.demana(id(100))
        // Mentrestant, T1 s'ha obert (un Claude amb la seva marca).
        b.lectures = [despres]
        await b.obertura.confirmaIObre()
        let proposta = try #require(b.proposta)
        #expect(proposta.haCanviat)
        #expect(proposta.pla.aObrir.map(\.pestanya.id) == [id(2)])
        #expect(b.urls.isEmpty && b.fitxersWarp.isEmpty)
    }

    /// Sense la finestra nova als 30 s: s'esborra igualment, i es diu.
    @Test func senseConfirmacioEsborraIgualment() async throws {
        let b = try Banc()
        await b.obertura.demana(id(100))
        await b.obertura.confirmaIObre()
        #expect(b.urls.count == 1)
        #expect(b.fitxersWarp.isEmpty)
        let llancament = try #require(b.estatAlDisc.llancaments.last)
        #expect(llancament.estat == .senseConfirmar && llancament.esborrat && llancament.segons == 30)
        #expect(b.llegides == 2 + 60, "el full, la comprovació i una lectura cada 0,5 s")
        #expect(b.obertura.resultat?.correcte == false)
        #expect(b.obertura.resultat?.text.hasPrefix("No s'ha pogut confirmar que s'hagi obert «W»") == true)
    }

    /// Si Warp no l'obre, el fitxer s'esborra de seguida.
    @Test func siNoEsPotObrirEsborraElFitxer() async throws {
        let b = try Banc()
        b.fallaObrir = NoObre()
        await b.obertura.demana(id(100))
        await b.obertura.confirmaIObre()
        #expect(b.fitxersWarp.isEmpty)
        let llancament = try #require(b.estatAlDisc.llancaments.last)
        #expect(llancament.estat == .error && llancament.esborrat)
        #expect(b.obertura.resultat == Obertura.Resultat(correcte: false, text: "No s'ha pogut obrir «W» a Warp: Warp no respon"))
        #expect(b.llegides == 2, "no s'espera cap finestra")
    }

    /// Cancel·lar no deixa res; i un `estat.json` d'una versió més nova no deixa ni començar.
    @Test func cancelaIBloqueig() async throws {
        let b = try Banc()
        await b.obertura.demana(id(100))
        b.obertura.cancela()
        #expect(b.obertura.estat == .cap)
        await b.obertura.confirmaIObre()
        #expect(b.urls.isEmpty && b.fitxersWarp.isEmpty && b.estatAlDisc.llancaments.isEmpty)

        let bloquejat = try Banc(estat: Data(#"{"versio": 9}"#.utf8))
        #expect(!bloquejat.obertura.potObrir(id(100)))
        #expect(!bloquejat.editor.potObrir(id(100)))
        await bloquejat.obertura.demana(id(100))
        #expect(bloquejat.obertura.estat == .cap && bloquejat.llegides == 0)
    }

    /// En arrencar: el fitxer d'un llançament que va quedar a mig fer s'esborra, i es diu a `estat.json`.
    @Test func netejaEnArrencar() async throws {
        let fitxer = try LaunchConfigWarp.genera(pestanyes: [PestanyaYAML(titol: "T", carpeta: "/x", exec: nil)],
                                                 llancament: id(600))
        var estat = EstatApp()
        estat.desa(Llancament(id: id(600), fitxer: fitxer.nomFitxer, mida: fitxer.mida, creat: t0, finestra: id(100),
                              pestanyes: [id(2)], estat: .pendent))
        let b = try Banc(estat: try estat.json())
        _ = try b.warp.escriu(fitxer)
        b.obertura.netejaEnArrencar()
        #expect(b.fitxersWarp.isEmpty)
        let llancament = try #require(b.estatAlDisc.llancaments.last)
        #expect(llancament.esborrat && llancament.estat == .senseConfirmar)
    }

    /// D-P4: sense el consentiment, en arrencar no es toca la carpeta de Warp; en acceptar, sí.
    @Test func senseConsentimentNoNeteja() async throws {
        let fitxer = try LaunchConfigWarp.genera(pestanyes: [PestanyaYAML(titol: "T", carpeta: "/x", exec: nil)],
                                                 llancament: id(600))
        var estat = EstatApp()
        estat.desa(Llancament(id: id(600), fitxer: fitxer.nomFitxer, mida: fitxer.mida, creat: t0, finestra: id(100),
                              pestanyes: [id(2)], estat: .pendent))
        let b = try Banc(estat: try estat.json(), consentiment: false)
        _ = try b.warp.escriu(fitxer)
        b.obertura.netejaEnArrencar()
        #expect(b.fitxersWarp == [fitxer.nomFitxer])
        #expect(b.estatAlDisc.llancaments.last?.esborrat == false)
        b.consentiment.accepta()
        b.obertura.netejaEnArrencar()
        #expect(b.fitxersWarp.isEmpty)
    }

    /// El Claude de T1 surt abans que Warp desi la finestra: el fitxer s'esborra de seguida, però s'espera la finestra
    /// per lligar també T2, que és només terminal (revisió de la 0.20.0).
    @Test func laMarcaAbansQueLaFinestra() async throws {
        let b = try Banc()
        await b.obertura.demana(id(100))
        b.lectures = [abans, abans, nomesLaMarca, despres]
        await b.obertura.confirmaIObre()
        #expect(b.fitxersEnLlegir == [0, 0, 1, 0], "esborrat en veure la marca")
        let estat = b.estatAlDisc
        #expect(estat.pestanyes[id(1)]?.pane == pane("n") && estat.pestanyes[id(1)]?.sessio == "s-nova")
        #expect(estat.pestanyes[id(2)]?.pane == pane("m"))
        let llancament = try #require(estat.llancaments.last)
        #expect(llancament.estat == .confirmat && llancament.esborrat && llancament.segons == 1.0)
        #expect(b.obertura.resultat?.correcte == true)

        // Si la finestra no arriba mai: la marca sola no la confirma, i es diu.
        let c = try Banc()
        await c.obertura.demana(id(100))
        c.lectures = [abans, abans, nomesLaMarca]
        await c.obertura.confirmaIObre()
        #expect(c.llegides == 2 + 60)
        #expect(c.estatAlDisc.llancaments.last?.estat == .senseConfirmar)
        #expect(c.estatAlDisc.pestanyes[id(1)]?.pane == pane("n"), "el pane de la marca sí que és segur")
        #expect(c.obertura.resultat == Obertura.Resultat(correcte: false, text: "No s'ha pogut reconèixer la finestra nova "
            + "de «W» (s'ha vist Claude a 1 de 1 pestanya): mira-la a Warp abans de tornar-la a obrir."))
    }

    /// La finestra nova, però el Claude de T1 no arrenca: s'espera fins als 30 s, i es diu. Si es tanca la finestra i
    /// es torna a obrir, T1 torna a reprendre la seva conversa (no en comença una de nova, que la hi faria perdre).
    @Test func senseElClaudeEsperaIHoDiu() async throws {
        let conversa = "1b2c3d4e-5f60-4a7b-8c9d-0e1f2a3b4c5d"
        let b = try Banc(estat: try EstatApp(pestanyes: [id(1): VincleEstat(sessio: conversa, origen: .importacio, vista: t0)])
            .json())
        let projecte = b.carpeta.appending(path: "projects/-x-t1")
        try FileManager.default.createDirectory(at: projecte, withIntermediateDirectories: true)
        try Data().write(to: projecte.appending(path: conversa + ".jsonl"))
        await b.obertura.demana(id(100))
        #expect(b.proposta?.pla.aObrir.first?.conversa == .repren(conversa))
        b.lectures = [abans, abans, despresSenseClaude]
        await b.obertura.confirmaIObre()
        #expect(b.llegides == 2 + 60)
        #expect(b.fitxersEnLlegir[2] == 1 && b.fitxersEnLlegir[3...].allSatisfy { $0 == 0 }, "esborrat en veure la finestra")
        let llancament = try #require(b.estatAlDisc.llancaments.last)
        #expect(llancament.estat == .confirmat && llancament.segons == 0.5)
        #expect(b.obertura.resultat == Obertura.Resultat(correcte: false, text: "S'ha obert «W» a Warp: 2 pestanyes, 1 amb "
            + "Claude. Claude encara no ha arrencat a «T1»: mira-ho a Warp."))

        b.obertura.descartaResultat()
        b.lectures = [abans]
        await b.obertura.demana(id(100))
        #expect(b.proposta?.pla.aObrir.first?.conversa == .repren(conversa))
    }

    /// Una altra pestanya (U1, a «V») recorda la mateixa conversa que T1. Mentre no es vegi el Claude de T1, U1 compta
    /// com a oberta (R9); en quant es veu, o als 10 min, ja no.
    @Test func unaConversaEnCursNoEsReprenDuesVegades() async throws {
        let conversa = "1b2c3d4e-5f60-4a7b-8c9d-0e1f2a3b4c5d"
        var config = configuracio
        config.finestres.append(Finestra(id: id(300), nom: "V", pestanyes: [
            Pestanya(id: id(3), titol: "U1", carpeta: "/x/t1", claude: .habituals),
        ]))
        let estat = EstatApp(pestanyes: [id(1): VincleEstat(sessio: conversa, origen: .importacio, vista: t0),
                                         id(3): VincleEstat(sessio: conversa, origen: .pane, vista: t0)])
        func banc() throws -> Banc {
            let b = try Banc(estat: try estat.json(), configuracio: config)
            let projecte = b.carpeta.appending(path: "projects/-x-t1")
            try FileManager.default.createDirectory(at: projecte, withIntermediateDirectories: true)
            try Data().write(to: projecte.appending(path: conversa + ".jsonl"))
            return b
        }
        let b = try banc()
        await b.obertura.demana(id(100))
        b.lectures = [abans, abans, despresSenseClaude]
        await b.obertura.confirmaIObre()
        b.obertura.descartaResultat()

        await b.obertura.demana(id(300))
        #expect(b.proposta?.pla.obertes.map(\.on) == [.conversaEnCurs])
        #expect(b.proposta?.pla.aObrir.isEmpty == true)
        b.obertura.cancela()

        // El Claude de T1 surt (i després es tanca): U1 ja no està en curs.
        var ambClaude = despresSenseClaude
        ambClaude.finestres[1].pestanyes[0].panes[0].claude = claudeT1()
        b.llegides = 0
        b.lectures = [ambClaude, abans]
        await b.obertura.demana(id(300))
        #expect(b.proposta?.pla.obertes.map(\.on) != [.conversaEnCurs])
        b.obertura.cancela()
        await b.obertura.demana(id(300))
        #expect(b.proposta?.pla.aObrir.first?.conversa == .repren(conversa))
        b.obertura.cancela()

        // Si no se'n veu mai el Claude: als 10 min.
        let c = try banc()
        await c.obertura.demana(id(100))
        c.lectures = [abans, abans, despresSenseClaude]
        await c.obertura.confirmaIObre()
        c.obertura.descartaResultat()
        c.ara += 10 * 60
        await c.obertura.demana(id(300))
        #expect(c.proposta?.pla.aObrir.first?.conversa == .repren(conversa))
    }

    /// 1.1.11: el mateix amb Codex. T1 (de Codex) reprèn la conversa X; mentre no es vegi el seu Codex, U1 (de Codex, a «V»),
    /// que també recorda X, compta com a oberta i no la reprèn. En quant es veu el Codex de T1, ja no. Abans, només hi
    /// entraven les de Claude, i dues obertures seguides reprenien la mateixa X.
    @Test func unaConversaDeCodexEnCursNoEsReprenDuesVegades() async throws {
        let conversa = "0199a000-0000-7000-8000-000000000001"
        var codex = ClaudePestanya.habituals
        codex.activat = false
        let config = Configuracio(plantilla: .habituals, finestres: [
            Finestra(id: id(100), nom: "W", pestanyes: [
                Pestanya(id: id(1), titol: "T1", carpeta: "/x/t1", claude: codex, codex: CodexPestanya()),
                Pestanya(id: id(2), titol: "T2", carpeta: "/x/t2", claude: ClaudePestanya(activat: false)),
            ]),
            Finestra(id: id(300), nom: "V", pestanyes: [
                Pestanya(id: id(3), titol: "U1", carpeta: "/x/t1", claude: codex, codex: CodexPestanya()),
            ]),
        ])
        let estat = EstatApp(pestanyes: [id(1): VincleEstat(origen: .marca, vista: t0, sessioCodex: conversa),
                                         id(3): VincleEstat(origen: .marca, vista: t0, sessioCodex: conversa)])
        let b = try Banc(estat: try estat.json(), configuracio: config)
        // La conversa, guardada (només la primera línia, inventada).
        let dia = b.carpeta.appending(path: "codex-sessions/2026/11/04")
        try FileManager.default.createDirectory(at: dia, withIntermediateDirectories: true)
        let meta = #"{"type":"session_meta","payload":{"id":"\#(conversa)","timestamp":"2026-11-04T00:00:00Z","cwd":"/x/t1","originator":"codex-tui"}}"#
        try Data((meta + "\n").utf8).write(to: dia.appending(path: "rollout-2026-11-04T00-00-00-\(conversa).jsonl"))

        await b.obertura.demana(id(100))
        #expect(b.proposta?.pla.aObrir.first?.conversa == .repren(conversa))
        b.lectures = [abans, abans, despresSenseClaude]
        await b.obertura.confirmaIObre()
        #expect(b.obertura.resultat?.text.contains("Codex encara no ha arrencat a «T1»") == true, "\(b.obertura.resultat?.text ?? "")")
        #expect(b.obertura.teConversesEnCurs)
        b.obertura.descartaResultat()

        await b.obertura.demana(id(300))
        #expect(b.proposta?.pla.obertes.map(\.on) == [.conversaEnCurs])
        #expect(b.proposta?.pla.obertes.first?.descripcio
            == "una altra pestanya acaba de reprendre la seva conversa (el Codex encara no s'ha vist)")
        #expect(b.proposta?.pla.aObrir.isEmpty == true)
        b.obertura.cancela()

        // El Codex de T1 arrenca, amb la seva marca: U1 ja no està en curs.
        var ambCodex = despresSenseClaude
        ambCodex.sessionsCodex = [SessioCodex(pid: 88, sessionId: conversa, carpeta: "/x/t1", iniciada: b.ara, ordre: ["codex"],
                                              paneUUID: pane("n"), dinsDeWarp: true, marca: id(1))]
        b.obertura.enLlegir(ambCodex)
        #expect(!b.obertura.teConversesEnCurs)
    }

    /// Actualització automàtica (docs/disseny.md, secció 11, 3.2): les converses en curs bloquegen el reinici, però per data.
    @Test func teConversesEnCursEsPerData() async throws {
        let conversa = "1b2c3d4e-5f60-4a7b-8c9d-0e1f2a3b4c5d"
        func banc() async throws -> Banc {
            let estat = EstatApp(pestanyes: [id(1): VincleEstat(sessio: conversa, origen: .importacio, vista: t0)])
            let b = try Banc(estat: try estat.json())
            let projecte = b.carpeta.appending(path: "projects/-x-t1")
            try FileManager.default.createDirectory(at: projecte, withIntermediateDirectories: true)
            try Data().write(to: projecte.appending(path: conversa + ".jsonl"))
            await b.obertura.demana(id(100))
            b.lectures = [abans, abans, despresSenseClaude]
            return b
        }

        let b = try await banc()
        #expect(!b.obertura.teConversesEnCurs, "abans d'obrir no n'hi ha cap")
        await b.obertura.confirmaIObre()
        #expect(b.obertura.teConversesEnCurs, "la finestra s'ha vist, però encara no el seu Claude")

        // Sense veure mai el Claude i sense cridar `conversesRecents()`: als 10 min deixa de ser cert. L'hora és la del llançament.
        let desDe = try #require(b.estatAlDisc.llancaments.last?.creat)
        b.ara = desDe + PlaObertura.tempsDarrerLlancament - 1
        #expect(b.obertura.teConversesEnCurs)
        b.ara = desDe + 601
        #expect(!b.obertura.teConversesEnCurs)

        // Amb el rellotge molt enrere tampoc no queda cert: esperaria fins que tornés a arribar a aquella hora.
        b.ara = desDe - 30 * 86_400
        #expect(!b.obertura.teConversesEnCurs)
        b.ara = desDe - PlaObertura.tempsDarrerLlancament + 1
        #expect(b.obertura.teConversesEnCurs, "uns segons enrere, encara és en curs")

        // Si es veu el Claude abans, deixa de ser cert de seguida.
        let c = try await banc()
        await c.obertura.confirmaIObre()
        #expect(c.obertura.teConversesEnCurs)
        var ambClaude = despresSenseClaude
        ambClaude.finestres[1].pestanyes[0].panes[0].claude = claudeT1()
        c.obertura.enLlegir(ambClaude)
        #expect(!c.obertura.teConversesEnCurs)
    }

    /// Mentre s'aplica una actualització, no es comença a obrir res.
    @Test func ambUnaActualitzacioAplicantNoEsPotObrir() throws {
        let b = try Banc()
        #expect(b.obertura.potObrir(id(100)) && b.obertura.potObrirTot)
        let aplicant = Bandera(false)
        b.obertura.aplicantActualitzacio = { aplicant.valor }
        #expect(b.obertura.potObrir(id(100)) && b.obertura.potObrirTot)
        aplicant.valor = true
        #expect(!b.obertura.potObrir(id(100)))
        #expect(!b.obertura.potObrirTot)
        aplicant.valor = false
        #expect(b.obertura.potObrir(id(100)) && b.obertura.potObrirTot)
    }

    /// Preparant o obrint finestres, l'app no es reinicia. Amb un full que només espera el clic, tampoc, però per un altre motiu.
    @Test func quanEstaObrint() throws {
        let b = try Banc()
        #expect(!b.obertura.estaObrint)
        b.obertura.estat = .preparantTot(UUID())
        #expect(b.obertura.estaObrint)
        b.obertura.estat = .preparant("Prova", UUID())
        #expect(b.obertura.estaObrint)
        b.obertura.estat = .noEsPot("no")
        #expect(!b.obertura.estaObrint && b.obertura.mostraFull)
    }

    /// «Actualitza l'estat de Warp» activa la restauració de Warp (D19): mentre s'obre res a Warp, Warp podria arrencar amb l'ajust
    /// activat, i mentre s'aplica una actualització, l'app sortiria a mig refresc. Amb un full que només espera el clic, sí.
    @Test func actualitzaLEstatNoEsPotMentreSObreNiSActualitza() async throws {
        let b = try Banc()
        let warp = EstatWarp(lector: { abans })
        let ordre = OrdreActualitzaWarp(warp: warp, consentiment: b.consentiment, obertura: b.obertura)
        let aplicant = Bandera(false)
        b.obertura.aplicantActualitzacio = { aplicant.valor }
        #expect(ordre.potExecutar)

        for obrint: Obertura.Estat in [.preparant("Prova", UUID()), .preparantTot(UUID())] {
            b.obertura.estat = obrint
            #expect(!ordre.potExecutar, "\(obrint)")
            await ordre.executa()
            #expect(warp.estat == .senseLlegir, "si el clic arriba igualment, no fa res")
        }

        b.obertura.estat = .cap
        aplicant.valor = true
        #expect(!ordre.potExecutar, "aplicant")
        await ordre.executa()
        #expect(warp.estat == .senseLlegir, "si el clic arriba igualment, no fa res")

        aplicant.valor = false
        b.obertura.estat = .noEsPot("no")
        #expect(ordre.potExecutar)
        await ordre.executa()
        #expect(warp.estat != .senseLlegir)
    }

    /// Importar també activa la restauració de Warp (D19), i el menú Arxiu i l'estat buit obren el full amb la mateixa ordre
    /// (`demanaImportar`). No mentre s'obre res a Warp ni s'aplica una actualització; i tampoc amb el full d'obrir a la vista,
    /// encara que només esperi el clic: «Obre» començaria a obrir amb la lectura a mig fer.
    @Test func importarNoEsPotMentreSObreNiSActualitza() async throws {
        let b = try Banc()
        let aplicant = Bandera(false)
        b.obertura.aplicantActualitzacio = { aplicant.valor }
        #expect(b.editor.potImportar)

        await b.obertura.demana(id(100))
        let proposta = try #require(b.proposta)
        for estat: Obertura.Estat in [.preparant("W", UUID()), .preparantTot(UUID()), .confirmant(proposta),
                                      .obrint(proposta, .comprovant), .noEsPot("no")] {
            b.obertura.estat = estat
            #expect(!b.editor.potImportar, "\(estat)")
            b.editor.demanaImportar()
            #expect(!b.editor.demanaImportacio, "si el clic arriba igualment, no fa res: \(estat)")
        }

        b.obertura.estat = .cap
        aplicant.valor = true
        #expect(!b.editor.potImportar, "aplicant")
        b.editor.demanaImportar()
        #expect(!b.editor.demanaImportacio, "si el clic arriba igualment, no fa res")

        aplicant.valor = false
        #expect(b.editor.potImportar)
        b.editor.demanaImportar()
        #expect(b.editor.demanaImportacio)
        #expect(!b.editor.potImportar, "ja és obert")
    }

    /// El botó de l'estat buit: sense configuració no hi ha res per obrir, però una actualització sí que es pot estar aplicant.
    @Test func senseConfiguracioTampocNoEsPotImportarMentreSActualitza() throws {
        let b = try Banc()
        let magatzem = MagatzemConfiguracio(carpeta: b.carpeta.appending(path: "config"), inici: "/Users/prova")
        try FileManager.default.removeItem(at: magatzem.fitxer)
        b.editor.carrega()
        #expect(b.editor.estat == .senseConfiguracio && b.editor.potImportar)

        let aplicant = Bandera(true)
        b.obertura.aplicantActualitzacio = { aplicant.valor }
        #expect(!b.editor.potImportar)
        b.editor.demanaImportar()
        #expect(!b.editor.demanaImportacio, "si el clic arriba igualment, no fa res")

        aplicant.valor = false
        b.editor.demanaImportar()
        #expect(b.editor.demanaImportacio)
    }

    /// El full d'importar llegeix Warp en obrir-se i amb dos botons (`potLlegir`). Si en obrir-se no pot, ho diu i no es queda
    /// llegint; si ja mostra una previsualització, la previsualització es queda.
    @Test func elFullDImportarNoLlegeixMentreSObreNiSActualitza() async throws {
        let b = try Banc()
        let lectures = ComptaLectures()
        let warp = EstatWarp(lector: {
            lectures.suma()
            return abans
        })
        let full = try #require(FullImportacio(editor: b.editor, warp: warp))
        let aplicant = Bandera(false)
        b.obertura.aplicantActualitzacio = { aplicant.valor }
        #expect(full.potLlegir)

        b.obertura.estat = .preparant("W", UUID())
        #expect(!full.potLlegir)
        await full.llegeix()
        #expect(full.estat == .error(FullImportacio.motiuNoEsPotLlegir), "en obrir-se, no es queda llegint")
        #expect(lectures.valor == 0 && warp.estat == .senseLlegir)

        b.obertura.estat = .cap
        #expect(full.potLlegir)
        await full.llegeix()
        let previsualitzada = try #require(full.importacio)
        #expect(lectures.valor == 1)

        aplicant.valor = true
        #expect(!full.potLlegir)
        await full.llegeix()
        #expect(full.importacio == previsualitzada, "la previsualització es queda")
        #expect(lectures.valor == 1, "si el clic arriba igualment, no llegeix")

        aplicant.valor = false
        b.obertura.estat = .preparantTot(UUID())
        #expect(!full.potLlegir)
        await full.llegeix()
        #expect(full.importacio == previsualitzada && lectures.valor == 1)
    }

    /// «Lliga amb Warp…» també llegeix Warp amb les finestres (D19). El full d'obrir ja l'impedia; una actualització que s'aplica,
    /// no. I, amb el full de lligar a la vista, no es pot importar.
    @Test func lligarNoEsPotMentreSActualitza() async throws {
        let b = try Banc()
        var llegides = 0
        let lligam = Lligam(editor: b.editor, sessions: b.sessions, inici: "/Users/prova", llegeix: {
            llegides += 1
            return .success(abans)
        }, ambRefresc: { false })
        let aplicant = Bandera(false)
        b.obertura.aplicantActualitzacio = { aplicant.valor }
        #expect(lligam.potLligar)

        aplicant.valor = true
        #expect(!lligam.potLligar)
        await lligam.demana()
        #expect(lligam.estat == .cap && llegides == 0, "si el clic arriba igualment, no fa res")

        aplicant.valor = false
        #expect(lligam.potLligar)
        await lligam.demana()
        #expect(lligam.mostraFull && llegides == 1)

        b.editor.lligam = lligam
        #expect(!b.editor.potImportar)
        lligam.cancela()
        #expect(b.editor.potImportar)
    }

    /// Amb el full d'importar obert, el menú de la icona encara es podia fer servir: la lectura del full activa la restauració de
    /// Warp (D19), i no pot coincidir amb una obertura. Tampoc amb les altres vies: totes passen per `potObrir` i `potObrirTot`.
    @Test func ambElFullDImportarObertNoEsComencaAObrir() async throws {
        let b = try Banc()
        #expect(b.editor.potObrir(id(100)) && b.editor.potObrirTot)

        b.editor.demanaImportacio = true
        #expect(!b.obertura.potObrir(id(100)))
        #expect(!b.obertura.potObrirTot)
        #expect(!b.editor.potObrir(id(100)) && !b.editor.potObrirTot)
        await b.obertura.demana(id(100))
        await b.obertura.demanaTot()
        #expect(b.obertura.estat == .cap && b.llegides == 0, "si el clic arriba igualment, no fa res")

        b.editor.demanaImportacio = false
        #expect(b.editor.potObrir(id(100)) && b.editor.potObrirTot)
    }

    /// Una pestanya tancada fa menys d'1 minut (el seu Claude encara és viu): el full ho diu, i no s'obre res.
    @Test func ambUnaPestanyaTancadaFaPocNoSObre() async throws {
        let b = try Banc()
        var tancada = abans
        tancada.sessionsSensePestanya = [claudeT1(pane: pane("z"))]
        b.lectures = [tancada]
        await b.obertura.demana(id(100))
        let proposta = try #require(b.proposta)
        #expect(proposta.pla.motiuEspera != nil && proposta.pla.aObrir.map(\.pestanya.id) == [id(2)])
        await b.obertura.confirmaIObre()
        #expect(b.urls.isEmpty && b.fitxersWarp.isEmpty && b.proposta != nil)
    }

    /// Sortir de l'app a mig obrir: el fitxer s'esborra abans de sortir, i el llançament queda sense confirmar.
    @Test func enSortirEsborraElFitxer() async throws {
        let b = try Banc()
        await b.obertura.demana(id(100))
        var enSortir: (fitxers: [String], llancament: Llancament?)?
        b.mentreObre = { [unowned b] in
            b.obertura.enSortir()
            enSortir = (b.fitxersWarp, b.estatAlDisc.llancaments.last)
        }
        await b.obertura.confirmaIObre()
        #expect(enSortir?.fitxers == [])
        #expect(enSortir?.llancament?.estat == .senseConfirmar && enSortir?.llancament?.esborrat == true)

        // Després de veure la finestra (esperant el Claude de T1): es desa confirmat, amb el pane de T2.
        let d = try Banc()
        await d.obertura.demana(id(100))
        d.lectures = [abans, abans, despresSenseClaude]
        var enSortirDespres: EstatApp?
        d.abansDeLlegir = { [unowned d] n in
            guard n == 3 else { return }
            d.obertura.enSortir()
            enSortirDespres = d.estatAlDisc
        }
        await d.obertura.confirmaIObre()
        #expect(enSortirDespres?.llancaments.last?.estat == .confirmat)
        #expect(enSortirDespres?.pestanyes[id(2)]?.pane == pane("m"))
        // Fora d'una obertura, no fa res.
        let c = try Banc()
        c.obertura.enSortir()
        #expect(c.estatAlDisc.llancaments.isEmpty)
    }

    /// Amb un `estat.json` que no es pot fer servir, la neteja no hi toca, però esborra els fitxers propis vells.
    @Test func netejaSenseEstat() async throws {
        let text = Data(#"{"versio": 9}"#.utf8)
        let b = try Banc(estat: text)
        let vell = try LaunchConfigWarp.genera(pestanyes: [PestanyaYAML(titol: "T", carpeta: "/x", exec: nil)], llancament: id(601))
        let nou = try LaunchConfigWarp.genera(pestanyes: [PestanyaYAML(titol: "T", carpeta: "/x", exec: nil)], llancament: id(602))
        _ = try b.warp.escriu(vell)
        _ = try b.warp.escriu(nou)
        try FileManager.default.setAttributes([.modificationDate: t0 - 3600],
                                              ofItemAtPath: b.warp.carpeta.appending(path: vell.nomFitxer).path)
        try FileManager.default.setAttributes([.modificationDate: t0 - 30],
                                              ofItemAtPath: b.warp.carpeta.appending(path: nou.nomFitxer).path)
        b.obertura.netejaEnArrencar()
        #expect(b.fitxersWarp == [nou.nomFitxer], "el de fa 30 s potser és d'una obertura en curs")
        #expect(try Data(contentsOf: b.carpeta.appending(path: "config").appending(path: EstatApp.nomFitxer)) == text)
    }

    // MARK: Warp Preview (D-P12, 0.29.2)

    /// Amb Warp Preview obert i Warp Stable no, o només amb Warp Preview, el full no surt: ho diu, i no obre res, tampoc
    /// Warp Stable.
    @Test func ambWarpPreviewHoDiuINoObreRes() async throws {
        for preview in [WarpPreview.obert, .nomesPreview] {
            let b = try Banc()
            b.lectures = [ambPreview(preview)]
            await b.obertura.demana(id(100))
            #expect(b.obertura.estat == .noEsPot(preview.text))
            if case let .noEsPot(text) = b.obertura.estat {
                #expect(text.hasPrefix("Warp Preview encara no és compatible: cal Warp Stable."))
            }
            #expect(b.engegades == 0 && b.urls.isEmpty && b.fitxersWarp.isEmpty && b.estatAlDisc.llancaments.isEmpty)
        }
    }

    /// Si Warp Preview s'obre (i Warp Stable es tanca) amb el full a la vista, «Obre» ho torna a mirar i no obre res.
    @Test func siWarpPreviewSObreAmbElFullNoObreRes() async throws {
        let b = try Banc()
        b.lectures = [senseBase([])]
        await b.obertura.demana(id(100))
        #expect(b.proposta != nil)
        b.lectures = [ambPreview(.obert)]
        b.llegides = 0
        await b.obertura.confirmaIObre()
        #expect(b.obertura.estat == .noEsPot(WarpPreview.obert.text))
        #expect(b.engegades == 0 && b.urls.isEmpty && b.fitxersWarp.isEmpty && b.estatAlDisc.llancaments.isEmpty)
    }

    /// 0.31.1: sense cap Warp (ni Stable ni Preview), el full no surt ni proposa obrir Warp: ho diu, i no obre res. Igual
    /// amb «Obre-ho tot» i en iniciar sessió. Abans, el full proposava obrir Warp i fallava en confirmar.
    @Test func senseCapWarpHoDiuINoObreRes() async throws {
        let b = try Banc()
        b.lectures = [ambPreview(.capWarp)]
        await b.obertura.demana(id(100))
        #expect(b.obertura.estat == .noEsPot("No s'ha trobat Warp en aquest Mac: cal Warp Stable."))
        #expect(b.proposta == nil)
        #expect(b.engegades == 0 && b.urls.isEmpty && b.fitxersWarp.isEmpty && b.estatAlDisc.llancaments.isEmpty)

        let tot = try Banc(configuracio: duesFinestres)
        tot.lectures = [ambPreview(.capWarp)]
        #expect(await tot.obertura.enIniciarSessio() == .mostra)
        #expect(tot.obertura.estat == .noEsPot(WarpPreview.capWarp.text))
        tot.obertura.cancela()
        await tot.obertura.demanaTot()
        #expect(tot.obertura.estat == .noEsPot(WarpPreview.capWarp.text))
        #expect(tot.engegades == 0 && tot.urls.isEmpty && tot.fitxersWarp.isEmpty && tot.estatAlDisc.llancaments.isEmpty)
    }

    /// Les ordres de l'editor només demanen el full.
    @Test func lEditorNomesDemanaElFull() async throws {
        let b = try Banc()
        #expect(b.editor.potObrir(id(100)))
        b.editor.demanaObertura(id(100))
        for _ in 0..<100 where b.proposta == nil { await Task.yield() }
        #expect(b.proposta != nil)
        #expect(b.urls.isEmpty && b.fitxersWarp.isEmpty)
        let senseObertura = Editor(senseCarpeta: "prova")
        #expect(!senseObertura.potObrir(id(100)))
    }
}


// MARK: - Obre-ho tot (fase 3.2)

/// «W» (T1 amb Claude, a /x/t1) i «V» (U1 amb Claude, a /x/u1); i «Buida».
private let duesFinestres = Configuracio(plantilla: .habituals, finestres: [
    Finestra(id: id(100), nom: "W", pestanyes: [Pestanya(id: id(1), titol: "T1", carpeta: "/x/t1", claude: .habituals)]),
    Finestra(id: id(300), nom: "V", pestanyes: [Pestanya(id: id(11), titol: "U1", carpeta: "/x/u1", claude: .habituals)]),
    Finestra(id: id(200), nom: "Buida"),
])

/// Sense restauració: el terminal i el Claude de cada pestanya, amb la seva marca.
private func obertesTotes(_ quines: [(UUID, String, Int32)]) -> LecturaWarp {
    senseBase(quines.map { TerminalViu(pid: $0.2, carpeta: $0.1, pane: pane("n"), marca: $0.0, claude: true) },
              sessions: quines.map {
                  SessioClaude(pid: $0.2 + 100, sessionId: "s-\($0.2)", carpeta: $0.1, iniciada: t0 + 1, ordre: ["claude"],
                               opcions: OpcionsClaude(), paneUUID: nil, dinsDeWarp: true, marca: $0.0)
              })
}

@MainActor
@Suite struct ObreTotTests {
    private var proposta: (Banc) -> Obertura.PropostaTot? = { b in
        if case let .confirmantTot(p) = b.obertura.estat { p } else { nil }
    }

    /// El full: totes les finestres amb pestanyes, totes marcades, i cap fitxer escrit.
    @Test func elFullLesMarcaTotes() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([])]
        #expect(b.obertura.potObrirTot)
        await b.obertura.demanaTot()
        let p = try #require(proposta(b))
        #expect(p.finestres.map(\.pla.finestra.nom) == ["W", "V"])
        #expect(p.triades == [id(100), id(300)])
        #expect(p.text.hasPrefix("S'obriran 2 finestres noves de Warp amb 2 pestanyes: 2 amb Claude"), "\(p.text)")
        #expect(b.fitxersWarp.isEmpty && b.urls.isEmpty)
        #expect(!b.obertura.potObrirTot, "una sola alhora")
    }

    /// Totes alhora: dues URL, els dos fitxers esborrats, els dos llançaments confirmats i el resum.
    @Test func lesObreTotesAlhora() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([])]
        await b.obertura.demanaTot()
        b.lectures = [senseBase([]), senseBase([]), obertesTotes([(id(1), "/x/t1", 601), (id(11), "/x/u1", 701)])]
        await b.obertura.confirmaIObreTot()
        #expect(b.urls.count == 2)
        #expect(b.fitxersWarp.isEmpty)
        let llancaments = b.estatAlDisc.llancaments
        #expect(llancaments.count == 2 && llancaments.allSatisfy { $0.estat == .confirmat && $0.esborrat })
        #expect(b.obertura.resultat?.correcte == true)
        #expect(b.obertura.resultat?.text == "S'han obert 2 finestres a Warp, amb 2 pestanyes, 2 amb Claude.")
        #expect(b.obertura.estat == .cap)
    }

    /// 1.1.11: amb pestanyes de Codex, el resum diu també quantes, com el d'una sola finestra.
    @Test func elResumDiuCodex() async throws {
        var codex = ClaudePestanya.habituals
        codex.activat = false
        var config = duesFinestres
        config.finestres[1].pestanyes[0].claude = codex
        config.finestres[1].pestanyes[0].codex = CodexPestanya()
        let b = try Banc(configuracio: config)
        b.lectures = [senseBase([])]
        await b.obertura.demanaTot()
        let oberta = senseBase([TerminalViu(pid: 601, carpeta: "/x/t1", pane: pane("n"), marca: id(1), claude: true),
                                TerminalViu(pid: 701, carpeta: "/x/u1", pane: pane("o"), marca: id(11), codex: true)],
                               sessions: [SessioClaude(pid: 711, sessionId: "s-601", carpeta: "/x/t1", iniciada: t0 + 1,
                                                       ordre: ["claude"], opcions: OpcionsClaude(), paneUUID: nil,
                                                       dinsDeWarp: true, marca: id(1))])
        b.lectures = [senseBase([]), senseBase([]), oberta]
        await b.obertura.confirmaIObreTot()
        #expect(b.obertura.resultat?.correcte == true)
        #expect(b.obertura.resultat?.text == "S'han obert 2 finestres a Warp, amb 2 pestanyes, 1 amb Claude i 1 amb Codex.")
    }

    /// 1.1.11: mentre arrenquen els agents, el full diu el que toca: Claude, Codex o, amb tots dos, «l'agent».
    @Test func laFaseDEsperaDiuLAgent() {
        func obrir(_ agent: Pestanya.Agent?) -> PestanyaAObrir {
            var p = Pestanya(id: UUID(), titol: "T", carpeta: "/x/t", claude: .habituals)
            p.posaAgent(agent)
            return PestanyaAObrir(pestanya: p, conversa: agent == nil ? .terminal : .nova(.senseConversa),
                                  argv: agent.map { [$0.rawValue] }, yaml: PestanyaYAML(titol: "T", carpeta: "/x/t", exec: nil))
        }
        let claude = [obrir(.claude), obrir(nil)], codex = [obrir(.codex), obrir(nil)], tots = [obrir(.claude), obrir(.codex)]
        #expect(Obertura.text(.esperantClaude, aObrir: claude) == "Esperant que arrenqui Claude a cada pestanya (fins a 30 s)…")
        #expect(Obertura.text(.esperantClaude, aObrir: codex) == "Esperant que arrenqui Codex a cada pestanya (fins a 30 s)…")
        #expect(Obertura.text(.esperantClaude, aObrir: tots) == "Esperant que arrenqui l'agent de cada pestanya (fins a 30 s)…")
        #expect(Obertura.text(.esperant, aObrir: codex) == "Esperant la finestra nova (fins a 30 s)…")
        #expect(Obertura.textTot(.esperant, finestres: 2, aObrir: claude)
            == "Esperant les finestres noves i els seus Claude (fins a 30 s)…")
        #expect(Obertura.textTot(.esperantClaude, finestres: 2, aObrir: codex)
            == "Esperant les finestres noves i els seus Codex (fins a 30 s)…")
        #expect(Obertura.textTot(.esperant, finestres: 2, aObrir: tots)
            == "Esperant les finestres noves i els seus agents (fins a 30 s)…")
        #expect(Obertura.textTot(.obrint, finestres: 2, aObrir: tots) == "Obrint 2 finestres a Warp…")
    }

    /// Decisió 6 d'en David (08/11/2026): amb una carpeta de prova (sense refresc) i un Warp Stable que encara no ha desat res
    /// (`warpSenseBase`), «Obre-ho tot…» les obre pels processos, en lloc de fallar.
    @Test func ambUnaCarpetaDeProvaISenseLaBaseLesObrePelsProcessos() async throws {
        let b = try Banc(configuracio: duesFinestres)
        #expect(b.consentiment.refresc == nil && b.consentiment.potContinuar, "com amb una carpeta de prova")
        b.lectures = [senseLaBaseDeWarp(senseBase([]))]
        await b.obertura.demanaTot()
        #expect(proposta(b)?.triades == [id(100), id(300)])
        b.lectures = [senseBase([]), senseBase([]), obertesTotes([(id(1), "/x/t1", 601), (id(11), "/x/u1", 701)])]
            .map(senseLaBaseDeWarp)
        await b.obertura.confirmaIObreTot()
        #expect(b.urls.count == 2 && b.engegades == 0)
        #expect(b.estatAlDisc.llancaments.count == 2 && b.estatAlDisc.llancaments.allSatisfy { $0.estat == .confirmat })
        #expect(b.obertura.resultat?.text == "S'han obert 2 finestres a Warp, amb 2 pestanyes, 2 amb Claude.")
    }

    /// Ronda 5: sense `settings.toml` i amb Warp tancat, Warp arrencarà amb la restauració de sèrie, activada. El full no diu
    /// que obrirà una finestra buida, sinó que restaurarà les d'abans, i el resum tampoc no en parla, encara que l'app creï el
    /// fitxer mentre Warp arrenca. Amb el fitxer, com sempre.
    @Test(arguments: [true, false])
    func senseFitxerDAjustosWarpRestauraraEnArrencar(senseFitxer: Bool) async throws {
        let ajust = AjustSenseFitxer(senseFitxer: senseFitxer)
        let b = try Banc(configuracio: duesFinestres, refresc: ajust.entorn)
        let refresc = try #require(b.consentiment.refresc)
        refresc.vigila()
        b.lectures = [senseBase([], warpObert: false)]
        await b.obertura.demanaTot()
        let p = try #require(proposta(b))
        #expect(p.warpTancat && p.warpDesaFinestres == senseFitxer)
        // Decisió 1 (08/11/2026): el full ho diu, i no demana d'obrir Warp primer. «Obre» continua obrint-lo.
        #expect(p.arrencaAmbFitxer == !senseFitxer)
        #expect(Obertura.textWarpTancat(restaura: p.warpDesaFinestres, arrencaAmbFitxer: p.arrencaAmbFitxer).hasSuffix(senseFitxer
            ? " Warp també restaurarà les finestres d'abans, sense Claude." : ", i tancarà la finestra buida que Warp obre en arrencar, si la reconeix."))
        b.llegides = 0
        b.enEngegar = {
            ajust.warpArrencat = true
            refresc.vigila()
        }
        let primera = obertesTotes([(id(1), "/x/t1", 601)])
        b.lectures = [senseBase([], warpObert: false), senseBase([], warpObert: false), senseBase([]), senseBase([])]
            + (senseFitxer ? [] : [primera, primera])
            + [obertesTotes([(id(1), "/x/t1", 601), (id(11), "/x/u1", 701)])]
        await b.obertura.confirmaIObreTot()
        #expect(b.engegades == (senseFitxer ? 1 : 0) && b.urls.count == 2)
        #expect(!ajust.senseFitxer && refresc.pendent == nil, "l'app ha creat el fitxer mentre Warp arrencava")
        #expect(b.obertura.resultat?.text == "S'han obert 2 finestres a Warp, amb 2 pestanyes, 2 amb Claude."
            + (senseFitxer ? "" : "\nWarp ha obert també una finestra seva, que pots tancar."))
    }

    /// 1.0.1: amb Warp tancat i la restauració desactivada sense dubte, Warp no s'engega buit: l'URL de la primera finestra
    /// l'engega, i les altres es demanen quan s'ha confirmat, com amb Warp obert. Els terminals que hi ha llavors (els de la
    /// primera, o el de la finestra de Warp) no són de les altres. El resum diu un sol cop que Warp pot obrir una finestra seva.
    @Test func ambWarpTancatLaPrimeraEngegaWarpIDespresLesAltres() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([], warpObert: false)]
        await b.obertura.demanaTot()
        let p = try #require(proposta(b))
        #expect(p.warpTancat && p.arrencaAmbFitxer)
        b.llegides = 0
        var lecturesEnObrir: [Int] = []
        b.mentreObre = { lecturesEnObrir.append(b.llegides) }
        // La de Warp, a l'inici: no la pren cap finestra.
        let deWarp = TerminalViu(pid: 500, carpeta: "/x/u1")
        let primera = senseBase([deWarp] + obertesTotes([(id(1), "/x/t1", 601)]).terminals,
                                sessions: obertesTotes([(id(1), "/x/t1", 601)]).sessionsSensePestanya)
        var totes = obertesTotes([(id(1), "/x/t1", 601), (id(11), "/x/u1", 701)])
        totes.terminals.append(deWarp)
        b.lectures = [senseBase([], warpObert: false), senseBase([], warpObert: false), senseBase([]), primera, primera, totes]
        await b.obertura.confirmaIObreTot()
        #expect(b.engegades == 0 && b.urls.count == 2)
        #expect(lecturesEnObrir == [1, 5], "la primera després de la comprovació; la segona, després de confirmar la primera")
        // 1.0.3: la finestra de Warp, un sol cop, al final (amb les dues URL ja demanades), amb les pestanyes de totes dues.
        #expect(b.tancaments.count == 1 && b.tancaments.first?.urls == 2)
        #expect(b.tancaments.first?.context.pestanyes == 2 && b.tancaments.first?.context.dubte == nil)
        #expect(b.estatAlDisc.llancaments.count == 2 && b.estatAlDisc.llancaments.allSatisfy { $0.estat == .confirmat })
        #expect(b.obertura.resultat == Obertura.Resultat(correcte: true, text: "S'han obert 2 finestres a Warp, amb 2 pestanyes, "
            + "2 amb Claude.\nWarp ha obert també una finestra seva, que pots tancar."))
    }

    /// 1.0.3: si l'app ha tancat la finestra de Warp, el resum de «Obre-ho tot» no en parla.
    @Test func ambTotSiHaTancatLaFinestraDeWarpNoEnParla() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.resultatTancament = .tancada(500)
        b.lectures = [senseBase([], warpObert: false)]
        await b.obertura.demanaTot()
        b.llegides = 0
        let primera = obertesTotes([(id(1), "/x/t1", 601)])
        b.lectures = [senseBase([], warpObert: false), senseBase([], warpObert: false), senseBase([]), primera, primera,
                      obertesTotes([(id(1), "/x/t1", 601), (id(11), "/x/u1", 701)])]
        await b.obertura.confirmaIObreTot()
        #expect(b.tancaments.count == 1 && b.tancaments.first?.urls == 2)
        #expect(b.obertura.resultat == Obertura.Resultat(correcte: true,
                                                         text: "S'han obert 2 finestres a Warp, amb 2 pestanyes, 2 amb Claude."))
    }

    /// 1.0.1: si la primera finestra, que engega Warp, no es confirma, la segona no es demana fins que se n'acaba l'espera
    /// amb el marge d'arrencada (30 s de la finestra més 30 s i 2 s de Warp), i no se'n torna a demanar cap. Si Warp encara no
    /// és obert, la segona també té el marge. El resum ho diu com qualsevol finestra que no es confirma.
    @Test func siLaPrimeraNoEsConfirmaLesAltresEsperenElMarge() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([], warpObert: false)]
        await b.obertura.demanaTot()
        #expect(try #require(proposta(b)).arrencaAmbFitxer)
        let inici = b.ara
        var quan: [TimeInterval] = []
        b.mentreObre = { quan.append(b.ara.timeIntervalSince(inici)) }
        await b.obertura.confirmaIObreTot()
        #expect(b.engegades == 0 && b.urls.count == 2, "cap reintent")
        #expect(quan.count == 2 && quan[0] < 1 && quan[1] >= 62, "\(quan)")
        #expect(b.ara.timeIntervalSince(inici) >= 124, "la segona també espera el marge")
        #expect(b.estatAlDisc.llancaments.count == 2 && b.estatAlDisc.llancaments.allSatisfy { $0.estat == .senseConfirmar })
        let text = try #require(b.obertura.resultat?.text)
        #expect(text.components(separatedBy: ExecucioObertura.finestraSeva).count == 2, "un sol cop: \(text)")
        #expect(b.tancaments.count == 1 && b.tancaments.first?.urls == 2, "un sol intent, al final")
    }

    /// Totes de cop (D4): la segona es demana a Warp sense esperar que s'hagi vist la primera, que aquí no es veu mai
    /// (amb una finestra rere l'altra, la segona trigaria 30 s).
    @Test func noEsperaLaPrimera() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([])]
        await b.obertura.demanaTot()
        var quan: [Date] = []
        b.mentreObre = { [unowned b] in quan.append(b.ara) }
        await b.obertura.confirmaIObreTot()
        #expect(quan.count == 2)
        #expect(quan.count == 2 && quan[1].timeIntervalSince(quan[0]) < 5, "\(quan)")
    }

    /// Dues finestres alhora amb una pestanya de terminal a la mateixa carpeta: el terminal nou d'una no fa esborrar el
    /// fitxer de l'altra, i cap no el compta com a seu dues vegades.
    @Test func unTerminalNoComptaPerADuesFinestres() async throws {
        let b = try Banc(configuracio: Configuracio(plantilla: .habituals, finestres: [
            Finestra(id: id(100), nom: "W", pestanyes: [
                Pestanya(id: id(1), titol: "T", carpeta: "/x/t", claude: ClaudePestanya(activat: false)),
            ]),
            Finestra(id: id(300), nom: "V", pestanyes: [
                Pestanya(id: id(11), titol: "T", carpeta: "/x/t", claude: ClaudePestanya(activat: false)),
            ]),
        ]))
        b.lectures = [senseBase([])]
        await b.obertura.demanaTot()
        // Només s'ha obert un terminal a /x/t: només una de les dues finestres el pot comptar.
        b.lectures = [senseBase([]), senseBase([]), senseBase([TerminalViu(pid: 601, carpeta: "/x/t")])]
        await b.obertura.confirmaIObreTot()
        let llancaments = b.estatAlDisc.llancaments
        #expect(llancaments.count == 2)
        #expect(llancaments.filter { $0.estat == .confirmat }.count == 1, "\(llancaments.map(\.estat))")
        #expect(b.obertura.resultat?.correcte == false)
        #expect(b.fitxersWarp.isEmpty, "als 30 s, tots dos s'esborren igualment")
    }

    /// 0.34.0: el shell d'una pestanya de terminal es desa si cap altra finestra que s'obre alhora no té cap pestanya a la
    /// seva carpeta. Si en té, el shell podria ser el de l'altra, i no se'n desa cap.
    @Test(arguments: [false, true])
    func elShellNomesSiCapAltraFinestraTeLaCarpeta(mateixa: Bool) async throws {
        let (a, b2) = mateixa ? ("/x/t", "/x/t") : ("/x/a", "/x/b")
        let hora = IniciProces(segons: 1_793_750_000, microsegons: 7)
        let b = try Banc(configuracio: Configuracio(plantilla: .habituals, finestres: [
            Finestra(id: id(100), nom: "W", pestanyes: [
                Pestanya(id: id(1), titol: "T", carpeta: a, claude: ClaudePestanya(activat: false)),
            ]),
            Finestra(id: id(300), nom: "V", pestanyes: [
                Pestanya(id: id(11), titol: "U", carpeta: b2, claude: ClaudePestanya(activat: false)),
            ]),
        ]))
        b.lectures = [senseBase([])]
        await b.obertura.demanaTot()
        b.lectures = [senseBase([]), senseBase([]), senseBase([TerminalViu(pid: 601, carpeta: a, inici: hora),
                                                               TerminalViu(pid: 701, carpeta: b2, inici: hora)])]
        await b.obertura.confirmaIObreTot()
        #expect(b.estatAlDisc.llancaments.allSatisfy { $0.estat == .confirmat })
        let shells = [id(1), id(11)].map { b.estatAlDisc.pestanyes[$0]?.shell }
        #expect(shells == (mateixa ? [nil, nil] : [ShellRecordat(pid: 601, inici: hora), ShellRecordat(pid: 701, inici: hora)]))
    }

    /// Desmarcar una finestra en torna a calcular el pla: la conversa que li tocava queda lliure per a l'altra.
    @Test func desmarcarAlliberaLaConversa() async throws {
        let b = try Banc(configuracio: Configuracio(plantilla: .habituals, finestres: [
            Finestra(id: id(100), nom: "W", pestanyes: [Pestanya(id: id(1), titol: "T1", carpeta: "/x/t1", claude: .habituals)]),
            Finestra(id: id(300), nom: "V", pestanyes: [Pestanya(id: id(11), titol: "T1 bis", carpeta: "/x/t1", claude: .habituals)]),
        ]))
        let projecte = b.carpeta.appending(path: "projects/-x-t1")
        try FileManager.default.createDirectory(at: projecte, withIntermediateDirectories: true)
        let conversa = "7a8b9c0d-1e2f-4a3b-8c4d-5e6f7a8b9c0d"
        try Data((#"{"type":"user","entrypoint":"cli","message":{}}"# + "\n" + #"{"type":"assistant","message":{}}"#).utf8)
            .write(to: projecte.appending(path: conversa + ".jsonl"))
        b.lectures = [senseBase([])]
        await b.obertura.demanaTot()
        #expect(proposta(b)?.finestres[1].pla.aObrir[0].conversa.repren == nil)
        let ids = proposta(b)?.llancaments
        b.obertura.tria(id(100), false)
        let p = try #require(proposta(b))
        #expect(p.finestres[1].pla.aObrir[0].conversa == .repren(conversa))
        #expect(p.llancaments == ids, "els mateixos llançaments")
        #expect(p.triades == [id(300)])
    }

    /// Una finestra desmarcada no s'obre.
    @Test func laDesmarcadaNoSObre() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([])]
        await b.obertura.demanaTot()
        b.obertura.tria(id(300), false)
        #expect(proposta(b)?.aObrir.map(\.pla.finestra.id) == [id(100)])
        b.lectures = [senseBase([]), senseBase([]), obertesTotes([(id(1), "/x/t1", 601)])]
        await b.obertura.confirmaIObreTot()
        #expect(b.urls.count == 1)
        #expect(b.estatAlDisc.llancaments.map(\.finestra) == [id(100)])
    }

    /// Si una no s'obre, l'altra continua, i el resum ho diu.
    @Test func siUnaFallaLAltraContinua() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([])]
        await b.obertura.demanaTot()
        let v = try #require(proposta(b)?.finestres.first { $0.pla.finestra.id == id(300) })
        b.fallaObrirLlancament = v.llancament
        b.lectures = [senseBase([]), senseBase([]), obertesTotes([(id(1), "/x/t1", 601)])]
        await b.obertura.confirmaIObreTot()
        #expect(b.urls.count == 2)
        #expect(b.fitxersWarp.isEmpty)
        #expect(b.obertura.resultat?.correcte == false)
        let text = try #require(b.obertura.resultat?.text)
        #expect(text.hasPrefix("S'han obert bé 1 de 2 finestres a Warp.\nNo s'ha pogut obrir «V» a Warp: Warp no respon"), "\(text)")
        let llancaments = b.estatAlDisc.llancaments
        #expect(llancaments.first { $0.finestra == id(100) }?.estat == .confirmat)
        #expect(llancaments.first { $0.finestra == id(300) }?.estat == .error)
    }

    /// Dues pestanyes de finestres diferents a la mateixa carpeta no reprenen mai la mateixa conversa (R9): la segona, sense
    /// cap altra conversa a la carpeta, en comença una de nova.
    @Test func duesFinestresNoReprenenLaMateixaConversa() async throws {
        let b = try Banc(configuracio: Configuracio(plantilla: .habituals, finestres: [
            Finestra(id: id(100), nom: "W", pestanyes: [Pestanya(id: id(1), titol: "T1", carpeta: "/x/t1", claude: .habituals)]),
            Finestra(id: id(300), nom: "V", pestanyes: [Pestanya(id: id(11), titol: "T1 bis", carpeta: "/x/t1", claude: .habituals)]),
        ]))
        let projecte = b.carpeta.appending(path: "projects/-x-t1")
        try FileManager.default.createDirectory(at: projecte, withIntermediateDirectories: true)
        let conversa = "7a8b9c0d-1e2f-4a3b-8c4d-5e6f7a8b9c0d"
        try Data((#"{"type":"user","entrypoint":"cli","message":{}}"# + "\n" + #"{"type":"assistant","message":{}}"#).utf8)
            .write(to: projecte.appending(path: conversa + ".jsonl"))
        b.lectures = [senseBase([])]
        await b.obertura.demanaTot()
        let p = try #require(proposta(b))
        let converses = p.finestres.map { $0.pla.aObrir[0].conversa }
        #expect(converses[0] == .repren(conversa))
        #expect(converses[1].repren == nil, "\(converses[1])")
    }

    /// Si Warp canvia entre el full i «Obre», es torna a confirmar i no s'obre res.
    @Test func siWarpCanviaEsTornaAConfirmar() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([])]
        await b.obertura.demanaTot()
        b.lectures = [obertesTotes([(id(11), "/x/u1", 701)])]
        await b.obertura.confirmaIObreTot()
        #expect(b.urls.isEmpty)
        let p = try #require(proposta(b))
        #expect(p.haCanviat)
        #expect(p.aObrir.map(\.pla.finestra.id) == [id(100)], "V ja és oberta")
    }

    /// En sortir de l'app a mig obrir-ho tot, s'esborren tots els fitxers.
    @Test func enSortirLesEsborraTotes() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([])]
        await b.obertura.demanaTot()
        var alSortir: [String]?
        b.mentreObre = { [unowned b] in
            if b.urls.count == 2 {
                b.obertura.enSortir()
                alSortir = b.fitxersWarp
            }
        }
        b.lectures = [senseBase([])]
        await b.obertura.confirmaIObreTot()
        #expect(alSortir == [])
    }
}

/// Les pestanyes que Warp ha restaurat sola, sense Claude (06/11/2026): el full ho diu, però deixa obrir.
@MainActor
@Suite struct TerminalsDesconegutsTests {
    @Test func elFullDiuQuantesNoReconeix() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([TerminalViu(pid: 900, carpeta: "/x/altra"), TerminalViu(pid: 901, carpeta: "/x/t1")])]
        await b.obertura.demanaTot()
        guard case let .confirmantTot(p) = b.obertura.estat else { Issue.record("\(b.obertura.estat)"); return }
        #expect(p.terminalsDesconeguts == 2)
        #expect(p.aObrir.count == 2, "deixa obrir")
    }

    /// La pestanya de l'app amb marca no compta. La de terminal (T2), sense la base de Warp no es reconeix (L4) i es tornaria
    /// a obrir: compta, perquè quedaria repetida.
    @Test func ambMarcaNoCompta() async throws {
        let b = try Banc()
        b.lectures = [senseBase([TerminalViu(pid: 602, carpeta: "/x/t2"),
                                 TerminalViu(pid: 601, carpeta: "/x/t1", pane: pane("n"), marca: id(1), claude: true)])]
        await b.obertura.demanaTot()
        guard case let .confirmantTot(p) = b.obertura.estat else { Issue.record("\(b.obertura.estat)"); return }
        #expect(p.aObrir.flatMap(\.pla.aObrir).map(\.pestanya.titol) == ["T2"])
        #expect(p.terminalsDesconeguts == 1)
    }

    /// Amb Warp tancat no n'hi ha cap.
    @Test func ambWarpTancatCap() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([], warpObert: false)]
        await b.obertura.demanaTot()
        guard case let .confirmantTot(p) = b.obertura.estat else { Issue.record("\(b.obertura.estat)"); return }
        #expect(p.terminalsDesconeguts == 0)
    }
}

/// En iniciar sessió (D3): espera Warp i prepara el full de «Obre-ho tot», sense obrir res.
@MainActor
@Suite struct EnIniciarSessioTests {
    /// El full surt de seguida, sense esperar Warp (en David, 06/11/2026), i no obre res.
    @Test func elFullSurtDeSeguida() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([])]
        #expect(await b.obertura.enIniciarSessio() == .mostra)
        guard case let .confirmantTot(p) = b.obertura.estat else { Issue.record("\(b.obertura.estat)"); return }
        #expect(p.aObrir.count == 2 && !p.warpTancat)
        #expect(b.ara == t0, "cap espera")
        #expect(b.urls.isEmpty && b.fitxersWarp.isEmpty && b.engegades == 0)
    }

    /// Amb Warp tancat (no és als ítems d'inici), el full surt igualment, de seguida, i diu que l'obrirà; si Warp s'obre sol
    /// abans del clic, el clic no l'engega una altra vegada.
    @Test func ambWarpTancatElFullDiuQueLObrira() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([], warpObert: false)]
        #expect(await b.obertura.enIniciarSessio() == .mostra)
        guard case let .confirmantTot(p) = b.obertura.estat else { Issue.record("\(b.obertura.estat)"); return }
        #expect(p.warpTancat)
        #expect(b.ara == t0 && b.urls.isEmpty && b.engegades == 0)
        // Warp s'obre sol abans del clic.
        b.lectures = [senseBase([]), senseBase([]), obertesTotes([(id(1), "/x/t1", 601), (id(11), "/x/u1", 701)])]
        await b.obertura.confirmaIObreTot()
        #expect(b.engegades == 0 && b.urls.count == 2)
    }

    /// D-P12: amb Warp Preview, «Obre-ho tot» no surt, i en iniciar sessió es mostra per què, sense obrir res.
    @Test func ambWarpPreviewDiuPerQue() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [ambPreview(.obert)]
        #expect(await b.obertura.enIniciarSessio() == .mostra)
        #expect(b.obertura.estat == .noEsPot(WarpPreview.obert.text))
        #expect(b.urls.isEmpty && b.fitxersWarp.isEmpty && b.engegades == 0)
        b.obertura.cancela()
        b.lectures = [ambPreview(.nomesPreview)]
        await b.obertura.demanaTot()
        #expect(b.obertura.estat == .noEsPot(WarpPreview.nomesPreview.text))
        #expect(b.urls.isEmpty && b.fitxersWarp.isEmpty && b.engegades == 0)
    }

    /// D-P12: si Warp Preview s'obre (i Warp Stable es tanca) amb el full de «Obre-ho tot» a la vista, «Obre» ho torna a
    /// mirar i no obre res, tampoc Warp Stable.
    @Test func siWarpPreviewSObreAmbElFullDeTotNoObreRes() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([])]
        await b.obertura.demanaTot()
        guard case let .confirmantTot(proposta) = b.obertura.estat else { Issue.record("sense full"); return }
        #expect(proposta.aObrir.count == 2)
        b.lectures = [ambPreview(.obert)]
        b.llegides = 0
        await b.obertura.confirmaIObreTot()
        #expect(b.obertura.estat == .noEsPot(WarpPreview.obert.text))
        #expect(b.engegades == 0 && b.urls.isEmpty && b.fitxersWarp.isEmpty && b.estatAlDisc.llancaments.isEmpty)
    }

    /// Totes les finestres ja són obertes: cap full, i l'editor es pot amagar.
    @Test func totesObertesCapFull() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [obertesTotes([(id(1), "/x/t1", 601), (id(11), "/x/u1", 701)])]
        #expect(await b.obertura.enIniciarSessio() == .amaga)
        #expect(b.obertura.estat == .cap)
        #expect(b.urls.isEmpty)
    }

    /// Si abans ja s'ha demanat obrir una finestra, no la trepitja ni amaga l'editor.
    @Test func noTrepitjaUnaAltraObertura() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([])]
        await b.obertura.demana(id(100))
        let abans = b.obertura.estat
        #expect(await b.obertura.enIniciarSessio() == .res)
        #expect(b.obertura.estat == abans)
    }

    /// El full d'importar obert tampoc no es trepitja, i l'editor no s'amaga: «Obre-ho tot» no es pot demanar (`potObrirTot`).
    @Test func noTrepitjaElFullDImportar() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([])]
        b.editor.demanaImportacio = true
        #expect(await b.obertura.enIniciarSessio() == .res)
        #expect(b.obertura.estat == .cap && b.llegides == 0)
    }

    /// En David demana «Obre a Warp…» mentre es prepara el full de l'inici: el seu es queda, i l'editor no s'amaga (revisió).
    @Test func unFullDemanatMentrestantEsQueda() async throws {
        let b = try Banc(configuracio: duesFinestres)
        b.lectures = [senseBase([])]
        let seva = Obertura.Estat.preparant("W", id(900))
        b.abansDeLlegir = { [unowned b] n in
            if n == 0 { b.obertura.estat = seva }
        }
        #expect(await b.obertura.enIniciarSessio() == .res)
        #expect(b.obertura.estat == seva)
    }

    /// D-P4: sense el consentiment, ni «Obre-ho tot» ni el full d'iniciar sessió: l'editor, al davant, mostra la pantalla de
    /// consentiment, i no es llegeix Warp. En acceptar, el full ja es pot proposar.
    @Test func senseConsentimentCapFull() async throws {
        let b = try Banc(configuracio: duesFinestres, consentiment: false)
        b.lectures = [senseBase([])]
        #expect(!b.consentiment.potContinuar)
        #expect(!b.obertura.potObrirTot && !b.editor.potObrirTot)
        #expect(!b.obertura.potObrir(id(100)) && !b.editor.potObrir(id(100)))
        await b.obertura.demanaTot()
        await b.obertura.demana(id(100))
        #expect(b.obertura.estat == .cap)
        b.editor.demanaObreTot()
        #expect(await b.obertura.enIniciarSessio() == .mostra)
        #expect(b.obertura.estat == .cap && !b.obertura.mostraFull)
        #expect(b.llegides == 0 && b.urls.isEmpty && b.fitxersWarp.isEmpty && b.engegades == 0)

        b.consentiment.accepta()
        #expect(b.obertura.potObrirTot)
        #expect(await b.obertura.enIniciarSessio() == .mostra)
        guard case let .confirmantTot(p) = b.obertura.estat else { Issue.record("\(b.obertura.estat)"); return }
        #expect(p.aObrir.count == 2)
        #expect(b.urls.isEmpty, "el full no obre res")
    }

    /// Amb `estat.json` que no es pot fer servir, el motiu queda a la vista (un full que no obre res), no s'amaga (revisió).
    @Test func ambEstatBloquejatEsDiuPerQue() async throws {
        let b = try Banc(estat: Data(#"{"versio": 9}"#.utf8), configuracio: duesFinestres)
        b.lectures = [senseBase([])]
        #expect(await b.obertura.enIniciarSessio() == .mostra)
        guard case let .noEsPot(motiu) = b.obertura.estat else { Issue.record("\(b.obertura.estat)"); return }
        #expect(motiu.hasPrefix("«estat.json» no es pot fer servir"))
        #expect(b.urls.isEmpty)
    }
}

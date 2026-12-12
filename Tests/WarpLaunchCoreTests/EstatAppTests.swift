import Foundation
import Testing
@testable import WarpLaunchCore

// `estat.json` (fase 3.1, 0.17.0): el format, el magatzem i les regles que posen al dia el pane i la conversa de cada
// pestanya. Sempre en carpetes temporals i amb lectures fictícies.

private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }
private let t0 = Date(timeIntervalSince1970: 1_793_750_400)  // 04/11/2026 00:00:00Z
private let dia: TimeInterval = 24 * 3600

private func pane(_ lletra: Character) -> String { String(repeating: lletra, count: 32) }

/// La configuració de les proves: T1, T2 i T3 en una finestra.
private let configuracio = Configuracio(plantilla: .habituals, finestres: [
    Finestra(id: id(100), nom: "a", pestanyes: [1, 2, 3].map {
        Pestanya(id: id($0), titol: "T\($0)", carpeta: "/x/t\($0)", claude: .habituals)
    }),
])

/// T1 al pane «a» amb la conversa s1; T2 al pane «b» sense conversa; T3 sense lligam.
private let estatInicial = EstatApp(pestanyes: [
    id(1): VincleEstat(pane: pane("a"), sessio: "s1", carpetaSessio: "/x/t1", origen: .importacio, vista: t0),
    id(2): VincleEstat(pane: pane("b"), origen: .importacio, vista: t0),
])

/// Una sessió interactiva viva.
private func sessio(_ sessionId: String, pane: String?, marca: UUID? = nil, dinsDeWarp: Bool = true,
                    carpeta: String = "/x/t1", iniciada: Date = t0) -> SessioClaude {
    SessioClaude(pid: Int32.random(in: 1000...9999), sessionId: sessionId, carpeta: carpeta, iniciada: iniciada,
                 ordre: ["claude"], opcions: OpcionsClaude(), paneUUID: pane, dinsDeWarp: dinsDeWarp, marca: marca)
}

/// Una lectura on les sessions no són a cap pestanya de la base (com just després d'obrir): les regles no en depenen.
private func lectura(_ sessions: [SessioClaude]) -> LecturaWarp {
    LecturaWarp(finestres: [], sessionsSensePestanya: sessions, avisos: [])
}

@Suite struct EstatAppTests {
    // MARK: El fitxer

    @Test func anadaITornada() throws {
        var estat = estatInicial
        estat.desa(Llancament(id: id(500), fitxer: "warp-launch-x.yaml", mida: 812, creat: t0 + 0.7, finestra: id(100),
                              pestanyes: [id(1), id(2)], estat: .confirmat, esborrat: true, segons: 0.8))
        let json = try estat.json(generador: "Warp Launch 0.17.0")
        #expect(try EstatApp.llegeix(json) == estat)
        #expect(String(decoding: json, as: UTF8.self) == """
            {
              "generador" : "Warp Launch 0.17.0",
              "llancaments" : [
                {
                  "creat" : "2026-11-04T00:00:00Z",
                  "esborrat" : true,
                  "estat" : "confirmat",
                  "finestra" : "00000000-0000-0000-0000-000000000100",
                  "fitxer" : "warp-launch-x.yaml",
                  "id" : "00000000-0000-0000-0000-000000000500",
                  "mida" : 812,
                  "pestanyes" : [
                    "00000000-0000-0000-0000-000000000001",
                    "00000000-0000-0000-0000-000000000002"
                  ],
                  "segons" : 0.8
                }
              ],
              "pestanyes" : {
                "00000000-0000-0000-0000-000000000001" : {
                  "carpetaSessio" : "/x/t1",
                  "origen" : "importacio",
                  "pane" : "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
                  "sessio" : "s1",
                  "vista" : "2026-11-04T00:00:00Z"
                },
                "00000000-0000-0000-0000-000000000002" : {
                  "origen" : "importacio",
                  "pane" : "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
                  "vista" : "2026-11-04T00:00:00Z"
                }
              },
              "versio" : 1
            }

            """)
    }

    /// Les dates es guarden a segons sencers: el JSON no té fraccions, i tornat a llegir ha de donar el mateix.
    @Test func lesDatesSonASegonsSencers() throws {
        let vincle = VincleEstat(origen: .marca, vista: t0 + 0.999, foraDesDe: t0 + 1.5)
        #expect(vincle.vista == t0 && vincle.foraDesDe == t0 + 1)
        let estat = EstatApp(pestanyes: [id(1): vincle])
        #expect(try EstatApp.llegeix(estat.json()) == estat)
    }

    @Test func elsLlancamentsEsGuardenVint() {
        var estat = EstatApp()
        for n in 1...25 {
            estat.desa(Llancament(id: id(n), fitxer: "f", mida: 1, creat: t0, finestra: id(100), pestanyes: [],
                                  estat: .pendent))
        }
        #expect(estat.llancaments.map(\.id) == (6...25).map(id))
        estat.desa(Llancament(id: id(25), fitxer: "f", mida: 1, creat: t0, finestra: id(100), pestanyes: [],
                              estat: .confirmat, esborrat: true))
        #expect(estat.llancaments.count == 20)
        #expect(estat.llancaments.last?.estat == .confirmat)
    }

    // MARK: El magatzem

    @Test func senseFitxerEsBuitINoEsCrea() throws {
        let tmp = try CarpetaTemporal()
        let magatzem = MagatzemEstat(carpeta: tmp.url("config"))
        #expect(try magatzem.carrega() == EstatApp())
        #expect(!FileManager.default.fileExists(atPath: tmp.url("config").path))
    }

    @Test func desaITornaALlegir() throws {
        let tmp = try CarpetaTemporal()
        let magatzem = MagatzemEstat(carpeta: tmp.url("config"))
        try magatzem.desa(estatInicial)
        #expect(try magatzem.carrega() == estatInicial)
        let atributs = try FileManager.default.attributesOfItem(atPath: magatzem.fitxer.path)
        #expect(atributs[.posixPermissions] as? Int == 0o644)
        #expect(try FileManager.default.contentsOfDirectory(atPath: tmp.url("config").path) == ["estat.json"])
    }

    /// Una versió més nova o un fitxer malmès no es trepitgen mai: l'app no hi escriu (ni obrirà res).
    @Test(arguments: [
        (#"{"versio": 2, "pestanyes": {}, "llancaments": [], "nou": true}"#, EstatApp.ErrorEstat.versioMesNova(2)),
        ("{no és json", .format("no és JSON o no té «versio»")),
    ])
    func noEsTrepitja(text: String, error: EstatApp.ErrorEstat) throws {
        let tmp = try CarpetaTemporal()
        let magatzem = MagatzemEstat(carpeta: URL(filePath: tmp.ruta))
        try Data(text.utf8).write(to: magatzem.fitxer)
        #expect(throws: error) { try magatzem.carrega() }
        #expect(throws: error) { try magatzem.desa(estatInicial) }
        #expect(try Data(contentsOf: magatzem.fitxer) == Data(text.utf8))
    }

    @Test func unIdDePestanyaQueNoEsUUIDEsUnError() {
        let json = #"{"versio": 1, "pestanyes": {"x": {"origen": "marca", "vista": "2026-11-04T00:00:00Z"}}, "llancaments": []}"#
        #expect(throws: EstatApp.ErrorEstat.format("«x» no és l'id d'una pestanya")) { try EstatApp.llegeix(Data(json.utf8)) }
    }

    // MARK: Les regles

    /// `/clear` (o `/resume` fet a mà): el mateix pane amb una conversa nova.
    @Test func unClearCanviaLaConversa() {
        let ara = t0 + 3600.4
        let nou = ActualitzaEstat.amb(lectura([sessio("s2", pane: pane("a"))]), configuracio: configuracio,
                                      estat: estatInicial, ara: ara)
        #expect(nou.pestanyes[id(1)] == VincleEstat(pane: pane("a"), sessio: "s2", carpetaSessio: "/x/t1", origen: .pane,
                                                     vista: t0 + 3600))
        #expect(nou.pestanyes[id(2)] == estatInicial.pestanyes[id(2)])
    }

    /// Si Claude surt (o no hi ha cap sessió), la conversa es manté, i no canvia res.
    @Test func siClaudeSurtNoCanviaRes() {
        #expect(ActualitzaEstat.amb(lectura([]), configuracio: configuracio, estat: estatInicial, ara: t0 + 60) == estatInicial)
        // La mateixa sessió una altra vegada: tampoc.
        let un = ActualitzaEstat.amb(lectura([sessio("s1", pane: pane("a"))]), configuracio: configuracio,
                                     estat: estatInicial, ara: t0 + 60)
        #expect(un == estatInicial)
    }

    /// La marca dona a la pestanya la seva sessió i el pane, encara que no en tingués cap.
    @Test func laMarcaDonaElPaneILaConversa() {
        let nou = ActualitzaEstat.amb(lectura([sessio("s3", pane: pane("c"), marca: id(3), carpeta: "/x/t3")]),
                                      configuracio: configuracio, estat: estatInicial, ara: t0 + 10)
        #expect(nou.pestanyes[id(3)] == VincleEstat(pane: pane("c"), sessio: "s3", carpetaSessio: "/x/t3", origen: .marca,
                                                     vista: t0 + 10))
        // Fora de Warp: la conversa sí, el pane no (es manté el que hi havia).
        let fora = ActualitzaEstat.amb(lectura([sessio("s4", pane: pane("z"), marca: id(2), dinsDeWarp: false)]),
                                       configuracio: configuracio, estat: estatInicial, ara: t0 + 10)
        #expect(fora.pestanyes[id(2)]?.pane == pane("b"))
        #expect(fora.pestanyes[id(2)]?.sessio == "s4")
    }

    /// Una marca d'una pestanya que no és d'aquesta configuració, o una sessió fora de Warp sense marca: res.
    @Test func elQueNoEsDeCapPestanyaNoCompta() {
        let sessions = [sessio("s5", pane: pane("z"), marca: id(99)), sessio("s6", pane: pane("a"), dinsDeWarp: false),
                        sessio("s7", pane: pane("q"))]
        #expect(ActualitzaEstat.amb(lectura(sessions), configuracio: configuracio, estat: estatInicial, ara: t0 + 10)
            == estatInicial)
    }

    /// Una marca d'una altra configuració en un pane d'aquesta: la sessió és d'aquell pane.
    @Test func unaMarcaDesconegudaAlPaneDUnaPestanya() {
        let nou = ActualitzaEstat.amb(lectura([sessio("s8", pane: pane("b"), marca: id(99))]), configuracio: configuracio,
                                      estat: estatInicial, ara: t0 + 10)
        #expect(nou.pestanyes[id(2)]?.sessio == "s8")
        #expect(nou.pestanyes[id(99)] == nil)
    }

    /// Dues pestanyes amb el mateix pane: el conserva la que ha canviat més tard.
    @Test func unPaneUnaPestanya() {
        let nou = ActualitzaEstat.amb(lectura([sessio("s9", pane: pane("a"), marca: id(3))]), configuracio: configuracio,
                                      estat: estatInicial, ara: t0 + 10)
        #expect(nou.pestanyes[id(3)]?.pane == pane("a"))
        #expect(nou.pestanyes[id(1)]?.pane == nil)
        #expect(nou.pestanyes[id(1)]?.sessio == "s1", "la conversa no es perd")
    }

    /// Una pestanya esborrada es guarda 30 dies (pel Desfés); si torna, es guarda per sempre.
    @Test func foraDeLaConfiguracio() {
        var sense = configuracio
        sense.finestres[0].pestanyes.removeFirst()  // T1
        let esborrada = ActualitzaEstat.amb(lectura([]), configuracio: sense, estat: estatInicial, ara: t0 + 100)
        #expect(esborrada.pestanyes[id(1)]?.foraDesDe == t0 + 100)
        let encara = ActualitzaEstat.amb(lectura([]), configuracio: sense, estat: esborrada, ara: t0 + 100 + 29 * dia)
        #expect(encara == esborrada)
        let tornada = ActualitzaEstat.amb(lectura([]), configuracio: configuracio, estat: encara, ara: t0 + 100 + 29 * dia)
        #expect(tornada == estatInicial)
        let oblidada = ActualitzaEstat.amb(lectura([]), configuracio: sense, estat: esborrada, ara: t0 + 101 + 30 * dia)
        #expect(oblidada.pestanyes[id(1)] == nil)
        #expect(oblidada.pestanyes[id(2)] == estatInicial.pestanyes[id(2)])
    }

    /// Després de tornar a importar, la pestanya M (oberta per l'app, amb la marca) és N, amb el mateix pane. Un `/clear`
    /// en aquell Claude (la marca de M, una conversa nova) ha d'arribar a N; i M el segueix, pel Desfés (revisió de la
    /// 0.20.0).
    @Test func laMarcaDUnaEntradaDeForaArribaALaPestanyaDelPane() {
        var reimportada = configuracio
        reimportada.finestres[0].pestanyes[0].id = id(21)  // T1 ara és N
        var estat = ActualitzaEstat.vincula([id(21): VincleImportat(pane: pane("a"), sessio: "s1", carpetaSessio: "/x/t1")],
                                            estat: estatInicial, ara: t0 + 5)
        estat = ActualitzaEstat.amb(lectura([]), configuracio: reimportada, estat: estat, ara: t0 + 6)
        #expect(estat.pestanyes[id(1)]?.foraDesDe == t0 + 6)
        let nou = ActualitzaEstat.amb(lectura([sessio("s-clear", pane: pane("a"), marca: id(1))]),
                                      configuracio: reimportada, estat: estat, ara: t0 + 10)
        #expect(nou.pestanyes[id(21)]?.sessio == "s-clear")
        #expect(nou.pestanyes[id(21)]?.pane == pane("a"))
        #expect(nou.pestanyes[id(1)]?.sessio == "s-clear")
    }

    /// Tornar a importar: una pestanya nova sense sessió viva hereta la conversa de l'entrada amb el mateix pane.
    @Test func tornarAImportarHeretaLaConversa() {
        let nou = ActualitzaEstat.vincula([
            id(11): VincleImportat(pane: pane("a")),
            id(12): VincleImportat(pane: pane("x"), sessio: "s12", carpetaSessio: "/x/t12"),
            id(13): VincleImportat(pane: pane("b")),
        ], estat: estatInicial, ara: t0 + 5)
        #expect(nou.pestanyes[id(11)] == VincleEstat(pane: pane("a"), sessio: "s1", carpetaSessio: "/x/t1",
                                                      origen: .importacio, vista: t0 + 5))
        #expect(nou.pestanyes[id(12)]?.sessio == "s12")
        #expect(nou.pestanyes[id(13)]?.sessio == nil)
        // Les entrades velles es queden (el Desfés les pot tornar a fer servir).
        #expect(nou.pestanyes[id(1)] == estatInicial.pestanyes[id(1)])
    }
}

// MARK: - El shell de les pestanyes de terminal (0.34.0)

private let hora = IniciProces(segons: 1_793_750_000, microsegons: 123_456)
private let shell7 = ShellRecordat(pid: 7, inici: hora)

/// `estat.json` tal com el llegeix la 0.33.0 (`git show v0.33.0:Sources/WarpLaunchCore/EstatApp.swift`): les seves estructures,
/// copiades aquí tal com eren, i la seva lectura. No s'han de posar al dia: són la versió publicada, que s'actualitzarà sola.
private enum Estat033 {
    enum OrigenVincle: String, Codable { case importacio, llancament, marca, pane }

    struct VincleEstat: Codable, Equatable {
        var pane: String?
        var sessio: String?
        var carpetaSessio: String?
        var origen: OrigenVincle
        var vista: Date
        var foraDesDe: Date?
    }

    struct Llancament: Codable, Equatable {
        enum Estat: String, Codable { case pendent, confirmat, senseConfirmar, error }
        var id: UUID
        var fitxer: String
        var mida: Int
        var creat: Date
        var finestra: UUID
        var pestanyes: [UUID]
        var estat: Estat
        var esborrat: Bool
        var segons: Double?
    }

    struct Fitxer: Codable {
        var versio: Int
        var generador: String?
        var pestanyes: [String: VincleEstat]
        var llancaments: [Llancament]
    }

    /// Com `EstatApp.llegeix` de la 0.33.0: primer la versió (com a molt, l'1), i després tot el fitxer.
    static func llegeix(_ dades: Data) throws -> Fitxer {
        struct NomesVersio: Decodable { var versio: Int }
        let descodificador = JSONDecoder()
        descodificador.dateDecodingStrategy = .iso8601
        let versio = try descodificador.decode(NomesVersio.self, from: dades).versio
        guard versio <= 1 else { throw CocoaError(.fileReadUnknown) }
        return try descodificador.decode(Fitxer.self, from: dades)
    }

    /// Com `EstatApp.json` de la 0.33.0.
    static func json(_ fitxer: Fitxer) throws -> Data {
        let codificador = JSONEncoder()
        codificador.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        codificador.dateEncodingStrategy = .iso8601
        return try codificador.encode(fitxer) + Data("\n".utf8)
    }
}

@Suite struct ShellDeLEstatTests {
    /// El camp nou és opcional i va dins de cada pestanya, sense canviar la versió (1). Sense shell, el JSON és el d'abans.
    @Test func elFormat() throws {
        let estat = EstatApp(pestanyes: [
            id(2): VincleEstat(origen: .llancament, vista: t0, shell: shell7),
            id(3): VincleEstat(pane: pane("c"), origen: .llancament, vista: t0),
        ])
        let json = try estat.json(generador: "Warp Launch 0.34.0")
        #expect(try EstatApp.llegeix(json) == estat)
        #expect(String(decoding: json, as: UTF8.self) == """
            {
              "generador" : "Warp Launch 0.34.0",
              "llancaments" : [

              ],
              "pestanyes" : {
                "00000000-0000-0000-0000-000000000002" : {
                  "origen" : "llancament",
                  "shell" : {
                    "inici" : {
                      "microsegons" : 123456,
                      "segons" : 1793750000
                    },
                    "pid" : 7
                  },
                  "vista" : "2026-11-04T00:00:00Z"
                },
                "00000000-0000-0000-0000-000000000003" : {
                  "origen" : "llancament",
                  "pane" : "cccccccccccccccccccccccccccccccc",
                  "vista" : "2026-11-04T00:00:00Z"
                }
              },
              "versio" : 1
            }

            """)
    }

    /// Regla 11: la 0.33.0, ja publicada i que s'actualitzarà sola, llegeix el fitxer de la 0.34.0 sense cap error, amb tot el
    /// que ja coneixia. Si el torna a desar, el shell es perd, i la 0.34.0 llegeix el resultat com un fitxer sense shell: la
    /// pestanya de terminal torna a ser com abans (es tornaria a obrir).
    @Test func la033LlegeixElFitxerDeLa034() throws {
        var estat = estatInicial
        estat.pestanyes[id(2)]?.shell = shell7
        estat.pestanyes[id(9)] = VincleEstat(origen: .llancament, vista: t0 + 60, foraDesDe: t0 + 120,
                                             shell: ShellRecordat(pid: 9, inici: hora))
        estat.desa(Llancament(id: id(500), fitxer: "warp-launch-x.yaml", mida: 812, creat: t0, finestra: id(100),
                              pestanyes: [id(1), id(2)], estat: .confirmat, esborrat: true, segons: 0.8))
        let json = try estat.json()
        #expect(String(decoding: json, as: UTF8.self).contains("\"shell\" : {"))

        let vell = try Estat033.llegeix(json)
        #expect(vell.versio == 1)
        #expect(vell.pestanyes.count == 3)
        #expect(vell.pestanyes[id(1).uuidString] == Estat033.VincleEstat(pane: pane("a"), sessio: "s1", carpetaSessio: "/x/t1",
                                                                          origen: .importacio, vista: t0))
        #expect(vell.pestanyes[id(2).uuidString] == Estat033.VincleEstat(pane: pane("b"), origen: .importacio, vista: t0))
        #expect(vell.pestanyes[id(9).uuidString] == Estat033.VincleEstat(origen: .llancament, vista: t0 + 60,
                                                                          foraDesDe: t0 + 120))
        #expect(vell.llancaments.map(\.id) == [id(500)] && vell.llancaments.first?.estat == .confirmat)

        // La 0.33.0 el torna a desar: el shell es perd, i res més.
        let desatPerLa033 = try Estat033.json(vell)
        #expect(!String(decoding: desatPerLa033, as: UTF8.self).contains("shell"))
        var senseShell = estat
        for clau in senseShell.pestanyes.keys { senseShell.pestanyes[clau]?.shell = nil }
        #expect(try EstatApp.llegeix(desatPerLa033) == senseShell)
    }

    /// La lectura de cada 60 s (`amb`) no toca el shell, tampoc el d'una pestanya esborrada que torna amb el Desfés.
    @Test func lesLecturesNoPerdenElShell() {
        var estat = estatInicial
        estat.pestanyes[id(2)]?.shell = shell7
        estat.pestanyes[id(3)] = VincleEstat(origen: .llancament, vista: t0, shell: ShellRecordat(pid: 8, inici: hora))
        let llegit = ActualitzaEstat.amb(lectura([sessio("s9", pane: pane("b"))]), configuracio: configuracio, estat: estat,
                                         ara: t0 + 10)
        #expect(llegit.pestanyes[id(2)]?.sessio == "s9" && llegit.pestanyes[id(2)]?.shell == shell7)
        #expect(llegit.pestanyes[id(3)] == estat.pestanyes[id(3)])

        var sense = configuracio
        sense.finestres[0].pestanyes.removeLast()  // T3
        let esborrada = ActualitzaEstat.amb(lectura([]), configuracio: sense, estat: llegit, ara: t0 + 20)
        #expect(esborrada.pestanyes[id(3)]?.foraDesDe == t0 + 20 && esborrada.pestanyes[id(3)]?.shell != nil)
        let tornada = ActualitzaEstat.amb(lectura([]), configuracio: configuracio, estat: esborrada, ara: t0 + 30)
        #expect(tornada.pestanyes[id(3)] == llegit.pestanyes[id(3)])
    }

    /// Després d'obrir: el shell de cada pestanya de terminal, amb la conversa i el pane que ja tenia; el d'una altra pestanya
    /// el perd (un shell, una pestanya); i un pane nou no esborra el shell.
    @Test func ambPanesDesaElShell() {
        let nou = ActualitzaEstat.ambPanes([:], shells: [id(2): shell7, id(4): ShellRecordat(pid: 8, inici: hora)],
                                           estat: estatInicial, ara: t0 + 10)
        #expect(nou.pestanyes[id(2)] == VincleEstat(pane: pane("b"), origen: .llancament, vista: t0 + 10, shell: shell7))
        #expect(nou.pestanyes[id(4)] == VincleEstat(origen: .llancament, vista: t0 + 10, shell: ShellRecordat(pid: 8, inici: hora)))
        #expect(nou.pestanyes[id(1)] == estatInicial.pestanyes[id(1)])
        #expect(ActualitzaEstat.ambPanes([:], shells: [id(2): shell7], estat: nou, ara: t0 + 20) == nou, "res de nou")

        let altra = ActualitzaEstat.ambPanes([:], shells: [id(3): shell7], estat: nou, ara: t0 + 20)
        #expect(altra.pestanyes[id(3)]?.shell == shell7 && altra.pestanyes[id(2)]?.shell == nil)
        #expect(altra.pestanyes[id(2)]?.pane == pane("b"))

        let ambPane = ActualitzaEstat.ambPanes([id(2): pane("z")], shells: [:], estat: nou, ara: t0 + 30)
        #expect(ambPane.pestanyes[id(2)]?.pane == pane("z") && ambPane.pestanyes[id(2)]?.shell == shell7)
    }

    /// Tornar a importar i «Lliga amb Warp…» no desen cap shell (la foto de Warp no diu quin és), però no esborren el que hi ha.
    @Test func importarILligarNoPerdenElShell() {
        var estat = estatInicial
        estat.pestanyes[id(2)]?.shell = shell7
        let importat = ActualitzaEstat.vincula([id(2): VincleImportat(pane: pane("y"))], estat: estat, ara: t0 + 5)
        #expect(importat.pestanyes[id(2)]?.pane == pane("y") && importat.pestanyes[id(2)]?.shell == shell7)
        let lligat = ActualitzaEstat.lliga([id(2): VincleImportat(pane: pane("x"))], estat: estat, ara: t0 + 5)
        #expect(lligat.pestanyes[id(2)]?.pane == pane("x") && lligat.pestanyes[id(2)]?.shell == shell7)
    }
}

// MARK: - La conversa de Codex (1.1.4)

/// Un Codex viu (`SessioCodex`), com els que dona `Lector.llegeix`.
private func codex(_ sessionId: String?, pane: String?, marca: UUID? = nil, dinsDeWarp: Bool = true,
                   carpeta: String = "/x/t1", iniciada: Date = t0, pid: Int32 = 4321) -> SessioCodex {
    SessioCodex(pid: pid, sessionId: sessionId, carpeta: carpeta, iniciada: iniciada, ordre: ["codex"], paneUUID: pane,
                dinsDeWarp: dinsDeWarp, marca: marca)
}

/// Una lectura amb Codex vius i, si cal, Claude vius.
private func lectura(codex: [SessioCodex], claude: [SessioClaude] = []) -> LecturaWarp {
    var lectura = LecturaWarp(finestres: [], sessionsSensePestanya: claude, avisos: [])
    lectura.sessionsCodex = codex
    return lectura
}

private let conversaA = "019a0000-0000-7000-8000-00000000000a"
private let conversaB = "019a0000-0000-7000-8000-00000000000b"

/// `estat.json` tal com el llegeix la 1.0.8 (`git show f085be0:Sources/WarpLaunchCore/EstatApp.swift`, l'últim codi de la
/// 1.0.8): les seves estructures, copiades aquí tal com eren, i la seva lectura. Són les de la 0.34.0 (amb el shell). No
/// s'han de posar al dia: són la versió publicada, que s'actualitza sola.
private enum Estat108 {
    enum OrigenVincle: String, Codable { case importacio, llancament, marca, pane }

    struct IniciProces: Codable, Hashable {
        var segons: Int64
        var microsegons: Int32
    }

    struct ShellRecordat: Codable, Hashable {
        var pid: Int32
        var inici: IniciProces
    }

    struct VincleEstat: Codable, Equatable {
        var pane: String?
        var sessio: String?
        var carpetaSessio: String?
        var origen: OrigenVincle
        var vista: Date
        var foraDesDe: Date?
        var shell: ShellRecordat?
    }

    struct Llancament: Codable, Equatable {
        enum Estat: String, Codable { case pendent, confirmat, senseConfirmar, error }
        var id: UUID
        var fitxer: String
        var mida: Int
        var creat: Date
        var finestra: UUID
        var pestanyes: [UUID]
        var estat: Estat
        var esborrat: Bool
        var segons: Double?
    }

    struct Fitxer: Codable {
        var versio: Int
        var generador: String?
        var pestanyes: [String: VincleEstat]
        var llancaments: [Llancament]
    }

    /// Com `EstatApp.llegeix` de la 1.0.8: primer la versió (com a molt, l'1), i després tot el fitxer.
    static func llegeix(_ dades: Data) throws -> Fitxer {
        struct NomesVersio: Decodable { var versio: Int }
        let descodificador = JSONDecoder()
        descodificador.dateDecodingStrategy = .iso8601
        let versio = try descodificador.decode(NomesVersio.self, from: dades).versio
        guard versio <= 1 else { throw CocoaError(.fileReadUnknown) }
        return try descodificador.decode(Fitxer.self, from: dades)
    }

    /// Com `EstatApp.json` de la 1.0.8.
    static func json(_ fitxer: Fitxer) throws -> Data {
        let codificador = JSONEncoder()
        codificador.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        codificador.dateEncodingStrategy = .iso8601
        return try codificador.encode(fitxer) + Data("\n".utf8)
    }
}

@Suite struct CodexDeLEstatTests {
    /// Els dos camps nous són opcionals i van dins de cada pestanya, sense canviar la versió (1) ni cap `origen`. Sense Codex,
    /// el JSON és el d'abans (`ShellDeLEstatTests.elFormat`, `EstatAppTests.anadaITornada`).
    @Test func elFormat() throws {
        let estat = EstatApp(pestanyes: [
            id(4): VincleEstat(pane: pane("d"), origen: .marca, vista: t0, sessioCodex: conversaA,
                               carpetaSessioCodex: "/x/t4"),
        ])
        let json = try estat.json(generador: "Warp Launch 1.1.4")
        #expect(try EstatApp.llegeix(json) == estat)
        #expect(String(decoding: json, as: UTF8.self) == """
            {
              "generador" : "Warp Launch 1.1.4",
              "llancaments" : [

              ],
              "pestanyes" : {
                "00000000-0000-0000-0000-000000000004" : {
                  "carpetaSessioCodex" : "/x/t4",
                  "origen" : "marca",
                  "pane" : "dddddddddddddddddddddddddddddddd",
                  "sessioCodex" : "\(conversaA)",
                  "vista" : "2026-11-04T00:00:00Z"
                }
              },
              "versio" : 1
            }

            """)
    }

    /// Regla 11: la 1.0.8, ja publicada i que s'actualitza sola, llegeix el fitxer de la 1.1.4 sense cap error, amb tot el que
    /// ja coneixia (també el shell). Si el torna a desar, la conversa de Codex es perd, i res més; la 1.1.4 llegeix el resultat
    /// com un fitxer sense Codex.
    @Test func la108LlegeixElFitxerAmbCodex() throws {
        var estat = estatInicial
        estat.pestanyes[id(1)]?.sessioCodex = conversaA
        estat.pestanyes[id(1)]?.carpetaSessioCodex = "/x/t1"
        estat.pestanyes[id(2)]?.shell = shell7
        estat.pestanyes[id(9)] = VincleEstat(origen: .marca, vista: t0 + 60, foraDesDe: t0 + 120, sessioCodex: conversaB,
                                             carpetaSessioCodex: "/x/t9")
        estat.desa(Llancament(id: id(500), fitxer: "warp-launch-x.yaml", mida: 812, creat: t0, finestra: id(100),
                              pestanyes: [id(1), id(2)], estat: .confirmat, esborrat: true, segons: 0.8))
        let json = try estat.json()
        let text = String(decoding: json, as: UTF8.self)
        #expect(text.contains("\"sessioCodex\" : \"\(conversaA)\"") && text.contains("\"versio\" : 1"))

        let vell = try Estat108.llegeix(json)
        #expect(vell.versio == 1)
        #expect(vell.pestanyes.count == 3)
        #expect(vell.pestanyes[id(1).uuidString] == Estat108.VincleEstat(pane: pane("a"), sessio: "s1", carpetaSessio: "/x/t1",
                                                                          origen: .importacio, vista: t0))
        #expect(vell.pestanyes[id(2).uuidString] == Estat108.VincleEstat(
            pane: pane("b"), origen: .importacio, vista: t0,
            shell: Estat108.ShellRecordat(pid: 7, inici: Estat108.IniciProces(segons: 1_793_750_000, microsegons: 123_456))))
        #expect(vell.pestanyes[id(9).uuidString] == Estat108.VincleEstat(origen: .marca, vista: t0 + 60, foraDesDe: t0 + 120))
        #expect(vell.llancaments.map(\.id) == [id(500)] && vell.llancaments.first?.estat == .confirmat)

        // La 1.0.8 el torna a desar: la conversa de Codex es perd, i res més.
        let desatPerLa108 = try Estat108.json(vell)
        #expect(!String(decoding: desatPerLa108, as: UTF8.self).contains("Codex"))
        var senseCodex = estat
        for clau in senseCodex.pestanyes.keys {
            senseCodex.pestanyes[clau]?.sessioCodex = nil
            senseCodex.pestanyes[clau]?.carpetaSessioCodex = nil
        }
        #expect(try EstatApp.llegeix(desatPerLa108) == senseCodex)
    }

    /// Un Codex amb la marca dona a la pestanya el pane i la seva conversa (`origen` `marca`), sense tocar la de Claude; fora
    /// de Warp, la conversa sí, el pane no.
    @Test func laMarcaDonaElPaneILaConversaDeCodex() {
        let nou = ActualitzaEstat.amb(lectura(codex: [codex(conversaA, pane: pane("c"), marca: id(3), carpeta: "/x/t3")]),
                                      configuracio: configuracio, estat: estatInicial, ara: t0 + 10)
        #expect(nou.pestanyes[id(3)] == VincleEstat(pane: pane("c"), origen: .marca, vista: t0 + 10, sessioCodex: conversaA,
                                                     carpetaSessioCodex: "/x/t3"))
        #expect(nou.pestanyes[id(1)] == estatInicial.pestanyes[id(1)])

        let fora = ActualitzaEstat.amb(lectura(codex: [codex(conversaB, pane: pane("z"), marca: id(1), dinsDeWarp: false)]),
                                       configuracio: configuracio, estat: estatInicial, ara: t0 + 10)
        #expect(fora.pestanyes[id(1)]?.pane == pane("a"))
        #expect(fora.pestanyes[id(1)]?.sessioCodex == conversaB)
        #expect(fora.pestanyes[id(1)]?.sessio == "s1", "la conversa de Claude no es perd")
    }

    /// Un Codex sense marca al pane d'una pestanya (un `/new` o un `codex resume` fets a mà) dona la conversa a la pestanya
    /// del pane; un de fora de Warp sense marca, o en un pane que no és de cap pestanya, no compta.
    @Test func unCodexAlPaneDonaLaConversa() {
        let nou = ActualitzaEstat.amb(lectura(codex: [codex(conversaA, pane: pane("b"), carpeta: "/x/t2")]),
                                      configuracio: configuracio, estat: estatInicial, ara: t0 + 3600.4)
        #expect(nou.pestanyes[id(2)] == VincleEstat(pane: pane("b"), origen: .pane, vista: t0 + 3600, sessioCodex: conversaA,
                                                     carpetaSessioCodex: "/x/t2"))
        let res = ActualitzaEstat.amb(lectura(codex: [codex(conversaA, pane: pane("a"), dinsDeWarp: false),
                                                      codex(conversaB, pane: pane("q"), pid: 4322)]),
                                      configuracio: configuracio, estat: estatInicial, ara: t0 + 10)
        #expect(res == estatInicial)
    }

    /// Un Codex que no diu quina conversa té (`sessionId` a `nil`: cap, diverses, o un `resume` amb nom) dona el pane, però
    /// no esborra la conversa recordada; i si Codex surt, la conversa es manté.
    @Test func unaConversaDesconegudaNoEsborraLaRecordada() {
        var estat = estatInicial
        estat.pestanyes[id(2)]?.sessioCodex = conversaA
        estat.pestanyes[id(2)]?.carpetaSessioCodex = "/x/t2"
        let nou = ActualitzaEstat.amb(lectura(codex: [codex(nil, pane: pane("e"), marca: id(2))]),
                                      configuracio: configuracio, estat: estat, ara: t0 + 10)
        #expect(nou.pestanyes[id(2)]?.pane == pane("e"))
        #expect(nou.pestanyes[id(2)]?.sessioCodex == conversaA && nou.pestanyes[id(2)]?.carpetaSessioCodex == "/x/t2")
        #expect(nou.pestanyes[id(2)]?.origen == .marca)
        // Sense cap Codex (ha sortit), o amb el mateix: no canvia res.
        #expect(ActualitzaEstat.amb(lectura(codex: []), configuracio: configuracio, estat: nou, ara: t0 + 70) == nou)
        #expect(ActualitzaEstat.amb(lectura(codex: [codex(nil, pane: pane("e"), marca: id(2))]),
                                    configuracio: configuracio, estat: nou, ara: t0 + 70) == nou)
    }

    /// Un pane, una pestanya, també amb Codex: un Codex amb la marca de T3 al pane de T1 se l'emporta, i T1 conserva les seves
    /// converses.
    @Test func unPaneUnaPestanyaAmbCodex() {
        var estat = estatInicial
        estat.pestanyes[id(1)]?.sessioCodex = conversaB
        let nou = ActualitzaEstat.amb(lectura(codex: [codex(conversaA, pane: pane("a"), marca: id(3))]),
                                      configuracio: configuracio, estat: estat, ara: t0 + 10)
        #expect(nou.pestanyes[id(3)]?.pane == pane("a") && nou.pestanyes[id(3)]?.sessioCodex == conversaA)
        #expect(nou.pestanyes[id(1)]?.pane == nil)
        #expect(nou.pestanyes[id(1)]?.sessio == "s1" && nou.pestanyes[id(1)]?.sessioCodex == conversaB)
    }

    /// El Codex del pane d'una pestanya (`PaneLlegit.codex`) també compta, i un Claude i un Codex vius a dues pestanyes es
    /// posen al dia en la mateixa lectura.
    @Test func elsCodexDelsPanesIClaudeAlhora() {
        let pane1 = PaneLlegit(uuid: pane("b"), carpeta: "/x/t2", origenCarpeta: .pane, carpetaExisteix: true,
                               codex: codex(conversaA, pane: pane("b"), carpeta: "/x/t2"))
        var lectura = LecturaWarp(finestres: [FinestraLlegida(numero: 1, pestanyaActiva: 0, pestanyes: [
            PestanyaLlegida(posicio: 0, titol: "T2", color: nil, panes: [pane1]),
        ])], sessionsSensePestanya: [sessio("s9", pane: pane("a"))], avisos: [])
        lectura.sessionsCodex = []
        let nou = ActualitzaEstat.amb(lectura, configuracio: configuracio, estat: estatInicial, ara: t0 + 10)
        #expect(nou.pestanyes[id(1)]?.sessio == "s9" && nou.pestanyes[id(1)]?.sessioCodex == nil)
        #expect(nou.pestanyes[id(2)]?.sessioCodex == conversaA && nou.pestanyes[id(2)]?.sessio == nil)
    }

    /// La conversa de Codex d'una altra pestanya no és «la més recent» d'aquesta; la pròpia, sí; i la d'una pestanya que ja no
    /// és a la configuració, tampoc no compta.
    @Test func recordadaPerUnaAltraCodex() {
        var estat = estatInicial
        estat.pestanyes[id(1)]?.sessioCodex = conversaA
        estat.pestanyes[id(9)] = VincleEstat(origen: .marca, vista: t0, foraDesDe: t0, sessioCodex: conversaB)
        #expect(estat.conversaCodex(de: id(1)) == conversaA && estat.conversaCodex(de: id(2)) == nil)
        #expect(estat.recordadaPerUnaAltraCodex(conversaA, pestanya: id(2)))
        #expect(!estat.recordadaPerUnaAltraCodex(conversaA, pestanya: id(1)))
        #expect(!estat.recordadaPerUnaAltraCodex(conversaB, pestanya: id(2)))
        #expect(!estat.recordadaPerUnaAltra(conversaA, pestanya: id(2)), "la de Claude és a part")
    }

    /// Tornar a importar: la conversa del Codex viu, o la de l'entrada amb el mateix pane; «Lliga»: la viva, la pròpia o
    /// l'heretada; obrir (`ambPanes`): es manté.
    @Test func importarLligarIObrirConservenLaConversaDeCodex() {
        var estat = estatInicial
        estat.pestanyes[id(1)]?.sessioCodex = conversaA
        estat.pestanyes[id(1)]?.carpetaSessioCodex = "/x/t1"

        let importat = ActualitzaEstat.vincula([
            id(11): VincleImportat(pane: pane("a")),
            id(12): VincleImportat(pane: pane("x"), sessioCodex: conversaB, carpetaSessioCodex: "/x/t12"),
            id(13): VincleImportat(pane: pane("b")),
        ], estat: estat, ara: t0 + 5)
        #expect(importat.pestanyes[id(11)] == VincleEstat(pane: pane("a"), sessio: "s1", carpetaSessio: "/x/t1",
                                                           origen: .importacio, vista: t0 + 5, sessioCodex: conversaA,
                                                           carpetaSessioCodex: "/x/t1"))
        #expect(importat.pestanyes[id(12)]?.sessioCodex == conversaB && importat.pestanyes[id(12)]?.carpetaSessioCodex == "/x/t12")
        #expect(importat.pestanyes[id(13)]?.sessioCodex == nil)

        let lligat = ActualitzaEstat.lliga([
            id(1): VincleImportat(pane: pane("y")),
            id(3): VincleImportat(pane: pane("b")),
            id(2): VincleImportat(pane: pane("z"), sessioCodex: conversaB, carpetaSessioCodex: "/x/t2"),
        ], estat: estat, ara: t0 + 5)
        #expect(lligat.pestanyes[id(1)]?.sessioCodex == conversaA, "la pròpia")
        #expect(lligat.pestanyes[id(2)]?.sessioCodex == conversaB, "la viva")
        #expect(lligat.pestanyes[id(3)]?.sessioCodex == nil)
        var ambHeretada = estat
        ambHeretada.pestanyes[id(2)]?.sessioCodex = conversaB
        let heretat = ActualitzaEstat.lliga([id(3): VincleImportat(pane: pane("b"))], estat: ambHeretada, ara: t0 + 5)
        #expect(heretat.pestanyes[id(3)]?.sessioCodex == conversaB, "l'heretada del pane")

        let obert = ActualitzaEstat.ambPanes([id(1): pane("w")], shells: [:], estat: estat, ara: t0 + 10)
        #expect(obert.pestanyes[id(1)]?.pane == pane("w") && obert.pestanyes[id(1)]?.sessioCodex == conversaA
            && obert.pestanyes[id(1)]?.carpetaSessioCodex == "/x/t1")
    }
}

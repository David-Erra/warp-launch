import Foundation
import Observation
import Testing
@testable import WarpLaunchCore
@testable import WarpLaunchUI

// D19: l'ajust de la restauració sempre desactivat, i la foto de les finestres. Tot fals: cap fitxer ni cap Warp de debò.

/// Quantes vegades ha canviat el que s'observa (`withObservationTracking`).
private final class Comptador: @unchecked Sendable {
    private let pany = NSLock()
    private var n = 0
    var valor: Int { pany.withLock { n } }
    func suma() { pany.withLock { n += 1 } }
}

private func foto(_ panes: [String], titol: String = "T") -> LecturaWarp {
    LecturaWarp(finestres: [FinestraLlegida(numero: 1, pestanyaActiva: 0, pestanyes: panes.enumerated().map { i, p in
        PestanyaLlegida(posicio: i, titol: titol, color: nil, panes: [
            PaneLlegit(uuid: p, carpeta: "/x", origenCarpeta: .pane, carpetaExisteix: true),
        ])
    })], sessionsSensePestanya: [], avisos: [])
}

private final class Mon: @unchecked Sendable {
    private let pany = NSLock()
    private var estat = (ajust: false, obert: true, canvis: [Bool](), esperes: 0, fallades: 0, potPosar: true, posats: 0,
                         mesTard: 0, mesTardDesactivar: 0, ajustMesTard: 0, quanSObriWarp: 0, warpMaiObert: 0,
                         ara: TimeInterval(1000))
    private var lectura: @Sendable (Bool, Int) -> LecturaWarp = { _, _ in LecturaWarp(finestres: [], sessionsSensePestanya: [], avisos: []) }
    var enEsperar: @Sendable (Int) -> Void = { _ in }

    var ajust: Bool { get { pany.withLock { estat.ajust } } set { pany.withLock { estat.ajust = newValue } } }
    var obert: Bool { get { pany.withLock { estat.obert } } set { pany.withLock { estat.obert = newValue } } }
    var canvis: [Bool] { pany.withLock { estat.canvis } }
    var esperes: Int { pany.withLock { estat.esperes } }
    /// Quantes vegades més falla el pròxim `posa`.
    var fallades: Int { get { pany.withLock { estat.fallades } } set { pany.withLock { estat.fallades = newValue } } }
    /// Quantes vegades més el pròxim `posa` torna `.mesTard`, sense canviar res (0.31.3: `settings.toml` acaba de canviar).
    var mesTard: Int { get { pany.withLock { estat.mesTard } } set { pany.withLock { estat.mesTard = newValue } } }
    /// Com `mesTard`, però només per desactivar-lo.
    var mesTardDesactivar: Int {
        get { pany.withLock { estat.mesTardDesactivar } } set { pany.withLock { estat.mesTardDesactivar = newValue } }
    }
    /// Quantes vegades més el pròxim `ajust` torna `nil` (0.31.3).
    var ajustMesTard: Int {
        get { pany.withLock { estat.ajustMesTard } } set { pany.withLock { estat.ajustMesTard = newValue } }
    }
    /// Cada crida a `posa`, també les que no canvien res.
    var posats: Int { pany.withLock { estat.posats } }
    /// Quantes vegades més desactivar-lo torna `.quanSObriWarp`, sense canviar res (ronda 5: sense `settings.toml`, i amb
    /// Warp tancat o acabat d'obrir).
    var quanSObriWarp: Int {
        get { pany.withLock { estat.quanSObriWarp } } set { pany.withLock { estat.quanSObriWarp = newValue } }
    }
    /// Els segons que el Mac porta despert (decisió 3, 08/11/2026): els mou la prova, sense esperar.
    var ara: TimeInterval { get { pany.withLock { estat.ara } } set { pany.withLock { estat.ara = newValue } } }
    /// Quantes vegades més desactivar-lo refusa perquè no hi ha la carpeta de Warp (`Refusat.warpMaiObert`, 0.31.2).
    var warpMaiObert: Int {
        get { pany.withLock { estat.warpMaiObert } } set { pany.withLock { estat.warpMaiObert = newValue } }
    }

    /// `(ajust activat, segons passats)` → què hi ha a la base.
    func base(_ cos: @escaping @Sendable (Bool, Int) -> LecturaWarp) { pany.withLock { lectura = cos } }

    var entorn: RefrescWarp.Entorn {
        RefrescWarp.Entorn(
            ajust: { [self] in
                pany.withLock {
                    guard estat.ajustMesTard == 0 else {
                        estat.ajustMesTard -= 1
                        return nil
                    }
                    return estat.ajust
                }
            },
            posa: { [self] nou in
                try pany.withLock {
                    estat.posats += 1
                    if estat.fallades > 0 {
                        estat.fallades -= 1
                        throw AjustRestauracio.Refusat(description: "no s'ha pogut escriure")
                    }
                    if estat.mesTard > 0 {
                        estat.mesTard -= 1
                        return .mesTard
                    }
                    if !nou, estat.mesTardDesactivar > 0 {
                        estat.mesTardDesactivar -= 1
                        return .mesTard
                    }
                    if !nou, estat.quanSObriWarp > 0 {
                        estat.quanSObriWarp -= 1
                        return .quanSObriWarp
                    }
                    if !nou, estat.warpMaiObert > 0 {
                        estat.warpMaiObert -= 1
                        throw AjustRestauracio.Refusat(description: "no hi ha la carpeta de Warp", warpMaiObert: true)
                    }
                    let canvia = estat.ajust != nou
                    if canvia { estat.canvis.append(nou) }
                    estat.ajust = nou
                    return canvia ? .escrit : .jaHiEra
                }
            },
            warpObert: { [self] in obert },
            llegeixBase: { [self] in pany.withLock { lectura(estat.ajust, estat.esperes) } },
            espera: { [self] _ in
                let n = pany.withLock { estat.esperes += 1; return estat.esperes }
                enEsperar(n)
                try Task.checkCancellation()
            },
            segonsDespert: { [self] in ara })
    }
}

/// Els terminals vius, com els diu la lectura.
private func amb(_ lectura: LecturaWarp, terminals: [String]) -> LecturaWarp {
    var l = lectura
    l.terminals = terminals.enumerated().map { TerminalViu(pid: Int32($0), carpeta: nil, pane: $1) }
    return l
}

/// El refresc d'un `Mon`, anotant què diu `RefrescWarp.demanaGest` (1.0.8) mentre dura: en començar cada espera i just abans de
/// cada desactivació de l'ajust. Al fil principal, com el refresc.
@MainActor
private final class Gest {
    private(set) var refresc: RefrescWarp?
    /// `demanaGest` en començar cada espera: la de la volta 1, la de la 2…
    private(set) var enEsperar: [Bool] = []
    /// `demanaGest` just abans de cada `posa(false)`.
    private(set) var enDesactivar: [Bool] = []

    /// - Parameter abansDEsperar: el que passa en començar l'espera de cada volta (1, 2…), abans de la del `Mon`: per aturar-hi
    ///   el refresc amb una `Porta`.
    init(_ mon: Mon, abansDEsperar: @escaping @Sendable (Int) async -> Void = { _ in }) {
        var entorn = mon.entorn
        let espera = entorn.espera, posa = entorn.posa
        entorn.espera = { [self] durada in
            let volta = await MainActor.run {
                enEsperar.append(refresc?.demanaGest == true)
                return enEsperar.count
            }
            await abansDEsperar(volta)
            try await espera(durada)
        }
        // `posa` és sincrònic, i el refresc el crida des del fil principal.
        entorn.posa = { [self] nou in
            if !nou { MainActor.assumeIsolated { enDesactivar.append(refresc?.demanaGest == true) } }
            return try posa(nou)
        }
        refresc = RefrescWarp(entorn: entorn)
    }
}

/// El refresc, per a un tancament de l'entorn que s'ha de crear abans que ell.
private final class CaixaRefresc: @unchecked Sendable {
    var refresc: RefrescWarp?
}

/// Com es talla un refresc en curs: abans d'engegar Warp o de sortir (`tanca`), en demanar sortir (`atura`) o amb «Restaura Warp
/// i surt…» (`retira`).
enum TallDelRefresc: String, CaseIterable, Sendable {
    case tanca, atura, retira

    @MainActor func fes(_ refresc: RefrescWarp) throws {
        switch self {
        case .tanca: refresc.tanca()
        case .atura: refresc.atura()
        case .retira: try refresc.retira(posant: false)
        }
    }
}

@MainActor
@Suite struct RefrescWarpTests {
    /// Actualització automàtica (docs/disseny.md, secció 11, 3.2): `refrescant` és cert mentre dura el refresc.
    @Test func refrescantNomesMentreDuraElRefresc() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa"]) }
        let porta = Porta()
        var entorn = mon.entorn
        entorn.espera = { _ in await porta.espera() }
        let r = RefrescWarp(entorn: entorn)
        #expect(!r.refrescant)
        let tasca = Task { await r.refresca() }
        for _ in 0..<1000 where !r.refrescant { await Task.yield() }
        #expect(r.refrescant)
        await porta.obre()
        _ = await tasca.value
        #expect(!r.refrescant)
    }

    /// La foto és antiga fins que l'ajust porta 2 s activat: s'acaba tot just Warp desa, i deixa l'ajust desactivat.
    @Test func quanWarpDesaEsDesactivaDeSeguida() async throws {
        let mon = Mon()
        mon.base { _, segons in amb(segons >= 2 ? foto(["aa", "bb"]) : foto(["aa"]), terminals: ["aa", "bb"]) }
        let r = RefrescWarp(entorn: mon.entorn)
        let lectura = try await r.refresca().get()
        #expect(lectura.finestres[0].pestanyes.count == 2)
        #expect(lectura.avisos.isEmpty)
        #expect(lectura.fotoSenseCanvis == false, "Warp ha desat (1.0.8)")
        #expect(mon.canvis == [true, false])
        #expect(mon.esperes == 2)
        #expect(!mon.ajust)
    }

    /// Sense cap canvi i tot quadra: l'estona mínima, no els 30 s.
    @Test func senseCanvisNomesLEstonaMinima() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa"]) }
        _ = try await RefrescWarp(entorn: mon.entorn).refresca().get()
        #expect(mon.esperes == RefrescWarp.segonsMinim)
        #expect(mon.canvis == [true, false])
    }

    /// Warp no desa: 30 s com a màxim, l'ajust acaba desactivat i la lectura ho avisa.
    @Test func siWarpNoDesaAvisaAlsTrentaSegons() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
        let lectura = try await RefrescWarp(entorn: mon.entorn).refresca().get()
        #expect(mon.esperes == RefrescWarp.segonsMaxim)
        #expect(!mon.ajust)
        #expect(lectura.avisos == [lectura.avisFinestresAntigues])
    }

    // MARK: - Si Warp ha desat durant el refresc (1.0.8)

    /// El defecte de la 1.0.7 (07/12/2026): Warp només desa quan hi passa alguna cosa, i si l'usuari es queda a l'editor la
    /// foto no canvia en tota l'espera. La lectura ho diu (`fotoSenseCanvis`), i l'avís demana tornar-ho a provar passant a
    /// Warp mentre l'app llegeix: no «espera 1 minut» (no s'ha tancat res), ni l'ordre al revés de la 1.0.7.
    @Test func siWarpNoDesaEnTotaLEsperaHoDiu() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
        let lectura = try await RefrescWarp(entorn: mon.entorn).refresca().get()
        #expect(mon.esperes == RefrescWarp.segonsMaxim && mon.canvis == [true, false])
        #expect(lectura.fotoSenseCanvis == true)
        #expect(lectura.fotoSenseRefrescar == nil, "l'ajust sí que s'ha activat")
        let avis = try #require(lectura.avisFoto)
        #expect(avis == """
            Warp no ha desat les finestres: n'hi ha 1 pestanya desada i 2 terminals vius. Pot ser antic: torna-ho a provar i, \
            mentre l'app llegeix, passa a Warp o canvia-hi de finestra.
            """)
        #expect(!avis.contains("1 minut") && !avis.contains("Actualitza"))
        #expect(lectura.avisos == [avis])
    }

    /// Warp sí que desa (la foto canvia), però encara hi ha un terminal de més, com quan s'acaba de tancar una pestanya, que
    /// Warp manté viva 1 minut: llavors sí que cal esperar, i l'avís no diu que Warp no ha desat.
    @Test func siWarpDesaIEncaraNoQuadraDiuQueCalEsperar() async throws {
        let mon = Mon()
        mon.base { _, segons in amb(segons >= 2 ? foto(["aa", "bb"]) : foto(["aa"]), terminals: ["aa", "bb", "cc"]) }
        let lectura = try await RefrescWarp(entorn: mon.entorn).refresca().get()
        #expect(mon.esperes == RefrescWarp.segonsMaxim && mon.canvis == [true, false])
        #expect(lectura.fotoSenseCanvis == false)
        let avis = try #require(lectura.avisFoto)
        #expect(avis == """
            Les finestres que Warp ha desat no quadren amb el que hi ha obert: n'hi ha 2 pestanyes desades i 3 terminals vius. \
            Si acabes de tancar alguna pestanya o finestra a Warp, espera 1 minut i torna-ho a provar.
            """)
        #expect(lectura.avisos == [avis])
    }

    /// Dues ordres seguides: a la primera Warp desa; la segona, idèntica, ja no veu cap canvi (Warp ja havia desat). Dins
    /// dels 90 s no diu que Warp no desa; passats, sí. Amb els segons del Mac despert, que la prova mou sense esperar.
    @Test func duesOrdresSeguidesRecordenQueWarpHaDesat() async throws {
        let mon = Mon()
        mon.base { _, segons in amb(segons >= 2 ? foto(["aa", "bb"]) : foto(["aa"]), terminals: ["aa", "bb", "cc"]) }
        let r = RefrescWarp(entorn: mon.entorn)
        let primera = try await r.refresca().get()
        #expect(primera.fotoSenseCanvis == false)

        mon.base { _, _ in amb(foto(["aa", "bb"]), terminals: ["aa", "bb", "cc"]) }
        mon.ara += RefrescWarp.segonsDesatRecent
        let segona = try await r.refresca().get()
        #expect(segona.fotoSenseCanvis == false, "Warp ha desat fa poc: la foto ja no havia de canviar")
        #expect(segona.avisFoto?.contains("espera 1 minut") == true)

        // La segona no ha vist cap canvi: els 90 s compten des de la primera.
        mon.ara += 1
        let tercera = try await r.refresca().get()
        #expect(tercera.fotoSenseCanvis == true, "fa més de 90 s de l'últim desat")
        #expect(tercera.avisFoto?.contains("Warp no ha desat les finestres") == true)
        #expect(tercera.avisFoto?.contains("1 minut") == false)
    }

    /// Un canvi vist només en una lectura que no quadra amb els terminals també compta: fins a la 1.0.7, aquestes lectures
    /// no es comparaven amb la foto d'abans. Aquí Warp desa al segon 3 (un títol nou) i al 4 torna a desar el d'abans: la
    /// lectura final és igual que la inicial, però Warp ha desat.
    @Test func unCanviEnUnaLecturaQueNoQuadraTambeCompta() async throws {
        let mon = Mon()
        mon.base { _, segons in amb(foto(["aa"], titol: segons == 3 ? "U" : "T"), terminals: ["aa", "bb"]) }
        let lectura = try await RefrescWarp(entorn: mon.entorn).refresca().get()
        #expect(mon.esperes == RefrescWarp.segonsMaxim, "no canvia quant s'espera")
        #expect(lectura.finestres[0].pestanyes[0].titol == "T")
        #expect(lectura.fotoSenseCanvis == false)
        #expect(lectura.avisFoto?.contains("espera 1 minut") == true)
    }

    /// Quan l'app no ha pogut demanar el desat (`settings.toml` acaba de canviar, o un error), o el refresc no ha arribat al
    /// final (Warp tancat, o que es tanca enmig), no se sap si Warp ha desat: `nil`, i l'avís és el de «no ha desat».
    @Test func senseHaverEsperatNoSeSapSiWarpHaDesat() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
        let r = RefrescWarp(entorn: mon.entorn)
        mon.mesTard = 1
        let mesTard = try await r.refresca().get()
        #expect(mesTard.fotoSenseRefrescar == true && mesTard.fotoSenseCanvis == nil)
        #expect(mesTard.avisFoto?.contains("Warp no ha desat les finestres") == true)
        mon.fallades = 1
        let fallada = try await r.refresca().get()
        #expect(fallada.fotoSenseRefrescar == true && fallada.fotoSenseCanvis == nil)
        #expect(mon.esperes == 0 && mon.canvis.isEmpty)

        mon.enEsperar = { [unowned mon] n in if n == 3 { mon.obert = false } }
        let tancatEnmig = try await r.refresca().get()
        #expect(tancatEnmig.fotoSenseCanvis == nil && tancatEnmig.avisFoto == LecturaWarp.avisFotoWarpTancat)
        let tancat = try await r.refresca().get()
        #expect(tancat.fotoSenseCanvis == nil && tancat.fotoSenseRefrescar == nil)
    }

    /// Una foto que quadra amb els terminals no porta cap avís, hagi desat Warp (una pestanya nova) o no (res per desar).
    @Test func unaFotoQueQuadraNoPortaCapAvis() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa"]) }
        let igual = try await RefrescWarp(entorn: mon.entorn).refresca().get()
        #expect(igual.avisFoto == nil && igual.avisos.isEmpty && igual.fotoSenseRefrescar == nil)
        #expect(igual.finestresQuadrenAmbTerminals)

        let altre = Mon()
        altre.base { _, segons in amb(segons >= 2 ? foto(["aa", "bb"]) : foto(["aa"]), terminals: ["aa", "bb"]) }
        let desada = try await RefrescWarp(entorn: altre.entorn).refresca().get()
        #expect(desada.avisFoto == nil && desada.avisos.isEmpty && desada.fotoSenseCanvis == false)
    }

    /// Un refresc que acaba quadrant no es recorda (revisió de la 1.0.8): Warp ha desat i la foto quadra; tot seguit s'obre
    /// una pestanya més i l'ordre es repeteix, dins dels 90 s, sense tocar Warp. La foto no canvia perquè Warp no ha desat, no
    /// perquè ja ho hagués fet: ha de dir «Warp no ha desat» i demanar el gest, no «espera 1 minut» (no s'ha tancat res: seria
    /// el defecte del 07/12/2026). Amb la memòria dels 90 s també després d'un refresc que quadra, deia el contrari.
    @Test func unRefrescQueAcabaQuadrantNoEsRecorda() async throws {
        let mon = Mon()
        mon.base { _, segons in amb(segons >= 2 ? foto(["aa", "bb"]) : foto(["aa"]), terminals: ["aa", "bb"]) }
        let r = RefrescWarp(entorn: mon.entorn)
        let primera = try await r.refresca().get()
        #expect(primera.fotoSenseCanvis == false && primera.finestresQuadrenAmbTerminals && primera.avisFoto == nil)

        // Una pestanya nova («cc»), i la mateixa ordre al cap de 10 s: Warp no desa res.
        mon.base { _, _ in amb(foto(["aa", "bb"]), terminals: ["aa", "bb", "cc"]) }
        mon.ara += 10
        let segona = try await r.refresca().get()
        #expect(mon.esperes == 2 + RefrescWarp.segonsMaxim, "no canvia quant s'espera")
        #expect(segona.fotoSenseCanvis == true, "el desat d'abans, que ja quadrava, no explica que ara no quadri")
        let avis = try #require(segona.avisFoto)
        #expect(avis == """
            Warp no ha desat les finestres: n'hi ha 2 pestanyes desades i 3 terminals vius. Pot ser antic: torna-ho a provar i, \
            mentre l'app llegeix, passa a Warp o canvia-hi de finestra.
            """)
        #expect(!avis.contains("1 minut"))
    }

    /// El desat es recorda encara que la lectura final falli (el permís de macOS, just en acabar): Warp ha desat igualment, i
    /// l'ordre repetida de seguida, que ja no veu cap canvi, no diu que Warp no desa.
    @Test func elDesatEsRecordaEncaraQueLaLecturaFinalFalli() async throws {
        let mon = Mon()
        mon.base { _, segons in amb(segons >= 2 ? foto(["aa", "bb"]) : foto(["aa"]), terminals: ["aa", "bb", "cc"]) }
        var entorn = mon.entorn
        let llegeix = entorn.llegeixBase
        let falla = Bandera(true)
        // La lectura final: després de l'espera, amb l'ajust ja desactivat.
        entorn.llegeixBase = { [unowned mon] in
            if falla.valor, !mon.ajust, mon.esperes > 0 { throw ErrorLectura.macOSNoDeixaLlegir }
            return try llegeix()
        }
        let r = RefrescWarp(entorn: entorn)
        guard case .failure = await r.refresca() else {
            Issue.record("la lectura final havia de fallar")
            return
        }
        #expect(mon.esperes == RefrescWarp.segonsMaxim && !mon.ajust)

        falla.valor = false
        mon.base { _, _ in amb(foto(["aa", "bb"]), terminals: ["aa", "bb", "cc"]) }
        mon.ara += 10
        let segona = try await r.refresca().get()
        #expect(segona.fotoSenseCanvis == false, "Warp ha desat fa poc")
        #expect(segona.avisFoto?.contains("espera 1 minut") == true)
    }

    /// La lectura final també es compara amb la foto d'abans (revisió de la 1.0.8): Warp pot desar just quan s'acaba l'espera,
    /// i el canvi només es veu a la lectura de després de desactivar l'ajust. Aquí la base no canvia en cap de les 30 voltes
    /// (l'ajust, activat) i sí a la lectura final: Warp ha desat, quadri la foto o no.
    @Test func elCanviQueNomesEsVeuALaLecturaFinalTambeCompta() async throws {
        let mon = Mon()
        mon.base { ajust, segons in
            amb(!ajust && segons > 0 ? foto(["aa", "bb"]) : foto(["aa"]), terminals: ["aa", "bb", "cc"])
        }
        let lectura = try await RefrescWarp(entorn: mon.entorn).refresca().get()
        #expect(mon.esperes == RefrescWarp.segonsMaxim && mon.canvis == [true, false])
        #expect(lectura.finestres[0].pestanyes.count == 2)
        #expect(lectura.fotoSenseCanvis == false, "Warp ha desat: la foto final no és la d'abans")
        #expect(lectura.avisFoto?.hasPrefix("Les finestres que Warp ha desat no quadren amb el que hi ha obert") == true)
        #expect(lectura.avisFoto?.contains("Warp no ha desat") == false)

        // I si la foto final ja quadra, tampoc no diu que Warp no ha desat (i no porta cap avís).
        let altre = Mon()
        altre.base { ajust, segons in amb(!ajust && segons > 0 ? foto(["aa", "bb"]) : foto(["aa"]), terminals: ["aa", "bb"]) }
        let quadra = try await RefrescWarp(entorn: altre.entorn).refresca().get()
        #expect(altre.esperes == RefrescWarp.segonsMaxim)
        #expect(quadra.fotoSenseCanvis == false && quadra.avisFoto == nil && quadra.finestresQuadrenAmbTerminals)
    }

    /// Un refresc tallat amb Warp obert (`tanca`, abans d'engegar Warp o de sortir; `atura`; `retira`) no ha esperat fins al
    /// final: no se sap si Warp hauria desat, i `fotoSenseCanvis` queda a `nil`. Fins ara només es provava amb Warp tancat
    /// enmig, que ja ho deixa a `nil` per un altre camí (l'avís de Warp tancat). Aquí Warp és obert tota l'estona i la foto no
    /// canvia: sense mirar si s'ha tallat, diria que Warp no ha desat (`true`) després de 3 voltes.
    @Test(arguments: TallDelRefresc.allCases)
    func unRefrescTallatAmbWarpObertNoDiuSiWarpHaDesat(tall: TallDelRefresc) async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
        let porta = Porta()
        let gest = Gest(mon) { volta in if volta == 4 { await porta.espera() } }
        let r = try #require(gest.refresc)
        let tasca = Task { await r.refresca() }
        #expect(await esperaQue { await porta.hiHaQuiEspera }, "el refresc no ha arribat a la volta 4")
        #expect(mon.ajust && mon.esperes == 3)
        try tall.fes(r)
        #expect(!mon.ajust)
        await porta.obre()
        let lectura = try await tasca.value.get()
        #expect(mon.obert && mon.esperes < RefrescWarp.segonsMaxim, "Warp és obert, i l'espera s'ha tallat")
        #expect(lectura.fotoSenseCanvis == nil, "\(tall): no s'ha esperat fins al final")
        #expect(lectura.fotoSenseRefrescar == nil, "l'ajust sí que s'havia activat")
        #expect(!mon.ajust)
    }

    /// El mateix si Warp es tanca a mig refresc i ja torna a ser obert quan s'acaba (l'usuari el reinicia): l'espera s'ha
    /// tallat a la volta 3, i que Warp sigui obert al final no vol dir que s'hagi esperat. Ni la tasca cancel·lada ni «Warp
    /// tancat» ho veuen: només que l'espera s'ha tallat.
    @Test func siWarpEsTancaIEsTornaAObrirEnmigNoDiuSiWarpHaDesat() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
        mon.enEsperar = { [unowned mon] n in if n == 3 { mon.obert = false } }
        var entorn = mon.entorn
        let posa = entorn.posa
        // Quan el refresc desactiva l'ajust, Warp ja torna a ser obert.
        entorn.posa = { [unowned mon] nou in
            if !nou { mon.obert = true }
            return try posa(nou)
        }
        let lectura = try await RefrescWarp(entorn: entorn).refresca().get()
        #expect(mon.esperes == 3 && mon.obert && !mon.ajust)
        #expect(lectura.avisFoto == lectura.avisFinestresAntigues, "Warp és obert i la foto no quadra")
        #expect(lectura.fotoSenseCanvis == nil, "l'espera s'ha tallat a la volta 3: no se sap si Warp hauria desat")
    }

    /// Warp es tanca quan l'espera ja ha fet les 30 voltes, mentre l'app desactiva l'ajust i abans de la lectura final: res no
    /// ha tallat l'espera, i només que Warp ja no sigui obert deixa `fotoSenseCanvis` a `nil` («Warp és tancat»). Sense
    /// mirar-ho, la lectura diria alhora «Warp és tancat» i que Warp no ha desat (`true`).
    @Test func siWarpEsTancaEnAcabarLEsperaNoDiuSiWarpHaDesat() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
        var entorn = mon.entorn
        let posa = entorn.posa
        // Quan el refresc desactiva l'ajust, Warp ja és tancat.
        entorn.posa = { [unowned mon] nou in
            if !nou { mon.obert = false }
            return try posa(nou)
        }
        let lectura = try await RefrescWarp(entorn: entorn).refresca().get()
        #expect(mon.esperes == RefrescWarp.segonsMaxim && !mon.obert && !mon.ajust)
        #expect(lectura.avisFoto == LecturaWarp.avisFotoWarpTancat)
        #expect(lectura.fotoSenseCanvis == nil, "Warp s'ha tancat en acabar l'espera")
    }

    /// El tall (`tanca`, `atura` o `retira`) arriba quan l'espera ja ha fet les 30 voltes, mentre l'app desactiva l'ajust: res
    /// no ha tallat l'espera, i només la tasca cancel·lada deixa `fotoSenseCanvis` a `nil`, com en qualsevol altre tall.
    @Test(arguments: TallDelRefresc.allCases)
    func unTallQuanLEsperaJaSHaAcabatNoDiuSiWarpHaDesat(tall: TallDelRefresc) async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
        var entorn = mon.entorn
        let posa = entorn.posa
        let fet = Bandera(false)
        let caixa = CaixaRefresc()
        // `posa` és sincrònic, i el refresc el crida des del fil principal: el tall, dins de la primera desactivació.
        entorn.posa = { nou in
            if !nou, !fet.valor {
                fet.valor = true
                try MainActor.assumeIsolated { if let r = caixa.refresc { try tall.fes(r) } }
            }
            return try posa(nou)
        }
        let r = RefrescWarp(entorn: entorn)
        caixa.refresc = r
        let lectura = try await r.refresca().get()
        #expect(fet.valor && mon.esperes == RefrescWarp.segonsMaxim && mon.obert && !mon.ajust)
        #expect(lectura.fotoSenseCanvis == nil, "\(tall): tallat després de l'espera sencera")
    }

    // MARK: - El gest, només quan pot servir (1.0.8)

    /// Revisió de la 1.0.8: Warp triga fins a 2 s a notar l'ajust (docs/fets-verificats.md, 07/12/2026, «Un temps mort en
    /// començar»), i un clic fet abans no desa res. `demanaGest` és fals fins que la volta 2 de l'espera ha passat; cert des
    /// de llavors, mentre el refresc espera; i fals en sortir de l'espera, abans de desactivar l'ajust. S'observa: les vistes
    /// (el bàner de progrés i els fulls d'importar i de lligar) en treuen la línia «Fes clic a una finestra de Warp.».
    @Test func elGestNomesEsDemanaQuanWarpJaHaNotatLAjust() async throws {
        #expect(RefrescWarp.voltesAbansDelGest == 2)
        // Warp no desa en tota l'espera: les 30 voltes.
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
        let gest = Gest(mon)
        let r = try #require(gest.refresc)
        #expect(!r.demanaGest, "abans de cap refresc")
        let canvis = Comptador()
        withObservationTracking { _ = r.demanaGest } onChange: { canvis.suma() }
        _ = try await r.refresca().get()
        // En començar l'espera de les voltes 1 i 2, encara no; des de la 3 (la 2 ja ha passat), sí.
        #expect(gest.enEsperar == [false, false] + Array(repeating: true, count: RefrescWarp.segonsMaxim - 2))
        #expect(gest.enDesactivar == [false], "abans de desactivar l'ajust, el gest ja no es demana")
        #expect(!r.demanaGest, "en acabar")
        #expect(canvis.valor == 1, "les vistes se n'han d'assabentar")

        // Warp desa a la volta 3 i tot quadra: surt de seguida, i tampoc no queda demanant el gest.
        let altre = Mon()
        altre.base { _, segons in amb(segons >= 3 ? foto(["aa", "bb"]) : foto(["aa"]), terminals: ["aa", "bb"]) }
        let curt = Gest(altre)
        _ = try await #require(curt.refresc).refresca().get()
        #expect(curt.enEsperar == [false, false, true] && curt.enDesactivar == [false])
        #expect(curt.refresc?.demanaGest == false)

        // Warp desa abans que passi la volta 2 (ja el tocaven): el gest no s'arriba a demanar.
        let rapid = Mon()
        rapid.base { _, segons in amb(segons >= 1 ? foto(["aa", "bb"]) : foto(["aa"]), terminals: ["aa", "bb"]) }
        let aviat = Gest(rapid)
        let senseCanvis = Comptador()
        withObservationTracking { _ = aviat.refresc?.demanaGest } onChange: { senseCanvis.suma() }
        _ = try await #require(aviat.refresc).refresca().get()
        #expect(aviat.enEsperar == [false] && aviat.enDesactivar == [false] && senseCanvis.valor == 0)
    }

    /// Quan el refresc no espera cap desat, el gest no es demana mai: sense poder activar l'ajust (`settings.toml` acaba de
    /// canviar, o un error), amb Warp tancat, sense la base de Warp, amb l'app sortint (`atura`) o retirat. Un clic a Warp no hi
    /// serviria de res.
    @Test func senseEsperarCapDesatElGestNoEsDemana() async throws {
        /// Un refresc sencer amb `mon`: cap canvi de `demanaGest`, cap espera.
        func senseGest(_ mon: Mon, _ cas: String, prepara: (RefrescWarp) throws -> Void = { _ in }) async throws {
            let gest = Gest(mon)
            let r = try #require(gest.refresc)
            try prepara(r)
            let canvis = Comptador()
            withObservationTracking { _ = r.demanaGest } onChange: { canvis.suma() }
            _ = await r.refresca()
            #expect(canvis.valor == 0 && !r.demanaGest, "\(cas)")
            #expect(gest.enEsperar.isEmpty && mon.esperes == 0, "\(cas): no ha esperat")
            #expect(gest.enDesactivar.allSatisfy { !$0 }, "\(cas)")
        }
        func mon(_ canvia: (Mon) -> Void = { _ in }) -> Mon {
            let mon = Mon()
            mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
            canvia(mon)
            return mon
        }
        try await senseGest(mon { $0.mesTard = 1 }, "settings.toml acaba de canviar")
        try await senseGest(mon { $0.fallades = 1 }, "no es pot activar")
        try await senseGest(mon { $0.obert = false }, "Warp tancat")
        try await senseGest(mon(), "l'app surt") { $0.atura() }
        try await senseGest(mon(), "retirat") { try $0.retira(posant: nil) }
        let senseBase = Mon()
        senseBase.base { _, _ in
            var lectura = LecturaWarp(finestres: [], sessionsSensePestanya: [], avisos: [], warpObert: true,
                                      terminals: [TerminalViu(pid: 51)], warpDesaFinestres: false)
            lectura.warpSenseBase = true
            return lectura
        }
        try await senseGest(senseBase, "sense la base de Warp")
    }

    /// Tallar el refresc (`tanca`, `atura`, `retira`) quan ja demana el gest: en acabar la crida ja no el demana, sense esperar
    /// que el cicle surti de l'espera. L'ajust ja és desactivat, i un clic a Warp ja no serviria. `EstatWarp.demanaGest`, que
    /// és el que miren les vistes, diu el mateix que el refresc, i sense refresc (una carpeta de prova), mai.
    @Test(arguments: TallDelRefresc.allCases)
    func enTallarElRefrescJaNoEsDemanaElGest(tall: TallDelRefresc) async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
        let porta = Porta()
        let gest = Gest(mon) { volta in if volta == 4 { await porta.espera() } }
        let r = try #require(gest.refresc)
        let warp = EstatWarp(lector: { amb(foto(["aa"]), terminals: ["aa", "bb"]) })
        #expect(!warp.demanaGest, "sense refresc, mai")
        warp.refresc = r
        #expect(!warp.demanaGest)
        let canvis = Comptador()
        withObservationTracking { _ = warp.demanaGest } onChange: { canvis.suma() }

        let tasca = Task { await warp.llegeixAmbFinestres() }
        #expect(await esperaQue { await porta.hiHaQuiEspera }, "el refresc no ha arribat a la volta 4")
        #expect(gest.enEsperar == [false, false, true, true])
        #expect(r.demanaGest && warp.demanaGest && mon.ajust, "a la volta 4, amb l'ajust activat, el demana")
        #expect(canvis.valor == 1, "les vistes se n'han d'assabentar")

        try tall.fes(r)
        #expect(!r.demanaGest && !warp.demanaGest, "\(tall): en acabar la crida ja no el demana")
        #expect(!mon.ajust)
        await porta.obre()
        await tasca.value
        #expect(!r.demanaGest && !warp.demanaGest)
        #expect(gest.enDesactivar.allSatisfy { !$0 }, "cap desactivació amb el gest encara demanat: \(gest.enDesactivar)")
    }

    /// Warp tancat: es llegeix el que hi ha i no s'escriu res: amb l'ajust activat, en obrir-se restauraria les finestres.
    @Test func ambWarpTancatLlegeixIlaFotoSenseEscriure() async throws {
        let mon = Mon()
        mon.obert = false
        mon.base { _, _ in foto(["aa"]) }
        let lectura = try await RefrescWarp(entorn: mon.entorn).refresca().get()
        #expect(lectura.finestres.count == 1)
        #expect(lectura.avisFoto == LecturaWarp.avisFotoWarpTancat)
        #expect(lectura.avisos == [LecturaWarp.avisFotoWarpTancat])
        #expect(mon.canvis.isEmpty && mon.esperes == 0)
    }

    /// Sense cap Warp ni la seva base, la lectura de l'app no té finestres (`Lector.llegeixDeLApp`): no hi ha cap foto, i no
    /// diu que n'és una d'antiga. Ni a la lectura ni al menú.
    @Test func senseCapWarpNoDiuQueEsUnaFoto() async throws {
        let mon = Mon()
        mon.obert = false
        mon.base { _, _ in
            var lectura = LecturaWarp(finestres: [], sessionsSensePestanya: [], avisos: [], warpObert: false,
                                      warpDesaFinestres: false)
            lectura.warpPreview = .capWarp
            return lectura
        }
        let lectura = try await RefrescWarp(entorn: mon.entorn).refresca().get()
        #expect(lectura.avisFoto == nil && lectura.avisos.isEmpty && lectura.warpPreview == .capWarp)
        #expect(mon.canvis.isEmpty && mon.esperes == 0)
        let estat = EstatWarp(lector: { LecturaWarp(finestres: [], sessionsSensePestanya: [], avisos: []) })
        estat.refresc = RefrescWarp(entorn: mon.entorn)
        await estat.llegeixAmbFinestres()
        #expect(estat.avisFoto == nil && estat.descripcio == "Warp: 0 terminals · 0 sessions de Claude")
    }

    /// Warp Stable sense la seva base (`warpSenseBase`: Warp encara no hi ha desat res). Amb Warp obert, el refresc no activa
    /// l'ajust, com quan la base no es podia llegir; amb Warp tancat, tampoc. La lectura no és cap error ni cap foto, i el
    /// menú diu els terminals, com la lectura de cada minut, i no «no s'ha pogut llegir».
    @Test(arguments: [true, false])
    func senseLaBaseNoActivaLAjust(obert: Bool) async throws {
        let mon = Mon()
        mon.obert = obert
        mon.base { _, _ in
            var lectura = LecturaWarp(finestres: [], sessionsSensePestanya: [], avisos: [], warpObert: obert,
                                      terminals: obert ? [TerminalViu(pid: 51)] : [], warpDesaFinestres: false)
            lectura.warpSenseBase = true
            return lectura
        }
        let lectura = try await RefrescWarp(entorn: mon.entorn).refresca().get()
        #expect(lectura.warpSenseBase == true && lectura.avisFoto == nil && lectura.avisos.isEmpty)
        #expect(mon.canvis.isEmpty && mon.posats == 0 && mon.esperes == 0 && !mon.ajust)
        let estat = EstatWarp(lector: { LecturaWarp(finestres: [], sessionsSensePestanya: [], avisos: []) })
        estat.refresc = RefrescWarp(entorn: mon.entorn)
        await estat.llegeixAmbFinestres()
        #expect(estat.avisFoto == nil)
        #expect(estat.descripcio == "Warp: \(obert ? "1 terminal" : "0 terminals") · 0 sessions de Claude")
        #expect(mon.posats == 0)
    }

    /// Warp es tanca a mig refresc: es desactiva de seguida, sense esperar.
    @Test func siWarpEsTancaAMigRefrescEsDesactiva() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
        mon.enEsperar = { [unowned mon] n in if n == 3 { mon.obert = false } }
        let lectura = try await RefrescWarp(entorn: mon.entorn).refresca().get()
        #expect(mon.esperes == 3 && !mon.ajust)
        #expect(lectura.avisFoto == LecturaWarp.avisFotoWarpTancat)
        #expect(lectura.fotoSenseCanvis == nil, "no s'ha esperat fins al final: no se sap si Warp hauria desat (1.0.8)")
    }

    /// Dos refrescos alhora són un de sol.
    @Test func dosRefrescosAlhoraSonUnDeSol() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa"]) }
        let r = RefrescWarp(entorn: mon.entorn)
        async let a = r.refresca()
        async let b = r.refresca()
        _ = await (a, b)
        #expect(mon.canvis == [true, false])
    }

    /// `vigila`: fora d'un refresc l'ajust es torna a desactivar (app penjada, núvol de Warp o a mà).
    @Test func laVigilanciaDesactivaLAjust() {
        let mon = Mon()
        mon.ajust = true
        let r = RefrescWarp(entorn: mon.entorn)
        r.vigila()
        #expect(!mon.ajust && r.avis == nil)
        r.vigila()
        #expect(mon.canvis == [false])
    }

    /// Durant un refresc no ha de desactivar l'ajust.
    @Test func laVigilanciaNoToquaUnRefrescEnCurs() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa"]) }
        let continua = AsyncStream<Void>.makeStream()
        let comenca = AsyncStream<Void>.makeStream()
        var entorn = mon.entorn
        let primera = entorn.espera
        entorn.espera = { d in
            comenca.continuation.yield()
            for await _ in continua.stream { break }
            try await primera(d)
        }
        let bloquejat = RefrescWarp(entorn: entorn)
        let tasca = Task { await bloquejat.refresca() }
        for await _ in comenca.stream { break }
        #expect(mon.ajust)
        bloquejat.vigila()
        #expect(mon.ajust, "el refresc és obert")
        continua.continuation.finish()
        _ = await tasca.value
        #expect(!mon.ajust)
    }

    /// `tanca`, abans de sortir o d'engegar Warp: en acabar la crida ja és desactivat, sense esperar el refresc.
    @Test func tancarDesactivaAlMoment() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
        let comenca = AsyncStream<Void>.makeStream()
        var entorn = mon.entorn
        let primera = entorn.espera
        entorn.espera = { d in
            comenca.continuation.yield()
            try await primera(d)
            try await Task.sleep(for: .milliseconds(20))
        }
        let r = RefrescWarp(entorn: entorn)
        let tasca = Task { await r.refresca() }
        for await _ in comenca.stream { break }
        #expect(mon.ajust)
        r.tanca()
        #expect(!mon.ajust)
        _ = await tasca.value
        #expect(!mon.ajust)
        #expect(mon.esperes < RefrescWarp.segonsMaxim)
    }

    /// Warp ha escrit el fitxer just abans: es torna a provar.
    @Test func desactivarEsTornaAProvar() {
        let mon = Mon()
        mon.ajust = true
        mon.fallades = 2
        let r = RefrescWarp(entorn: mon.entorn)
        r.tanca()
        #expect(!mon.ajust && r.avis == nil)
    }

    /// Si no es pot desactivar, el menú ho ha de dir; i la vigilància ho torna a provar.
    @Test func siNoEsPotDesactivarHoDiu() {
        let mon = Mon()
        mon.ajust = true
        mon.fallades = 3
        let r = RefrescWarp(entorn: mon.entorn)
        r.tanca()
        #expect(mon.ajust)
        #expect(r.avis?.contains("No s'ha pogut desactivar") == true)
        r.vigila()
        #expect(!mon.ajust && r.avis == nil)
    }

    /// Si no es pot activar, es llegeix el que hi ha, sense esperar.
    @Test func siNoEsPotActivarLlegeixElQueHiHa() async throws {
        let mon = Mon()
        mon.fallades = 1
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
        let r = RefrescWarp(entorn: mon.entorn)
        let lectura = try await r.refresca().get()
        #expect(lectura.finestres.count == 1)
        #expect(lectura.avisFoto == lectura.avisFinestresAntigues, "encara que no es pugui refrescar, ha de dir que és antiga")
        #expect(lectura.fotoSenseRefrescar == true, "«Actualitza l'estat de Warp» no hi posa al dia la configuració (1.0.5)")
        #expect(mon.esperes == 0 && !mon.ajust)
        #expect(r.avis?.contains("No es pot activar") == true)
    }

    /// Sense poder llegir la base (sense permís), activar l'ajust no serviria de res: 0 canvis, i l'error arriba.
    @Test func senseLlegirLaBaseNoActiva() async {
        let mon = Mon()
        var entorn = mon.entorn
        entorn.llegeixBase = { throw ErrorLectura.macOSNoDeixaLlegir }
        let resultat = await RefrescWarp(entorn: entorn).refresca()
        guard case let .failure(error) = resultat else { Issue.record("havia de fallar"); return }
        #expect(mon.canvis.isEmpty && mon.esperes == 0)
        // Decisió 8 (0.36.0): l'error diu que és el del permís, perquè el full d'importar n'ofereixi la pàgina.
        #expect(error.calPermis)
    }

    /// Una alerta pot aturar la sortida: mentrestant, cap refresc activa l'ajust; si es cancel·la, tornen.
    @Test func enAturarCapRefrescActiva() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa"]) }
        let r = RefrescWarp(entorn: mon.entorn)
        r.atura()
        _ = await r.refresca()
        #expect(mon.canvis.isEmpty)
        r.repren()
        _ = await r.refresca()
        #expect(mon.canvis == [true, false])
    }

    /// `tanca` mentre el cicle llegeix la base d'abans: no ha d'activar l'ajust després.
    @Test func tancarAbansDActivarNoActiva() async throws {
        let mon = Mon()
        let comenca = AsyncStream<Void>.makeStream()
        let continua = AsyncStream<Void>.makeStream()
        var entorn = mon.entorn
        entorn.llegeixBase = {
            comenca.continuation.yield()
            let semafor = DispatchSemaphore(value: 0)
            Task { for await _ in continua.stream { break }; semafor.signal() }
            semafor.wait()
            return amb(foto(["aa"]), terminals: ["aa"])
        }
        let r = RefrescWarp(entorn: entorn)
        let tasca = Task { await r.refresca() }
        for await _ in comenca.stream { break }
        r.tanca()
        continua.continuation.finish()
        _ = await tasca.value
        #expect(mon.canvis.isEmpty)
    }

    // MARK: - Si `settings.toml` acaba de canviar (0.31.3)

    /// Si no se sap el valor (el fitxer acaba de canviar), la vigilància no hi escriu res ni avisa de res; d'aquí a un
    /// minut, sí.
    @Test func laVigilanciaNoFaResSiNoSeSapElValor() {
        let mon = Mon()
        mon.ajust = true
        mon.ajustMesTard = 1
        let r = RefrescWarp(entorn: mon.entorn)
        r.vigila()
        #expect(mon.ajust && mon.posats == 0 && r.avis == nil && r.pendent == .acabaDeCanviar)
        r.vigila()
        #expect(!mon.ajust && mon.canvis == [false] && r.avis == nil && !r.desactivacioPendent)
    }

    /// Si en desactivar-lo el fitxer acaba de canviar, no és cap error: cap avís, i no es torna a provar de seguida (no
    /// serviria), sinó amb la vigilància següent.
    @Test func siEnDesactivarAcabaDeCanviarHoTornaAProvarSenseAvis() {
        let mon = Mon()
        mon.ajust = true
        mon.mesTard = 1
        let r = RefrescWarp(entorn: mon.entorn)
        r.vigila()
        #expect(mon.ajust && mon.posats == 1 && r.avis == nil && r.desactivacioPendent)
        r.vigila()
        #expect(!mon.ajust && mon.posats == 2 && r.avis == nil && !r.desactivacioPendent)
        // Sortint de l'app, tampoc no avisa.
        mon.ajust = true
        mon.mesTard = 1
        r.tanca()
        #expect(mon.ajust && r.avis == nil && r.desactivacioPendent)
    }

    /// Un refresc no activa l'ajust si el fitxer acaba de canviar: sense avís de l'ajust, sense esperar, i la lectura diu
    /// que la foto pot ser antiga. Encara que quadri amb els terminals, diu que no s'ha refrescat (1.0.5): l'ordre i la finestra
    /// de cada pestanya poden ser vells, i «Actualitza l'estat de Warp» no hi posa al dia la configuració.
    @Test func siEnActivarAcabaDeCanviarNoActivaNiAvisa() async throws {
        let mon = Mon()
        mon.mesTard = 1
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
        let r = RefrescWarp(entorn: mon.entorn)
        let lectura = try await r.refresca().get()
        #expect(lectura.avisFoto == lectura.avisFinestresAntigues)
        #expect(lectura.fotoSenseRefrescar == true)
        #expect(lectura.fotoSenseCanvis == nil, "sense demanar el desat, no se sap si Warp desa (1.0.8)")
        #expect(mon.canvis.isEmpty && mon.esperes == 0 && mon.posats == 1 && r.avis == nil)
        mon.mesTard = 1
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa"]) }
        let quadra = try await r.refresca().get()
        #expect(quadra.avisFoto == nil && quadra.fotoSenseRefrescar == true)
    }

    /// Al final d'un refresc, si el fitxer acaba de canviar, es torna a provar de desactivar-lo cada segon, i no d'aquí a un
    /// minut: com menys estona activat, millor.
    @Test func alFinalDUnRefrescHoTornaAProvarCadaSegon() async throws {
        let mon = Mon()
        mon.mesTardDesactivar = 2
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa"]) }
        let r = RefrescWarp(entorn: mon.entorn)
        let lectura = try await r.refresca().get()
        #expect(lectura.fotoSenseRefrescar == nil, "s'ha refrescat")
        #expect(mon.canvis == [true, false] && !mon.ajust)
        #expect(mon.esperes == RefrescWarp.segonsMinim + 2)
        #expect(r.avis == nil && !r.desactivacioPendent)
    }

    /// Si al final del refresc el fitxer continua canviant, ho deixa per a la vigilància de cada minut, sense avís.
    @Test func siContinuaCanviantHoDeixaPerALaVigilancia() async throws {
        let mon = Mon()
        mon.mesTardDesactivar = 10
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa"]) }
        let r = RefrescWarp(entorn: mon.entorn)
        _ = try await r.refresca().get()
        #expect(mon.ajust && mon.esperes == RefrescWarp.segonsMinim + RefrescWarp.segonsTornaAProvar)
        #expect(r.avis == nil && r.desactivacioPendent)
        mon.mesTardDesactivar = 0
        r.vigila()
        #expect(!mon.ajust && r.avis == nil && !r.desactivacioPendent)
    }

    /// «Restaura Warp i surt…»: si el fitxer acaba de canviar, no hi escriu res, ho diu (l'ha demanat l'usuari), i el refresc
    /// continua com abans.
    @Test func siEnRetirarAcabaDeCanviarNoCanviaRes() {
        let mon = Mon()
        mon.mesTard = 1
        let r = RefrescWarp(entorn: mon.entorn)
        #expect(throws: RefrescWarp.MesTard()) { try r.retira(posant: true) }
        #expect(!mon.ajust && mon.canvis.isEmpty)
        mon.ajust = true
        r.vigila()
        #expect(!mon.ajust, "la vigilància continua")
    }

    /// Abans d'engegar Warp i en sortir de l'app: si en desactivar-lo el fitxer acaba de canviar, es torna a provar cada
    /// segon, uns quants cops, abans de continuar (si no, Warp arrencaria, o l'app sortiria, amb l'ajust activat). Si
    /// continua canviant, ho deixa per a la vigilància, sense avís.
    @Test func abansDEngegarWarpHoTornaAProvarCadaSegon() async {
        let mon = Mon()
        mon.ajust = true
        mon.mesTardDesactivar = 2
        let r = RefrescWarp(entorn: mon.entorn)
        await r.tancaEsperant()
        #expect(!mon.ajust && mon.posats == 3 && mon.esperes == 2 && r.avis == nil && r.pendent == nil)
        // Ja desactivat: ni espera.
        await r.tancaEsperant()
        await r.acabaDeDesactivar()
        #expect(mon.esperes == 2)
        mon.ajust = true
        mon.mesTardDesactivar = 10
        await r.tancaEsperant()
        #expect(mon.ajust && mon.esperes == 2 + RefrescWarp.segonsTornaAProvar && r.avis == nil)
        #expect(r.pendent == .acabaDeCanviar)
    }

    /// Sense el fitxer i amb Warp tancat (ronda 5), esperar no serviria: `tancaEsperant` no espera.
    @Test func abansDEngegarWarpSenseElFitxerNoEspera() async {
        let mon = Mon()
        mon.ajust = true
        mon.quanSObriWarp = 10
        let r = RefrescWarp(entorn: mon.entorn)
        await r.tancaEsperant()
        #expect(mon.esperes == 0 && mon.posats == 1 && r.pendent == .quanSObriWarp && r.avis == nil)
    }

    // MARK: - Si `settings.toml` no para de canviar (decisió 3, 08/11/2026)

    /// Si fa més de 5 minuts seguits que l'ajust no es pot desactivar perquè `settings.toml` no para de canviar (unes vegades
    /// no se'n sap el valor, i d'altres no s'hi pot escriure), el menú ho diu (s'observa). Fins als 5 minuts, cap avís. Quan
    /// es pot desactivar, l'avís marxa.
    @Test func siFaMesDe5MinutsQueNoEsPotDesactivarAvisa() async {
        let mon = Mon()
        mon.ajust = true
        mon.mesTardDesactivar = 1
        let r = RefrescWarp(entorn: mon.entorn)
        r.vigila()
        #expect(mon.ajust && r.pendent == .acabaDeCanviar && r.avis == nil)
        // Cada minut: un cop no se'n sap el valor, i l'altre no s'hi pot escriure. Al minut 5 just, encara res.
        for minut in 1...5 {
            mon.ara += 60
            if minut.isMultiple(of: 2) { mon.mesTardDesactivar = 1 } else { mon.ajustMesTard = 1 }
            r.vigila()
            #expect(mon.ajust && r.pendent == .acabaDeCanviar && r.avis == nil, "minut \(minut)")
        }
        // També abans d'engegar Warp: els reintents de cada segon tampoc no reinicien el compte.
        mon.mesTardDesactivar = RefrescWarp.segonsTornaAProvar + 1
        await r.tancaEsperant()
        #expect(r.avis == nil)
        let canvis = Comptador()
        withObservationTracking { _ = r.avis } onChange: { canvis.suma() }
        mon.ara += 1
        mon.ajustMesTard = 1
        r.vigila()
        #expect(canvis.valor == 1, "el menú ho ha de veure")
        #expect(r.avis == RefrescWarp.avisNoParaDeCanviar && r.pendent == .acabaDeCanviar && r.nota == nil)
        #expect(mon.ajust && mon.canvis.isEmpty)
        // Continua igual mentre no es pot, i marxa quan es pot.
        mon.ara += 60
        mon.mesTardDesactivar = 1
        r.vigila()
        #expect(r.avis == RefrescWarp.avisNoParaDeCanviar)
        mon.ara += 60
        r.vigila()
        #expect(!mon.ajust && mon.canvis == [false] && r.avis == nil && r.pendent == nil)
    }

    /// Els 5 minuts són seguits: si entremig s'ha pogut desactivar, es tornen a comptar des de la vegada següent que no es pot.
    @Test func elsCincMinutsSonSeguits() {
        let mon = Mon()
        mon.ajust = true
        mon.mesTardDesactivar = 1
        let r = RefrescWarp(entorn: mon.entorn)
        r.vigila()
        mon.ara += 4 * 60
        r.vigila()
        #expect(!mon.ajust && r.pendent == nil && r.avis == nil)
        mon.ara += 60
        mon.ajust = true
        mon.mesTardDesactivar = 1
        r.vigila()
        mon.ara += 4 * 60
        mon.ajustMesTard = 1
        r.vigila()
        #expect(r.avis == nil, "fa 4 minuts, i no 9")
        mon.ara += 2 * 60
        mon.ajustMesTard = 1
        r.vigila()
        #expect(r.avis == RefrescWarp.avisNoParaDeCanviar)
        // Ja era desactivat (l'ha desactivat un altre): l'avís també marxa.
        mon.ajust = false
        r.vigila()
        #expect(r.avis == nil && r.pendent == nil)
    }

    /// Els 5 minuts han de ser de debò: amb l'hora del rellotge, un Mac que ha dormit avisaria a la primera, i un rellotge que
    /// va enrere (decisió 2) no avisaria fins que l'hora tornés a passar. L'app fa servir els segons que el Mac porta despert.
    @Test func elsCincMinutsNoSonDeLHoraDelRellotge() {
        let entorn = RefrescWarp.Entorn(ajust: { false }, posa: { _ in .jaHiEra }, warpObert: { true },
                                        llegeixBase: { LecturaWarp(finestres: [], sessionsSensePestanya: [], avisos: []) })
        #expect(abs(entorn.segonsDespert() - ProcessInfo.processInfo.systemUptime) < 60)
    }

    /// Sense haver pogut mirar mai el valor (per exemple, l'app s'acaba d'obrir i el fitxer ja no parava de canviar), l'ajust
    /// tampoc no es pot desactivar, i pot ser activat: també avisa passats 5 minuts seguits, sense escriure res. Quan se'n
    /// pot saber el valor, el desactiva, i l'avís marxa.
    @Test func siFaMesDe5MinutsQueNoSeSapElValorTambeAvisa() {
        let mon = Mon()
        mon.ajust = true
        mon.ajustMesTard = 1
        let r = RefrescWarp(entorn: mon.entorn)
        r.vigila()
        for minut in 1...5 {
            mon.ara += 60
            mon.ajustMesTard = 1
            r.vigila()
            #expect(mon.ajust && mon.posats == 0 && r.avis == nil, "minut \(minut)")
        }
        let canvis = Comptador()
        withObservationTracking { _ = r.avis } onChange: { canvis.suma() }
        mon.ara += 1
        mon.ajustMesTard = 1
        r.vigila()
        #expect(canvis.valor == 1, "el menú ho ha de veure")
        #expect(r.avis == RefrescWarp.avisNoParaDeCanviar && r.nota == nil)
        #expect(mon.ajust && mon.posats == 0, "no se'n sap el valor: no s'hi escriu res")
        mon.ara += 60
        r.vigila()
        #expect(!mon.ajust && mon.canvis == [false] && r.avis == nil && r.pendent == nil)
    }

    /// Si el fitxer apareix i no para de canviar, la nota que no hi és (o que no hi ha la carpeta de Warp) ja no és certa.
    @Test func siNoSeSapElValorLaNotaQueNoHiHaElFitxerMarxa() {
        for pendent in [RefrescWarp.Pendent.quanSObriWarp, .warpMaiObert] {
            let mon = Mon()
            mon.ajust = true
            if pendent == .quanSObriWarp { mon.quanSObriWarp = 1 } else { mon.warpMaiObert = 1 }
            let r = RefrescWarp(entorn: mon.entorn)
            r.vigila()
            #expect(r.pendent == pendent && r.nota != nil)
            mon.ajustMesTard = 1
            r.vigila()
            #expect(r.pendent == .acabaDeCanviar && r.nota == nil && r.avis == nil)
        }
    }

    /// L'avís diu el que se sap: que el fitxer no para de canviar i que no s'hi pot desactivar la restauració, i que ho
    /// continua provant. No diu qui l'escriu, ni que Warp restaurarà res (potser ja era desactivada).
    @Test func lAvisDiuLaVeritat() {
        #expect(RefrescWarp.avisNoParaDeCanviar == "El fitxer d'ajustos de Warp no para de canviar, i Warp Launch no hi pot "
            + "desactivar la restauració de sessió. Ho continua provant cada minut.")
        #expect(!RefrescWarp.avisNoParaDeCanviar.contains("restaurarà") && RefrescWarp.segonsAvisMesTard == 300)
    }

    // MARK: - Sense `settings.toml`, i amb Warp tancat o encara arrencant (ronda 5)

    /// Si l'ajust no crea el fitxer perquè Warp és tancat o encara arrenca, no és cap error: cap avís, queda pendent, el menú
    /// ho diu (`nota`) i se n'assabenta (s'observa), i la vigilància següent ho torna a provar.
    @Test func senseElFitxerIAmbWarpTancatQuedaPendentSenseAvis() {
        let mon = Mon()
        mon.ajust = true
        mon.quanSObriWarp = 1
        let r = RefrescWarp(entorn: mon.entorn)
        let canvis = Comptador()
        withObservationTracking { _ = r.nota } onChange: { canvis.suma() }
        r.vigila()
        #expect(canvis.valor == 1, "el menú ho ha de veure")
        #expect(mon.ajust && mon.posats == 1 && r.avis == nil && r.pendent == .quanSObriWarp && r.desactivacioPendent)
        #expect(r.nota == RefrescWarp.notaSenseFitxer)
        r.vigila()
        #expect(!mon.ajust && mon.posats == 2 && r.avis == nil && r.pendent == nil && r.nota == nil)
    }

    /// La nota diu que Warp encara no té fitxer d'ajustos i que Warp Launch hi desactivarà la restauració quan Warp sigui
    /// obert. No diu que Warp restaurarà res: potser és tancat, i potser no té cap finestra desada. Si `settings.toml`
    /// acabava de canviar, cap nota: es torna a provar d'aquí a pocs segons.
    @Test func laNotaDiuLaVeritat() {
        #expect(RefrescWarp.notaSenseFitxer == "Warp encara no té fitxer d'ajustos. Quan Warp sigui obert amb alguna pestanya, "
            + "Warp Launch hi desactivarà la restauració de sessió en menys d'un minut.")
        #expect(!RefrescWarp.notaSenseFitxer.contains("restaurarà") && !RefrescWarp.notaSenseFitxer.contains("Claude"))
        let mon = Mon()
        mon.ajust = true
        mon.mesTardDesactivar = 1
        let r = RefrescWarp(entorn: mon.entorn)
        r.vigila()
        #expect(r.pendent == .acabaDeCanviar && r.nota == nil && r.avis == nil)
    }

    /// Al final d'un refresc, si l'ajust no ha creat el fitxer perquè Warp s'ha tancat, no es torna a provar cada segon: no
    /// serviria. Ho fa la vigilància de cada minut.
    @Test func alFinalDUnRefrescSenseElFitxerNoHoTornaAProvarCadaSegon() async throws {
        let mon = Mon()
        mon.quanSObriWarp = 10
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa"]) }
        let r = RefrescWarp(entorn: mon.entorn)
        _ = try await r.refresca().get()
        #expect(mon.esperes == RefrescWarp.segonsMinim && mon.posats == 2)
        #expect(mon.ajust && r.avis == nil && r.pendent == .quanSObriWarp)
    }

    // MARK: - Sense la carpeta de Warp (decisió 5, 08/11/2026)

    /// Sense la carpeta de Warp, Warp no s'ha obert mai en aquest usuari i no té res per restaurar: no és cap avís (el
    /// triangle), sinó una nota, i el menú se n'assabenta (s'observa). Tornar-ho a provar de seguida no serviria: un sol
    /// intent per vigilància, sense esperar. Un avís d'abans ja no val. Quan Warp crea la carpeta, la nota marxa.
    @Test func senseLaCarpetaDeWarpEsUnaNotaINoUnAvis() async {
        let mon = Mon()
        mon.ajust = true
        mon.fallades = 3
        let r = RefrescWarp(entorn: mon.entorn)
        r.vigila()
        #expect(r.avis != nil && r.nota == nil && r.pendent == nil)
        mon.warpMaiObert = 10
        let canvis = Comptador()
        withObservationTracking { _ = r.nota } onChange: { canvis.suma() }
        let posats = mon.posats
        r.vigila()
        #expect(canvis.valor == 1, "el menú ho ha de veure")
        #expect(mon.posats == posats + 1, "un sol intent")
        #expect(r.avis == nil && r.nota == RefrescWarp.notaWarpMaiObert && r.pendent == .warpMaiObert)
        #expect(!r.warpRestauraEnArrencar, "no hi ha res per restaurar")
        await r.tancaEsperant()
        #expect(mon.esperes == 0 && mon.posats == posats + 2 && r.nota == RefrescWarp.notaWarpMaiObert)
        mon.warpMaiObert = 0
        r.vigila()
        #expect(!mon.ajust && r.avis == nil && r.nota == nil && r.pendent == nil)
    }

    /// «Restaura Warp i surt…»: si l'ajust no pot crear el fitxer perquè Warp és tancat, no canvia res, ho diu (amb què cal
    /// fer), i el refresc continua com abans.
    @Test func siEnRetirarNoEsPotCrearElFitxerNoCanviaRes() {
        let mon = Mon()
        mon.ajust = true
        mon.quanSObriWarp = 1
        let r = RefrescWarp(entorn: mon.entorn)
        #expect(throws: RefrescWarp.QuanSObriWarp()) { try r.retira(posant: false) }
        #expect(RefrescWarp.QuanSObriWarp().description == "Warp no té «settings.toml», i Warp Launch només el crea amb "
            + "Warp obert i amb alguna pestanya, perquè Warp hi pugui passar abans els seus ajustos antics (obre Warp i "
            + "torna-ho a provar)")
        #expect(mon.ajust && mon.canvis.isEmpty)
        r.vigila()
        #expect(!mon.ajust, "la vigilància continua")
    }

    // MARK: - Deixar de fer servir Warp Launch (0.31.0, decisió 3)

    /// `retira` posa l'ajust al valor d'abans, i després res no el toca: ni la vigilància de cada minut, ni sortir de l'app
    /// (encara que la sortida es cancel·li), ni un refresc, que llegeix la base tal com és.
    @Test func retirarPosaElValorIDespresNoElTocaRes() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa"]) }
        let r = RefrescWarp(entorn: mon.entorn)
        try r.retira(posant: true)
        #expect(mon.ajust && mon.canvis == [true])
        r.vigila()
        r.tanca()
        r.atura()
        r.repren()
        r.vigila()
        let lectura = try await r.refresca().get()
        #expect(lectura.finestres.count == 1)
        #expect(mon.ajust && mon.canvis == [true] && mon.esperes == 0)
        try r.retira(posant: false)
        #expect(mon.canvis == [true], "un sol cop")
    }

    /// Sense valor (l'app no l'havia canviat mai), no s'escriu res, i després tampoc.
    @Test func retirarSenseValorNoEscriu() {
        let mon = Mon()
        mon.ajust = true
        let r = RefrescWarp(entorn: mon.entorn)
        try? r.retira(posant: nil)
        r.vigila()
        r.tanca()
        #expect(mon.ajust && mon.canvis.isEmpty)
    }

    /// A mig refresc (l'ajust activat uns segons): s'atura, i en acabar no el desactiva.
    @Test func retirarAturaElRefrescEnCurs() async throws {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa", "bb"]) }
        let comenca = AsyncStream<Void>.makeStream()
        let continua = AsyncStream<Void>.makeStream()
        var entorn = mon.entorn
        let primera = entorn.espera
        entorn.espera = { d in
            comenca.continuation.yield()
            for await _ in continua.stream { break }
            try await primera(d)
        }
        let r = RefrescWarp(entorn: entorn)
        let tasca = Task { await r.refresca() }
        for await _ in comenca.stream { break }
        #expect(mon.ajust && mon.canvis == [true])
        try r.retira(posant: true)
        continua.continuation.finish()
        _ = await tasca.value
        #expect(mon.ajust && mon.canvis == [true], "el cicle no l'ha tornat a desactivar")
        #expect(mon.esperes == 1)
    }

    /// Si no es pot posar, no ha canviat res, i el refresc continua com abans.
    @Test func siNoEsPotRetirarContinuaComAbans() {
        let mon = Mon()
        mon.fallades = 1
        let r = RefrescWarp(entorn: mon.entorn)
        #expect(throws: AjustRestauracio.Refusat.self) { try r.retira(posant: true) }
        #expect(!mon.ajust && mon.canvis.isEmpty)
        mon.ajust = true
        r.vigila()
        #expect(!mon.ajust, "la vigilància continua")
    }

    /// Si el permís no s'ha pogut retirar, l'ajust torna a quedar desactivat de seguida, i el refresc continua.
    @Test func desferLaRetiradaTornaADesactivar() {
        let mon = Mon()
        let r = RefrescWarp(entorn: mon.entorn)
        try? r.retira(posant: true)
        r.desfesRetirada()
        #expect(!mon.ajust && mon.canvis == [true, false])
        mon.ajust = true
        r.vigila()
        #expect(!mon.ajust)
        r.desfesRetirada()
        #expect(mon.canvis == [true, false, false], "sense retirada, res a desfer")
    }

    /// El menú diu que és una foto, i ho deixa de dir amb la lectura següent.
    @Test func elMenuDiuQueEsUnaFoto() async throws {
        let mon = Mon()
        mon.obert = false
        mon.base { _, _ in foto(["aa"]) }
        let estat = EstatWarp(lector: { LecturaWarp(finestres: [], sessionsSensePestanya: [], avisos: []) })
        estat.refresc = RefrescWarp(entorn: mon.entorn)
        await estat.llegeixAmbFinestres()
        #expect(estat.avisFoto == LecturaWarp.avisFotoWarpTancat)
        await estat.llegeix()
        #expect(estat.avisFoto == nil)
    }

    /// `EstatWarp`: sense refresc, llegeix com sempre; amb, en fa servir la lectura i avisa qui escolta.
    @Test func estatWarpLlegeixAmbFinestres() async throws {
        let senseRefresc = EstatWarp(lector: { amb(foto(["zz"]), terminals: []) })
        #expect(try await senseRefresc.llegeixAmbFinestres().get().finestres[0].pestanyes[0].panes[0].uuid == "zz")

        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa"]) }
        let estat = EstatWarp(lector: { amb(foto(["zz"]), terminals: []) })
        estat.refresc = RefrescWarp(entorn: mon.entorn)
        var escoltades = 0
        estat.enLlegir = { _ in escoltades += 1 }
        #expect(try await estat.llegeixAmbFinestres().get().finestres[0].pestanyes[0].panes[0].uuid == "aa")
        #expect(escoltades == 1)
        #expect(estat.descripcio.hasPrefix("Warp: 1 finestra · 1 pestanya"))
    }
}


/// «Actualitza l'estat de Warp» (0.32.6): quan es pot demanar i què fa. La vista (`ItemActualitzaWarp`) només hi posa el botó.
@MainActor
@Suite struct OrdreActualitzaWarpTests {
    private nonisolated static let buida = LecturaWarp(finestres: [], sessionsSensePestanya: [], avisos: [])
    /// Sense carpeta de configuració, el permís no cal (`ConsentimentRestauracio.Estat.noCal`).
    private static func senseCalPermis() -> ConsentimentRestauracio {
        ConsentimentRestauracio(magatzem: nil, creaEntornRefresc: nil)
    }

    @Test func esDiuComVaDemanarEnDavid() {
        #expect(WarpLaunch.ordreActualitzaEstat == "Actualitza l'estat de Warp")
    }

    /// D-P4: sense el permís, l'app no llegeix Warp. Desactivada al menú Arxiu, i si el clic arribés igualment, no fa res.
    @Test func senseElPermisNoLlegeixWarp() async throws {
        let carpeta = FileManager.default.temporaryDirectory.appending(path: "warp-launch-ordre-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        let lectures = Comptador()
        let warp = EstatWarp(lector: { lectures.suma(); return Self.buida })
        let consentiment = ConsentimentRestauracio(magatzem: MagatzemPreferencies(carpeta: carpeta), creaEntornRefresc: nil)
        let ordre = OrdreActualitzaWarp(warp: warp, consentiment: consentiment, obertura: nil)
        #expect(consentiment.estat == .pendent && !ordre.potExecutar)
        await ordre.executa()
        #expect(lectures.valor == 0 && warp.estat == .senseLlegir)

        consentiment.accepta()
        #expect(ordre.potExecutar)
        await ordre.executa()
        #expect(lectures.valor == 1)
    }

    /// Mentre es llegeix, no es pot tornar a demanar; en acabar, sí. I després d'una lectura que falla, també: és quan cal.
    @Test func mentreEsLlegeixNoEsPot() async {
        struct Falla: Error {}
        let porta = DispatchSemaphore(value: 0)
        let warp = EstatWarp(lector: {
            porta.wait()
            throw Falla()
        })
        let ordre = OrdreActualitzaWarp(warp: warp, consentiment: Self.senseCalPermis(), obertura: nil)
        #expect(ordre.potExecutar)
        let lectura = Task { await warp.llegeix() }
        for _ in 0..<1000 where warp.estat != .llegint { await Task.yield() }
        #expect(warp.estat == .llegint && !ordre.potExecutar)
        porta.signal()
        _ = await lectura.value
        guard case .error = warp.estat else {
            Issue.record("havia de fallar: \(warp.estat)")
            return
        }
        #expect(ordre.potExecutar)
    }

    /// Un refresc pot durar 30 s, i la lectura de cada minut pot acabar a mig refresc: l'estat torna a `.llegit`, i l'ordre ha de
    /// continuar desactivada. L'ordre fa el refresc (D19), i el menú se n'assabenta: `refrescant` s'observa.
    @Test func duraTotElRefresc() async {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa"]) }
        let porta = Porta()
        var entorn = mon.entorn
        entorn.espera = { _ in await porta.espera() }
        let refresc = RefrescWarp(entorn: entorn)
        let warp = EstatWarp(lector: { Self.buida })
        warp.refresc = refresc
        let ordre = OrdreActualitzaWarp(warp: warp, consentiment: Self.senseCalPermis(), obertura: nil)

        let canvis = Comptador()
        withObservationTracking { _ = refresc.refrescant } onChange: { canvis.suma() }
        let feina = Task { await ordre.executa() }
        for _ in 0..<1000 where !refresc.refrescant { await Task.yield() }
        #expect(refresc.refrescant && !ordre.potExecutar)
        #expect(canvis.valor == 1, "el menú s'ha d'assabentar que el refresc ha començat")

        await warp.llegeix()
        #expect(warp.estat == .llegit(ResumWarp(Self.buida)) && !ordre.potExecutar)

        withObservationTracking { _ = refresc.refrescant } onChange: { canvis.suma() }
        await porta.obre()
        await feina.value
        #expect(!refresc.refrescant && ordre.potExecutar)
        #expect(canvis.valor == 2, "i que ha acabat")
        #expect(mon.canvis == [true, false], "l'ordre és la lectura amb finestres: activa l'ajust i el torna a desactivar")
    }

    /// 1.0.7: la línia de Warp del menú de la icona diu «Warp: llegint…» durant tot el refresc, també després que la lectura de
    /// cada minut hi acabi enmig i torni l'estat a `.llegit` (abans, deixava de dir-ho); en acabar, el que s'ha llegit.
    @Test func elMenuDiuLlegintTotElRefresc() async {
        let mon = Mon()
        mon.base { _, _ in amb(foto(["aa"]), terminals: ["aa"]) }
        let porta = Porta()
        var entorn = mon.entorn
        entorn.espera = { _ in await porta.espera() }
        let warp = EstatWarp(lector: { Self.buida })
        warp.refresc = RefrescWarp(entorn: entorn)
        let ordre = OrdreActualitzaWarp(warp: warp, consentiment: Self.senseCalPermis(), obertura: nil)

        let feina = Task { await ordre.executa() }
        #expect(await esperaQue { await porta.hiHaQuiEspera }, "el refresc no ha arribat a la porta")
        #expect(warp.estat == .llegint && warp.descripcio == "Warp: llegint…")
        await warp.llegeix()
        #expect(warp.estat == .llegit(ResumWarp(Self.buida)))
        #expect(warp.descripcio == "Warp: llegint…", "la lectura de cada minut ha acabat, però el refresc continua")
        await porta.obre()
        await feina.value
        #expect(warp.descripcio.hasPrefix("Warp: 1 finestra · 1 pestanya"), "\(warp.descripcio)")
    }
}

import Foundation
import WarpLaunchCore
@testable import WarpLaunchUI

// Dades de prova compartides per les proves del model de l'editor.

/// L'hora de l'ajust de Warp de debò (`AjustRestauracio`) a les proves (0.31.3): fixa, i un minut després de crear-la, perquè
/// els fitxers que s'hi escriuen no acabin de canviar. Les proves de l'escriptura prudent la mouen, sense esperar res. La
/// mateixa a `WarpLaunchCoreTests/AjustRestauracioTests.swift`.
final class RellotgeDeProva: @unchecked Sendable {
    private let pany = NSLock()
    private var valor = Date() + 60

    var ara: Date { get { pany.withLock { valor } } set { pany.withLock { valor = newValue } } }
    var funcio: @Sendable () -> Date { { [self] in ara } }

    /// Posa la data de modificació del fitxer a fa `segons`.
    func modificat(_ fitxer: URL, fa segons: TimeInterval) throws {
        try FileManager.default.setAttributes([.modificationDate: ara - segons], ofItemAtPath: fitxer.path)
    }
}

/// Si el Warp de les proves ha acabat d'arrencar (`AjustRestauracio.potCrearElFitxer`, ronda 5): el fals del que l'app mira
/// pels processos (`Lector.warpHaAcabatDArrencar`). Per omissió, sí (Warp obert amb terminals). `enPreguntar`: el que fa
/// Warp just quan l'ajust ho pregunta. La mateixa a `WarpLaunchCoreTests/AjustRestauracioTests.swift`.
final class ArrencadaWarpDeProva: @unchecked Sendable {
    private let pany = NSLock()
    private var estat: (arrencat: Bool, crides: Int, enPreguntar: (@Sendable () -> Void)?) = (true, 0, nil)

    var arrencat: Bool { get { pany.withLock { estat.arrencat } } set { pany.withLock { estat.arrencat = newValue } } }
    /// Quantes vegades l'ajust ho ha preguntat.
    var crides: Int { pany.withLock { estat.crides } }
    var enPreguntar: (@Sendable () -> Void)? {
        get { pany.withLock { estat.enPreguntar } } set { pany.withLock { estat.enPreguntar = newValue } }
    }
    var funcio: @Sendable () -> Bool {
        { [self] in
            let (arrencat, enPreguntar) = pany.withLock { () -> (Bool, (@Sendable () -> Void)?) in
                estat.crides += 1
                return (estat.arrencat, estat.enPreguntar)
            }
            enPreguntar?()
            return arrencat
        }
    }
}

extension ClaudePestanya {
    /// Dada de prova: `claude --dangerously-skip-permissions --effort ultracode`, continuant la conversa. Fins a la 0.27.3
    /// era la plantilla d'importar sense configuració; des de la 0.28.0 l'app ja no la té (D11, revisada el 07/11/2026). La mateixa a `WarpLaunchCoreTests/Fixtures.swift`.
    static let habituals = ClaudePestanya(esforc: "xhigh", ultracode: true, saltaPermisos: true)
}

/// Un booleà que una prova canvia després de passar-lo a un tancament `@MainActor` (que és `Sendable`).
final class Bandera: @unchecked Sendable {
    var valor: Bool
    init(_ valor: Bool) { self.valor = valor }
}

/// Atura el refresc (o qualsevol espera) fins que la prova ho digui. Un cop oberta, ja no atura res.
actor Porta {
    private var oberta = false
    private var esperant: [CheckedContinuation<Void, Never>] = []
    /// Hi ha algú aturat a la porta (1.0.7): el refresc ja ha llegit la base i activat l'ajust, i espera que Warp desi.
    var hiHaQuiEspera: Bool { !esperant.isEmpty }
    func espera() async {
        if oberta { return }
        await withCheckedContinuation { esperant.append($0) }
    }
    func obre() {
        oberta = true
        esperant.forEach { $0.resume() }
        esperant = []
    }
}

/// Un refresc de prova (`RefrescWarp`) que la prova atura mentre espera que Warp desi (1.0.8): Warp obert, la base sempre igual
/// (`lectura`), i l'ajust, de mentida. L'espera de cada volta de `aturades` (1, 2…) no acaba fins que se n'obre la porta; les
/// altres, de seguida. A la volta 1, el refresc encara no demana el gest (`RefrescWarp.demanaGest`); a la
/// `RefrescWarp.voltesAbansDelGest + 1`, ja el demana. Cap Warp ni cap fitxer de debò.
@MainActor
func refrescAturat(_ lectura: LecturaWarp, a aturades: [Int: Porta]) -> RefrescWarp {
    let voltes = Voltes()
    return RefrescWarp(entorn: RefrescWarp.Entorn(
        ajust: { false }, posa: { _ in .jaHiEra }, warpObert: { true }, llegeixBase: { lectura },
        espera: { _ in await aturades[voltes.seguent()]?.espera() }, segonsDespert: { 0 }))
}

/// Compta les voltes de l'espera d'un refresc de prova, des de qualsevol fil.
final class Voltes: @unchecked Sendable {
    private let pany = NSLock()
    private var n = 0
    /// La volta que comença ara: 1, 2…
    func seguent() -> Int { pany.withLock { n += 1; return n } }
}

/// Espera que `condicio` es compleixi, mirant-ho cada mil·lisegon, com a molt `segons` (1.0.7): sense cap `sleep` llarg, i sense
/// dependre de quantes voltes fa una tasca d'un altre fil. Diu si s'ha complert, i la prova ho ha de comprovar
/// (`#expect(await esperaQue { … })`): si no, les comprovacions «mentre espera» es farien abans d'hora i podrien passar sense
/// provar res (revisió de la 1.0.7).
///
/// El marge és llarg (30 s) perquè dins de la suite `DisposicioEditorTests` ocupa el fil principal uns segons seguits (fa girar
/// `RunLoop.main`), i ni aquest bucle ni la tasca que s'espera no hi poden córrer; si es compleix, torna de seguida. La condició es
/// mira un cop més després del marge: si el fil principal ha estat ocupat fins llavors, encara hi és a temps.
@MainActor
func esperaQue(segons: Double = 30, _ condicio: @MainActor () async -> Bool) async -> Bool {
    let fi = Date() + segons
    while !(await condicio()) {
        guard Date() < fi else { return false }
        try? await Task.sleep(for: .milliseconds(1))
    }
    return true
}

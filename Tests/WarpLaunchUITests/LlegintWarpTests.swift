import Foundation
import Testing
@testable import WarpLaunchCore
@testable import WarpLaunchUI

// La línia del gest que fa desar Warp («Fes clic a una finestra de Warp.», 1.0.8), mentre l'app llegeix Warp amb les finestres:
// al bàner de progrés de l'editor i als fulls d'importar i de lligar. Tots tres la treuen de la mateixa vista (`LlegintWarp`), i
// només quan el refresc la demana (`RefrescWarp.demanaGest`). Què diu el refresc a cada volta: `RefrescWarpTests`. El bàner,
// dibuixat amb la línia i sense: `DisposicioEditorTests`. El full d'importar: `PosadaAlDiaTests`.

private let arrel = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

/// El codi d'un fitxer de `Sources/WarpLaunchUI`, sense les línies que només són un comentari.
private func codi(_ fitxer: String) throws -> String {
    let text = try String(contentsOf: arrel.appending(path: "Sources/WarpLaunchUI/\(fitxer)"), encoding: .utf8)
    return text.split(separator: "\n", omittingEmptySubsequences: false)
        .filter { !$0.drop(while: { $0 == " " }).hasPrefix("//") }
        .joined(separator: "\n")
}

/// El tros d'un `switch` que va del primer `case .llegint:` fins al cas següent: el que el full ensenya durant la lectura.
private func casLlegint(_ codi: String) throws -> String {
    let inici = try #require(codi.range(of: "case .llegint:\n"))
    let resta = codi[inici.upperBound...]
    let fi = try #require(resta.range(of: "\n        case "))
    return String(resta[..<fi.lowerBound])
}

@MainActor
@Suite struct LlegintWarpTests {
    /// L'única tria de la vista: el títol i, només si es demana el gest, la línia del gest. En les 10 llengües.
    @Test func laLiniaDelGestNomesQuanEsDemana() {
        let titol = "Llegint Warp i les sessions de Claude…"
        #expect(LlegintWarp.linies(titol: titol, demanaGest: false) == [titol])
        #expect(LlegintWarp.linies(titol: titol, demanaGest: true) == [titol, "Fes clic a una finestra de Warp."])
        #expect(BanerLlegintWarp.titol == "Llegint Warp…")
        #expect(Idioma.llenguesDisponibles.count == 10)
        for llengua in Idioma.llenguesDisponibles {
            Idioma.$deProva.withValue(llengua) {
                let sense = LlegintWarp.linies(titol: BanerLlegintWarp.titol, demanaGest: false)
                let amb = LlegintWarp.linies(titol: BanerLlegintWarp.titol, demanaGest: true)
                #expect(sense == [BanerLlegintWarp.titol], "\(llengua): \(sense)")
                #expect(amb.count == 2 && amb.first == BanerLlegintWarp.titol && amb.last == LlegintWarp.gest, "\(llengua): \(amb)")
                #expect(!LlegintWarp.gest.isEmpty && LlegintWarp.gest != BanerLlegintWarp.titol, "\(llengua)")
                if llengua != Idioma.original {
                    #expect(LlegintWarp.gest != "Fes clic a una finestra de Warp.", "\(llengua): sense traduir")
                }
            }
        }
    }

    /// Els tres llocs on l'app llegeix Warp amb les finestres ensenyen `LlegintWarp`, i el gest hi depèn del refresc
    /// (`EstatWarp.demanaGest`): si un full deixa d'ensenyar la línia quan toca, o la torna a ensenyar sempre (com abans de la
    /// revisió: un clic fet els primers 2 s no desa res), aquesta prova ho veu. Sobre el codi: els fulls no es dibuixen a les proves.
    @Test func elBanerIElsDosFullsDemanenElGestAmbLaMateixaVista() throws {
        let importar = try codi("VistaImportacio.swift"), lligar = try codi("FullLligam.swift")
        let editor = try codi("VistaEditor.swift")
        // El full d'importar, durant la lectura: amb el que diu el seu model, que ho treu d'`EstatWarp`.
        #expect(try casLlegint(importar).contains(#"LlegintWarp(titol: t("Llegint Warp…"), demanaGest: full.demanaGest)"#))
        #expect(try codi("FullImportacio.swift").contains("public var demanaGest: Bool { warp.demanaGest }"))
        // El full de lligar: `Lligam` no té l'estat de Warp, i el full el rep de l'editor.
        #expect(try casLlegint(lligar).contains(
            #"LlegintWarp(titol: t("Llegint Warp i les sessions de Claude i de Codex…"), demanaGest: warp.demanaGest)"#))
        #expect(lligar.contains("    let warp: EstatWarp\n"))
        #expect(editor.contains("FullLligam(lligam: lligam, warp: warp, inici: inici)"))
        // El bàner de progrés, amb la llista i sense: sempre amb el que diu l'estat de Warp.
        let baners = editor.split(separator: "\n").map { $0.drop(while: { $0 == " " }) }.filter { $0.hasPrefix("BanerLlegintWarp(") }
        #expect(baners == ["BanerLlegintWarp(alcadaMaxima: alcada, demanaGest: warp.demanaGest)",
                           "BanerLlegintWarp(alcadaMaxima: AlcadaBaners.textMaxim, demanaGest: warp.demanaGest)"], "\(baners)")
        #expect(editor.contains("LlegintWarp(titol: Self.titol, demanaGest: demanaGest)"))
        #expect(try codi("EstatWarp.swift").contains("public var demanaGest: Bool { refresc?.demanaGest == true }"))

        // El text del gest i `gest`, només a la vista compartida: ningú més no l'ensenya pel seu compte, ni el demana sempre.
        let fitxers = try FileManager.default.contentsOfDirectory(atPath: arrel.appending(path: "Sources/WarpLaunchUI").path)
            .filter { $0.hasSuffix(".swift") }.sorted()
        #expect(fitxers.count > 20, "no s'ha trobat el codi a \(arrel.path)")
        var ambElText: [String] = [], ambGest: [String] = [], sempre: [String] = [], vistes: [String] = []
        for fitxer in fitxers {
            let text = try codi(fitxer)
            if text.contains("Fes clic a una finestra de Warp.") { ambElText.append(fitxer) }
            if text.contains("LlegintWarp.gest") || text.contains("Self.gest") { ambGest.append(fitxer) }
            if text.contains("demanaGest: true") { sempre.append(fitxer) }
            // `LlegintWarp(`, i no `BanerLlegintWarp(`.
            if text.contains(" LlegintWarp(") { vistes.append(fitxer) }
        }
        #expect(ambElText == ["LlegintWarp.swift"], "\(ambElText)")
        #expect(ambGest.isEmpty, "\(ambGest)")
        #expect(sempre.isEmpty, "\(sempre)")
        #expect(vistes == ["FullLligam.swift", "VistaEditor.swift", "VistaImportacio.swift"], "\(vistes)")
    }
}

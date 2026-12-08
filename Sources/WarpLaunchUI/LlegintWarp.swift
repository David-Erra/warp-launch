import SwiftUI
import WarpLaunchCore

/// L'indicador i les línies de «Llegint Warp…» mentre l'app llegeix Warp amb les finestres (D19): el títol i, només quan toca, el
/// gest que fa desar Warp. La mateixa vista als tres llocs que fan aquest refresc: el bàner de progrés de l'editor
/// (`BanerLlegintWarp`) i els fulls d'importar (`VistaImportacio`) i de lligar (`FullLligam`). Els fulls d'obrir no: llegeixen
/// pels processos.
///
/// **El gest, només quan pot servir (1.0.8).** Warp només desa les finestres quan hi passa alguna cosa, no quan l'app activa
/// l'ajust (docs/fets-verificats.md, 07/12/2026), i triga fins a 2 s a notar-lo («Un temps mort en començar»): un clic fet abans
/// fa passar Warp al davant sense desar res, i després el resultat demanaria el que l'usuari ja ha fet. Per això la línia només
/// surt quan el refresc ho diu (`EstatWarp.demanaGest`, de `RefrescWarp.demanaGest`: l'espera ja porta
/// `RefrescWarp.voltesAbansDelGest` voltes i encara dura). Abans i després, només el títol; sense refresc (una carpeta de prova),
/// mai.
///
/// Qui la fa servir llegeix `demanaGest` al seu `body`, perquè la vista es torni a dibuixar quan canvia.
struct LlegintWarp: View {
    /// «Llegint Warp…», o el text de cada full.
    let titol: String
    /// Si ara toca demanar el gest (`EstatWarp.demanaGest`).
    let demanaGest: Bool

    /// El que cal fer perquè Warp desi les finestres. Amb l'editor al davant, Warp no és l'app activa, i el clic l'hi fa passar:
    /// és el gest que l'autor ha provat (07/12/2026, 2,4 s).
    static var gest: String { t("Fes clic a una finestra de Warp.") }
    /// Entre l'indicador i el text.
    static let separacio: CGFloat = 8
    /// Entre les dues línies.
    static let entreLinies: CGFloat = 2

    /// Les línies que es veuen al costat de l'indicador: el títol i, només si toca, el gest. L'única tria de la vista: les proves
    /// la miren aquí (`LlegintWarpTests`), i `AmpladesTests` en mesura el cas pitjor (amb el gest).
    static func linies(titol: String, demanaGest: Bool) -> [String] {
        demanaGest ? [titol, gest] : [titol]
    }

    var body: some View {
        HStack(alignment: .top, spacing: Self.separacio) {
            ProgressView()
                .controlSize(.small)
            VStack(alignment: .leading, spacing: Self.entreLinies) {
                ForEach(Array(Self.linies(titol: titol, demanaGest: demanaGest).enumerated()), id: \.offset) { posicio, linia in
                    Text(linia)
                        .foregroundStyle(posicio == 0 ? HierarchicalShapeStyle.primary : .secondary)
                }
            }
        }
    }
}

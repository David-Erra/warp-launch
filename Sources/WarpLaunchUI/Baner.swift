import SwiftUI

/// Un bàner de dalt de la llista de pestanyes (1.0.6; docs/disseny.md, «Disposició», «Bàners»): la icona i el text a l'esquerra,
/// amb tota l'amplada que deixen els botons, i els botons a la dreta, sempre sencers (la llista no es fa més estreta que
/// `VistaEditor.llistaMinima`).
///
/// El text no fa créixer mai la columna: com a molt `alcadaMaxima` pt, i el que no hi cap es desplaça dins del bàner. **Cap
/// `fixedSize` vertical** (guarda `capBanerNoFixaLAlcada`): `NavigationSplitView` demana l'alçada mínima de la columna amb una
/// amplada gairebé nul·la, i un text que no es pot retallar hi surt amb una lletra per línia. Amb la 1.0.5, el text del permís
/// feia 4.584 pt d'alt, les columnes passaven a fer aquella alçada i la finestra de l'editor quedava en blanc
/// (docs/fets-verificats.md). Aquí el text va dins d'un `ScrollView`, que no passa la seva alçada a la columna, i el marc és el
/// del text mesurat a l'amplada de debò (`onGeometryChange`), retallat a `alcadaMaxima`.
///
/// Sense botons (1.0.7, el de progrés d'«Actualitza l'estat de Warp»), només el text, amb tota l'amplada.
struct Baner<Contingut: View, Botons: View>: View {
    let to: ToBaner
    let alcadaMaxima: CGFloat
    let contingut: Contingut
    let botons: Botons
    /// L'alçada del text a l'amplada del bàner. Abans de mesurar-la, la màxima. Sense `@State`: amb aquest SDK, l'atribut és una
    /// macro de SwiftUI que les Command Line Tools no tenen.
    private var alcadaText = State<CGFloat?>(initialValue: nil)
    /// L'alçada dels botons quan van a sota del text: en fila, un sota l'altre o petits (revisió de la 1.0.6). Abans de
    /// mesurar-la, la d'un botó.
    private var alcadaBotons = State<CGFloat?>(initialValue: nil)

    /// Un resultat: el fons verd si ha anat bé, i el taronja si no.
    init(correcte: Bool, alcadaMaxima: CGFloat, @ViewBuilder contingut: () -> Contingut, @ViewBuilder botons: () -> Botons) {
        self.init(to: correcte ? .correcte : .avis, alcadaMaxima: alcadaMaxima, contingut: contingut, botons: botons)
    }

    init(to: ToBaner, alcadaMaxima: CGFloat, @ViewBuilder contingut: () -> Contingut, @ViewBuilder botons: () -> Botons) {
        self.to = to
        self.alcadaMaxima = alcadaMaxima
        self.contingut = contingut()
        self.botons = botons()
    }

    /// Un bàner sense botons (1.0.7): el de progrés, que no es pot tancar ni cancel·lar.
    init(to: ToBaner, alcadaMaxima: CGFloat, @ViewBuilder contingut: () -> Contingut) where Botons == EmptyView {
        self.init(to: to, alcadaMaxima: alcadaMaxima, contingut: contingut, botons: { EmptyView() })
    }

    /// Sense botons, el text va sol, amb les vores de quan els botons hi van al costat.
    private var teBotons: Bool { Botons.self != EmptyView.self }

    /// L'amplada a partir de la qual el text va al costat dels botons. Més estret (a 680 pt amb l'inspector obert, la columna en
    /// fa uns 140), els botons van a sota del text, en fila o un sota l'altre, i si encara no hi caben, petits: sencers mentre la
    /// llista faci com a mínim `VistaEditor.llistaMinima` («Torna-ho a provar», petit, en fa 114 i les vores, 16).
    static var ampladaMinimaText: CGFloat { 140 }

    var body: some View {
        Group {
            if teBotons {
                ambBotons
            } else {
                text(alcadaMaxima)
                    .padding(.horizontal, AlcadaBaners.voraLateral)
            }
        }
        .padding(.vertical, AlcadaBaners.vora)
        .background(to.fons)
    }

    private var ambBotons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                text(alcadaMaxima)
                    .frame(minWidth: Self.ampladaMinimaText, idealWidth: Self.ampladaMinimaText, maxWidth: .infinity)
                botonsEnFila
                    .layoutPriority(1)
            }
            .padding(.horizontal, AlcadaBaners.voraLateral)
            // A sota, els botons (els que hi ha, mesurats) es mengen una part de l'alçada del text: el bàner sencer fa el mateix.
            VStack(alignment: .trailing, spacing: AlcadaBaners.separacioBotons) {
                text(AlcadaBaners.textAmbBotonsASota(alcadaMaxima, botons: alcadaBotons.wrappedValue))
                ViewThatFits(in: .horizontal) {
                    botonsEnFila
                    botonsEnColumna
                    botonsEnColumna
                        .controlSize(.small)
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { alcadaBotons.wrappedValue = $0 }
            }
            .padding(.horizontal, 8)
        }
    }

    /// El text, amb tota l'amplada que li deixen, i com a molt `maxim` d'alt: el que no hi cap es desplaça.
    private func text(_ maxim: CGFloat) -> some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 4) {
                contingut
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { alcadaText.wrappedValue = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        // Si no hi cap, les barres es mostren un moment: hi ha més text.
        .scrollIndicatorsFlash(trigger: alcadaText.wrappedValue)
        .frame(height: min(alcadaText.wrappedValue ?? maxim, maxim))
    }

    private var botonsEnFila: some View {
        HStack(spacing: 8) {
            botons
        }
    }

    private var botonsEnColumna: some View {
        VStack(alignment: .trailing, spacing: 6) {
            botons
        }
    }
}

/// El fons d'un bàner: el verd d'un resultat bo, el taronja d'un avís o d'un resultat que no ha anat bé, i un de neutre (1.0.7)
/// mentre una feina dura, que encara no és ni una cosa ni l'altra. Sempre amb icona i text, mai només color.
enum ToBaner: Equatable, Sendable {
    case correcte, avis, neutre

    var fons: Color {
        switch self {
        case .correcte: Color.green.opacity(0.10)
        case .avis: Color.orange.opacity(0.12)
        case .neutre: Color.gray.opacity(0.12)
        }
    }
}

/// Quant poden fer els bàners (1.0.6; revisió): cada un, com a molt la seva part del 40 % de l'alçada de la columna (el 40 %
/// entre el nombre de bàners), amb les vores i els botons, i el text, com a molt `textMaxim`. Si ni així no hi cap, el seu
/// mínim: una línia de text, els botons i les vores. Amb la finestra a 560 pt d'alt i un sol bàner, la part (203 pt) passa del
/// bàner més alt (el text, 112, i les vores); amb els quatre alhora a la finestra mínima amb l'inspector (680 × 412: la
/// columna, 140 × 360 pt), cada un fa el seu mínim, junts en fan 274 (el 76 %), i la llista conserva una fila
/// (`DisposicioEditorTests`).
enum AlcadaBaners {
    /// El text d'un bàner, com a molt: unes 7 línies.
    static let textMaxim: CGFloat = 112
    /// I com a mínim, encara que no hi càpiga: una línia.
    static let textMinim: CGFloat = 16
    /// Un botó, abans de mesurar els de sota del text.
    static let alcadaBoto: CGFloat = 24
    /// Entre el text i els botons de sota.
    static let separacioBotons: CGFloat = 6
    /// La part de la columna que es reparteixen els bàners (cada un, com a molt la seva part, o el seu mínim).
    static let partDeLaColumna: CGFloat = 0.4
    /// La vora de dalt i la de baix de cada bàner.
    static let vora: CGFloat = 8
    /// La de l'esquerra i la de la dreta, amb els botons al costat del text o sense botons (el de progrés, 1.0.7). Amb els botons a
    /// sota, 8.
    static let voraLateral: CGFloat = 12

    /// L'alçada màxima del text de cada bàner amb els botons al costat, amb `nombre` bàners en una columna de `columna` pt: la
    /// seva part, menys les vores (sense mesurar, la màxima). Amb els botons a sota, `textAmbBotonsASota`.
    static func text(columna: CGFloat?, nombre: Int) -> CGFloat {
        guard let columna, columna > 0, nombre > 0 else { return textMaxim }
        return min(textMaxim, max(textMinim, columna * partDeLaColumna / CGFloat(nombre) - 2 * vora))
    }

    /// Amb els botons a sota del text: el que en queda, menys els botons i la separació.
    static func textAmbBotonsASota(_ maxim: CGFloat, botons: CGFloat?) -> CGFloat {
        max(textMinim, maxim - separacioBotons - (botons ?? alcadaBoto))
    }
}

import SwiftUI
import WarpLaunchCore

/// El full de «Lliga amb Warp…»: quina pestanya de Warp correspon a cada pestanya de la configuració, amb xifres, i les
/// que s'han de comprovar (no coincideixen el títol i la carpeta), que es poden desmarcar. Només desa amb «Lliga».
struct FullLligam: View {
    let lligam: Lligam
    /// Per saber quan toca demanar el gest que fa desar Warp mentre el full llegeix (`EstatWarp.demanaGest`): `Lligam` només en
    /// té la lectura.
    let warp: EstatWarp
    let inici: String

    /// També per a la prova de les amplades (F6, `AmpladesTests`).
    static let amplada: CGFloat = 600

    var body: some View {
        VStack(spacing: 0) {
            Form {
                contingut
            }
            .formStyle(.grouped)
            .frame(maxHeight: 600)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                botons
            }
            .padding(20)
        }
        .frame(width: Self.amplada)
    }

    // MARK: - Contingut

    @ViewBuilder
    private var contingut: some View {
        switch lligam.estat {
        case .cap:
            EmptyView()
        case .llegint:
            Section(t("Lliga amb Warp")) {
                // 1.0.8: a sota, quan toca (`EstatWarp.demanaGest`), el gest que fa desar Warp, com al bàner de progrés de
                // l'editor: el full fa el mateix refresc. Cada línia, sencera en les 10 llengües (`AmpladesTests`).
                LlegintWarp(titol: t("Llegint Warp i les sessions de Claude i de Codex…"), demanaGest: warp.demanaGest)
            }
        case let .error(motiu):
            Section(t("No es pot lligar amb Warp")) {
                Label(motiu, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                    .textSelection(.enabled)
                // Decisió 4 (1.0.5): l'interruptor pot sortir encès i no valer, si és d'una signatura d'abans.
                if lligam.calPermis {
                    Text(ErrorLectura.siElPermisJaHiEsActivat)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(t("No s'ha desat res."))
                    .foregroundStyle(.secondary)
            }
        case let .fet(n, error):
            Section(t("Lliga amb Warp")) {
                if let error {
                    // L'error ja diu «no s'ha pogut desar «estat.json»: …».
                    Label(error.prefix(1).uppercased() + error.dropFirst(), systemImage: "exclamationmark.triangle.fill")
                        .symbolRenderingMode(.multicolor)
                        .textSelection(.enabled)
                } else {
                    Label(t("S'han lligat \(n) pestanyes amb Warp."), systemImage: "checkmark.circle")
                    Text(t("«Obre a Warp…» ja no tornarà a obrir les que són obertes, i l'app en recordarà la conversa de Claude o de Codex."))
                        .foregroundStyle(.secondary)
                }
            }
        case let .llest(proposta):
            seccions(proposta)
        }
    }

    @ViewBuilder
    private func seccions(_ p: LligamWarp.Proposta) -> some View {
        let perComprovar = p.parelles.filter { !$0.criteri.segur }
        let segures = p.parelles.filter(\.criteri.segur)
        Section(t("Lliga amb Warp")) {
            Text(t("""
                Per a cada pestanya de la configuració, la pestanya de Warp on ja és oberta. Les lligades no es tornaran a \
                obrir mentre siguin obertes, i l'app en recordarà la conversa de Claude o de Codex. No canvia la configuració, ni \
                obre o tanca res de Warp.
                """))
                .foregroundStyle(.secondary)
            if let avis = lligam.avisLectura {
                Label(avis, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            }
            if p.parelles.isEmpty {
                Label(p.senseParella.isEmpty ? t("Totes les pestanyes ja estan lligades amb Warp")
                                             : t("Cap pestanya sense lligam no té parella a Warp"),
                      systemImage: p.senseParella.isEmpty ? "checkmark.circle" : "info.circle")
            }
            ForEach(Self.xifres(p, desmarcades: lligam.desmarcades), id: \.self) { Text($0) }
        }
        if !p.parelles.isEmpty {
            Section(t("Per finestra")) {
                ForEach(p.finestres) { f in
                    LabeledContent(f.nom) {
                        Text(Self.lligades(f.lligades(excepte: lligam.desmarcades), de: f.pestanyes, warp: f.numerosWarp))
                    }
                }
            }
        }
        if !perComprovar.isEmpty {
            Section {
                ForEach(perComprovar) { parella in
                    Toggle(isOn: Binding(get: { !lligam.desmarcades.contains(parella.id) },
                                         set: { marcada in
                                             if marcada { lligam.desmarcades.remove(parella.id) }
                                             else { lligam.desmarcades.insert(parella.id) }
                                         })) {
                        Text(t("\(parella.finestra) › \(parella.pestanya.titol)"))
                        Text(Self.detall(parella, inici: inici))
                    }
                }
            } header: {
                Text(t("Comprova-les (\(perComprovar.count))"))
            } footer: {
                Text(t("Desmarca les que no siguin la mateixa pestanya: quedaran sense lligar, i s'obriran si n'obres la finestra."))
                    .foregroundStyle(.secondary)
            }
        }
        if !p.senseParella.isEmpty {
            Section(t("Sense parella (\(p.senseParella.count)): s'obriran si n'obres la finestra")) {
                ForEach(p.senseParella) { s in
                    LabeledContent(t("\(s.finestra) › \(s.pestanya.titol)"),
                                   value: Rutes.abreujada(s.pestanya.carpeta, inici: inici))
                }
            }
        }
        if !segures.isEmpty {
            Section {
                DisclosureGroup(t("Les altres (\(segures.count))")) {
                    ForEach(segures) { parella in
                        LabeledContent(t("\(parella.finestra) › \(parella.pestanya.titol)"), value: Self.detall(parella, inici: inici))
                    }
                }
            }
        }
    }

    /// Les xifres, una per línia, sense les parelles `desmarcades` (estàtica per a les proves, 1.1.9).
    static func xifres(_ p: LligamWarp.Proposta, desmarcades: Set<UUID>) -> [String] {
        guard !p.parelles.isEmpty || !p.senseParella.isEmpty else {
            return p.jaLligades > 0 ? [t("Ja lligades: \(p.jaLligades)")] : []
        }
        let pendents = p.parelles.count + p.senseParella.count
        var linies = [p.senseParella.isEmpty
            ? t("\(pendents) pestanyes sense lligam: \(p.parelles.count) amb parella a Warp")
            : t("\(pendents) pestanyes sense lligam: \(p.parelles.count) amb parella a Warp, \(p.senseParella.count) sense")]
        // Per la conversa, cada agent amb la seva (1.1.9): una parella de Codex no té Claude (`LligamWarp.Parella.codex`).
        let perConversaCodex = p.parelles.filter { $0.criteri == .conversa && Self.esDeCodex($0) }.count
        let criteris: [(Int, (Int) -> String)] = [
            (p.compta(.conversa) - perConversaCodex, { t("\($0) per la conversa de Claude") }),
            (perConversaCodex, { t("\($0) per la conversa de Codex") }),
            (p.compta(.titolICarpeta), { t("\($0) pel títol i la carpeta") }),
            (p.compta(.titol), { t("\($0) només pel títol") }), (p.compta(.carpeta), { t("\($0) només per la carpeta") }),
        ]
        let parts = criteris.compactMap { n, text in n > 0 ? text(n) : nil }
        if !parts.isEmpty { linies.append(parts.joined(separator: " · ")) }
        let marcades = p.parelles.filter { !desmarcades.contains($0.id) }
        let ambClaude = marcades.filter { $0.claude != nil }.count
        if ambClaude > 0 {
            linies.append(t("\(ambClaude) amb Claude obert: se'n recordarà la conversa"))
        }
        // Les de Codex, només si se'n sap la conversa: és la que es desa (`LligamWarp.Proposta.vincles`).
        let ambCodex = marcades.filter { $0.claude == nil && $0.codex?.sessionId != nil }.count
        if ambCodex > 0 {
            linies.append(t("\(ambCodex) amb Codex obert: se'n recordarà la conversa"))
        }
        if p.jaLligades > 0 { linies.append(t("Ja lligades: \(p.jaLligades) (no canvien)")) }
        if p.sobrants > 0 {
            linies.append(t("\(p.sobrants) pestanyes de Warp no són de cap pestanya de la configuració"))
        }
        return linies
    }

    /// «2 de 3 · finestra 4 de Warp», «2 de 3 · finestres 1, 2 i 4 de Warp» o, sense cap finestra de Warp, «2 de 3». Els
    /// números de les finestres, com a text, i la conjunció, la de la llengua (`Idioma.llista`).
    private static func lligades(_ lligades: Int, de pestanyes: Int, warp numeros: [Int]) -> String {
        guard let darrer = numeros.last else { return t("\(lligades) de \(pestanyes)") }
        if numeros.count == 1 { return t("\(lligades) de \(pestanyes) · finestra \(String(darrer)) de Warp") }
        return t("\(lligades) de \(pestanyes) · finestres \(Idioma.llista(numeros.map(String.init))) de Warp")
    }

    /// Si la parella és d'un Codex (1.1.9): el pane no té Claude i hi corre Codex.
    static func esDeCodex(_ parella: LligamWarp.Parella) -> Bool { parella.claude == nil && parella.codex != nil }

    /// El detall d'una parella (estàtic per a les proves, 1.1.9).
    static func detall(_ parella: LligamWarp.Parella, inici: String) -> String {
        let carpeta = Rutes.abreujada(parella.carpetaWarp, inici: inici)
        return switch parella.criteri {
        case .conversa: Self.esDeCodex(parella) ? t("\(parella.lloc): hi corre la seva conversa de Codex")
            : t("\(parella.lloc): hi corre la seva conversa de Claude")
        case .titolICarpeta: parella.lloc
        case .titol: t("\(parella.lloc), a \(carpeta): el títol coincideix, la carpeta no")
        case .carpeta: t("\(parella.lloc), a \(carpeta): la carpeta coincideix, el títol no")
        }
    }

    // MARK: - Botons

    @ViewBuilder
    private var botons: some View {
        switch lligam.estat {
        case let .llest(proposta) where !proposta.parelles.isEmpty:
            let n = proposta.parelles.filter { !lligam.desmarcades.contains($0.id) }.count
            Button(t("Cancel·la"), role: .cancel) { lligam.cancela() }
                .keyboardShortcut(.cancelAction)
            // Lligar no obre res: només desa a `estat.json`. Retorn hi va bé.
            Button(t("Lliga \(n) pestanyes")) { lligam.confirma() }
                .keyboardShortcut(.defaultAction)
                .disabled(n == 0)
                .help(t("Desa els lligams a «estat.json». No canvia la configuració ni toca Warp"))
        case .llegint:
            Button(t("Cancel·la"), role: .cancel) { lligam.cancela() }
                .keyboardShortcut(.cancelAction)
        default:
            Button(t("D'acord")) { lligam.cancela() }
                .keyboardShortcut(.defaultAction)
        }
    }
}

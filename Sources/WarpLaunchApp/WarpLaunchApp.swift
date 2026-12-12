import AppKit
import SwiftUI
import WarpLaunchCore
import WarpLaunchObridor
import WarpLaunchUI

/// App de barra de menú (docs/disseny.md): l'editor, el menú de la icona i la Configuració. Llegeix Warp (en segon pla)
/// i la configuració, i només escriu de Warp l'ajust de la restauració (D19), i només amb el consentiment de l'usuari
/// (D-P4): fins llavors, totes les finestres mostren la pantalla de consentiment. **Només obre res de Warp des del full de
/// confirmació** (fase 3.1, `Obertura`): una finestra cada vegada, amb Warp ja obert. L'única connexió a internet és la de Sparkle,
/// que l'app només engega amb el consentiment (`ServeiActualitzacions`).
@main
struct WarpLaunchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegat

    var body: some Scene {
        let aplicacio = delegat.aplicacio

        Window(WarpLaunch.nom, id: Aplicacio.idEditor) {
            // D-P4: fins que no s'accepta, la pantalla de consentiment.
            PortaConsentiment(consentiment: aplicacio.consentiment, carpetaDeProva: aplicacio.carpetaDeProva,
                              surt: { NSApp.terminate(nil) }) {
                VistaEditor(editor: aplicacio.editor, warp: aplicacio.warp, inici: aplicacio.inici,
                            carpetaDeProva: aplicacio.carpetaDeProva, primerUs: aplicacio.primerUs)
            }
            .background(AccesFinestra { aplicacio.activacio.adopta($0) })
            // Les dates, els nombres i els plurals de SwiftUI, en la llengua dels textos (docs/disseny.md, secció 12).
            .environment(\.locale, Idioma.locale)
        }
        .defaultSize(width: VistaEditor.ampladaPerDefecte, height: 560)
        .restorationBehavior(.disabled)
        // Reoberta sola després d'actualitzar-se: l'editor no surt. Un clic al Finder l'obre igual (`obreEditor`).
        .defaultLaunchBehavior(aplicacio.reobertura == .automatica ? .suppressed : .automatic)
        .commands {
            OrdresEditor(actualitzaWarp: aplicacio.actualitzaWarp)
            SidebarCommands()
            CommandGroup(after: .appInfo) {
                ItemActualitzacions(aplicacio: aplicacio)
                    .disabled(!aplicacio.consentiment.potContinuar)
            }
        }

        Settings {
            PortaConsentiment(consentiment: aplicacio.consentiment, carpetaDeProva: aplicacio.carpetaDeProva,
                              surt: { NSApp.terminate(nil) }) {
                VistaConfiguracio(editor: aplicacio.editor, carpeta: aplicacio.carpetaDescrita,
                                  deProva: aplicacio.arguments.deProva, arrencada: aplicacio.arrencada,
                                  idioma: aplicacio.idioma, diagnostic: aplicacio.copiaDiagnostic,
                                  desinstallacio: aplicacio.desinstallacio,
                                  actualitzacions: aplicacio.actualitzacions)
            }
            .background(AccesFinestra { aplicacio.activacio.adoptaConfiguracio($0) })
            .environment(\.locale, Idioma.locale)
        }
        // La mida de la pestanya que es veu: tan alta com el contingut, fins a 640 pt (`VistaConfiguracio.formulari`).
        .windowResizability(.contentSize)

        MenuBarExtra {
            MenuIcona(aplicacio: aplicacio)
                .environment(\.locale, Idioma.locale)
        } label: {
            EtiquetaIcona(aplicacio: aplicacio)
        }
    }
}

/// Tot el que viu tant com l'app.
@MainActor
final class Aplicacio {
    static let idEditor = "editor"

    let inici: String
    let arguments: ArgumentsApp
    let editor: Editor
    let warp: EstatWarp
    /// D-P4: el permís per gestionar la restauració de Warp (`preferencies.json`). Fins que no s'accepta, l'app no toca Warp.
    let consentiment: ConsentimentRestauracio
    /// La restauració de sessió de Warp, sempre desactivada, i la foto de les finestres (D19). `nil` amb una carpeta de prova
    /// o sense el consentiment: només el crea `ConsentimentRestauracio`, i l'app no en guarda cap altre.
    var refresc: RefrescWarp? { consentiment.refresc }
    /// Els lligams de cada pestanya (`estat.json`, a la mateixa carpeta que la configuració).
    let sessions: EstatSessions
    /// Obrir una finestra a Warp (fase 3.1). `nil` sense carpeta.
    let obertura: Obertura?
    let activacio: Activacio
    /// «Obre Warp Launch en iniciar sessió» (D3): l'interruptor de la Configuració.
    let arrencada: ArrencadaSessio
    /// «Idioma» (F4): la llengua de l'app, a les seves preferències (`ServeiIdioma`). `nil` sense paquet (l'executable sol).
    let idioma: SelectorIdioma?
    /// Pla A4: «Copia el diagnòstic», a la Configuració, amb el mateix Warp i Claude que llegeix l'app. Només llegeix.
    let copiaDiagnostic: CopiaDiagnostic
    /// Decisió 3 (0.31.0): «Deixa de fer servir Warp Launch», a la Configuració. Només es pot amb la configuració de debò i el
    /// permís (sense el refresc, el botó és desactivat).
    let desinstallacio: Desinstallacio
    /// L'actualització automàtica: el model (sempre) i el servei (només si aquesta còpia es pot actualitzar).
    let actualitzacions: Actualitzacions
    let servei: ServeiActualitzacions?
    /// L'app s'acaba de reobrir per una actualització, i de quin tipus. Només amb la configuració de debò.
    let reobertura: IntentActualitzacio.Tipus?
    /// Obre l'editor quan SwiftUI encara no l'ha creat: `applicationShouldHandleReopen` no té `openWindow`.
    var obreEditor: @MainActor () -> Void = {}
    /// Aquesta arrencada és la de l'inici de sessió (es decideix a `applicationDidFinishLaunching`).
    var enIniciarSessio = false
    /// Cada quant es torna a llegir Warp mentre l'app és en marxa (D18).
    static let lecturaPeriodica: Duration = .seconds(60)

    init() {
        inici = FileManager.default.homeDirectoryForCurrentUser.path
        arguments = ArgumentsApp(CommandLine.arguments, inici: inici)
        // Una sola vegada, abans de tot: amb una carpeta de prova, no es llegeix mai.
        var arrencadaIntent: IntentActualitzacio.Arrencada?
        if case let .real(carpeta) = arguments.carpeta {
            let arrencada = IntentActualitzacio.enArrencar(magatzem: MagatzemIntent(carpeta: carpeta), versioActual: WarpLaunch.versio, ara: Date(),
                                                           segonsEncesa: TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000_000)
            Actualitzacions.registra(arrencada)
            arrencadaIntent = arrencada
        }
        reobertura = arrencadaIntent?.reobertura
        let editor: Editor, sessions: EstatSessions, preferencies: MagatzemPreferencies?, carpeta: URL?
        switch arguments.carpeta {
        case let .real(c), let .prova(c):
            carpeta = c
            editor = Editor(magatzem: MagatzemConfiguracio(carpeta: c, inici: inici))
            sessions = EstatSessions(magatzem: MagatzemEstat(carpeta: c))
            preferencies = MagatzemPreferencies(carpeta: c)
        case let .incorrecta(motiu):
            carpeta = nil
            editor = Editor(senseCarpeta: motiu)
            sessions = EstatSessions(magatzem: nil)
            preferencies = nil
        }
        self.editor = editor
        self.sessions = sessions
        let processos = ProcessosDelSistema()
        // Warp, Claude i Codex de debò (només lectura): el lector no té res per defecte.
        let lector = Lector(rutaWarp: LectorWarp.rutaPerDefecte, rutaAjustos: LectorAjustosWarp.rutaPerDefecte,
                            carpetaSessions: LectorSessions.carpetaPerDefecte, processos: processos, warp: TrobaWarp.delSistema,
                            lectorCodex: LectorCodex(sessions: LectorCodex.carpetaPerDefecte),
                            inici: inici)
        // Les transcripcions i la confiança de Claude de debò (només lectura): els lectors no tenen cap ruta per defecte.
        let transcripcions = LectorTranscripcions(carpeta: LectorTranscripcions.carpetaPerDefecte)
        let confianca = LectorConfianca(ruta: LectorConfianca.rutaPerDefecte)
        // D19: només amb la configuració de debò. Una carpeta de prova no toca res de Warp. L'única connexió amb l'ajust de debò.
        // D-P4: `ConsentimentRestauracio` només crida `creaEntornRefresc` (i només llavors es crea l'ajust) amb el
        // consentiment acceptat.
        var creaEntornRefresc: (@MainActor () -> RefrescWarp.Entorn)?
        if case .real = arguments.carpeta, let preferencies {
            creaEntornRefresc = {
                // Sense `settings.toml`, només el crea amb Warp obert i amb algun terminal (ronda 5).
                let ajust = AjustRestauracio(ruta: LectorAjustosWarp.rutaPerDefecte, potCrearElFitxer: { lector.warpHaAcabatDArrencar() })
                return RefrescWarp.Entorn(ajust: { try ajust.valor() },
                                          // El primer canvi de l'app desa a `preferencies.json` el valor que hi havia.
                                          posa: { nou in
                                              try preferencies.posaRestauracio(nou, valor: { try ajust.valor() },
                                                                               posa: { try ajust.posa($0) })
                                          },
                                          warpObert: { lector.warpObert() },
                                          llegeixBase: { try lector.llegeixDeLApp(base: .sempre) })
            }
        }
        let consentiment = ConsentimentRestauracio(magatzem: preferencies, creaEntornRefresc: creaEntornRefresc)
        self.consentiment = consentiment
        // Amb l'ajust gestionat per l'app (la configuració de debò), la base només és la foto: les lectures de cada minut, i
        // obrir, van pels processos, també durant un refresc o si l'ajust ha quedat activat. Sense el consentiment, l'app no
        // llegeix Warp.
        let base: BaseWarp = creaEntornRefresc == nil ? .segonsAjust : .mai
        // Sense cap Warp ni la seva base, també amb una carpeta de prova: que no hi ha Warp, com amb la de debò.
        let warp = EstatWarp(lector: { try lector.llegeixDeLApp(base: base) })
        // Decisió 8: «Obre la configuració del sistema», quan macOS no deixa llegir les dades de Warp. L'única connexió amb
        // `ServeiPermis`.
        warp.obrePaginaPermis = ServeiPermis.obreArxiusICarpetes
        self.warp = warp
        if case .incorrecta = arguments.carpeta {
            obertura = nil
        } else {
            // L'única connexió amb l'obridor (`ObreWarp`) i amb la carpeta de Warp de debò.
            obertura = Obertura(editor: editor, sessions: sessions, consentiment: consentiment, entorn: Obertura.Entorn(
                llegeix: { await warp.llegeix() },
                obre: { try await ObreWarp.obre($0, warp: lector.installacio()) },
                // Amb l'ajust activat, Warp restauraria les seves finestres en arrencar.
                engegaWarp: { await consentiment.refresc?.tancaEsperant(); try await ObreWarp.engega(warp: lector.installacio()) },
                fitxers: FitxersLaunchWarp.real,
                transcripcions: transcripcions,
                codex: lector.lectorCodex,
                confianca: confianca,
                versioWarp: { lector.installacio().app.versio },
                inici: inici,
                // 1.0.3: la finestra que Warp obre sola quan l'engega l'URL de la primera, només sense cap dubte.
                tancaFinestraDeWarp: { context in
                    FinestraDeWarp.tanca(context, foto: { processos.fotoFinestraDeWarp(executable: lector.installacio().executable) },
                                         shellUsuari: ProcessInfo.processInfo.environment["SHELL"],
                                         acaba: { ObreWarp.acabaShellDeLaFinestraDeWarp($0, processos: processos) })
                }))
        }
        editor.obertura = obertura
        editor.lligam = obertura == nil ? nil
            : Lligam(editor: editor, sessions: sessions, inici: inici, llegeix: { await warp.llegeixAmbFinestres() },
                     ambRefresc: { warp.refresc != nil })
        // Els ítems d'inici de macOS, només amb la configuració de debò: una de prova no s'obre mai sola.
        let arrencada: ArrencadaSessio
        if case .real = arguments.carpeta {
            arrencada = ArrencadaSessio(entorn: ServeiArrencada.entorn, motiuNoDisponible: ServeiArrencada.motiuNoDisponible)
        } else {
            arrencada = ArrencadaSessio(entorn: nil, motiuNoDisponible: t("Amb una configuració de prova, l'app no s'obre sola."))
        }
        self.arrencada = arrencada
        // La llengua és de l'app, no de la configuració: també amb una de prova.
        idioma = ServeiIdioma.entorn.map { SelectorIdioma(entorn: $0) }
        let desinstallacio = Desinstallacio(consentiment: consentiment, arrencada: arrencada, surt: { NSApp.terminate(nil) })
        self.desinstallacio = desinstallacio
        editor.conversaDe = { sessions.conversaAReprendre($0, transcripcions: transcripcions, codex: lector.lectorCodex) }
        editor.enImportar = { sessions.vincula($0.vincles) }
        editor.avisCarpetaDeClaude = { sessions.avisCarpeta($0, inici: $1, carpetaExisteix: $2) }
        sessions.enCanviar = { editor.refrescaAvisos() }
        // Sense configuració, `estat.json` no s'escriu.
        warp.enLlegir = { [obertura] lectura in
            if editor.estat == .oberta { sessions.actualitza(amb: lectura, configuracio: editor.configuracio) }
            obertura?.enLlegir(lectura)
        }
        let activacio = Activacio(enAdoptarDesfer: { editor.usaUndoManager($0) },
                              enAdoptarDesferConfiguracio: { editor.usaDesferPlantilla($0) },
                              // El fitxer pot haver canviat fora mentre la Configuració era amagada.
                              enMostrarConfiguracio: {
                                  editor.comprovaCanviExtern()
                                  // Es pot haver canviat a Configuració del Sistema.
                                  arrencada.actualitza()
                                  desinstallacio.actualitza()
                              },
                              enTancarConfiguracio: {
                                  // D-P4: tancar la pantalla de consentiment és no acceptar-lo, com tancar l'editor.
                                  guard consentiment.continuaEnTancarFinestra(surt: { NSApp.terminate(nil) }) else { return }
                                  editor.desaSiCal()
                              },
                              enAmagar: {
                                  // D-P4: tancar la pantalla de consentiment és no acceptar-lo. No hi ha res per desar.
                                  guard consentiment.continuaEnTancarFinestra(surt: { NSApp.terminate(nil) }) else { return }
                                  // Un nom a mig escriure es desa: amb l'editor amagat, el camp no es veuria.
                                  editor.acabaNom(desant: true)
                                  // Un camp de l'inspector pot tenir el cursor: el que s'hi escrigui després és un
                                  // altre pas de Desfés.
                                  editor.acabaAgrupacio()
                                  editor.desaSiCal()
                              },
                              enMostrar: { editor.enMostrar() })
        self.activacio = activacio
        // L'última connexió: el model mira els altres, i per això es crea al final.
        let creats = ServeiActualitzacions.crea(arguments: arguments, permis: { consentiment.potContinuar }, models: { [obertura] in
            let lligam = editor.lligam
            return SituacioApp.Models(
                errorEnDesar: editor.errorDesat != nil, nomAMigEscriure: editor.nomEnEdicio != nil, obrint: obertura?.estaObrint == true,
                fullObert: obertura?.mostraFull == true || lligam?.mostraFull == true || desinstallacio.confirmant
                    || editor.demanaImportacio || editor.demanaNovaPestanya || activacio.hiHaFullObert,
                conversesEnCurs: obertura?.teConversesEnCurs == true, refrescant: consentiment.refresc?.refrescant == true,
                ajustPerDesactivar: consentiment.refresc?.pendent == .acabaDeCanviar, finestraVisible: activacio.hiHaFinestraVisible,
                canvisSenseDesar: editor.canvisSenseDesar, potDesfer: editor.undoManager.canUndo || editor.desferPlantilla.canUndo,
                segonsDesDelDarrerCanvi: editor.darrerCanvi.map { Date().timeIntervalSince($0) })
        }, intent: arrencadaIntent?.intent ?? IntentActualitzacio())
        let actualitzacions = creats.model
        servei = creats.servei
        self.actualitzacions = actualitzacions
        obertura?.aplicantActualitzacio = { actualitzacions.aplicant }
        var entornDiagnostic = EntornDiagnostic(lector: lector, carpetaConfiguracio: carpeta,
                                                configuracioDeProva: arguments.deProva,
                                                transcripcions: transcripcions, confianca: confianca)
        // El diagnòstic corre fora del fil principal, que espera lliure (`CopiaDiagnostic.copia`).
        entornDiagnostic.actualitzacions = { DispatchQueue.main.sync { MainActor.assumeIsolated { actualitzacions.textDiagnostic } } }
        copiaDiagnostic = CopiaDiagnostic(diagnostic: { [entornDiagnostic] in Diagnostic.executa(entornDiagnostic, anonimitza: $0) })
        editor.carrega()
        sessions.carrega()
        // Ara mateix si ja s'havia acceptat (o no cal); si no, en acceptar.
        consentiment.enContinuar { [obertura] in
            warp.refresc = consentiment.refresc
            // Els fitxers temporals que hagin quedat d'una obertura a mig fer (només els propis, amb la marca).
            obertura?.netejaEnArrencar()
        }
    }

    /// Llegeix Warp en arrencar i, després, cada minut (D18). No obre ni toca res de Warp ni de Claude, llevat de tornar a
    /// desactivar l'ajust de la restauració si és activat (D19).
    func llegeixPeriodicament() async {
        while !Task.isCancelled {
            refresc?.vigila()
            await warp.llegeix()
            actualitzacions.vigila(ara: ProcessInfo.processInfo.systemUptime)
            try? await Task.sleep(for: Self.lecturaPeriodica)
        }
    }

    /// «Actualitza l'estat de Warp», la mateixa ordre al menú Arxiu i al de la icona.
    var actualitzaWarp: OrdreActualitzaWarp { OrdreActualitzaWarp(warp: warp, consentiment: consentiment, obertura: obertura) }

    /// El primer ús (0.36.0): l'enllaç de l'estat buit de l'editor deixa la Configuració a «General», on hi ha l'interruptor
    /// d'iniciar sessió, i la vista l'obre. No activa res.
    var primerUs: PrimerUs {
        PrimerUs(arrencada: arrencada, preparaGeneral: { [activacio, actualitzacions] in
            activacio.posaAlDavant()
            actualitzacions.pestanyaConfiguracio = .general
        })
    }

    /// Per a l'editor: la carpeta, si és de prova.
    var carpetaDeProva: String? {
        if case let .prova(carpeta) = arguments.carpeta { Rutes.abreujada(carpeta.path, inici: inici) } else { nil }
    }

    /// Per a la Configuració: la carpeta, o per què no n'hi ha cap.
    var carpetaDescrita: String {
        switch arguments.carpeta {
        case let .real(carpeta), let .prova(carpeta): Rutes.abreujada(carpeta.path, inici: inici)
        case let .incorrecta(motiu): t("Cap: \(motiu)")
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let aplicacio = Aplicacio()

    func applicationWillFinishLaunching(_ notification: Notification) {
        aplicacio.activacio.enArrencar(silenciosa: aplicacio.reobertura == .automatica)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Aquí, i no a WillFinish: l'esdeveniment d'obertura (kAEOpenApplication) només és viu mentre AppKit el despatxa, i
        // aquesta crida en surt. El temps compta també les estones en repòs (`CLOCK_MONOTONIC`, no `systemUptime`).
        aplicacio.enIniciarSessio = InicDeSessio.es(
            comElementDInici: ServeiArrencada.obertaComElementDInici,
            segonsEncesa: TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000_000,
            registrada: aplicacio.arrencada.obreSola,
            reobertaPerActualitzacio: aplicacio.reobertura != nil)
        // Que el focus torni a l'app d'abans: en reobrir-se, l'actualitzador la posa al davant.
        if aplicacio.reobertura == .automatica { NSApp.hide(nil) }
        let aplicacio = aplicacio
        // D-P4: sense el consentiment, primer la pantalla de consentiment (també en iniciar sessió). L'app no llegeix ni toca
        // Warp, ni proposa res, fins que s'accepta.
        let ambConsentiment = aplicacio.consentiment.potContinuar
        if aplicacio.enIniciarSessio, !ambConsentiment { aplicacio.activacio.mostraEditor(obre: {}) }
        aplicacio.consentiment.enContinuar {
            aplicacio.servei?.engega()
            Task { await aplicacio.llegeixPeriodicament() }
            // D3: el full de «Obre-ho tot», quan Warp és a punt. Si no falta cap finestra, l'editor s'amaga; però no just
            // després d'haver acceptat el consentiment.
            guard aplicacio.enIniciarSessio, let obertura = aplicacio.obertura else { return }
            Task {
                switch await obertura.enIniciarSessio() {
                case .mostra: aplicacio.activacio.mostraEditor(obre: {})
                case .amaga: if ambConsentiment { aplicacio.activacio.amagaEditorSiNoSHaFetServir() }
                case .res: break
                }
            }
        }
    }

    /// Tancar l'editor no tanca l'app: la icona de la barra de menú continua.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Obrir l'app des d'Aplicacions o del Finder quan ja és oberta mostra l'editor.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Sense l'editor creat (reoberta sola), cal `openWindow`, que només tenen les vistes: el guarda l'etiqueta de la icona.
        aplicacio.activacio.mostraEditor(obre: aplicacio.obreEditor)
        return false
    }

    /// Desa abans de sortir. Si no es pot, és l'únic cas en què es demana confirmació. A mig obrir una finestra a Warp,
    /// esborra el fitxer temporal abans de sortir (`Obertura.enSortir`).
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        aplicacio.editor.acabaNom(desant: true)
        // Sempre, també si després es cancel·la. Durant l'alerta, cap refresc: l'app podria sortir amb l'ajust activat.
        aplicacio.refresc?.atura()
        if aplicacio.editor.desaSiCal() {
            aplicacio.obertura?.enSortir()
            return surtAmbLAjustDesactivat()
        }
        aplicacio.activacio.posaAlDavant()
        let alerta = NSAlert()
        alerta.alertStyle = .warning
        alerta.messageText = t("No s'han pogut desar els canvis")
        alerta.informativeText = t("\(aplicacio.editor.errorDesat?.description ?? ""). Si surts ara, es perdran.")
        alerta.addButton(withTitle: t("Cancel·la"))
        let surt = alerta.addButton(withTitle: t("Surt sense desar"))
        surt.hasDestructiveAction = true
        guard alerta.runModal() == .alertSecondButtonReturn else {
            aplicacio.refresc?.repren()
            return .terminateCancel
        }
        aplicacio.obertura?.enSortir()
        return surtAmbLAjustDesactivat()
    }

    /// Si `settings.toml` acabava de canviar quan `atura` ha volgut desactivar l'ajust (`RefrescWarp.Pendent.acabaDeCanviar`),
    /// l'app no surt fins que l'ha pogut desactivar, com a molt uns segons (`RefrescWarp.acabaDeDesactivar`): si sortís, la
    /// restauració de Warp podria quedar activada, i ningú no la tornaria a desactivar.
    private func surtAmbLAjustDesactivat() -> NSApplication.TerminateReply {
        guard let refresc = aplicacio.refresc, refresc.pendent == .acabaDeCanviar else { return .terminateNow }
        Task { @MainActor in
            await refresc.acabaDeDesactivar()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

/// La icona de la barra de menú. Es mostra sempre, des de l'arrencada: per això guarda com obrir l'editor.
private struct EtiquetaIcona: View {
    let aplicacio: Aplicacio
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let obre = openWindow
        let _ = aplicacio.obreEditor = { obre(id: Aplicacio.idEditor) }
        Label(WarpLaunch.nom, systemImage: "macwindow.on.rectangle")
    }
}

/// «Comprova si hi ha actualitzacions…» o, amb una versió a punt, reiniciar: al menú de la icona i al de l'app (docs/disseny.md, secció 11, 2.1).
private struct ItemActualitzacions: View {
    let aplicacio: Aplicacio
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let actualitzacions = aplicacio.actualitzacions
        Button(actualitzacions.textMenu) {
            let ara = ProcessInfo.processInfo.systemUptime
            switch actualitzacions.accioMenu {
            case .reinicia:
                actualitzacions.reinicia(ara: ara)
            case .mostraFinestra:
                actualitzacions.mostraFinestra()
            case .mostraIComprova:
                aplicacio.activacio.posaAlDavant()
                openSettings()
                actualitzacions.mostraIComprova(ara: ara)
            case .cap:
                break
            }
        }
        .disabled(actualitzacions.accioMenu == .cap)
    }
}

/// Menú de la icona de la barra de menú (docs/disseny.md, «Menú de la icona»).
private struct MenuIcona: View {
    let aplicacio: Aplicacio
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    // Cada bloc en una `Section` sense títol, sense `Divider` solts: una `Section` amb títol seguida d'un `Divider` feia
    // dos separadors seguits (revisió del pas 11).
    var body: some View {
        if aplicacio.consentiment.potContinuar {
            menu
        } else {
            // D-P4: fins que no s'accepta, només la pantalla de consentiment i sortir.
            Section {
                Button(t("Mostra Warp Launch")) { mostraEditor() }
            }
            Section {
                Button(WarpLaunch.ordreSurt) { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
    }

    @ViewBuilder
    private var menu: some View {
        let editor = aplicacio.editor

        Section {
            Button(t("Mostra l'editor")) { mostraEditor() }
        }

        if editor.estat == .oberta, !editor.configuracio.finestres.isEmpty {
            Section(t("Finestres")) {
                // El full de confirmació surt a l'editor: no obre res fins que s'hi confirma.
                Button(t("Obre-ho tot a Warp…")) {
                    mostraEditor()
                    editor.demanaObreTot()
                }
                .disabled(!editor.potObrirTot)
                ForEach(editor.configuracio.finestres) { finestra in
                    Menu(t("\(finestra.nom) — \(finestra.resum)")) {
                        Button(t("Mostra a l'editor")) {
                            editor.lateral = .finestra(finestra.id)
                            mostraEditor()
                        }
                        // El full de confirmació surt a l'editor: no obre res fins que s'hi confirma.
                        Button(t("Obre a Warp…")) {
                            editor.lateral = .finestra(finestra.id)
                            mostraEditor()
                            editor.demanaObertura(finestra.id)
                        }
                        .disabled(!editor.potObrir(finestra.id))
                    }
                }
            }
        }

        Section {
            Text(aplicacio.warp.descripcio)
            // Decisió 8: sense el permís d'Arxius i carpetes, la pàgina del permís a Configuració del Sistema, i res més.
            if aplicacio.warp.potObrirPermis {
                Button(t("Obre la configuració del sistema")) { aplicacio.warp.obrePermis() }
            }
            // Decisió 4 (1.0.5): l'interruptor pot sortir encès i no valer, si és d'una signatura d'abans. També després
            // d'«Actualitza l'estat de Warp», fins a «D'acord»: la lectura de cada minut no llegeix la base, i no falla.
            if aplicacio.warp.calPermis || editor.resultatWarp?.calPermis == true {
                Label(ErrorLectura.siElPermisJaHiEsActivat, systemImage: "info.circle")
            }
            ItemActualitzaWarp(ordre: aplicacio.actualitzaWarp)
            // 1.0.5: què ha fet amb la configuració, també amb l'editor amagat, en una línia curta (un ítem de menú no es
            // parteix); un clic obre l'editor, on el bàner diu el detall.
            if let resultat = editor.resultatWarp {
                Button { mostraEditor() } label: {
                    Label(resultat.curt, systemImage: resultat.correcte ? "checkmark.circle" : "exclamationmark.triangle")
                }
            }
            if let avis = aplicacio.warp.avisFoto {
                Label(avis, systemImage: "exclamationmark.triangle")
            }
            if let avis = aplicacio.refresc?.avis {
                Label(avis, systemImage: "exclamationmark.triangle")
            }
            // No és cap error, i no porta el triangle: Warp encara no té `settings.toml`, i l'app el crearà quan Warp sigui obert
            // (ronda 5), o Warp no s'ha obert mai en aquest usuari i no té res per restaurar (decisió 5).
            if let nota = aplicacio.refresc?.nota {
                Label(nota, systemImage: "info.circle")
            }
        }

        let avisos = editor.avisosMenu
        if !avisos.isEmpty || aplicacio.arguments.carpeta != .real(Rutes.carpetaConfiguracio(inici: aplicacio.inici)) {
            Section {
                // Un clic obre l'editor, que diu què passa i com arreglar-ho.
                ForEach(avisos, id: \.self) { avis in
                    Button { mostraEditor() } label: {
                        Label(avis.text, systemImage: "exclamationmark.triangle")
                    }
                }
                switch aplicacio.arguments.carpeta {
                case .real:
                    EmptyView()
                case let .prova(carpeta):
                    Label(t("Configuració de prova: \(carpeta.path)"), systemImage: "testtube.2")
                case let .incorrecta(motiu):
                    Label(t("Sense configuració: \(motiu)"), systemImage: "exclamationmark.triangle")
                }
            }
        }

        Section {
            Button(t("Configuració…")) {
                aplicacio.activacio.posaAlDavant()
                openSettings()
            }
            .keyboardShortcut(",")
            ItemActualitzacions(aplicacio: aplicacio)
            Button(WarpLaunch.ordreSobre) {
                aplicacio.activacio.posaAlDavant()
                NSApp.orderFrontStandardAboutPanel(nil)
            }
            Button(WarpLaunch.ordreSurt) { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }

    private func mostraEditor() {
        aplicacio.activacio.mostraEditor { openWindow(id: Aplicacio.idEditor) }
    }
}

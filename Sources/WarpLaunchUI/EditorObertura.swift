import Foundation
import WarpLaunchCore

/// Les ordres «Obre a Warp…» (menú Arxiu, barra d'eines, menú contextual i inspector de la finestra, i menú
/// de la icona): només demanen el full de confirmació. Obrir de debò només ho fa el botó del full
/// (`Obertura.confirmaIObre`).
///
/// Cap no es pot demanar mentre «Actualitza l'estat de Warp» treballa (revisió de la 1.0.7, `actualitzantWarp`): amb el full
/// obert, l'ordre, que ja ha esperat que Warp desés, no posaria res al dia («Amb un full obert a l'editor…»). Són uns segons, i
/// el bàner de progrés ho diu. El full d'iniciar sessió (`Obertura.enIniciarSessio`) no hi passa: surt en arrencar l'app.
extension Editor {
    /// Si es pot demanar el full per a aquesta finestra (vegeu `Obertura.potObrir`).
    public func potObrir(_ finestra: Finestra.ID?) -> Bool {
        obertura?.potObrir(finestra) == true && lligam?.mostraFull != true && !actualitzantWarp
    }

    /// Prepara el full de confirmació de la finestra. No obre res.
    public func demanaObertura(_ finestra: Finestra.ID) {
        guard let obertura, potObrir(finestra) else { return }
        Task { await obertura.demana(finestra) }
    }

    /// Si es pot demanar el full de «Obre-ho tot a Warp…» (vegeu `Obertura.potObrirTot`).
    public var potObrirTot: Bool {
        obertura?.potObrirTot == true && lligam?.mostraFull != true && !actualitzantWarp
    }

    /// Prepara el full de «Obre-ho tot a Warp…». No obre res.
    public func demanaObreTot() {
        guard let obertura, potObrirTot else { return }
        Task { await obertura.demanaTot() }
    }

    /// Si es pot demanar el full de «Lliga amb Warp…» (vegeu `Lligam.potLligar`).
    public var potLligar: Bool { lligam?.potLligar == true }

    /// Llegeix Warp i mostra el full de «Lliga amb Warp…». No desa res.
    public func demanaLligam() {
        guard let lligam, lligam.potLligar else { return }
        Task { await lligam.demana() }
    }
}

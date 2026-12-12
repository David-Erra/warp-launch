import Foundation

/// Què sabem d'un procés viu.
public struct InfoProces: Sendable, Equatable {
    /// Ruta de l'executable.
    public var executable: String
    public var argv: [String]
    public var entorn: [String: String]

    public init(executable: String, argv: [String], entorn: [String: String] = [:]) {
        self.executable = executable
        self.argv = argv
        self.entorn = entorn
    }

    /// El pid es pot reutilitzar quan un procés acaba: comprova que és `claude`.
    var esClaude: Bool {
        let primer = argv.first.map { ($0 as NSString).lastPathComponent }
        return primer == "claude" || executable.contains("/claude")
    }

    /// El nom exacte del fitxer de l'`argv[0]` o de l'executable és `codex` (1.1.0). No n'hi ha prou que la ruta contingui
    /// `/codex`: `codex-code-mode-host` hi és a `…/bin/codex-code-mode-host` (docs/fets-verificats.md, «Codex»).
    var esBinariCodex: Bool {
        argv.first.map { ($0 as NSString).lastPathComponent } == "codex"
            || (executable as NSString).lastPathComponent == "codex"
    }

    /// Un Codex amb la interfície interactiva d'una conversa (`OpcionsCodex.interactiu`): sense subordre, `resume` o `fork`.
    /// `codex app-server`, `codex exec`, `codex mcp`… no són cap pestanya de Codex.
    public var esCodex: Bool {
        esBinariCodex && OpcionsCodex.analitza(argv).interactiu
    }
}

/// Quan va començar un procés (`p_starttime`), en segons i microsegons des de 1970. No canvia amb `exec`. Amb el pid,
/// identifica el procés: quan acaba, el pid es pot reutilitzar, però el procés nou té una altra hora d'inici.
public struct IniciProces: Codable, Sendable, Hashable {
    public var segons: Int64
    public var microsegons: Int32

    public init(segons: Int64, microsegons: Int32) {
        self.segons = segons
        self.microsegons = microsegons
    }
}

/// D'on surt la informació dels processos. Les proves en fan servir una de falsa.
public protocol FontProcessos: Sendable {
    /// `nil` si el procés no existeix o no és de l'usuari.
    func proces(_ pid: Int32) -> InfoProces?
    /// Pid del pare, o `nil` si el procés no existeix.
    func pare(_ pid: Int32) -> Int32?
    /// L'hora d'inici del procés, o `nil` si no existeix (0.34.0: el shell d'una pestanya de terminal, `ShellRecordat`).
    func inici(_ pid: Int32) -> IniciProces?
    /// Pids dels processos de l'usuari amb aquest nom (`p_comm`: el nom de l'executable, tallat a 16 caràcters).
    func pids(nom: String) -> [Int32]
    /// Els fills de cada procés de l'usuari (pare → fills), d'una sola lectura.
    func fills() -> [Int32: [Int32]]
    /// La carpeta de treball d'un procés, o `nil` si no es pot saber.
    func carpeta(_ pid: Int32) -> String?
    /// El Warp Stable del paquet d'un binari que corre (`AppWarp.delBinari`, decisió 4, 0.31.1): en llegeix l'`Info.plist`.
    /// És aquí, i no a `InstallacioWarp.ambLaCopiaOberta`, perquè els processos falsos de les proves només el llegeixin
    /// dins de la seva carpeta temporal: un binari inventat amb una ruta de debò no ha de llegir el Warp de debò.
    func warpDelBinari(_ ruta: String) -> AppWarp?
    /// Quants processos fills té un procés, de qualsevol usuari (1.0.3: el shell de la finestra de Warp, `FinestraDeWarp`);
    /// `nil` si no es pot saber. Per defecte, els de `fills()`, que només són els de l'usuari.
    func nombreDeFills(_ pid: Int32) -> Int?
}

extension FontProcessos {
    public func nombreDeFills(_ pid: Int32) -> Int? { fills()[pid]?.count ?? 0 }

    /// Els processos d'un binari: el nom que en sap el sistema (`p_comm`, tallat a 16 caràcters) i la ruta exacta.
    func processos(executable: String) -> [(pid: Int32, info: InfoProces)] {
        let nom = String((executable as NSString).lastPathComponent.prefix(16))
        return pids(nom: nom).compactMap { pid in
            guard let info = proces(pid), info.executable == executable else { return nil }
            return (pid, info)
        }
    }

    /// Warp és obert: corre l'app sense cap argument, com l'obre macOS (el 04/11/2026, `ps`). Amb arguments és el seu
    /// `terminal-server` o el CLI (`--help`, subcomandes). `executable`: el binari de l'app que s'obriria
    /// (`InstallacioWarp.executable`, 0.29.2); aquí, una còpia de Warp en una altra carpeta no compta. Quina còpia corre ho
    /// mira abans `InstallacioWarp.ambLaCopiaOberta` (decisió 4, 0.31.1).
    public func warpObert(executable: String) -> Bool {
        processos(executable: executable).contains { $0.info.argv.count <= 1 }
    }

    /// Si el Warp que corre ja ha acabat d'arrencar (ronda 5): l'app de Warp (`warpObert`) té un `terminal-server` fill seu,
    /// i aquest, algun terminal (un procés fill seu, com a `terminalsDeWarp`). L'app només crea `settings.toml` llavors
    /// (`AjustRestauracio.potCrearElFitxer`), perquè Warp ja hi ha passat els ajustos de les preferències de macOS.
    ///
    /// **Per què un terminal, i no només el `terminal-server`** (codi públic de `warpdotdev/warp` a `abb3fe33`, `master` del
    /// 06/11/2026, llegit el 08/11/2026, no vist; potser no és la versió instal·lada): Warp crea el `terminal-server` molt aviat
    /// (`app/src/lib.rs`, `run_internal`, `PtySpawner::new`), just després d'obrir `settings.toml` i abans d'inicialitzar els
    /// ajustos. La migració única es fa després, a `initialize_app` (`settings::init`, `needs_settings_file_migration`), i
    /// mira si el fitxer existeix en aquell moment. Els terminals, en canvi, només els demana a `launch()`, després
    /// d'`initialize_app`, quan obre les finestres: amb un terminal, la migració ja s'ha fet. Sense comptar el temps: un
    /// rellotge no diu si Warp ha passat per `settings::init`.
    ///
    /// El `terminal-server` ha de penjar d'una app de Warp que corre: Warp el crea com a fill seu, i ell mateix s'atura quan
    /// canvia de pare (`server/event_loop.rs`); un d'orfe no diu res del Warp d'ara. Warp obert sense cap finestra no té cap
    /// terminal, i no compta: no té res per restaurar, i el fitxer es crearà quan n'obri una.
    public func warpHaAcabatDArrencar(executable: String) -> Bool {
        let tots = processos(executable: executable)
        let apps = Set(tots.filter { $0.info.argv.count <= 1 }.map(\.pid))
        guard !apps.isEmpty else { return false }
        let servidors = tots.filter { $0.info.argv.contains("terminal-server") && pare($0.pid).map(apps.contains) == true }
        guard !servidors.isEmpty else { return false }
        let arbre = fills()
        return servidors.contains { servidor in (arbre[servidor.pid] ?? []).contains { proces($0) != nil } }
    }

    /// Els terminals vius de Warp: els fills del seu `terminal-server` (el de `executable`), un per pane. No depèn de
    /// `warp.sqlite`, i és el que hi ha ara mateix. Del shell només se'n sap el pid, l'hora d'inici i la carpeta (el seu
    /// entorn surt buit): el pane i la marca surten dels seus fills, que els hereten (docs/fets-verificats.md, 05/11/2026).
    public func terminalsDeWarp(executable: String) -> [TerminalViu] {
        let servidors = processos(executable: executable).filter { $0.info.argv.contains("terminal-server") }.map(\.pid)
        guard !servidors.isEmpty else { return [] }
        let arbre = fills()
        return servidors.flatMap { arbre[$0] ?? [] }.sorted().compactMap { shell in
            guard proces(shell) != nil else { return nil }
            var terminal = TerminalViu(pid: shell, carpeta: carpeta(shell).map(Rutes.canonica), inici: inici(shell))
            for fill in (arbre[shell] ?? []).sorted() {
                guard let info = proces(fill) else { continue }
                if terminal.pane == nil { terminal.pane = info.entorn["WARP_TERMINAL_SESSION_UUID"]?.lowercased() }
                if terminal.marca == nil { terminal.marca = info.entorn[OrdreClaude.variableMarca].flatMap(UUID.init(uuidString:)) }
                if info.esClaude {
                    terminal.claude = true
                    terminal.conversa = OpcionsClaude.analitza(info.argv).repren
                }
            }
            if let codex = codexDelTerminal(shell, arbre: arbre) {
                terminal.codex = true
                terminal.pidCodex = codex.pid
                terminal.conversaCodex = OpcionsCodex.analitza(codex.info.argv).repren
            }
            return terminal
        }
    }
}

extension FontProcessos {
    /// Cerca entre els avantpassats el `stable terminal-server` de Warp, del qual pengen els shells (abans, a `LectorSessions`;
    /// des de la 1.1.3 també la fan servir els Codex, `Lector`).
    func penjaDeWarp(_ pid: Int32) -> Bool {
        var actual = pare(pid)
        var passos = 0
        while let p = actual, p > 1, passos < 16 {
            if let info = proces(p), info.argv.contains("terminal-server"), info.executable.contains("Warp") {
                return true
            }
            actual = pare(p)
            passos += 1
        }
        return false
    }

    /// Quants nivells per sota del shell es busca Codex (1.1.0): instal·lat amb npm, el shell obre `node`, i aquest, el
    /// binari `codex` (shell → `node` → `codex`); amb un nivell de marge.
    static var nivellsCodex: Int { 3 }

    /// El primer Codex interactiu (`InfoProces.esCodex`) entre els descendents del shell, fins a `nivellsCodex` nivells, del
    /// nivell més proper al més llunyà i, dins de cada nivell, pel pid. No baixa per dins d'un `claude` ni d'un `codex`: el
    /// que hi corre és seu (les ordres que executa), no de la pestanya.
    func codexDelTerminal(_ shell: Int32, arbre: [Int32: [Int32]]) -> (pid: Int32, info: InfoProces)? {
        var nivell = (arbre[shell] ?? []).sorted()
        for _ in 0..<Self.nivellsCodex {
            var seguent: [Int32] = []
            for pid in nivell {
                guard let info = proces(pid) else { continue }
                if info.esCodex { return (pid, info) }
                if info.esClaude || info.esBinariCodex { continue }
                seguent += arbre[pid] ?? []
            }
            nivell = seguent.sorted()
        }
        return nil
    }
}

/// Processos reals del Mac, llegits amb `sysctl`. Només llegeix: no envia cap senyal.
public struct ProcessosDelSistema: FontProcessos {
    public init() {}

    /// `KERN_PROC_UID`: els processos de l'usuari.
    private func llista() -> [kinfo_proc] {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: getuid())]
        for _ in 0..<3 {
            var mida = 0
            guard sysctl(&mib, 4, nil, &mida, nil, 0) == 0, mida > 0 else { return [] }
            mida += mida / 8  // marge: entre les dues crides poden començar processos
            var processos = [kinfo_proc](repeating: kinfo_proc(), count: mida / MemoryLayout<kinfo_proc>.stride)
            mida = processos.count * MemoryLayout<kinfo_proc>.stride
            guard sysctl(&mib, 4, &processos, &mida, nil, 0) == 0 else {
                if errno == ENOMEM { continue }
                return []
            }
            return Array(processos.prefix(mida / MemoryLayout<kinfo_proc>.stride))
        }
        return []
    }

    public func pids(nom: String) -> [Int32] {
        llista().compactMap { info in
            var comm = info.kp_proc.p_comm
            let text = withUnsafeBytes(of: &comm) { bytes in
                String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
            }
            return text == nom ? info.kp_proc.p_pid : nil
        }
    }

    public func fills() -> [Int32: [Int32]] {
        Dictionary(grouping: llista(), by: \.kp_eproc.e_ppid).mapValues { $0.map(\.kp_proc.p_pid) }
    }

    public func warpDelBinari(_ ruta: String) -> AppWarp? { AppWarp.delBinari(ruta) }

    /// `proc_listchildpids`: els fills de qualsevol usuari (un `sudo`, per exemple, no surt a `fills()`). `nil` si falla.
    public func nombreDeFills(_ pid: Int32) -> Int? {
        var pids = [Int32](repeating: 0, count: 1024)
        let n = pids.withUnsafeMutableBytes { proc_listchildpids(pid, $0.baseAddress, Int32($0.count)) }
        guard n >= 0 else { return nil }
        return pids.prefix(Int(n)).filter { $0 > 0 }.count
    }

    /// `PROC_PIDVNODEPATHINFO`: la carpeta de treball del procés.
    public func carpeta(_ pid: Int32) -> String? {
        var info = proc_vnodepathinfo()
        let mida = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, mida) == mida else { return nil }
        let ruta = withUnsafeBytes(of: &info.pvi_cdir.vip_path) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
        return ruta.isEmpty ? nil : ruta
    }

    public func pare(_ pid: Int32) -> Int32? { info(pid)?.kp_eproc.e_ppid }

    /// `p_starttime` (`p_un.__p_starttime`). El 11/11/2026, el d'un shell coincidia amb el `lstart` de `ps`.
    public func inici(_ pid: Int32) -> IniciProces? {
        guard let hora = info(pid)?.kp_proc.p_un.__p_starttime, hora.tv_sec > 0 else { return nil }
        return IniciProces(segons: Int64(hora.tv_sec), microsegons: hora.tv_usec)
    }

    /// `KERN_PROC_PID`: el `kinfo_proc` d'un procés, o `nil` si no existeix.
    private func info(_ pid: Int32) -> kinfo_proc? {
        var info = kinfo_proc()
        var mida = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &info, &mida, nil, 0) == 0, mida > 0 else { return nil }
        return info
    }

    /// `KERN_PROCARGS2`: argc, ruta de l'executable, argv i entorn, separats per zeros.
    public func proces(_ pid: Int32) -> InfoProces? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var mida = 0
        guard sysctl(&mib, 3, nil, &mida, nil, 0) == 0, mida > 0 else { return nil }
        var dades = [UInt8](repeating: 0, count: mida)
        guard sysctl(&mib, 3, &dades, &mida, nil, 0) == 0, mida > MemoryLayout<Int32>.size else { return nil }
        let argc = dades.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        var i = MemoryLayout<Int32>.size

        func cadena() -> String {
            let inici = i
            while i < mida, dades[i] != 0 { i += 1 }
            let text = String(decoding: dades[inici..<i], as: UTF8.self)
            i += 1
            return text
        }

        let executable = cadena()
        while i < mida, dades[i] == 0 { i += 1 }  // farciment després de la ruta
        var argv: [String] = []
        for _ in 0..<max(argc, 0) where i < mida {
            argv.append(cadena())
        }
        var entorn: [String: String] = [:]
        while i < mida {
            let variable = cadena()
            guard !variable.isEmpty else { break }
            if let igual = variable.firstIndex(of: "=") {
                entorn[String(variable[..<igual])] = String(variable[variable.index(after: igual)...])
            }
        }
        return InfoProces(executable: executable, argv: argv, entorn: entorn)
    }
}

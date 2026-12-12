import Foundation

/// Les converses guardades de Codex (OpenAI), a `~/.codex/sessions/AAAA/MM/DD/rollout-<data>-<id>.jsonl` (1.1.2;
/// docs/fets-verificats.md, «Codex»). **Només lectura**, i només la primera línia de cada fitxer (`session_meta`: l'id, la
/// carpeta, l'hora, d'on ve i la versió): mai el contingut de la conversa. No llegeix `history.jsonl` ni les bases SQLite
/// (`state_5.sqlite`, `thread_history_1.sqlite`…), que Codex escriu en calent.
///
/// Codex no escriu cap fitxer per procés, i el procés no té la conversa oberta: la d'una pestanya viva es reconeix per la
/// carpeta i l'hora (`lliga`), o per `codex resume <id>`.
public struct LectorCodex: Sendable {
    public static let carpetaPerDefecte = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: ".codex/sessions")

    /// D'on ve una conversa de la interfície interactiva d'un terminal (`codex`, `codex resume`). Les de `codex exec`,
    /// `codex app-server` i les altres apps en porten un altre: no són de cap pestanya.
    public static let origenTerminal = "codex-tui"

    /// Quants segons hi pot haver entre l'hora d'inici del procés i la de la seva conversa (`session_meta.timestamp`). El
    /// 12/12/2026 n'hi havia 1, en una sola observació: el marge és de 3, i fora d'aquí no es lliga res.
    public static let margeLligam: TimeInterval = 3

    /// Fins on es busca el final de la primera línia. `session_meta` porta les instruccions de base, de desenes de KB.
    static let maximPrimeraLinia = 2 * 1024 * 1024

    /// La carpeta de les converses (`~/.codex/sessions` a l'app i al CLI).
    public var sessions: URL

    /// Sense valor per defecte, com `LectorTranscripcions`: una prova que se l'oblidés llegiria les converses de debò, i cap
    /// guarda de línia no ho veuria. L'etiqueta no és `carpeta:` perquè no es confongui amb els lectors de Claude, que es
    /// poden crear amb `.init(carpeta:` (`GuardaTests`). L'app i el CLI hi posen `LectorCodex.carpetaPerDefecte`.
    public init(sessions: URL) {
        self.sessions = sessions
    }

    /// La primera línia d'una conversa guardada (`session_meta`).
    public struct Meta: Sendable, Equatable {
        /// `payload.id`, un UUID, en minúscules.
        public var id: String
        /// `payload.cwd`, canònica.
        public var carpeta: String
        /// `payload.timestamp`: quan va començar la conversa.
        public var iniciada: Date
        /// `payload.originator`: `codex-tui` per a les del terminal.
        public var origen: String?
        /// `payload.cli_version`: la versió de Codex CLI que l'ha escrita (només per al diagnòstic).
        public var versio: String?
        public var fitxer: URL

        public var esDelTerminal: Bool { origen == LectorCodex.origenTerminal }
    }

    /// Un procés `codex` viu d'una pestanya, el que en cal per trobar-ne la conversa.
    public struct Proces: Sendable, Equatable {
        public var pid: Int32
        /// La carpeta de treball del procés, canònica; `nil` si no es pot saber (llavors no es lliga per l'hora).
        public var carpeta: String?
        /// L'hora d'inici del procés.
        public var inici: Date
        /// La conversa de `codex resume <id>` (`OpcionsCodex.repren`), si n'hi ha.
        public var repren: String?
    }

    /// La conversa d'un procés.
    public struct Lligam: Sendable, Equatable {
        public var pid: Int32
        /// La de `resume <id>` o, si no, l'única de la seva carpeta que va començar a `margeLligam` de l'hora del procés.
        /// `nil` si no n'hi ha cap, si n'hi ha més d'una o si és també d'un altre procés: no se sap quina és.
        public var sessionId: String?
        /// Totes les converses del terminal de la seva carpeta començades des que va arrencar el procés (menys el marge), de
        /// la més antiga a la més nova: qualsevol pot ser la que té oberta ara (un `/new` en comença una altra), i cap no es
        /// pot reprendre en una altra pestanya (R9).
        public var conversesDesDInici: [String]
    }

    // MARK: - Una conversa

    /// La primera línia d'un fitxer, si és `session_meta` amb un id que és un UUID, la carpeta i l'hora. `nil` si no ho és,
    /// si està trencada o si no s'acaba en els primers `maximPrimeraLinia`.
    public static func meta(_ fitxer: URL) -> Meta? {
        guard let linia = primeraLinia(fitxer),
              let objecte = (try? JSONSerialization.jsonObject(with: linia)) as? [String: Any],
              objecte["type"] as? String == "session_meta",
              let payload = objecte["payload"] as? [String: Any],
              let id = payload["id"] as? String, UUID(uuidString: id) != nil,
              let cwd = payload["cwd"] as? String, cwd.hasPrefix("/"),
              let text = (payload["timestamp"] as? String) ?? (objecte["timestamp"] as? String),
              let iniciada = data(text)
        else { return nil }
        return Meta(id: id.lowercased(), carpeta: Rutes.canonica(cwd), iniciada: iniciada,
                    origen: (payload["originator"] as? String) ?? (objecte["originator"] as? String),
                    versio: (payload["cli_version"] as? String) ?? (objecte["cli_version"] as? String), fitxer: fitxer)
    }

    /// Una hora ISO 8601, amb fraccions de segon o sense.
    static func data(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: Date.ISO8601FormatStyle()))
    }

    /// La primera línia, sense el salt de línia. Si el fitxer no en té cap, tot el que hi ha.
    private static func primeraLinia(_ fitxer: URL) -> Data? {
        guard let lector = try? FileHandle(forReadingFrom: fitxer) else { return nil }
        defer { try? lector.close() }
        var llegit = Data()
        while llegit.count < maximPrimeraLinia, let tros = try? lector.read(upToCount: 64 * 1024), !tros.isEmpty {
            if let salt = tros.firstIndex(of: 0x0A) {
                return llegit + tros[tros.startIndex..<salt]
            }
            llegit.append(tros)
        }
        return llegit.count < maximPrimeraLinia && !llegit.isEmpty ? llegit : nil
    }

    // MARK: - Els fitxers

    /// Un fitxer de conversa i quan es va modificar.
    struct Fitxer {
        var url: URL
        var modificat: Date
    }

    /// Les carpetes dels dies (`AAAA/MM/DD`), de la més nova a la més antiga. Només carpetes de debò, no enllaços.
    func dies() -> [String] {
        func subcarpetes(_ ruta: String, xifres: Int) -> [String] {
            let cami = sessions.appending(path: ruta, directoryHint: .isDirectory)
            guard let noms = try? FileManager.default.contentsOfDirectory(atPath: cami.path) else { return [] }
            return noms.filter { nom in
                guard nom.count == xifres, nom.allSatisfy(\.isASCII), nom.allSatisfy(\.isNumber) else { return false }
                var info = stat()
                return lstat(cami.appending(path: nom).path, &info) == 0 && (info.st_mode & S_IFMT) == S_IFDIR
            }.map { ruta.isEmpty ? $0 : ruta + "/" + $0 }
        }
        return subcarpetes("", xifres: 4)
            .flatMap { subcarpetes($0, xifres: 2) }
            .flatMap { subcarpetes($0, xifres: 2) }
            .sorted(by: >)
    }

    /// Els fitxers de conversa (`rollout-*.jsonl`, fitxers de debò) d'aquests dies.
    func fitxers(dies: [String]) -> [Fitxer] {
        dies.flatMap { dia -> [Fitxer] in
            let cami = sessions.appending(path: dia, directoryHint: .isDirectory)
            guard let noms = try? FileManager.default.contentsOfDirectory(atPath: cami.path) else { return [] }
            return noms.compactMap { nom in
                guard nom.hasPrefix("rollout-"), nom.hasSuffix(".jsonl") else { return nil }
                let url = cami.appending(path: nom)
                var info = stat()
                guard lstat(url.path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { return nil }
                let modificat = Date(timeIntervalSince1970: TimeInterval(info.st_mtimespec.tv_sec)
                    + TimeInterval(info.st_mtimespec.tv_nsec) / 1_000_000_000)
                return Fitxer(url: url, modificat: modificat)
            }
        }
    }

    /// Els dies (`AAAA/MM/DD`) d'una hora, en UTC i en l'hora local, i el d'abans i el de després: Codex posa la conversa a la
    /// carpeta del dia en què comença, i no se sap amb quin fus.
    static func diesAlVoltant(_ data: Date) -> Set<String> {
        var dies: Set<String> = []
        for fus in [TimeZone(identifier: "UTC")!, TimeZone.current] {
            var calendari = Calendar(identifier: .gregorian)
            calendari.timeZone = fus
            for desplacament in -1...1 {
                guard let dia = calendari.date(byAdding: .day, value: desplacament, to: data) else { continue }
                let c = calendari.dateComponents([.year, .month, .day], from: dia)
                guard let any = c.year, let mes = c.month, let d = c.day else { continue }
                dies.insert(String(format: "%04d/%02d/%02d", any, mes, d))
            }
        }
        return dies
    }

    // MARK: - Consultes

    /// On és la conversa `sessio` (un UUID): el fitxer `rollout-*-<id>.jsonl` de qualsevol dia, el més recent si n'hi ha més
    /// d'un. `nil` si no hi és, o si l'id no és un UUID.
    public func on(sessio: String) -> URL? {
        guard UUID(uuidString: sessio) != nil else { return nil }
        let final = "-" + sessio.lowercased() + ".jsonl"
        return fitxers(dies: dies())
            .filter { $0.url.lastPathComponent.lowercased().hasSuffix(final) }
            .max { $0.modificat < $1.modificat }?.url
    }

    /// Les converses del terminal (`codex-tui`) de la carpeta (canònica), de la més recent a la més antiga, `maxim` com a molt.
    /// Compta la data de modificació del fitxer, que Codex escriu a cada missatge. Una conversa en diversos fitxers hi surt un
    /// sol cop, amb el més recent.
    public func recents(carpeta: String, maxim: Int = 8) -> [LectorTranscripcions.Recent] {
        var trobades: [LectorTranscripcions.Recent] = []
        var vistes: Set<String> = []
        for fitxer in fitxers(dies: dies()).sorted(by: { $0.modificat > $1.modificat }) {
            // De més recent a més antic: amb `maxim`, les que queden ja no poden entrar.
            if trobades.count >= maxim { break }
            guard let meta = Self.meta(fitxer.url), meta.esDelTerminal, meta.carpeta == carpeta,
                  vistes.insert(meta.id).inserted else { continue }
            trobades.append(LectorTranscripcions.Recent(id: meta.id, darrerMissatge: fitxer.modificat))
        }
        return trobades
    }

    /// La conversa de cada procés (en el mateix ordre). Amb `resume <id>` (un UUID), aquella; amb `resume <nom>`, cap. Si no, la
    /// conversa del terminal de la seva carpeta que va començar a `margeLligam` de l'hora d'inici del procés, si és l'única i no
    /// és de cap altre procés (ni per l'hora ni per `resume`). Amb qualsevol dubte, cap: l'app no la reprendrà ni la donarà per
    /// seva.
    public func lliga(_ processos: [Proces]) -> [Lligam] {
        guard !processos.isEmpty else { return [] }
        // Des del dia abans del procés més antic (en qualsevol fus) fins avui.
        let minim = processos.flatMap { Self.diesAlVoltant($0.inici) }.min() ?? ""
        let converses = fitxers(dies: dies().filter { $0 >= minim })
            .compactMap { Self.meta($0.url) }
            .filter(\.esDelTerminal)
        let represes = Set(processos.compactMap { $0.repren.flatMap(Self.uuid) })

        func perHora(_ proces: Proces) -> Set<String> {
            guard let carpeta = proces.carpeta, proces.repren == nil else { return [] }
            return Set(converses.filter {
                $0.carpeta == carpeta && abs($0.iniciada.timeIntervalSince(proces.inici)) <= Self.margeLligam
            }.map(\.id))
        }
        let candidates = processos.map(perHora)
        // Les que són candidates de més d'un procés no són de cap.
        var vegades: [String: Int] = [:]
        for ids in candidates { for id in ids { vegades[id, default: 0] += 1 } }

        return zip(processos, candidates).map { proces, ids in
            let sessio: String?
            if let repren = proces.repren.flatMap(Self.uuid) {
                sessio = repren
            } else {
                let netes = ids.filter { vegades[$0] == 1 && !represes.contains($0) }
                sessio = ids.count == 1 && netes.count == 1 ? netes.first : nil
            }
            let desDInici = proces.carpeta.map { carpeta in
                converses.filter {
                    $0.carpeta == carpeta && $0.iniciada >= proces.inici.addingTimeInterval(-Self.margeLligam)
                }
                .sorted { ($0.iniciada, $0.id) < ($1.iniciada, $1.id) }
                .map(\.id)
            } ?? []
            var uniques: [String] = []
            for id in desDInici where !uniques.contains(id) { uniques.append(id) }
            return Lligam(pid: proces.pid, sessionId: sessio, conversesDesDInici: uniques)
        }
    }

    /// L'id en minúscules, si és un UUID. `codex resume` també accepta el nom d'una conversa: amb un nom, no se sap quina és.
    static func uuid(_ text: String) -> String? {
        UUID(uuidString: text) != nil ? text.lowercased() : nil
    }
}

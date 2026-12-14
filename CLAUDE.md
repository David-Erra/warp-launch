# CLAUDE.md — Warp Launch

App de macOS de **David Erra** per **llegir, editar i tornar a obrir les finestres i pestanyes
de Warp, cadascuna amb la seva sessió de Claude Code**. Ha de poder fer-ho sola en iniciar sessió al Mac.
És una app nativa de barra de menú (SwiftUI). Comanda: `warp-launch`. Identificador: `cat.davide.warp-launch`.

**Idioma:** català (codi, comentaris, missatges, commits i documentació). **To:** directe, concís, amb xifres i fets.

## El problema

Qui fa servir Warp amb moltes sessions de Claude Code les ha de tornar a obrir a mà després de cada reinici: totes les
finestres i, a cada pestanya, la seva sessió de Claude. La configuració que desa Warp no ho resol: les sessions s'han
d'iniciar a mà i s'ha de recordar tota la configuració.

Aquí, **una finestra de Warp és un grup de sessions**; no ho confonguis amb els *tab groups* de Warp.
Cada pestanya sol ser un repo, amb el seu agent de Claude Code. En un Mac de prova (03/11/2026) hi havia desenes de
pestanyes de terminal, però menys d'una quarta part amb una sessió de Claude viva, d'uns 500 MB cadascuna.
Els requisits són a `docs/especificacio.md`.

## Estat (14/12/2026, 1.1.12 al codi; publicades, la 1.1.9 i, el 09/12/2026, la 1.0.8; la 1.0.0, publicada el 14/11/2026, signada amb Developer ID i notaritzada)

- **Fins a la 1.0.0 (decisió de l'autor, 11/11/2026; el detall, al seu pla privat, fora del repo):** 0.34, el nucli fiable (les pestanyes només de terminal
  es reconeixen i no es dupliquen; reinici, L2 i L5 amb l'OK; en publicar-la, la primera actualització automàtica real); 0.35, multidioma en 10 llengües (ca, en, es, fr, de, it, pt-BR, ja,
  zh-Hans i ko; el del sistema per defecte i selector: la 1.0.0 ha d'acceptar multidioma; al codi de la 0.35.0, de F1 a F6; falta F7, la revisió visual de l'autor); 0.36, la candidata (primer ús guiat, botó del permís i versions provades; al codi l'11/11/2026, sense veure); 0.37, Developer ID i notarització, quan l'autor tingui el certificat; beta amb pre-releases
  de GitHub i 1.0.0. Fora de la 1.0.0: D20, D9, les pestanyes fetes a mà a Warp i els extres de l'editor. D16 queda desmentida i acceptada.
  **Acord amb una altra sessió de feina de l'autor (11/11/2026):** cap prova real d'aquest repo obre finestres amb els seus repos de feina; si cal obrir pestanyes reals, s'avisa abans.
- **Repo:** `David-Erra/warp-launch` a GitHub, públic, amb llicència MIT (`LICENSE`). Comença amb un sol commit inicial,
  sense l'historial anterior ni les versions d'abans de la 0.28.0. El `README.md` explica com instal·lar-la.
  - **Homebrew:** el tap és `David-Erra/homebrew-tap`, públic (`Casks/warp-launch.rb`): `brew install --cask
    david-erra/tap/warp-launch`. `publica.sh --aplica` en posa al dia la recepta: provat de debò amb la 0.31.5
    (09/11/2026, commit `cd8c304` del tap) i, amb la clau i l'appcast, amb la 0.33.0 (11/11/2026, l'autor, commit `7600cdf` del tap).
    `docs/disseny.md`, secció 10, «Homebrew»; `docs/fets-verificats.md`, «Homebrew».
  - **Compte de GitHub:** les ordres de `gh` que escriuen (`publica.sh`, `gh release`) necessiten `GH_TOKEN` d'un compte
    que pugui escriure al repo i al tap, passat només a aquella ordre (`GH_TOKEN="$(gh auth token -u <compte>)"`). No canviïs el compte
    actiu de `gh` (`gh auth switch`): el poden fer servir altres sessions.
- **Fase 1 (lectura) feta, versió 0.2.0.** `warp-launch llegeix [--json]` mostra les finestres, les pestanyes, la
  carpeta i la sessió de Claude de cada pestanya.
- **Fase 2 (editor) feta (06/11/2026; en David dona per bona la icona):** format v1 de la configuració, magatzem (desar i còpies), esquelet de
  l'app (pas 4, prova 1 feta el 04/11/2026), ordre de Claude (pas 5), importació i avisos (pas 6, al CLI:
  `warp-launch importa`), model de l'editor (pas 7) i barra lateral, llista i full d'importació (pas 8: l'app ja
  pot crear la configuració des de Warp; prova 2 feta el 04/11/2026), inspector (pas 9, prova 3) i copiar i enganxar
  pestanyes (pas 9b, proves 4 i 5), arrossegar i «Mou a ▸» (pas 10, prova 6), obrir la finestra arrossegant per
  deixar-hi les pestanyes en una posició (pas 10b, prova 7) i reordenar les finestres a la barra lateral (arrossegant-les,
  o «Mou amunt» i «Mou avall»; prova 7c feta el 04/11/2026), i menús, dreceres, menú de la icona i la plantilla a la
  Configuració, amb el seu Desfés (pas 11, provat a l'app el 04/11/2026). Del pas 12, el paquet és fet (0.26.0: `Info.plist` i `scripts/instal·la.sh`); la icona, dibuixada amb codi (`scripts/icona-dibuixa.swift`, decisió d'en David del 06/11/2026), a la 0.26.1.
  Prova 8 feta el 06/11/2026 amb la 0.26.0. Passos a `docs/disseny.md`, secció 4.
- **Fase 3.1 (obrir una finestra a Warp, R12): passos fets, de la 0.15.0 a la 0.24.0** (triada per en David abans del pas 12).
  Per donar-la per feta falten proves reals (L2 i L5; la del CLI `--obre`, feta l'11/11/2026) i l'OK d'en David. Pla, passos i proves L1 a L5 a
  `docs/disseny.md`, secció 7. Fet: l'ordre sense `--continue` (D15),
  el generador del fitxer temporal (D5, D16), la lectura per obrir (marca, sessions
  en segon pla, Warp obert, transcripcions i confiança), `estat.json` (el pane i la conversa de cada pestanya, al
  costat de la configuració; l'app el posa al dia cada 60 s, D18), i el pla d'obertura amb `warp-launch obre
  <finestra>` en mode de prova (D17: mostra què s'obriria, el fitxer i l'URL; no escriu ni obre res). **Des de la
  0.20.0, l'app pot obrir una finestra a Warp** («Obre a Warp…», el full de confirmació i `ObreWarp`). Abans, dues
  revisions (correccions a la 0.20.1 i la 0.20.2). **L1 feta el 05/11/2026** (4 obertures, 3 amb Claude): Warp accepta
  el fitxer i l'app confirma en 0,6 s, però D16 queda desmentit (la línia surt a l'historial). En arrencar, l'app
  esborra els seus fitxers temporals que hagin quedat a la carpeta de launch configurations de Warp (només els
  propis, amb la marca). **0.21.0: «Lliga amb Warp…»** lliga una configuració sense `estat.json` (com `prova2`) amb
  les pestanyes ja obertes, per a L3 amb `/tmp/warp-launch-provaL3`. **El 05/11/2026, en una prova real, l'app torna a obrir
  totes les finestres i pestanyes** (totes confirmades, però cap conversa represa, i diversos Claude aturats perquè l'app
  no avisava bé de la confiança; corregit a la 0.21.1). «Obrir-ho tot» és la fase 3.2 (0.25.0) i obrir-se en iniciar sessió, la 3.3 (0.27.0).
- **0.22.1: cada pestanya reprèn sempre la conversa més recent de la seva carpeta** (D7, revisada per en David el 05/11/2026),
  si no és viva ni d'una altra pestanya. **0.22.2:** només compten les escrites al terminal on Claude ha respost, i la més recent
  és la de l'últim missatge al terminal, no la data del fitxer.
- **0.22.3: les feines noves `claude --bg` dels agents van en bypass** (en David, 05/11/2026), si la pestanya hi va: la línia porta `CLAUDE_ENV_FILE`
  (`EntornClaude`, `entorn-claude.sh` a la carpeta de la configuració). Les que ja existeixen es desperten sense el paràmetre, per no fer còpies.
  Sense efecte a les pestanyes ja obertes. Prova real feta el 05/11/2026 amb una feina: va en bypass.
- **D6 (05/11/2026): la restauració de sessió de Warp va desactivada** («aquesta app substitueix la funcionalitat»).
  Així, Warp no desa les finestres a `warp.sqlite`. **Des de la 0.22.0, l'app sap què hi ha obert pels processos** (els fills
  de `stable terminal-server`, `docs/disseny.md`, «Sense la base de Warp») i no llegeix la base si la restauració és
  desactivada; no en veu les finestres ni els títols. Per importar i lligar, des de la 0.23.0 en fa una foto (D19). Si Warp és tancat, «Obre» l'obre.
- **0.23.0 (D19): l'app gestiona `restore_session`.** Sempre desactivat, també en sortir. **Des de la 0.27.3, només quan l'usuari ho demana** (abans, cada 5 min):
  amb Warp obert, l'activa fins que Warp desa perquè la base tingui una foto de les finestres: fins que la foto quadra amb els terminals vius (als 5 s si ja
  quadrava sense canvis) i, com a molt, 30 voltes d'1 s (32 o 33 s). **Warp només desa quan hi passa alguna cosa** (passar-hi des d'una altra app, canviar-hi
  de finestra), no quan canvia l'ajust: si ningú no el toca, s'esgoten les 30 voltes (`docs/fets-verificats.md`, 07/12/2026; 1.0.8). En un reinici de prova,
  Warp va restaurar la foto sol (les pestanyes, sense Claude). «Actualitza l'estat de Warp», importar i lligar: amb Warp obert, refresquen i llegeixen; amb Warp tancat, l'última foto. Obrir
  finestres continua pels processos. Prova real feta el 05/11/2026: dos refrescs de 5 i 6 s, i la foto quadra amb tots els terminals oberts.
- **0.24.0 (D17): `warp-launch obre <finestra> --obre`** obre la finestra pel mateix camí que el botó de l'app (`ExecucioObertura`, compartit).
  No fa res si l'app és oberta (tots dos escriurien `estat.json`), i si Warp és tancat, primer l'obre (en David, 05/11/2026). **Provat de debò l'11/11/2026**
  amb la 0.34.0 (`docs/fets-verificats.md`): sempre **amb l'OK d'en David per a cada prova** (regla 1).
- **Fase 3.2, 0.25.0 (D4): «Obre-ho tot a Warp…»** (menú Fitxer i menú de la icona): un full amb una casella per finestra, totes
  marcades, i les obre totes de cop; si una falla, les altres continuen. **Provat el 06/11/2026 amb la 0.26.0**, amb la represa d'una conversa (prova 1), una finestra oberta en part (3) i la prova 8 (4): totes bé. `docs/disseny.md`, secció 8.
- **Fase 3.3, 0.27.0 (D3): obrir-se en iniciar sessió.** Un interruptor a la Configuració afegeix l'app als ítems d'inici de macOS
  (`SMAppService.mainApp`, només a `ServeiArrencada`; regla 3: només quan en David l'activa, i només amb l'app a `/Applications`). En
  iniciar sessió, mostra de seguida el full de «Obre-ho tot» (0.27.2: sense esperar Warp): no obre res sense el clic. **En un reinici de prova
  amb la 0.27.2,** l'app s'obre sola i prepara el full en 2 s, però Warp també s'obre sol i restaura les pestanyes sense Claude
  (`docs/fets-verificats.md`). D'aquí la 0.27.3: la foto només quan l'usuari la demana, i el full avisa de les pestanyes que no
  reconeix. Falta un reinici amb la 0.27.3. Warp es va obrir sol amb l'opció que l'obre en iniciar sessió («Start Warp at login»)
  desactivada, segons en David (07/11/2026): no se sap qui l'obre. `docs/disseny.md`, secció 9.
- **0.28.0 (D11, revisada per en David el 07/11/2026): la plantilla segura.** Una configuració nova (sense fitxer) s'importa amb
  `claude` sense saltar els permisos ni ultracode (`.perOmissio`, continuant la conversa). «Salta els permisos», l'esforç i
  «Ultracode» es trien a la Configuració › «Pestanyes noves» o per pestanya a l'inspector. La configuració que ja existeix
  conserva la seva plantilla.
- **Per a altres usuaris, de la 0.29.0 a la 0.31.4** (decisions d'en David del 07 i el 08/11/2026 a `docs/especificacio.md`;
  passos, proves i el que queda per decidir a `docs/disseny.md`, secció 10). **La versió de GitHub és la 0.31.5** (09/11/2026, la va publicar en David); la 0.31.4, en David
  l'ha provada a l'app i en un usuari de macOS nou (09/11/2026, ho ha dit ell).
  - **0.29.0 (D-P4): consentiment previ** perquè l'app gestioni `restore_session` (D19). `preferencies.json` (versió 1, al costat
    de la configuració) el desa amb el valor original de l'ajust. Sense consentiment, l'app no toca ni llegeix Warp i no proposa
    obrir res; la pantalla («Accepta» o «Surt de l’app Warp Launch») surt a l'editor i a la Configuració. Una carpeta amb
    `configuracio.json` o `estat.json` compta com a acceptada (a qui ja feia servir l'app no li pregunta; decisió 1, es queda així). Només `ConsentimentRestauracio` crea el refresc (`GuardaTests`).
  - **0.29.1 (D-P5a):** en una configuració nova, les pestanyes on no corria Claude queden només terminal (amb la lectura d'un
    Mac de prova del 04/11/2026, una cinquena part amb Claude i la resta només terminal, en lloc de tres quartes parts amb Claude). Des de la 0.31.5, també en tornar a importar.
  - **0.29.2 i 0.29.3 (D-P12): Warp Stable a qualsevol carpeta.** On és ho diu macOS, només a `WarpLaunchObridor/TrobaWarp.swift`
    (l'única `urlForApplication`); si no, `/Applications`. Una còpia a la Paperera no compta. El binari surt del paquet
    (`CFBundleExecutable`). Amb només Warp Preview, o Preview obert i Stable no, l'app no obre res i ho diu.
  - **0.30.0 i 0.30.1: diagnòstic de només lectura.** `warp-launch diagnostica` i Configuració › General › «Diagnòstic» ›
    «Copia el diagnòstic»: 8 comprovacions dels formats de Warp i de Claude Code que l'app llegeix, en anglès i, si es vol,
    anonimitzat. No bloqueja res. `VersionsProvades` (Warp 0.2026.10.21, Claude Code 2.1.317 a 2.1.318) es posa al dia a mà.
  - **0.30.2: la Configuració en dues pestanyes,** «General» i «Pestanyes noves». Cadascuna fa l'alçada del contingut, com a
    molt 640 pt, i el que no hi cap es desplaça; en canviar de pestanya, la finestra creix o s'encongeix per baix. Mida fixa per
    pestanya, com a macOS (decisió 11).
  - **0.30.3 (decisions 2, 8, 9 i 12):** a la pantalla del permís, Retorn accepta i Escapada no fa res; tancar-hi la
    Configuració fa sortir de l'app, com tancar l'editor; «Comença en blanc» i després «Torna a importar-ho tot» és com una
    configuració nova (les pestanyes sense Claude, només terminal, també al CLI); a «Pestanyes
    noves», la primera secció no repeteix el títol. I tres textos: importar i el diagnòstic amb `--config`, i la versió de Claude
    Code un sol cop al diagnòstic.
  - **0.31.0 (decisió 3): deixar de fer servir l'app.** Configuració › General › «Restaura Warp i surt…» treu l'app dels ítems
    d'inici, torna `restore_session` com era (activat, el de sèrie, si el permís és `migrat`), retira el permís (`retirat` a
    `preferencies.json`, que ja no compta com a migrat) i surt; després, l'app no torna a tocar l'ajust. És la línia i el camí
    de la segona excepció de la regla 7 (`RefrescWarp`), però només amb el clic: mai sense l'OK d'en David, perquè deixa la
    restauració activada. README, «Desinstal·lar».
  - **0.31.1 (decisió 4): compta el Warp que corre,** també si és una altra còpia de Warp Stable (pels processos,
    `Lector.installacio()`). Sense cap Warp, ho diu i no proposa obrir res.
  - **0.31.2 (decisió A, ronda 4): sense la línia `restore_session`, l'app l'afegeix** a `settings.toml` (regla 7, segona
    excepció): just després de `[general]`; sense la taula, la taula; sense el fitxer, el crea només amb la línia, d'un sol cop i
    només si Warp no l'ha creat mentrestant. Sense `~/.warp`, no la crea, i el menú diu que Warp no s'ha obert mai. Tot el que és
    ambigu (dues `[general]`, `general` com a clau, CRLF, una marca d'ordre de bytes, textos de diverses línies, un enllaç…) es
    refusa sense tocar res. Sense la línia, el valor és el de sèrie (`true`): és el que desa `preferencies.json`, i «Restaura
    Warp i surt…» hi deixa `restore_session = true`. Ho diuen el diagnòstic, la pantalla del permís i l'script (`estat`:
    «activat (de sèrie, sense la línia)»). També: «Lliga amb Warp…» amb `--config` diu per què no hi ha finestres
    (`MotiuSenseFinestres`), i sense cap Warp ni la seva base l'app diu que no hi ha Warp també amb `--config`
    (`Lector.llegeixDeLApp`).
  - **0.31.3 (ronda 5).** Warp buida `settings.toml` i l'escriu sencer a cada canvi, i en arrencar, si el fitxer no hi és, hi passa
    una vegada els ajustos de les preferències de macOS (`docs/fets-verificats.md`, codi públic de Warp, llegit i no vist).
    - **Escriptura prudent:** si `settings.toml` ha canviat fa menys de 2 s, l'app no l'analitza ni hi escriu (`.mesTard`, no és
      cap error) i ho torna a provar: cada minut, o cada segon fins a 3 cops al final d'un refresc, abans d'engegar Warp i en sortir
      (`terminateLater`). Abans del `rename`, el `stat` i el contingut han de ser els de la lectura. El que acaba d'escriure l'app
      no compta com a recent.
    - **El fitxer nou, només amb Warp obert** (decisió d'en David): sense `settings.toml`, l'app el crea només quan el Warp que corre
      ja té algun terminal (els terminals arriben després de la migració; el `terminal-server` sol, no), i si no, espera
      (`.quanSObriWarp`). Mentrestant, la restauració de Warp és la de sèrie: el menú ho diu amb una nota, el diagnòstic diu com és
      Warp ara, i els fulls d'obrir, amb Warp tancat, que Warp pot restaurar les finestres d'abans. Afegir la línia o la taula a un
      fitxer que ja hi és, com a la 0.31.2.
    - **Warp Stable sense la seva base** (no s'ha obert mai en aquest usuari): importar, lligar i el CLI diuen «Warp encara no ha
      desat cap finestra en aquest usuari: obre'l un cop i torna-ho a provar.» en lloc de «no trobo la base de Warp», i el menú,
      els terminals. Amb Warp Preview obert, que cal obrir Warp Stable.
    - **Guardes:** els lectors de Claude ja no tenen ruta per defecte (una prova que se l'oblidi no compila); la carpeta de Warp, el
      diagnòstic i l'ajust no poden canviar permisos ni atributs, ni obrir, crear o escriure per altres camins (només el `fchmod`
      del fitxer que `FitxersLaunchWarp` acaba de crear); l'ajust té un sol `rename(`; i, a les proves, `Lector.init(` també ha de
      portar les dues rutes de prova.
  - **0.31.4 (ronda 6, set decisions d'en David del 08/11/2026).**
    - **Rellotge:** a `settings.toml`, «recent» vol dir de 2 s enrere a 2 s endavant; una data més enllà ja no bloqueja l'app.
    - **Si `settings.toml` no para de canviar** i fa més de 5 minuts seguits que l'ajust no es pot desactivar ni se'n pot saber
      el valor (comptats amb el Mac despert), el menú de la icona ho diu, amb el triangle (`RefrescWarp.avisNoParaDeCanviar`). Pot
      sortir amb l'ajust ja desactivat: mentre el fitxer canvia, l'app no ho sap.
    - **Sense `~/.warp`,** el menú ho diu com a nota, sense el triangle (`Pendent.warpMaiObert`, `notaWarpMaiObert`).
    - **Warp obert i sense la base:** «si Warp s'acaba d'obrir, torna-ho a provar d'aquí a uns segons» (`LecturaWarp.senseBase`).
    - **Ja era així, ara amb proves:** amb Warp tancat i sense `settings.toml`, els fulls d'obrir avisen que Warp restaurarà les
      finestres d'abans (`Obertura.textWarpTancat`); amb una carpeta de prova i sense la base, «Obre a Warp…» obre pels processos.
    - **Guardes:** `Lector`, `LectorWarp` i `LectorAjustosWarp` ja no tenen cap valor per defecte (l'app i el CLI hi posen les
      rutes de debò, `lectorsDeWarpDeDebo`; una prova que se n'oblidi una no compila), i a tot `Sources/` només dues crides
      canvien permisos o atributs de fitxers: el `fchmod` del fitxer acabat de crear a `EscripturaAtomica` i a `FitxersLaunchWarp`.
  - **0.31.5 (cinc decisions d'en David del 09/11/2026; publicada el mateix dia; proves 2, 3 i 5 de `docs/disseny.md`, secció 10, fetes a l'app amb Warp de debò el mateix dia).**
    - **La carpeta:** si Warp i Claude no coincideixen i Claude és viu, mana la de Claude, excepte si és `~` o no existeix. Avís a
      «Per revisar» (`Validacio.avisCarpetaDeClaude`): la carpeta de Warp només és a la memòria (`estat.json` no canvia de format),
      i després d'un reinici l'avís només surt si l'última carpeta de Claude no és la de la pestanya. «Lliga amb Warp…» compara
      totes dues.
    - **Warp a `~` i Claude viu en una carpeta que no existeix:** la pestanya es queda a `~` amb Claude desactivat i les opcions
      de la seva ordre, com les altres de `~`, amb una nota (`.claudeSenseCarpeta`). Només amb proves de dades fictícies.
    - **Tornar a importar:** les pestanyes sense Claude viu queden sempre «Només terminal» (revisa D11), també al CLI.
    - **`~/.warp/launch_configurations`:** «Obre» la crea si no hi és (regla 7, tercera excepció).
    - **Avís** als fulls d'obrir i al README: tancar Warp pot deixar a mitges les feines en segon pla de Claude.
  - **Guardes (08/11/2026, sense versió):** cap expressió de `GuardaTests` no fa servir `\b`, que no veia els noms amb mòdul
    (`Foundation.Process()`, `NSApp.terminate`); `Process` i `kill` compten com a paraula sencera, i `exec…` i `NSUser…Task` són
    prohibides; les proves no poden fer servir la carpeta d'inici de debò per cap camí; i `Lector(carpetaSessions:)` és
    obligatori. Després de la 0.31.2: la carpeta de Warp i el diagnòstic tampoc no poden esborrar, moure, crear ni enllaçar
    fitxers per cap altra crida (també `remove` de C); `copyfile`, `linkItem`, `createSymbolicLink` i `renamex_np` només a
    `AjustRestauracio.swift`, que no pot obrir `settings.toml` per escriure-hi directament; i els lectors de Claude de debò, només
    a l'app i al CLI (`lectorsDeClaudeDeDebo`).
- **0.32.6 (en David, 09/11/2026): la mateixa funció es diu igual als dos menús.** «Actualitza l'estat de Warp» (abans, «Torna a llegir Warp», només
  al menú de la icona) és també al menú Arxiu, i al peu del full d'importació: una sola vista (`ItemActualitzaWarp`), desactivada
  sense el permís, mentre ja es llegeix i, des de la 0.32.7, mentre s'obre res a Warp o s'aplica una actualització (`OrdreActualitzaWarp`). «Obre la finestra a Warp…» és «Obre a Warp…». El menú de la icona
  i la pantalla del permís diuen «Sobre l’app Warp Launch» i «Surt de l’app Warp Launch», com el menú que posa macOS. Guarda:
  `laMateixaOrdreEsDiuIgualAlsDosMenus`. Només proves i codi llegit: no s'ha vist a l'app.
  - **0.32.8: importar i lligar, amb la mateixa condició** (`Obertura.impedeixRefresc`), perquè també activen la restauració de Warp (D19). `Editor.potImportar` i
    `demanaImportar` (el menú Arxiu i l'estat buit), `FullImportacio.potLlegir` (els dos botons del full; si en obrir-se no pot llegir, ho diu) i `Lligam.potLligar`
    (l'actualització que s'aplica). Importar tampoc amb el full d'obrir o de lligar a la vista, i amb el full d'importar obert no es comença cap obertura (el menú de
    la icona ho deixava), ni el full d'iniciar sessió el trepitja. Guarda: `lesLecturesAmbFinestresPassenPerLaSevaCondicio`. Només proves i codi llegit: no s'ha vist a l'app.
- **0.34.0 (11/11/2026): les pestanyes només de terminal es reconeixen pel seu shell** (aprovat per en David l'11/11/2026). En confirmar un
  llançament, `ConfirmacioObertura.shells` desa a `estat.json` el pid i l'hora d'inici del shell de cada pestanya de terminal (`VincleEstat.shell`,
  opcional; la versió del fitxer continua a 1, i la 0.33.0 el llegeix: `EstatAppTests`), només si no hi ha cap dubte. Mentre el shell sigui viu
  (mateix pid i mateixa hora), el pla la dona per oberta (`OnOberta.shellViu`) i no la torna a obrir. Amb la restauració activada mana la base.
  «Lliga» no en desa cap. **Prova real feta l'11/11/2026** amb el CLI: la segona vegada no obre res, i després de tancar la finestra les tornaria a obrir (`docs/fets-verificats.md`).
- **0.35.0 (12/11/2026): l'app en 10 llengües** (triades per l'autor; `docs/disseny.md`, secció 12, de F1 a F6). Els textos, a
  `Sources/WarpLaunchCore/Textos/<llengua>.lproj` (667 textos i 58 plurals a la 0.35.0; 701 i 66 a la 1.0.8; la clau és el català) amb `t(_:)`; els noms de macOS, de les taules de macOS 27.
  `AmpladesTests` mesura amb `NSFont` que els textos de les amplades fixes hi caben en les 10 (l'inspector, de 320 pt com a mínim, i la finestra, de
  680); les comes i els parèntesis, de la llengua (`Idioma.llista`, `Idioma.frases`); i una pseudollengua troba el que no passa per `t(_:)`.
  Només proves i codi llegit: no s'ha vist a l'app (F7).
- **0.36.0 (12/11/2026, `docs/disseny.md`, secció 14):** el primer ús guiat (l'estat buit de l'editor, en tres passos, i un enllaç a Configuració › General);
  «Obre la configuració del sistema» obre Arxius i carpetes quan macOS no deixa llegir Warp (decisió 8: només `ServeiPermis`, amb una adreça d'una llista fixa,
  llegida a `tccd` de macOS 27.2); i les versions provades, Warp 0.2026.11.04 i Claude Code fins a la 2.1.322. Només proves i codi llegit: no s'ha vist a l'app.
- **1.0.0, publicada per l'autor el 14/11/2026** (recepta del tap, `3f38646`): signada amb «Developer ID Application: David Erra (NPB9KH56SJ)», amb «hardened
  runtime» i segell de temps, i notaritzada (Apple l'accepta, enviament `dc74f835…`; el tiquet, grapat). Comprovat des de fora el mateix dia: l'appcast dona la
  1.0.0; el zip (5.283.165 bytes) quadra amb l'appcast i el sha256 de la recepta; la signatura EdDSA, bé; `stapler validate`, bé; `spctl -a -vv -t exec`:
  «accepted, source=Notarized Developer ID». El certificat és al clauer de l'autor (amb l'intermedi «Developer ID - G2» d'Apple) i les credencials de
  `notarytool`, al perfil `warp-launch`. Falta: les proves de l'autor (el reinici amb la L5, la L2,
  les altres llengües) i la beta.
- **1.0.1 (14/11/2026, al codi; sense provar a l'app): amb Warp tancat i la restauració desactivada sense cap dubte, Warp no s'engega
  buit** (decisió de l'autor, opció A): «Obre a Warp…», «Obre-ho tot», el full d'iniciar sessió i `--obre` obren l'URL de la primera
  finestra, que engega Warp, i n'esperen la confirmació 30 s més els 32 s d'arrencada; després, les altres. Amb la restauració activada
  o qualsevol dubte (`RefrescWarp` amb una desactivació pendent o un avís; al CLI, sense `restore_session = false`), el camí d'abans
  (`ObreWarp.engega`). Els textos diuen que Warp «pot» obrir també una finestra seva: falta un reinici real. `docs/disseny.md`, secció 7, «Warp tancat».
  **1.0.2 (revisió, sense provar a l'app):** a «Obre-ho tot», si després de la primera no es pot llegir Warp, les altres també
  esperen el marge d'arrencada; el CLI diu l'espera real (62 s). **Amb la 1.0.2, l'autor ha vist** (14/11/2026) que funciona (6 de
  6, la primera confirmada en 1,2 s), però que Warp obre igualment la seva finestra per defecte (una pestanya a `~`), i que `exit`
  la tanca (`docs/fets-verificats.md`).
- **1.0.3 (14/11/2026, al codi; sense provar a l'app): l'app tanca la finestra que Warp obre en arrencar** (decisió de l'autor, «fes-ho»;
  regla 2, excepció). Només en el camí de la 1.0.1 (l'URL ha engegat Warp en aquella acció: «Obre a Warp…», «Obre-ho tot», el full
  d'iniciar sessió i `--obre`), un sol cop, quan s'han acabat totes les finestres. Tria el shell a `FinestraDeWarp` (pura, amb
  proves) i, amb qualsevol dubte, no fa res; l'acaba amb SIGHUP a `ObreWarp.acabaShellDeLaFinestraDeWarp`, l'única crida de senyal
  de `Sources`, després de tornar-ho a comprovar. Si l'ha tancada, el resultat no en parla; si no, «Warp ha obert també una finestra
  seva, que pots tancar.». `docs/disseny.md`, secció 7, «Warp tancat». Falta un reinici real.
  **1.0.4 (revisió, sense provar a l'app):** una pestanya de l'app a `~` fa dubtar també si la seva finestra ha fallat; marge
  d'arrencada de 5 s (abans, 10); sense cap finestra oberta, el resultat no parla de la de Warp; la guarda, més crides de Darwin
  que acaben processos i cap referència amagada a la funció.
- **1.0.5 (29/11/2026, al codi; sense provar a l'app): «Actualitza l'estat de Warp» posa al dia la configuració** (quatre decisions de
  l'autor del 29/11/2026, a `docs/especificacio.md`; disseny i casos límit a `docs/disseny.md`, secció 7, «Posar al dia amb Warp»). Només
  l'ordre del menú Arxiu i del de la icona, no el peu del full d'importar. Cada finestra oberta passa a tenir les pestanyes de la seva
  finestra de Warp, en el seu ordre (les tancades, fora: decisió 1); les finestres de Warp que no són de cap s'afegeixen al final amb el
  nom de la carpeta, excepte la que només té pestanyes a `~` sense Claude (decisió 2); el nom i l'id de les finestres no canvien. **Les
  finestres tancades queden igual, amb una excepció:** una pestanya seva que segur que és en una altra finestra de Warp (la marca del seu
  Claude, el pane o el shell d'`estat.json`; no la conversa) hi passa, i la tancada pot quedar buida, amb el seu nom. És proposta de
  l'agent, pendent de l'autor, com les tries b i c de D21 (`docs/especificacio.md`, «Decisions obertes»); la d i la e, l'autor les deixa com ara (29/11/2026). S'aplica sol, amb un pas de
  Desfés i la còpia `importacio`; el bàner de l'editor diu què ha canviat, amb les notes de les pestanyes noves, i el menú de la icona,
  una línia curta que obre l'editor (decisió 3). Desa els lligams a `estat.json` com «Lliga amb Warp…». Nucli pur a `PosadaAlDiaWarp`
  (Core). No toca res amb una carpeta de prova, Warp tancat, una foto vella, sense refrescar (`LecturaWarp.fotoSenseRefrescar`) o
  incompleta (salvaguarda, també pels shells vius d'`estat.json`), un full obert, un desat que ha fallat o el fitxer canviat fora amb
  canvis sense desar; si la lectura falla, el bàner també ho diu. Decisió 4: sense el permís de macOS, el menú, el bàner, els fulls
  d'importar i de lligar i el diagnòstic diuen que, si l'interruptor ja és encès, cal treure Warp Launch de la llista d'Arxius i carpetes
  amb «−», fer «Actualitza l'estat de Warp» i tornar-lo a activar (`docs/fets-verificats.md`; l'autor ho ha arreglat així el 29/11/2026 amb la 1.0.5).
  **Revisió (mateix dia, sense provar a l'app):** les pestanyes només de terminal amb el shell viu i sense pane ja no es dupliquen; una
  marca només val a la carpeta de la pestanya o amb el seu títol (una línia de l'historial no mou res); una carpeta comuna sense títol
  propi no tria la finestra de Warp d'una de tancada; i, si s'acaba de tancar una pestanya, el text diu que cal esperar 1 minut.
- **1.0.6 (29/11/2026; l'autor l'ha vista a l'app el 30/11/2026, amb un resultat curt): l'editor ja no queda en blanc per un bàner.** Amb la 1.0.5, l'autor va veure
  tota la finestra buida després d'«Actualitza l'estat de Warp»: el `fixedSize` vertical del bàner nou feia les columnes de milers de
  punts (el text del permís, 4.584 pt) perquè `NavigationSplitView` en demana l'alçada mínima amb una amplada gairebé nul·la
  (`docs/fets-verificats.md`). Ara els quatre bàners passen per `Baner`: el text, com a molt 112 pt (amb diversos, es reparteixen el 40 %
  de la columna) i el que no hi cap es desplaça; els botons, sempre sencers (en una columna estreta, a sota del text). Les tres columnes
  porten una xarxa de seguretat (`.frame(minHeight: 0, maxHeight: .infinity)`). Prova nova, `DisposicioEditorTests`: l'editor en una
  finestra fora de la pantalla, amb cada bàner a 680 i 900 pt (amb l'inspector i sense) i els quatre alhora; falla amb el codi de la
  1.0.5. És l'única prova amb una finestra (guardes `laFinestraDeLaProvaNoEsVeu` i `capBanerNoFixaLAlcada`). `docs/disseny.md`,
  «Disposició», «Bàners».
  **Revisió (mateix dia, sense provar a l'app):** cada bàner, com a molt la seva part del 40 % o, si no hi cap, el seu mínim (una
  línia i els botons, ara mesurats); la llista, com a mínim 140 pt (`VistaEditor.llistaMinima`: amb l'inspector obert a 680, la barra
  lateral ja no la deixa en 40 pt amb els botons escurçats); la prova també mira l'amplada del text i l'alçada de cada bàner, i la
  finestra ja no es posa a la pantalla (`orderFrontRegardless` no calia); i guardes més amples (cap panell, `NSAlert` ni
  `NSRunningApplication` a les proves; `performZoom`, `order(`, `setFrameUsingName`…; `GuardaTests.swift`, per la ruta sencera;
  `capVistaDeLesColumnesFixaLAlcada`, a totes les vistes de `WarpLaunchUI`).
  **Vist a l'app (30/11/2026, l'autor):** el bàner curt de la posada al dia («Principal» (1 pestanya nova)), a dalt de la llista, amb
  la llista sencera a sota. El text llarg del permís, no.
- **1.0.7 (30/11/2026, al codi; a l'app, el 07/12/2026, només se n'ha comprovat el registre): «Actualitza l'estat de Warp» diu que treballa** (petició de l'autor: «Ara he
  vist que si que actualitza, pero no veig el progrés. […] Afegeix un indicador de que esta operant.»). Mentre dura (uns segons amb
  Warp obert, fins a uns 30), un bàner de progrés a dalt de la llista, al lloc del resultat (`BanerLlegintWarp`: un indicador
  indeterminat, «Llegint Warp…» i «Pot trigar fins a uns 30 s.», en les 10 llengües; fons neutre, `ToBaner.neutre`; sense botons,
  perquè el refresc no es pot cancel·lar). `Editor.actualitzantWarp`, que només posa l'ordre (`ambActualitzacioWarp`) i torna a fals
  en tots els camins (bona, refusada, fallida, la configuració tornada a carregar enmig). El menú de la icona diu «Warp: llegint…»
  durant tot el refresc (`EstatWarp.descripcio`, amb `llegint`: abans, la lectura de cada minut el tallava). El registre
  (`posada-al-dia`) diu quan comença l'ordre i quant ha durat. Proves noves al model, al menú i a `DisposicioEditorTests` (el bàner de
  progrés sol i amb tres més); fallen sense el canvi. `docs/disseny.md`, secció 7, «Posar al dia amb Warp», i «Bàners».
  **Revisió (mateix dia, sense provar a l'app):** la segona línia, curta (abans, «Warp desa les finestres: pot trigar fins a 30 s.»,
  que a la columna més estreta feia 7 línies i es desplaçava en 5 llengües; ara, com a molt 6 en totes, `AmpladesTests`), amb «uns»
  (el refresc pot passar una mica dels 30 s) i un espai que no es parteix entre «30» i «s»; el bàner també sense configuració o amb
  un error al fitxer (a dalt de tot); mentre treballa, importar, lligar i obrir a Warp es desactiven (amb el full obert, l'ordre no
  posava res al dia); `esperaQue` diu si s'ha complert i les proves ho comproven; i `process == "WarpLaunch"` a l'ordre del registre
  i a `mesura-reinici.sh` (les proves hi escriuen amb el mateix subsistema).
  **A l'app (l'autor, 07/12/2026):** tres ordres amb la 1.0.7, i el registre en porta l'inici i la durada (32,7, 32,8 i 2,4 s). No
  consta si s'hi ha vist el bàner de progrés. A la 1.0.8, la segona línia del bàner canvia.
- **1.0.8 (07/12/2026; publicada per l'autor el 09/12/2026; sense provar a l'app). Comprovat des de fora el 14/12/2026:** l'appcast dona
  la 1.0.8; el zip (5.468.395 bytes) quadra amb l'appcast i el sha256 de la recepta; la signatura EdDSA, bé; `stapler validate`, bé; `spctl`:
  «accepted, source=Notarized Developer ID». El bloc de la recepta que treia la marca de baixada ja no hi és (commit `54c2b34` del tap, 14/11/2026).
  **Què fa: «Actualitza l'estat de Warp» diu que Warp no ha desat, i demana el gest que el
  fa desar.** És l'opció A de tres que va proposar l'agent; l'autor ha provat el gest, però no ha triat entre les opcions
  (`docs/especificacio.md`, fila del 07/12/2026 i D22).
  **El defecte (l'autor, 07/12/2026, amb la 1.0.7):** l'ordre des de l'editor, dues vegades, 32,7 i 32,8 s, i el bàner «Warp no ha
  desat les finestres a temps… Si acabes de tancar alguna pestanya o finestra a Warp, espera 1 minut…», sense haver tancat res.
  **La causa:** Warp només desa les finestres quan hi passa alguna cosa (passar-hi des d'una altra app, canviar-hi de finestra, prémer
  sola una tecla modificadora), no quan canvia l'ajust. Amb l'autor a l'editor, no va desar res, i la foto era la de l'01/12 (4
  finestres i 49 panes, contra 56 terminals vius). La frase de l'«1 minut» sortia sempre que hi havia més terminals vius que panes, i
  l'avís del menú deia l'ordre al revés: un desat fet abans d'activar l'ajust no escriu res (`docs/fets-verificats.md`, 07/12/2026).
  **La prova real (l'autor, 13:20, 1.0.7):** l'ordre des de l'editor i, tot seguit, un clic a una finestra de Warp. Acaba en 2,4 s
  («2 finestres canviades (0 noves), 2 lligams, 0 notes»), i la base queda amb 5 finestres i 56 panes, com els 56 terminals vius.
  «Ara he fet la prova i si ha funcionat.»
  **Què fa ara** (amb la revisió del mateix dia: sis correccions de l'agent dins de l'opció A, sense cap decisió de l'autor ni
  cap prova a l'app):
  - **El refresc sap si Warp ha desat:** `LecturaWarp.fotoSenseCanvis` (opcional i només a la memòria, com `fotoSenseRefrescar`).
    `RefrescWarp.cicle` compara amb la foto d'abans totes les lectures de l'espera, també les que no quadren, i la final. Si un
    refresc dels últims 90 s (`segonsDesatRecent`, amb el Mac despert) ja havia vist un canvi i havia acabat sense quadrar, no
    diu que Warp no desa. Revisió: un refresc que acaba quadrant esborra aquesta memòria (si no, obrir una pestanya i repetir
    l'ordre sense tocar Warp tornava a dir «espera 1 minut»). `nil` si no ha pogut activar l'ajust, amb Warp tancat o sense la
    base, o si l'espera s'ha tallat.
  - **El bàner, tres motius segons `fotoSenseCanvis`.** `true`, `PosadaAlDiaWarp.Motiu.warpNoHaDesat`: «Warp no ha desat les
    finestres: la configuració no s'ha canviat. Warp només les desa quan hi fas alguna cosa: torna-ho a provar i, mentre l'app
    llegeix, passa a Warp o canvia-hi de finestra.» `false`, `fotoDesadaNoQuadra(tancadaFaPoc:)` (revisió): «La foto de Warp no
    quadra amb el que hi ha obert: la configuració no s'ha canviat.» i, només si sobren terminals, «Si acabes de tancar alguna
    pestanya o finestra a Warp, espera 1 minut…»; abans hi deia «Warp no ha desat les finestres a temps», al revés que l'avís
    del menú. `nil` (no se sap), `fotoVella`, amb aquest text «…a temps». `fotoSenseRefrescar` es mira abans que tots tres.
  - **L'avís del menú de la icona i dels fulls d'importar i de lligar** (`avisFinestresAntigues`), amb dues variants i l'ordre
    bo: «Warp no ha desat les finestres…» (`true` o `nil`) i «Les finestres que Warp ha desat no quadren…» (`false`). Diu
    «torna-ho a provar», sense el nom de cap ordre.
  - **Mentre l'app llegeix, demana el gest, i només quan pot servir:** «Fes clic a una finestra de Warp.», la segona línia del
    bàner de progrés (en lloc de «Pot trigar fins a uns 30 s.»: totes dues no hi caben a la columna estreta, en 7 de les 10
    llengües passarien dels 112 pt) i dels fulls d'importar i de lligar, sota el seu «Llegint…». Revisió: la línia només surt
    quan la volta 2 de l'espera ha passat (`RefrescWarp.demanaGest`, `voltesAbansDelGest`: Warp triga fins a 2 s a notar
    l'ajust, i un clic fet abans no desa res) i fins que s'acaba l'espera; mai si el refresc no espera cap desat. Als tres
    llocs, la mateixa vista (`LlegintWarp`, amb `EstatWarp.demanaGest`). Quan surt la línia, el bàner creix a mig refresc.
  - **El registre:** a `refresc`, una línia per refresc que ha esperat (voltes, si la foto ha canviat, panes, terminals i si
    quadra); a `posada-al-dia`, el motiu amb un codi fix («no es toca la configuració: warp-no-ha-desat»; amb la revisió, també
    `foto-desada-no-quadra` i `foto-desada-no-quadra-tancada-fa-poc`).
  - **No canvia** quan s'activa ni es desactiva l'ajust, ni quant s'espera, ni cap format desat; cap foto que abans es refusés no
    s'accepta ara. 3 textos nous, 1 de tret i 1 plural nou en les 10 llengües (701 i 66); les 9 traduccions són de l'agent, sense
    revisar. La revisió no en canvia el nombre: dues claus passen de «mentre llegeix» a «mentre l'app llegeix», i el coreà
    guanya un espai. Un repàs posterior de les traduccions (de l'agent, sense cap parlant) hi posa qui llegeix en 8 llengües;
    l'anglès ja ho deia. I, en francès, la frase de l'«espera 1 minut» porta l'espai que no es parteix (08/12/2026).
    27 proves noves i cap d'esborrada: 11 (`RefrescWarpTests`, `PosadaAlDiaWarpTests`, `PosadaAlDiaTests`,
    `AjustRestauracioTests`, `AppWarpTests`) i, amb les revisions, 16 més (també `LlegintWarpTests`, nou; les 2 últimes, del
    08/12/2026, fixen que `fotoSenseCanvis` queda a `nil` si Warp es tanca o el refresc es talla quan l'espera ja s'ha
    acabat, sense tocar `Sources`). En total, 873 a `WarpLaunchCoreTests` i 492 a `WarpLaunchUITests` (`scripts/test.sh`).
  - **Queda:** els casos límit (una foto idèntica no prova que Warp no hagi desat; una foto vella que ja quadra es dona per bona
    als 5 s; amb Warp ja al davant o minimitzat, el clic no serveix; un clic fet abans que surti la línia es pot perdre; dins
    dels 90 s d'un refresc amb canvi que no ha quadrat, una ordre sense el gest diu «espera 1 minut»; l'avís del menú, d'una
    sola línia, fa fins a 1.436 pt en alemany), a `docs/disseny.md`, secció 7, «Posar al dia amb Warp», «Si Warp no desa», i
    «Bàners». **Per decidir (D22):** que l'app passi Warp al davant un instant (C) o deixi l'ordre pendent (B), sortir abans
    dels 30 s quan Warp ja ha desat, «Substitueix» al full d'importar amb una foto que no quadra i, amb la revisió, si el text
    «…a temps» de quan no se sap si Warp ha desat es queda com és, i si el menú ha de callar l'«espera 1 minut» quan Warp ha
    desat i no sobren terminals, com el bàner. **Falta la prova de l'autor amb la 1.0.8:** fer l'ordre i quedar-se a l'editor
    (el text nou, als 32 o 33 s), fer-la amb el clic, i veure que la línia del gest surt uns 2 s després de començar i
    desapareix en acabar, al bàner i als dos fulls.
- **De la 1.1.0 a la 1.1.9 (12/12/2026, al codi; sense provar a l'app ni publicar): pestanyes de Codex (OpenAI), com les de
  Claude.** Petició de l'autor: «Vull que afegeixis la funcionalitat per gestionar pestanyes de codex a warp-launch.» Quatre
  decisions seves (`docs/especificacio.md`, fila del 12/12/2026): reprendre la conversa (`codex resume <id>`); sense una de segura,
  la més recent de la carpeta que no sigui viva ni d'una altra pestanya (com D7); sempre amb
  `--dangerously-bypass-approvals-and-sandbox`, sense opcions per pestanya; i la versió 2 del fitxer de configuració només amb
  alguna pestanya de Codex (sense, la 1, byte a byte; una còpia 1.0.8 refusa la 2 i no l'escriu, regla 11). Les tries que no són
  seves (a: una pestanya que ja hi és no canvia d'agent en posar-se al dia; b: amb Claude i Codex a la mateixa pestanya, mana el
  primer pane; c: «Continua la conversa» també a Codex; d: la plantilla, només de Claude) són provisionals, a D23. Fets:
  `docs/fets-verificats.md`, «Codex»; disseny: `docs/disseny.md`, secció 15.
  - **1.1.0:** els processos (`InfoProces.esCodex`, pel nom exacte, només la interfície interactiva; `OpcionsCodex`; el Codex de
    cada terminal, fins a 3 nivells per npm). **1.1.1:** el format v2 (`CodexPestanya`, `Pestanya.agent`, `versioNecessaria`).
    **1.1.2:** `LectorCodex`, només la primera línia de `~/.codex/sessions/AAAA/MM/DD/rollout-*.jsonl`; la conversa d'un Codex
    viu, per la carpeta i l'hora (±3 s) o per `resume <id>`. **1.1.3:** la lectura (`SessioCodex`, `Lector.init(lectorCodex:)`,
    obligatori). **1.1.4:** `estat.json` recorda la conversa de Codex (`sessioCodex`, opcional; la versió continua a 1).
    **1.1.5:** obrir (`OrdreCodex`, el pla i la confirmació). **1.1.6:** l'editor («Obre-hi»: Claude Code, Codex o Només
    terminal; el bloc de Codex). **1.1.7:** importar, «Actualitza l'estat de Warp», «Lliga amb Warp…», els avisos i
    `importa`. **1.1.8:** el diagnòstic, amb deu comprovacions: `codex-sessions` (la carpeta, la primera línia de les 20
    converses més recents i si cada Codex dels terminals de Warp té la seva) i `codex-version` (`cli_version`, mai executant
    `codex`), comparada amb `VersionsProvades.codex` (0.177.3); i l'ajuda del CLI diu que llegeix `~/.codex/sessions`.
    **1.1.9:** cinc troballes de la revisió: una pestanya de Codex tancada ja no es dona per oberta per la conversa d'un altre
    Codex de la carpeta; la recordada no es reprèn amb la carpeta dubtosa (un `codex resume --last` la pot tenir) ni si un
    Codex viu la podria tenir (`LecturaWarp.conversesCodexIncertes`; també a l'inspector); «Substitueix» del full d'importar
    compta Claude i Codex; i el full de lligar parla de la conversa de Codex (`docs/disseny.md`, secció 15, «La revisió»).
  - **Proves:** 980 a `WarpLaunchCoreTests` i 507 a `WarpLaunchUITests`, sempre amb processos i converses inventats en carpetes
    temporals. Les guardes, només esteses (els lectors de Codex de debò, només a l'app i al CLI; `~/.codex` escrit, enlloc de
    les proves). Textos nous en les 10 llengües, traduccions de l'agent sense revisar.
  - **Falta:** la prova real (D23, e; regla 1: 1 finestra, 1 pestanya de Codex en un repo personal, amb l'OK de l'autor), les
    decisions provisionals de D23 i les regles per a `~/.codex` (només lectura) i `codex` (només `--help` i `--version` sense
    OK), que els agents ja han complert en aquesta feina però que encara no són a les regles de sota: les decideix l'autor.
- **1.1.10 (14/12/2026, al codi; sense provar a l'app): «Actualitza l'estat de Warp» passa una pestanya a l'agent que hi corre.**
  L'autor, amb la 1.1.9 publicada: «la pestanya de JDE CLI es de codex i a warp launch posa Claude després d'actualitzar». Revisa
  D23, a (`docs/especificacio.md`): una pestanya que ja és a la configuració pren l'agent viu del pane principal de la seva
  pestanya de Warp (`PosadaAlDiaWarp.ambAgentViu`). A Codex, el bloc de Claude es queda amb les opcions, desactivat; a Claude,
  amb les que tenia (o les de la plantilla). Compta com a canvi («N pestanyes passades a un altre agent»), amb una nota a la
  pestanya, i el lligam desa la conversa de l'agent nou. «Només terminal» no canvia (pregunta oberta a l'autor); «Lliga amb
  Warp…» tampoc no canvia l'agent. `docs/disseny.md`, secció 2, «L'agent que hi corre (1.1.10)». Proves: 7 de noves
  (`CanviDAgentTests`) i una de canviada (`ImportarCodexTests`, que fixava la regla vella).
- **1.1.11 (14/12/2026, al codi; sense provar a l'app): onze troballes menors d'una revisió de les pestanyes de Codex.** Les
  converses represes per Codex també es protegeixen mentre el seu Codex no ha arrencat; tornar una pestanya a Codex en
  recupera les opcions (a la memòria de l'editor, sense canviar el format); un bloc `claude` sense `activat` amb Codex es llegeix
  desactivat; la recordada de Codex d'una altra carpeta avisa; i els textos d'obrir diuen Codex on toca (l'avís del terminal a
  la carpeta, «sense Codex», l'espera, el resultat no reconegut i el d'«Obre-ho tot»), i «es perden 2 sessions» en català.
  `docs/disseny.md`, secció 15, «La revisió (1.1.11)». 9 textos i 3 plurals nous; dues proves canviades
  (`ConfiguracioTests.claudeICodexActiusAlhoraSonUnError` i `ObrirCodexTests.unCodexDUnaAltraPestanyaNoFaDubtar`, que fixaven
  el comportament d'abans).
- **1.1.12 (14/12/2026, al codi; sense provar a l'app): tres troballes d'una revisió de la 1.1.10 i la 1.1.11, en «Actualitza
  l'estat de Warp».** Una pestanya de Codex que la posada al dia passa a Claude ja no en perd les opcions: `PosadaAlDiaWarp`
  les torna (`Resultat.codexDeixats`), l'editor les recorda (`codexRecordats`, com a la 1.1.11) i, si torna a Codex, amb «Obre-hi»
  o amb una altra posada al dia (`calcula(codexRecordats:)`), les recupera («Continua la conversa» desactivat no torna a ser
  actiu). I de Codex a Claude, Claude torna sempre amb les opcions que tenia, mai amb les de la plantilla: un bloc de Claude
  amb les opcions de sèrie desactivat és igual que «Només terminal», i agafava, per exemple, «Salta els permisos» de la
  plantilla sense que ningú ho triés. Sense el bloc (un fitxer escrit a mà), les de sèrie. Corregeix una tria de l'agent de la
  1.1.10 (D23, a), no de l'autor. `docs/disseny.md`, secció 15, «La revisió (1.1.12)». Proves: 3 de noves i una de canviada
  (`CanviDAgentTests.deCodexAClaude`, que fixava la plantilla). Cap text nou.
- **0.99.0 (12/11/2026, decisió de l'autor; publicada per l'autor el 13/11/2026, recepta del tap `df97d2e`): la candidata, el mateix codi que serà la
  1.0.0, sense notaritzar.** Comprovat des de fora el 13/11: l'appcast de l'app dona la 0.99.0, el zip (5.258.095 bytes) quadra amb l'appcast i amb
  el sha256 de la recepta, la signatura EdDSA amb la clau pública, i l'app de dins porta l'adreça, les 10 llengües i passa `codesign`. Arriba sola a
  les còpies 0.33.0 (la primera actualització automàtica real) i fa de beta (la fa la primera usuària, 7 dies). La 1.0.0 serà aquest codi signat amb
  Developer ID i notaritzat, quan l'autor tingui el certificat (aquesta setmana, segons ell). Les proves que queden (el reinici amb la L5, la L2 i
  les altres llengües), aquesta setmana.
- **1.0.0 (12/11/2026, al codi): tot el pla de la 1.0.0, sense proves a l'app** (l'autor: «Desenvolupa fins a v1 sense demanar-me proves. Provarem la v1»).
  Porta la 0.34.0, la 0.35.0, la 0.36.0 i la notarització preparada (secció 13 de `docs/disseny.md`). **`publica.sh` no publica la 1.0.0 ni cap
  posterior sense Developer ID** (criteri de la 1.0.0, D-P1), tampoc amb `--promou`; com a `--beta` sí, per provar-la (`ScriptPublicaTests`).
  Per provar-la: `publica.sh --beta` (l'autor) i `instal·la.sh --github --versio 1.0.0`. Per publicar-la: el certificat, el `TEAM_ID` i `--promou`
  o una publicació normal. Falten: la revisió visual de les altres llengües (F7; l'alemany, «tot bé» segons l'autor el 12/11/2026), el reinici amb la L5, la L2 i la beta amb 2-4 persones.
- **Actualització automàtica amb Sparkle 2.10.1 (al codi de la 0.32.0 a la 0.32.5, 09/11/2026; publicada amb la 0.33.0, 11/11/2026).** Les 13 decisions
  de l'autor són a `docs/especificacio.md`; el disseny, els passos, les proves reals i com s'atura una versió dolenta, a
  `docs/disseny.md`, secció 11; els fets, a `docs/fets-verificats.md`, «Sparkle».
  - **L'autor ha decidit activar-la (09/11/2026, després de publicar la 0.31.5).** Vol dir fer el que falta, en l'ordre de sota: no treu l'OK de cada ronda
    (regla 4), i la clau i publicar només els fa ell (regles 3 i 12).
  - **Rondes de prova fetes: la A, la B i la C, en part,** totes amb un servidor local, una clau d'un sol ús i l'OK de l'autor (`docs/fets-verificats.md`, «Sparkle», seccions 15 a 17).
    **A** (09/11/2026, una app de prova, signatura ad hoc, canal d'ordres en lloc de clics): cicle complet, sortir amb la versió a punt, sortida cancel·lada, un zip dolent,
    interruptor apagat sense cap petició, instal·lació fallida (`chflags uchg`), sense servidor i appcasts refusats. **B** (10/11/2026, l'app de prova amb «Warp Launch Dev» a
    `/Applications`, clics reals): s'actualitza **sense cap diàleg de macOS**, també amb «Instal·la i reinicia»; refusa un zip dolent i una altra clau. **C** (10/11/2026, la Warp
    Launch de debò substituïda per versions de prova del codi de la 0.32.9): s'aplica sola amb l'editor tancat i sense tocar el Mac, i no amb l'editor obert; torna sense finestra, sense
    Dock i amb el focus a l'app d'abans; conserva el permís d'Arxius i carpetes i l'ítem d'inici. No s'han vist C5 (el clic al Finder després d'un reinici sol), C7 ni C10.
  - **Decisió de l'autor (10/11/2026): no es fan més rondes.** La D, la E i la F no es fan; per tant, la decisió 11 (esperar el Developer ID si la E no sortia neta) ja no pot passar.
    Res no s'ha vist amb l'adreça i la clau de debò.
  - **0.32.9: el que va sortir de la ronda A.** «Mostra la finestra» (la finestra de baixada acabada no es pot tancar i l'app no té Dock), el reinici ajornat diu per què, l'intent es treu si l'app
    no surt, l'estat no promet el que no farà ni diu «comprovar» quan falla la baixada, i desmarcar la casella de Sparkle apaga l'interruptor. A la ronda B, amb l'app de prova, s'han vist
    «Mostra la finestra», els textos nous i la casella; el reinici ajornat i l'intent tret, no.
  - **0.33.0 (11/11/2026, pas 11): l'adreça i la clau pública, al repo.** L'autor ha creat la clau EdDSA l'11/11/2026, amb còpia fora del Mac (ho diu ell).
    `Recursos/Actualitzacions.plist` porta `SUFeedURL` i `SUPublicEDKey` (la part pública, que no és secreta); la guarda en fixa tots dos valors i que no n'hi hagi
    cap més. `build-app.sh release --amb-feed` comprovat sense publicar: el paquet porta les dues claus iguals que el fitxer i passa `codesign --verify --deep --strict`
    amb el requisit; després s'ha esborrat. Sense `--amb-feed`, el paquet no porta cap de les dues.
  - **Fet (11/11/2026): pas 12 i publicació.** Pujats `main` i la recepta del tap amb `auto_updates true` i `zap` (commit `d9581af` del tap). L'autor ha publicat la
    0.33.0 (v0.33.0; recepta, commit `7600cdf`). Comprovat des de fora: l'adreça de l'app (`releases/latest/download/appcast.xml`) dona la 0.33.0; el zip fa la mida de
    l'appcast i el sha256 de la recepta; la seva signatura quadra amb la clau pública (`scripts/verifica-signatura.swift`); l'app de dins porta l'adreça i la clau i passa
    `codesign --verify --deep --strict` amb el requisit. La clau privada té còpia en un gestor de contrasenyes (ho diu l'autor).
  - **Falta:** la primera actualització real (una versió superior publicada, que les còpies 0.33.0 s'instal·lin soles), també amb Homebrew. Fins llavors, no s'anuncia.
  - **Les còpies d'abans (0.31.5 o anteriors) necessiten una última actualització a mà:** no porten res per actualitzar-se ni per
    avisar-ne. Com a molt 7 instal·lacions (baixades dels zips, API de GitHub, 09/11/2026: 1 de la 0.31.5, 4 de la 0.31.4 i 2 de la 0.28.0).
  - **Com va:** l'únic `import Sparkle` és a `ServeiActualitzacions.swift`; la lògica, sense Sparkle i amb proves, a
    `PoliticaActualitzacions`, `IntentActualitzacio` i el model `Actualitzacions`. Mira un cop al dia, va encès de sèrie, té pestanya
    a la Configuració («Actualitzacions») i ítem al menú. Només amb el permís de la restauració acceptat o migrat, a `/Applications`,
    i amb l'adreça, que només hi posa `build-app.sh --amb-feed`. Es reinicia sola amb 2 minuts sense teclat ni ratolí i sense res de
    l'app en ús; Warp i Claude no es toquen. `actualitzacio.json` (l'intent i les fallades) és al costat de la configuració, i
    l'escriu l'app.
  - **Privacitat:** és la primera connexió a internet de l'app: GitHub veu l'adreça IP i la versió. A `Sources/` no hi ha cap crida
    de xarxa (guarda): la fa Sparkle.
- **Signatura:** `scripts/build-app.sh` signa amb el certificat «Warp Launch Dev» del clauer d'en David (D12).
  Per llegir les dades de Warp, cal donar a l'app el permís de Privacitat i seguretat › Arxius i carpetes.
- **Ordre de feina acordat:**
  1. Lectura de la configuració actual de Warp.
  2. Editor.
  3. Llançaments, pas a pas.
- **El prototip `espai` (Python) està desinstal·lat:** no hi ha LaunchAgent ni comanda. Des del 07/11/2026, `prototip/`
  ja no és al repo (en David): el codi del prototip és a l'historial, al commit 114c97d (`git show 114c97d:prototip/espai.py`).
  En David creu que **tot el que es va fer abans potser no val i s'ha de revisar**: el codi, les proves i els fets que se'n van treure.
- **L'app nova no pot dependre de res creat abans fora d'aquest repo**, com `espai`, `~/.config/espai-warp/`
  o les configuracions `espai-*.yaml`.

Llegeix, en aquest ordre:
- `docs/especificacio.md`: requisits, decisions preses i obertes, fases.
- `docs/fets-verificats.md`: què hem comprovat de Warp, de Claude Code i de l'entorn. No tornis a descobrir
  els fets datats; els marcats «(prototip)» s'han de tornar a verificar abans de basar-hi codi.
- `docs/antecedents.md`: què existeix ja, i per què fem l'app igualment.
- `docs/disseny.md`: el disseny i els passos de les fases 2 (l'editor) i 3 (els llançaments). Mana sobre la skill `mac-design`.

## Entorn i comandes

- Swift 6.4.2 de les **Command Line Tools**, en mode de llenguatge Swift 6. **Una sola dependència externa: Sparkle 2.10.1,**
  amb la versió exacta i només al target de l'app (regla 10). La resta, només frameworks de macOS: Foundation, SwiftUI, AppKit, SQLite3,
  UniformTypeIdentifiers, CoreTransferable, ServiceManagement i os (i CryptoKit, només a `scripts/verifica-signatura.swift`).
  La primera compilació d'un clon nou necessita internet, també només per al CLI.
  La compilació s'ha provat només a macOS 27.2; la versió mínima declarada és macOS 26.
- **Proves amb `swift-testing`** (`import Testing`), que fa servir les macros de TestingMacros. XCTest no
  està disponible amb les Command Line Tools.
- **Xcode 27.2 només fa falta per compilar la icona** (`scripts/icona-compila.sh` i `icona-revisa.sh`).
  - La llicència i la configuració inicial (`sudo /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild -runFirstLaunch`)
    es fan un sol cop i les fa en David; fetes el 03/11/2026 (`docs/fets-verificats.md`).
  - `xcode-select` apunta a les Command Line Tools: per fer servir Xcode, cal
    `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` (els scripts ja el posen).
- **Signatura:** el projecte no fa servir cap certificat de desenvolupador d'Apple. `build-app.sh` signa amb «Warp Launch Dev», un certificat
  propi del clauer d'en David (D12); si no el troba (en un altre Mac), ad hoc.

```bash
swift build                              # compila tot (debug)
scripts/test.sh                          # proves; no facis servir `swift test` sol (vegeu sota)
.build/debug/warp-launch --versio        # CLI
.build/debug/warp-launch llegeix [--json]  # què hi ha obert a Warp i a Claude (només lectura)
.build/debug/warp-launch importa [--json]  # la configuració que sortiria de Warp, amb els avisos (no escriu res)
.build/debug/warp-launch configuracio valida  # errors i avisos de ~/.config/warp-launch (només lectura)
.build/debug/warp-launch obre <finestra> [--json] [--config <carpeta>]  # mode de prova: què s'obriria (no escriu ni obre res)
.build/debug/warp-launch obre <finestra> --obre [--config <carpeta>]   # obre de debò (regla 1: només amb l'OK d'en David)
.build/debug/warp-launch diagnostica [--json] [--anonimitza]  # si Warp, Claude Code i Codex tenen la forma que l'app llegeix (només lectura; no és a la regla 4: sobre l'estat real, amb l'OK d'en David)
/usr/bin/log show --last 10m --predicate 'subsystem == "cat.davide.warp-launch" AND process == "WarpLaunch"'  # registre de l'app (arrossegar; les proves hi escriuen amb el mateix subsistema)
scripts/build-app.sh [release|debug]     # crea «build/Warp Launch.app» (release, signada amb «Warp Launch Dev» o ad hoc); no l'obre. --amb-feed només el passa publica.sh
scripts/instal·la.sh [--aplica]          # sense --aplica, diu què copiaria a /Applications; amb, copia (regla 3: només amb l'OK d'en David)
scripts/instal·la.sh --github [--aplica] [--versio x.y.z]  # igual, amb la versió publicada a GitHub (per a altres Macs; README.md)
GH_TOKEN=… scripts/publica.sh [--aplica]  # sense --aplica, compila i diu què publicaria; amb, signa el zip, crea la versió a GitHub i posa al dia la recepta de Homebrew (regles 3 i 12: --aplica només l'executa l'autor, al seu terminal)
scripts/revisa-idioma.sh <llengua> [--aplica]  # obre build/ en una llengua amb una configuració buida de prova (F7 del multidioma; --aplica, regla 4: només amb l'OK)
scripts/mesura-reinici.sh                # després d'un reinici (R7 i L5): arrencada, registre de les obertures, sessions de Claude i memòria (només lectura)
scripts/warp-restauracio.sh estat         # si Warp desa les finestres (només lectura)
scripts/warp-restauracio.sh activa|desactiva [--aplica]  # regla 7: sense --aplica no escriu; amb, cal l'OK d'en David
scripts/genera-imatge.sh "<prompt>" <sortida.png> [1:1]   # imatge amb nano-banana (cal GEMINI_API_KEY)
```

- **Elements gràfics** (decisió d'en David, 03/11/2026):
  - La icona de l'app es dibuixa amb codi (`scripts/icona-dibuixa.swift`, en David, 06/11/2026); nano-banana (`scripts/genera-imatge.sh`) queda com a alternativa.
  - La icona de la barra de menú i els botons de l'editor són SF Symbols.
  - **Clau:** exporta `GEMINI_API_KEY` amb la teva clau abans d'executar l'script, sense mostrar-la ni escriure-la al repo.
  - Cada imatge es paga: genera només les que calguin.

- `swift test` sol falla de manera intermitent amb «plugin for module 'TestingMacros' not found».
  `scripts/test.sh` hi passa la ruta del connector.
- Els avisos de `ld` «search path '/Library/Developer/CommandLineTools/…' not found» són de SwiftPM amb
  les Command Line Tools i no afecten la compilació.

| Ruta | Què hi ha |
|---|---|
| `Sources/WarpLaunchCore/` | Lògica sense interfície: models, lectura de Warp i de Claude, configuració JSON |
| `Sources/WarpLaunchUI/` | Model de l'editor (`Editor`, `EstatWarp`) i vistes SwiftUI; no toca `NSApp` |
| `Sources/WarpLaunchObridor/` | L'única crida que obre res a Warp (`ObreWarp`), l'única crida de senyal (acabar el shell de la finestra buida de Warp, 1.0.3) i l'única pregunta a macOS d'on és Warp (`TrobaWarp`); la fan servir l'app i el CLI, cap prova no en depèn |
| `Sources/WarpLaunchApp/` | App de barra de menú, prima: escenes, activació i Dock (executable `WarpLaunch`, `--config <carpeta>`); `ServeiActualitzacions.swift`, l'únic que importa Sparkle |
| `Sources/WarpLaunchCLI/` | Comanda `warp-launch`: només hi posa els valors reals; la lògica és a `OrdreCLI` (core), que es prova amb fixtures |
| `Tests/WarpLaunchCoreTests/` | Proves `swift-testing`, sempre amb dades fictícies; inclou la prova de guarda (`GuardaTests`) |
| `Tests/WarpLaunchUITests/` | Proves del model de l'editor, amb carpetes temporals; `DisposicioEditorTests` (1.0.6) dibuixa l'editor en una finestra fora de la pantalla, l'única prova amb finestra |
| `Recursos/Info.plist` | Plantilla del bundle (`LSUIElement`; la versió surt de `VERSION`); `ca.lproj` i `en.lproj` per als menús que posa macOS |
| `Recursos/Actualitzacions.plist` | L'adreça de les actualitzacions i la clau pública (pas 11, 0.33.0; una guarda en fixa els valors): només les porta la còpia que es compila amb `--amb-feed`, la que es publica |
| `scripts/` | `test.sh` (proves), `build-app.sh` (empaqueta i signa el `.app`), `instal·la.sh` (el copia a `/Applications`, també des de GitHub), `publica.sh` (publica la versió a GitHub i posa al dia la recepta de Homebrew), `verifica-signatura.swift` (comprova la signatura del zip amb la clau pública de l'app), `warp-restauracio.sh` (regla 7), `genera-imatge.sh` (nano-banana) i `icona-*` (icona; `icona-dibuixa.swift` en dibuixa les capes) |
| `.claude/skills/mac-design/` | Normes de disseny d'app de Mac (adaptada de BAMA, MIT); `docs/disseny.md` hi mana |
| `.claude/skills/app-icon/` | Com es fa la icona: dibuix amb codi (nano-banana, com a alternativa), Icon Composer i `actool` (adaptada de BAMA, MIT) |
| `.claude/settings.json` | Regles `deny` de Claude Code (vegeu sota) |
| `LICENSE` | Llicència MIT (© 2026 David Erra); les skills de BAMA porten la seva (`LICENSE-BAMA`), i la de Sparkle va dins de l'app (`LICENSE-Sparkle`) |

## Regles de seguretat (obligatòries)

L'app toca l'entorn de treball real d'en David. Cada Claude penja del procés de Warp, i un error obre
desenes de sessions o les tanca totes de cop.

**Sessions i finestres**

1. **No obris finestres de Warp ni sessions de Claude sense l'OK explícit d'en David, per a cada prova.**
   - Les proves de llançament es fan amb Warp i sessions reals, perquè en David ho vol així, però pas a pas.
     Abans de cada prova, digues-li quantes finestres i sessions s'obriran.
   - Sense OK no executis `open "warp://..."`, ni `claude` (excepte `--help` i `--version`), ni
     `claude agents` (pot engegar el supervisor).
   - Si executes el binari de Warp (`Warp.app/Contents/MacOS/stable`, `oz`), passa-hi sempre `--help` o
     una subcomanda. Sense arguments, obre l'app.
2. **No tanquis, reiniciïs ni forcis la sortida de Warp**, ni tanquis-ne pestanyes o finestres: es tancarien
   totes les sessions de Claude que hi corren. No matis mai cap procés de Claude. Si una prova demana
   reiniciar Warp o el Mac, ho fa en David.
   - **Única excepció (en David, 14/11/2026, 1.0.3): l'app** pot acabar el shell de la finestra buida que Warp obre en arrencar,
     només quan l'ha engegat ella mateixa amb l'URL de la primera finestra en aquella mateixa acció, i amb totes les condicions de
     `FinestraDeWarp.tria` (un sol shell desconegut, a `~`, sense fills, un shell i no `claude` ni `node`, començat en arrencar
     Warp…), tornant-les a comprovar just abans. Un sol SIGHUP, des d'un sol lloc (`ObreWarp.acabaShellDeLaFinestraDeWarp`; guarda
     `nomesLObridorAcabaElShellDeLaFinestraDeWarp`). Cap altra pestanya, finestra ni procés, i mai Claude. Tu no envies cap senyal
     a cap procés real, tampoc per provar-ho.

**Instal·lació i execució**

3. **No registris cap arrencada automàtica** (LaunchAgent, `SMAppService`, ítems d'inici de sessió) ni copiïs
   l'app a `/Applications` sense l'OK d'en David. Abans, digues-li com es desfà.
   - **Des de la 0.27.0 (D3),** l'app té un interruptor a la Configuració («Obre Warp Launch en iniciar sessió») que l'afegeix
     als ítems d'inici. Només l'activa en David, a mà; tu no l'activis ni el provis sense el seu OK. Es desfà amb el mateix
     interruptor o a Configuració del Sistema › General › Ítems d’inici de sessió.
   - **No publiquis cap versió a GitHub** (`scripts/publica.sh --aplica`): l'executa només l'autor, al seu terminal (decisió 6 de
     Sparkle; regla 12). La instal·la qui faci la comanda del README, i també posa al dia la recepta de Homebrew del tap (la rep qui
     faci `brew upgrade`).
   - **Des de la primera versió publicada amb Sparkle (la 0.33.0 o posterior), publicar arriba sol a tots els Macs en un dia i no es desfà.** Es para com diu `docs/disseny.md`,
     secció 11, apartat 7: `latest` torna a l'anterior, es reverteix la recepta i es publica una correcció amb una versió superior.
     Fins llavors (cap còpia no s'actualitza sola), es desfà en aquest ordre, perquè Homebrew no demani un zip que ja no hi és:
     `git revert <commit>` (el que diu l'script) en un clon del tap, i push; després, `gh release delete vX.Y.Z --repo
     David-Erra/warp-launch --cleanup-tag`.
   - Sparkle crea una tasca temporal de `launchd` a cada instal·lació (llegit a les seves fonts): no és un ítem d'inici ni un
     LaunchAgent permanent, i no l'ha de registrar cap codi nostre.
4. **No obris l'app** (`open "build/Warp Launch.app"`, `.build/*/WarpLaunch`) sense OK.
   - **Una prova d'actualització reinicia l'app:** l'OK ha de cobrir-ho, i has de dir quantes vegades. Cap ronda obre finestres de
     Warp ni sessions de Claude (`docs/disseny.md`, secció 11, apartat 8).
   - Del CLI, sense OK només pots executar ordres de lectura: `--versio`, `llegeix`, i a la fase 2 `importa` sense
     `--desa` i `configuracio valida` (OK d'en David, 03/11/2026).
   - Tota ordre que obri finestres o escrigui fora del repo ha de tenir un mode de prova, i ha de ser el
     comportament per defecte.
5. **El prototip ja no és al repo** (07/11/2026): és a l'historial, al commit 114c97d. Per entendre'l, llegeix-ne el codi
   (`git show 114c97d:prototip/espai.py`). No el recuperis per executar-lo, ni amb cap subcomanda: `instal·la` el tornaria a
   instal·lar, `desa` escriu l'estat i `obre` obre Warp.

**Fitxers**

6. **`~/.claude/` és només de lectura**: transcripcions, `sessions/` i configuració. L'única excepció és la
   memòria d'aquest projecte, que gestiona Claude Code. Els hooks de Claude per a l'app només es poden
   injectar en cada llançament amb `--settings`, mai escrivint a `~/.claude/settings.json`.
7. **Els fitxers de Warp són només de lectura.**
   - `warp.sqlite` s'obre sempre en només lectura (`SQLITE_OPEN_READONLY`, o `?mode=ro` des del
     terminal), perquè Warp l'escriu en calent.
   - No toquis `~/.warp/` (`settings.toml`, `tab_configs/`, launch configurations, incloses les
     `espai-*.yaml` del prototip), ni les preferències de Warp.
   - **Única excepció (en David, 05/11/2026):** la línia `restore_session` de `[general]` a `~/.warp/settings.toml`, per
     activar la restauració de sessió una estona i poder llegir les finestres i els títols de Warp.
     - Només amb `scripts/warp-restauracio.sh`, i només amb l'OK d'en David per a cada vegada. L'script només canvia la línia:
       si no hi és, no l'afegeix (`desactiva` falla).
     - Abans, digues-li què passa mentre és activada: si Warp es tanca, restaura les seves finestres, i, amb Settings Sync,
       l'ajust arriba a les altres instal·lacions.
     - En acabar, torna-la a desactivar i comprova-ho amb `estat`, passat 1 s (Warp podria tornar a posar el valor d'abans).
   - **Segona excepció (en David, 05/11/2026, D19; 08/11/2026, decisió A): l'app** pot canviar o afegir aquesta mateixa línia i,
     si no hi són, la taula `[general]` o el fitxer `settings.toml` (mai la carpeta `~/.warp`), sola i sense OK per a cada vegada,
     només amb la carpeta de debò i el permís acceptat o migrat (`AjustRestauracio`, `RefrescWarp`). Cap altre codi ni cap altra
     línia. **Sense el fitxer, l'app el crea només amb Warp obert** (en David, 08/11/2026, ronda 5; a la 0.31.3, quan el Warp que
     corre ja té algun terminal), perquè Warp hi hagi passat abans els seus ajustos antics; amb Warp tancat, espera que s'obri.
     Mentre l'app és en marxa, l'ajust que activis a mà es torna a desactivar en 60 s: per fer servir l'script, primer surt de
     l'app.
   - **Tercera excepció (en David, 09/11/2026): l'app** crea la carpeta `~/.warp/launch_configurations` en fer «Obre», si no hi
     és (`FitxersLaunchWarp.escriu`, un sol `mkdir`, un sol nivell). Mai `~/.warp`: si no hi és, com fins ara, no s'obre res.
     Res si el camí o `~/.warp` són un enllaç o un fitxer. Només amb la carpeta de debò i el permís acceptat o migrat
     (`ConsentimentRestauracio.potCrearCarpetaDeWarp`); el CLI no la crea.
   - Quan arribi la fase 3, l'app només escriurà els fitxers que generi ella, amb una marca pròpia, i amb l'OK d'en David.
8. **`~/.config/espai-warp/` és només de lectura.** Hi ha la configuració i l'historial del prototip.
9. **La configuració JSON de Warp Launch és d'en David** (a `~/.config/warp-launch/`). Edita-la només si t'ho
   demana, i fes-ne còpia abans. Les proves fan servir sempre una ruta temporal.

**Canvis**

10. **Res de dependències noves sense acordar-ho:** ni paquets SwiftPM, ni eines de Homebrew, ni llibreries fora de macOS.
    L'única acordada és Sparkle (fila del 07/11/2026, decisió 6), amb la versió exacta: pujar-la és un canvi més d'aquesta regla.
11. **Canvis de format amb migració.** La configuració porta un camp de versió. Si el format canvia, cal
    escriure una migració que no perdi dades i demanar l'OK abans. Amb les actualitzacions automàtiques, una migració arriba a
    tothom sense que ningú ho decideixi: cap canvi de format sense que la versió anterior en sàpiga llegir el resultat o recuperar
    la còpia.

**Clau de signatura de les actualitzacions**

12. **Cap agent no crea, llegeix ni fa servir la clau EdDSA de Sparkle.**
    - No executis `generate_keys` (sense arguments la crea; només `--help`), `sign_update` ni `generate_appcast` amb la clau real,
      ni `scripts/publica.sh --aplica` (decisió 6).
    - Tampoc cap ordre que llegeixi o busqui la seva entrada al clauer (`security find-generic-password`, `dump-keychain`…).
    - Les proves fan servir falsos, o una clau d'un sol ús en un fitxer temporal.
    - Si aquesta clau es perd sense còpia, cap instal·lació no es pot tornar a actualitzar sola (`docs/disseny.md`, secció 11, apartat 5).

**Sobre `.claude/settings.json`:** les regles `deny` es compleixen fins i tot amb
`--dangerously-skip-permissions`. Bloquegen dues coses:
- l'edició amb Edit/Write dels fitxers protegits (`~/.claude`, que no inclou la memòria; Warp; LaunchAgents;
  `espai-warp`; la configuració de Warp Launch, `~/.config/warp-launch/`);
- algunes ordres de Bash: `killall`, `pkill`, `osascript`, `launchctl bootstrap|load|enable|kickstart`,
  `claude agents`, les subcomandes d'`espai.py`, les eines de la clau de Sparkle, `publica.sh --aplica` i les ordres que llegeixen
  el clauer, `security find-generic-password` i `dump-keychain` (regla 12). La regla de `publica.sh` val per a tota l'ordre: un
  missatge o un text que porti tots dos trossos també queda bloquejat. Les de `security` comencen per l'ordre (amb `env`, `command`,
  `exec`, `PATH=` o una ruta al davant): parlar-ne en un `grep` passa, i `security find-identity`, que fa servir `build-app.sh`, també.
  Només afecten els agents, no l'autor al seu terminal. Tampoc no són un mur: una ordre indirecta (`bash -c`, una variable, un
  script) no hi coincideix, i la regla 12 s'ha de complir igualment.

**No cobreixen** l'escriptura amb altres ordres de Bash (`sed -i`, `cp`, redireccions) ni `open warp://`.
Aquestes regles s'han de complir igualment. `Edit(~/.warp/**)` es manté també amb l'excepció de la regla 7: l'únic camí
és l'script.

## Com treballar

- **Una prova per cada bug o comportament nou.** Les proves no llegeixen mai l'estat real de Warp ni de
  Claude: fan servir fixtures generats a la prova (una base SQLite de mostra, JSON de sessió falsos).
- **Commits petits a `main`, en català** (`feat: …`, `fix: …`, `docs: …`, `chore: …`).
  - Cada canvi funcional porta un bump de `VERSION` (semver) i de `WarpLaunch.versio`. Una prova comprova
    que coincideixen, i `build-app.sh` també.
  - Fes push a `origin` quan en David doni per bona una funcionalitat.
- **Les decisions obertes de `docs/especificacio.md` les pren en David.**
  - Planteja-les amb una recomanació, i no les donis per fetes.
  - Explica cada opció pel que passarà al seu Mac (què s'obre, què es trenca), no pel mecanisme.
- **Fets nous de Warp, de Claude Code o de l'entorn:** afegeix-los a `docs/fets-verificats.md` amb la data i
  com els has comprovat. Si un fet queda desmentit, corregeix-lo.

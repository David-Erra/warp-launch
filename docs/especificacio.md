# Especificació — Warp Launch

## Visió

En iniciar sessió al Mac, l'usuari recupera el seu espai de treball sense fer res: les mateixes finestres de
Warp, les mateixes pestanyes a les mateixes carpetes i, a cada pestanya, **la mateixa conversa de Claude
Code** on la va deixar. Com s'organitza tot això es decideix des d'una app, sense haver de recordar
cap configuració.

## Requisits (en David, 03/11/2026)

Per a en David, **una finestra de Warp és un grup de sessions** (pestanyes). No s'ha de confondre amb els
*tab groups* de Warp.

| # | Requisit | Fase |
|---|---|---|
| R1 | Llegir la configuració actual de Warp: finestres, pestanyes de cada finestra, nom de cada pestanya, carpeta i comanda amb què s'ha iniciat Claude Code | 1 |
| R2 | Que la configuració inicial de l'app surti d'aquesta lectura | 1–2 |
| R3 | Editor: crear, editar i esborrar finestres i pestanyes (nombre de finestres i de sessions per finestra). Arrossegar pestanyes d'una finestra a una altra. *Proposta:* també reordenar-les dins de la mateixa finestra | 2 |
| R4 | Per pestanya: carpeta d'inici, model, esforç, ultracode sí/no, continuar la conversa (**activat per defecte**) i nom fix de la sessió. *Proposta:* també «Claude sí/no», per a pestanyes que només són terminal | 2 |
| R5 | Obrir totes les finestres i pestanyes, cadascuna amb la seva sessió de Claude activa | 3 |
| R6 | Arrencar sola en iniciar sessió al Mac, sense intervenció. Què obre i si demana confirmació es decideix a D3 | 3 |
| R7 | Substituir la restauració pròpia de Warp, que s'ha de desactivar perquè no dupliqui pestanyes | 3 |
| R8 | Fer servir el CLI de Warp. Avui no n'hi ha cap que ho permeti: vegeu D10 | 1–3 |
| R9 | No duplicar mai una pestanya o sessió que ja està oberta | 3 |
| R10 | No sobrecarregar el Mac en obrir desenes de sessions (uns 500 MB cadascuna: 60 sessions són uns 30 GB) | 3 |
| R11 | Instal·lada a Aplicacions (`/Applications`), perquè surti a Apps com qualsevol altra app | 2 |
| R12 | Obrir a mà, des de l'editor, una finestra amb totes les seves pestanyes i les seves sessions de Claude | 3 |

## Decisions preses (en David)

| Data | Decisió |
|---|---|
| 03/11/2026 | **Nom:** Warp Launch. Comanda `warp-launch`, identificador `cat.davide.warp-launch` |
| 03/11/2026 | **Interfície:** app nativa SwiftUI |
| 03/11/2026 | **Format de configuració:** JSON (sense dependències), amb camp de versió |
| 03/11/2026 | **Ultracode:** interruptor independent de l'esforç. Exemple: `--effort high --settings '{"ultracode":true}'`. Només funciona amb models que l'admeten i amb els dynamic workflows activats; l'editor n'ha d'avisar |
| 03/11/2026 | **Configuració inicial:** es llegeix de Warp (finestres i pestanyes obertes) i de les sessions de Claude vives |
| 03/11/2026 | **Prototip `espai`:** desinstal·lat. L'app no pot dependre de res creat abans fora del repo, i tot el que es va fer abans s'ha de revisar |
| 03/11/2026 | **Proves de llançament:** amb finestres i sessions reals, pas a pas, i amb OK per a cada prova |
| 03/11/2026 | **Ordre:** lectura → editor → llançaments |
| 03/11/2026 | **Configuració de l'app (D8):** a `~/.config/warp-launch/` |
| 03/11/2026 | **Disseny de l'editor (D14):** les normes de la skill `mac-design` de BAMA (MIT), copiades al repo sense els passos que instal·len, obren o tanquen l'app |
| 03/11/2026 | **Carpeta arreglada d'una pestanya sense Claude:** Claude no s'activa sol; l'editor mostra un botó «Activa Claude» |
| 03/11/2026 | **Icona:** finestres en cascada (la del davant blanca, les del darrere translúcides) sobre fons índigo |
| 03/11/2026 | **Pestanyes sense Claude a la configuració inicial (D11):** s'hi activa Claude amb la plantilla `.habituals` (`--dangerously-skip-permissions`, ultracode i continuar). Les que són a `~` o a una carpeta que ja no existeix queden sense Claude fins que se n'arregli la carpeta. Les que ja tenen Claude conserven la comanda llegida. El mode de permisos és un camp de cada pestanya, que es pot canviar a l'editor. **Des de la 0.29.1, només en tornar a importar:** en una configuració nova, les pestanyes sense Claude queden només terminal (decisió 5 del 07/11/2026). **Des de la 0.30.3,** una configuració que encara no té cap pestanya també compta com a nova (decisió 9 de la fila del 08/11/2026). **Des de la 0.31.5, sempre:** també en tornar a importar (en David, 09/11/2026) |
| 07/11/2026 | **Plantilla de les configuracions noves (D11, revisada per en David):** per a una configuració nova (sense fitxer), la plantilla d'importar és la segura (`.perOmissio`): `claude` continuant la conversa, sense saltar els permisos ni ultracode. Les opcions es trien per pestanya (inspector) i a la plantilla (Configuració › «Pestanyes noves»). La configuració que ja existeix conserva la seva plantilla. Substitueix la plantilla `.habituals` de la decisió de dalt (0.28.0) |
| 09/11/2026 | **Cinc decisions de la 0.31.5 (en David).** <br>1. Si Warp i Claude no coincideixen en la carpeta d'una pestanya i Claude és viu, mana la de Claude, excepte si és `~` o no existeix. Avís a «Per revisar». «Lliga amb Warp…» compara totes dues carpetes. <br>2. Tornar a importar: les pestanyes sense Claude viu queden sempre «Només terminal» (revisa D11). <br>3. L'app crea `~/.warp/launch_configurations` en fer «Obre» si no hi és (regla 7): només aquesta carpeta i un sol nivell, res si el camí és un enllaç o un fitxer, i només amb la carpeta de debò i el permís. <br>4. Avís als fulls d'obrir i al README: tancar Warp pot deixar a mitges les feines en segon pla de Claude, i reobrir les pestanyes no les fa continuar. <br>5. Si Warp és a `~` i Claude és viu en una carpeta que ja no existeix, la pestanya es queda a `~` amb Claude desactivat i les opcions de la seva ordre, com les altres de `~` (precisa D11: «les que ja tenen Claude conserven la comanda llegida»): la conserven, però no s'engega a `~` |
| 04/11/2026 | **Com s'obre una finestra (D5):** amb una launch configuration temporal. Per obrir-la, l'app escriu un fitxer seu (`warp-launch-…yaml`, amb marca) a `~/.warp/launch_configurations/`, demana a Warp que l'obri (`warp://launch/<nom>`) i l'esborra. No en queda res a ⌃⌘L |
| 04/11/2026 | **Què vol dir «continuar» (D7):** cada pestanya reprèn la seva conversa exacta (`--resume <id>`). L'app recorda quina conversa té cada pestanya; si no ho sap, en comença una de nova (mai `--continue`, que podria agafar la d'una altra pestanya) |
| 05/11/2026 | **Els agents engeguen les feines en bypass (en David):** «Cal afegir-ho a l'app que els agents engeguin amb `--permission-mode bypassPermissions`». Les pestanyes en bypass fan que les feines noves del seu agent el portin; les que ja existeixen es desperten sense, per no fer còpies (`docs/disseny.md`, «Les feines de l'agent»). |
| 05/11/2026 | **Quina conversa es reprèn (D7, revisada):** sempre la més recent de la carpeta de la pestanya, amb `--resume <id>`, si no és viva ni la darrera d'una altra pestanya. Si no n'hi ha cap, la recordada; si tampoc, una de nova. Només compten les converses escrites al terminal (ni `claude -p`, ni Claude Desktop, ni les feines en segon pla) on Claude ha respost, i la més recent és la de l'últim missatge al terminal (0.22.2). Mai `--continue`, que no mira res d'això. Substitueix la decisió de sota |
| 04/11/2026 | **L'ordre que es mostra (D15):** fora `--continue` a l'inspector, «Copia l'ordre», la Configuració i el CLI. L'inspector diu a part quina conversa es reprendrà («reprèn 1b2c3d4e» o «nova»), i «Copia l'ordre» hi posa `--resume <id>` si el sap |
| 04/11/2026 | **Historial (D16):** les ordres que l'app fa escriure a Warp comencen amb un espai, perquè zsh no les desi (Warp obre zsh amb `HIST_IGNORE_SPACE`). Es comprova a la prova L2. **Desmentida a L1 (05/11/2026):** les ordres surten igualment a l'historial de zsh i a la taula `commands` de Warp (`docs/fets-verificats.md`). **L'autor ho accepta (11/11/2026):** no fa cap mal, i no se'n busca cap altra manera |
| 04/11/2026 | **CLI (D17):** `warp-launch obre <finestra>` per defecte només mostra què obriria (mode de prova, regla 4). Amb una opció explícita, també obre la finestra; Claude no la fa servir mai sense l'OK d'en David. **05/11/2026:** amb l'app oberta, no fa res; si Warp és tancat, l'obre |
| 04/11/2026 | **Lectura periòdica (D18):** mentre l'app és en marxa, cada 60 s mira quina conversa té cada pestanya i ho desa a `estat.json` si ha canviat |
| 04/11/2026 | **Finestra ja oberta en part (D13):** abans diu quines pestanyes ja són obertes, i obre una finestra nova només amb les que falten |
| 07/11/2026 | **Per a altres usuaris (en David, 07/11/2026).** Vuit decisions per fer que l'app la pugui fer servir qualsevol: <br>1. **Signatura:** Developer ID d'Apple i notarització, en lloc de «Warp Launch Dev». Als Macs que ja la tenen instal·lada, el permís d'Arxius i carpetes i l'inici de sessió es tornen a activar un cop. <br>2. **Nom:** es manté «Warp Launch», amb l'avís de no afiliació. <br>3. **Idioma:** anglès i català, i els que porti Warp de sèrie (el 07/11/2026, la 0.2026.11.04 només ve en anglès: sense `.lproj` ni `CFBundleLocalizations`). Per defecte, el del sistema; a la Configuració es pot triar «el del sistema» o un idioma concret. El fitxer de configuració, el CLI, els documents i els commits no canvien. <br>4. **Restauració de Warp (D19):** igual per a tothom, però **amb el permís previ de l'usuari**. El primer cop, l'app explica per què ha de desactivar `restore_session` (i que Settings Sync ho porta als altres Macs). Si no hi està d'acord, l'app no es pot fer servir. <br>5. **Pestanyes sense Claude en importar** (configuració nova): només terminal, en lloc d'obrir-hi Claude. Les altres tres propostes (feines `--bg` sense bypass, bloquejar «Obre-ho tot» si no reconeix cap pestanya, avís de memòria), no. <br>6. **Actualitzacions amb Sparkle:** és la primera dependència externa, acordada per la regla 10. Serà la primera connexió a internet de l'app. <br>7. **Abast:** només Claude Code i Warp Stable. <br>8. **Excepcions limitades a la prova de guarda:** obrir la pàgina del permís a Configuració del Sistema, la xarxa de Sparkle i trobar Warp fora d'`/Applications`. Cadascuna en un sol fitxer, amb les adreces en una llista fixa, i una prova que demostri que fallen a qualsevol altre lloc. <br>També: es presenta com a «restaurar Warp i Claude després d'un reinici», i `prototip/` surt del repo. <br>**Fet (07/11/2026, sense provar a l'app):** la 4 a la 0.29.0; la 5 a la 0.29.1; trobar Warp fora d'`/Applications` (de la 8) i avisar de Warp Preview (de la 7) a la 0.29.2 i la 0.29.3; `prototip/` fora del repo (a l'historial, 114c97d); i, a més, un diagnòstic de només lectura (0.30.0). Detall, proves i el que queda per decidir: `docs/disseny.md`, secció 10. <br>**Precisades a la fila del 08/11/2026:** la 3, per la decisió 7 (al llançament, anglès i català), i la 4, per la decisió 1 (qui ja tenia configuració no veu la pantalla). **I a la de la ronda 4:** la 4, per la decisió A (el permís també cobreix afegir la línia si no hi és, i la pantalla ho diu). <br>**La 6 i la part de Sparkle de la 8 són al codi des de la 0.32.0, sense publicar i sense haver-les vist funcionar** (fila del 09/11/2026). De la 8, Sparkle no ha necessitat cap excepció de xarxa: a `Sources/` no n'hi ha cap crida, i un sol fitxer importa Sparkle. La pàgina del permís, encara no |
| 08/11/2026 | **Per a altres usuaris, el que quedava per decidir (en David: de l'1 al 7, rondes 1 i 2, 07/11/2026; del 8 al 12, ronda 3, 08/11/2026).** El codi les cita pel número («decisió 3», desinstal·lar; «decisió 4», les dues còpies): no són les vuit de la fila del 07/11/2026. <br>1. **Permís de la restauració, només als nous:** qui ja tenia configuració (`migrat`) no veu la pantalla. Com ja feia la 0.29.0. <br>2. **A la pantalla del permís, Retorn accepta** («Accepta», botó per defecte). Escapada no fa res, perquè «Surt de Warp Launch» tanca l'app. **0.30.3.** <br>3. **Desinstal·lar:** Configuració › General › «Restaura Warp i surt…» treu l'app dels ítems d'inici, torna `restore_session` com era (activat, el de sèrie, si no se sap), retira el permís i surt; el README explica com desinstal·lar-la. **0.31.0.** Substitueix el «Warp queda sense restauració fins que l'activi a mà» de D19. <br>4. **Dues còpies de Warp Stable, arreglat abans de convidar ningú:** compta el Warp obert, reconegut pels processos. **0.31.1**, amb el cas sense cap Warp: ho diu i no proposa obrir res. <br>5. **Warp Preview obert i Stable tancat:** no s'obre res, com ja feia la 0.29.2. <br>6. **L'historial del repo públic es queda com és.** <br>7. **Idiomes del llançament: anglès i català.** Per fer. <br>8. **Tancar la Configuració amb la pantalla del permís fa sortir de l'app,** com tancar l'editor. **0.30.3.** <br>9. **«Comença en blanc» i després «Torna a importar-ho tot de Warp»:** una configuració sense cap pestanya s'importa com una de nova (les pestanyes sense Claude, només terminal). **0.30.3**, també al CLI. <br>10. **Importar amb Warp tancat i sense configuració:** totes només terminal, com ja feia la 0.29.1. <br>11. **La Configuració, de mida fixa per pestanya,** com a macOS: com ja feia la 0.30.2. <br>12. **A «Pestanyes noves», la secció que es diu igual perd el títol.** **0.30.3.** <br>A més, a la 0.30.3, tres textos que enganyaven (el full d'importar i el diagnòstic amb una carpeta de prova, i la versió de Claude Code al diagnòstic). **Res de la 0.30.3 a la 0.31.1 no s'ha vist a l'app.** Detall: `docs/disseny.md`, secció 10. <br>**Precisada a la fila de la ronda 4 (08/11/2026):** la 3, per la decisió A (si no hi havia la línia, en desinstal·lar hi queda `restore_session = true`) |
| 08/11/2026 | **Per a altres usuaris, ronda 4 (en David, 08/11/2026).** El codi la cita per la lletra («decisió A»). <br>A. **Sense la línia `restore_session`, l'app l'afegeix.** Warp només escriu els ajustos que s'han canviat, i de sèrie l'ajust val `true`: on ningú no l'ha canviat mai, `settings.toml` no té la línia (deduït, no vist per a aquest ajust: `fets-verificats.md`). Fins a la 0.31.1, l'app ho refusava, i no podia fer D19 a cap usuari nou. Ara, amb el permís acceptat (o migrat) i la configuració de debò, hi afegeix `restore_session = false` a `[general]`; si no hi ha la taula `[general]`, l'afegeix; si no hi ha el fitxer, el crea només amb això. La carpeta de Warp (`~/.warp`), no la crea mai. És la mateixa excepció de la regla 7 (D19), escrivint la línia en lloc de canviar-la. Desinstal·lar la deixa a `true`, com ve de sèrie. Més endavant es comprovarà amb un usuari de macOS nou què escriu un Warp net. **0.31.2.** **Precisada per la ronda 5 (fila següent):** el fitxer nou, només amb Warp obert. <br>B. **Quatre decisions petites, totes com ja feia l'app:** <br>1. Un Warp obert des de la Paperera no compta (0.29.3 i 0.31.1). <br>2. `retirat` va a `preferencies.json` sense canviar-ne la versió (1) (0.31.0). <br>3. Si algú esborra només `preferencies.json` i deixa `configuracio.json`, la migració el torna a donar per acceptat (0.29.0; el README diu d'esborrar tota la carpeta). <br>4. Una configuració amb només finestres buides compta com a «sense pestanyes» (0.30.3). <br>A més, a la 0.31.2, dos textos amb una carpeta de prova: «Lliga amb Warp…» diu per què no hi ha finestres, i sense cap Warp l'app diu que no n'hi ha (abans, «no trobo la base de Warp»). **Res de la 0.31.2 no s'ha vist a l'app.** Detall: `docs/disseny.md`, secció 10 |
| 08/11/2026 | **Per a altres usuaris, ronda 5 (en David, 08/11/2026): `settings.toml` nou, només amb Warp obert.** Precisa la decisió A. Si `settings.toml` no hi és, Warp Launch el crea només amb Warp obert; amb Warp tancat, espera que s'obri. Afegir la línia o la taula a un fitxer que ja hi és, com a la 0.31.2, també amb Warp tancat. **Per què:** en arrencar, si el fitxer no existeix, Warp hi passa una sola vegada els ajustos de les preferències de macOS (la migració); si algú el crea abans, Warp se la salta i aquells ajustos deixen de comptar (`fets-verificats.md`, codi públic de Warp, llegit i no vist). **Fet a la 0.31.3:** «obert» vol dir que el Warp que corre ja té algun terminal, perquè Warp només els crea després de la migració. Mentrestant, la restauració de Warp és la de sèrie (activada), sense cap avís: el menú de la icona ho diu amb una nota, el diagnòstic diu com és Warp ara i, amb Warp tancat, els fulls d'obrir diuen que Warp pot restaurar les finestres d'abans. A la mateixa versió: l'app no escriu `settings.toml` si ha canviat fa menys de 2 s (Warp el podria estar escrivint), importar i lligar diuen que Warp encara no ha desat res quan no en troben la base, i més guardes. **Res de la 0.31.3 no s'ha vist a l'app.** Detall: `docs/disseny.md`, secció 10 |
| 08/11/2026 | **Per a altres usuaris, ronda 6 (en David, 08/11/2026): el que quedava de la 0.31.3, totes com recomanaven les revisions.** El codi les cita amb la data o amb la ronda («decisió 2 d'en David, 08/11/2026», «decisió 7 (ronda 6)»): no són les dotze de la fila del 08/11/2026. <br>1. **Warp tancat i sense `settings.toml`:** «Obre a Warp…» i «Obre-ho tot…» continuen avisant que Warp restaurarà les finestres d'abans, sense Claude. No es demana d'obrir Warp primer, perquè no ho evita. **Ja era així** (0.31.3); a la 0.31.4, el text és en un sol lloc i té prova. <br>2. **Rellotge que va enrere:** una data de modificació de `settings.toml` del futur no bloqueja l'app; compta com a recent només de 2 s enrere a 2 s endavant. **0.31.4.** <br>3. **Si fa més de 5 minuts que l'app no pot desactivar l'ajust perquè `settings.toml` no para de canviar** («més tard» seguit), ho avisa al menú de la icona. **0.31.4**, comptats amb el Mac despert, i també quan no se'n pot saber el valor. <br>4. **Warp obert i sense la base:** el text diu «si Warp s'acaba d'obrir, torna-ho a provar d'aquí a uns segons». **0.31.4.** <br>5. **«Warp encara no s'ha obert mai…»** (sense la carpeta de Warp) surt al menú com a nota, sense el triangle d'avís, perquè no hi ha res per restaurar. **0.31.4.** <br>6. **Amb una carpeta de prova i sense la base de Warp, «Obre a Warp…» pot obrir pels processos,** en lloc de fallar. **Ja era així** (0.31.3); a la 0.31.4, amb proves. <br>7. **Els lectors de Warp deixen de tenir la ruta de debò per defecte** (com els de Claude a la 0.31.3), i la protecció dels permisos i atributs de fitxers val per a tot `Sources/`. **0.31.4**, sense cap canvi visible. <br>**Res de la 0.31.4 no s'ha vist a l'app.** Detall: `docs/disseny.md`, secció 10 |
| 09/11/2026 | **Tap propi de Homebrew, abans de notaritzar (en David, 09/11/2026).** L'app s'instal·la amb `brew install --cask david-erra/tap/warp-launch`, des del repo públic `David-Erra/homebrew-tap`, sense esperar el Developer ID. Mentre no sigui notaritzada, la recepta li treu la marca de quarantena perquè macOS la deixi obrir. `scripts/publica.sh` posa al dia la recepta a cada versió publicada. No substitueix les decisions 1 (Developer ID i notarització) i 6 (Sparkle) de la fila del 07/11/2026: quan arribin, la recepta canvia. Detall: `docs/disseny.md`, secció 10, «Homebrew». <br>El mateix dia, la 0.31.4 és a GitHub, i en David l'ha provada a l'app i en un usuari de macOS nou (ho ha dit ell): els «Res de la 0.3x no s'ha vist a l'app» de les files anteriors són d'abans d'aquesta prova |
| 09/11/2026 | **Actualització automàtica amb Sparkle 2.10.1 (l'autor, 09/11/2026: totes les recomanacions).** Precisa la decisió 6 de la fila del 07/11/2026. El codi les cita com «decisió N de Sparkle»: no són les de les altres files. <br>1. **Només actualitzacions signades amb la clau EdDSA,** des de la primera versió (`SUVerifyUpdateBeforeExtraction`). <br>2. **No es reinicia mentre es fa servir el Mac:** 2 minuts sense teclat ni ratolí. <br>3. **Només les versions publicades s'actualitzen soles:** les compilacions locals, mai. <br>4. **«Comprova ara» també baixa la versió,** si la ronda A surt bé. <br>5. **Editor oblidat obert:** només un avís al menú, passats 7 dies. <br>6. **`publica.sh --aplica` l'executa l'autor al seu terminal:** cap agent no publica. <br>7. **La pantalla del permís diu que l'app es connecta.** <br>8. **Comprova cada 24 h.** <br>9. **Encès de sèrie,** avisat a les notes i al README. <br>10. **No es publica per etapes.** <br>11. **Si les rondes B o E no surten netes, s'espera el Developer ID.** <br>12. **Repo públic d'un sol ús per a la ronda F.** <br>13. **Regles `deny` per a `generate_keys`, `sign_update` i `publica.sh --aplica`.** <br>**Res d'això s'ha vist funcionar.** Disseny, passos, proves reals i el que falta comprovar: `docs/disseny.md`, secció 11; fets: `docs/fets-verificats.md`, «Sparkle». <br>**Estat (09/11/2026):** al codi, de la 0.32.0 a la 0.32.5, sense publicar. Compila i passa les proves amb falsos; cap app no s'ha obert. La 4 es confirma a la ronda A, i la 11 es decideix per les rondes B i E. Falten les rondes A a F, la clau de l'autor i `Recursos/Actualitzacions.plist` (pas 11), la recepta amb `auto_updates true` (pas 12), publicar i la primera actualització real. La 13 s'ha ampliat amb `generate_appcast`, que també signa amb el clauer i no s'hi anomenava: es pot treure. **Ampliació de l'autor (09/11/2026):** també hi ha regles `deny` per a les ordres que llegeixen el clauer, `security find-generic-password` i `dump-keychain`; `security find-identity` no s'hi inclou, perquè el fa servir `build-app.sh`. Les còpies d'abans (0.31.4 o anteriors) necessiten una última actualització a mà. <br>**10/11/2026:** fetes les rondes A, B i C (en part); la D, la E i la F no es fan (fila del 10/11/2026) |
| 09/11/2026 | **L'autor activa l'actualització automàtica (09/11/2026, després de publicar la 0.31.5).** Vol dir fer el que falta de la fila anterior, en aquest ordre: les rondes A a F, la clau de signatura i `Recursos/Actualitzacions.plist` (pas 11), la recepta amb `auto_updates true` i `zap` (pas 12), publicar i la primera actualització real, també amb Homebrew. Fins llavors, no s'anuncia. <br>**No treu l'OK de cada ronda** (regla 4): cada una el necessita, amb una clau d'un sol ús. **La clau de signatura i publicar només els fa ell,** al seu terminal (regles 3 i 12). Si les rondes B o E no surten netes, s'espera el Developer ID (decisió 11 de Sparkle). Detall: `docs/disseny.md`, secció 11. <br>**10/11/2026:** les rondes s'acaben a la C, en part, i la D, la E i la F no es fan (fila següent). <br>**11/11/2026:** la clau (amb còpia en un gestor de contrasenyes), la 0.33.0 amb l'adreça i la part pública, la recepta i la publicació, fets. Falta la primera actualització real |
| 12/11/2026 | **Com es treu la 1.0.0 (l'autor, 12/11/2026, amb les recomanacions).** <br>1. **Ara, la 0.99.0:** el codi de la 1.0.0 sense notaritzar, publicada com una versió normal. Arriba sola a les còpies 0.33.0 (la primera actualització automàtica real). <br>2. **La beta la fa només la primera usuària,** amb la 0.99.0, que ja li arriba sola: no cal cap pre-release. <br>3. **Apple aquesta setmana:** el certificat Developer ID i el Team ID, i llavors la 1.0.0 notaritzada (`publica.sh` no publica la 1.0.0 sense). <br>4. **Les proves que queden, aquesta setmana:** el reinici amb «Obre-ho tot» (també la L5), la L2 i les altres llengües. L'alemany, «tot bé» segons l'autor el 12/11/2026 |
| 10/11/2026 | **L'autor no fa més rondes de Sparkle (10/11/2026, de nit, durant la C).** La C es queda en part (sense C7 ni C10), i la D, la E i la F no es fan: es passa a activar. Per tant, la decisió 11 de Sparkle ja no pot passar (la B va sortir neta i la E no es fa), ni la 12 (el repo de la ronda F). Resultat de la C: `docs/fets-verificats.md`, «Sparkle», secció 17; `docs/disseny.md`, secció 11 <br>**11/11/2026 (l'autor):** la regla «qualsevol canvi de Sparkle passa per les rondes A i C» del disseny deixa de demanar rondes: `publica.sh` en fa un avís només informatiu |
| 09/11/2026 | **Els dos menús, amb els mateixos noms (en David, 09/11/2026, 0.32.6).** «Fes que en el menu de l'app i en el menu contextual la mateixa funcio es digui igual.» «Torna a llegir Warp» passa a dir-se «Actualitza l'estat de Warp», i és també al menú Arxiu i al full d'importació. «Obre la finestra a Warp…» passa a «Obre a Warp…». El menú de la icona i la pantalla del permís diuen «Sobre l’app Warp Launch» i «Surt de l’app Warp Launch», els textos que macOS posa al menú de l'app. «Torna a importar-ho tot de Warp…» no canvia: és una altra funció, substitueix la configuració. |
| 03/11/2026 | **Elements gràfics:** la icona de l'app es genera amb nano-banana (API de Gemini), amb la skill `app-icon` de BAMA adaptada al repo (`.claude/skills/app-icon/`). La icona de la barra de menú i els botons de l'editor són SF Symbols. **06/11/2026:** la icona de l'app es dibuixa amb codi (`scripts/icona-dibuixa.swift`) |
| 29/11/2026 | **«Actualitza l'estat de Warp» posa al dia la configuració (l'autor, 29/11/2026; 1.0.5).** «Implementa que quan facis actualitza l'estat de warp es faci això que em proposes fer en manual. I s'actualitzi només les finestres que estan obertes. Les que estan tancades queden igual a warp launch. I vull que es conservi el nom de les finestres.» El que es feia a mà: afegir a la finestra de la configuració les pestanyes noves de la seva finestra de Warp i després «Lliga amb Warp…». El codi les cita com «decisió N» de la 1.0.5. <br>1. **Una pestanya tancada d'una finestra oberta, «la treu»:** la finestra queda igual que a Warp, amb les mateixes pestanyes i en el mateix ordre. ⌘Z o la còpia la recuperen. <br>2. **Una finestra de Warp sense cap pestanya de la configuració, «l'afegeix al final»,** amb el nom de la carpeta comuna com a la importació, únic. Una finestra només amb pestanyes a la carpeta d'inici i sense Claude, com la que Warp obre en arrencar, no. <br>3. **«S'apliquen sols»:** l'app canvia la configuració, la desa amb còpia d'abans i diu en una línia què ha canviat. ⌘Z ho desfà. <br>4. **El permís de macOS:** quan macOS no deixa llegir Warp, l'app diu també que, si l'interruptor ja és encès, cal treure Warp Launch de la llista d'Arxius i carpetes amb «−», tornar-ho a provar i tornar-lo a activar (`docs/fets-verificats.md`, «Com es dona el permís»: l'autor ho ha vist el 29/11/2026 amb la 1.0.4; el «−» ho arregla: l'autor, el mateix dia amb la 1.0.5). <br>5. **D21 d i e (l'autor, 29/11/2026, després de la proposta): «d. 1, e. 1», com ara.** Una finestra de la configuració partida en dues a Warp queda partida: la finestra de Warp de més entra com a finestra nova. Una finestra esborrada de la configuració hi torna a cada «Actualitza» mentre és oberta a Warp. <br>Disseny i casos límit: `docs/disseny.md`, secció 7, «Posar al dia amb Warp (1.0.5)». |
| 30/11/2026 | **Un indicador mentre «Actualitza l'estat de Warp» treballa (l'autor, 30/11/2026, amb la 1.0.6 a l'app; 1.0.7).** «Perque quan actualitzo l'estat de warp quan afegeixo una pestanya no actualitza. […] Ara he vist que si que actualitza, pero no veig el progrés. […] Afegeix un indicador de que esta operant.» (Els […] són dues captures de pantalla.) Va afegir una pestanya a Warp, va fer l'ordre des de l'editor i no va veure cap canvi; una estona després va sortir el bàner amb la pestanya nova. El com és de l'agent: mentre l'ordre treballa, un bàner de progrés a dalt de la llista, al lloc del del resultat (un indicador indeterminat, «Llegint Warp…» i «Pot trigar fins a uns 30 s.»; amb la revisió, també sense configuració, i sense poder obrir cap full que llegeixi Warp mentre dura), sense botons ni comptador; el menú de la icona diu «Warp: llegint…» durant tot el refresc; i el registre, quan comença i quant ha durat. Detall: `docs/disseny.md`, secció 7, «Posar al dia amb Warp», i secció 1, «Bàners». **A la 1.0.8,** la segona línia del bàner passa a demanar el gest que fa desar Warp (fila del 07/12/2026). |
| 07/12/2026 | **«Actualitza l'estat de Warp» quan Warp no desa (1.0.8): la prova del gest és de l'autor; la tria de l'opció, de l'agent.** Amb la 1.0.7, l'autor va fer l'ordre dues vegades des de l'editor i totes dues van acabar, al cap de 32,7 i 32,8 s, amb «Warp no ha desat les finestres a temps: la configuració no s'ha canviat. Si acabes de tancar alguna pestanya o finestra a Warp, espera 1 minut…», sense haver tancat res. La causa (`docs/fets-verificats.md`, 07/12/2026): Warp només desa les finestres quan hi passa alguna cosa, no quan l'app li ho demana, i l'autor era a l'editor. L'agent va proposar tres opcions i va recomanar la A: <br>A. Que l'app digui què passa i què cal fer: textos nous, i que la lectura sàpiga si Warp ha desat. <br>B. La A, i l'ordre queda pendent fins que l'usuari passi a Warp. <br>C. La A, i l'app passa Warp al davant un instant i torna. <br>L'autor va fer la prova del gest amb la 1.0.7 (13:20: l'ordre des de l'editor i, tot seguit, un clic a una finestra de Warp; acaba en 2,4 s, amb 2 finestres canviades) i va respondre: «Ara he fet la prova i si ha funcionat.» **No ha triat cap de les tres opcions explícitament.** L'agent ha implementat la A com a 1.0.8, sense provar-la a l'app; la B, la C i el que n'ha quedat fora són a D22 («Decisions obertes»). <br>**Revisió (mateix dia):** després d'una revisió amb verificació, l'agent ha fet sis correccions dins de l'opció A, sense cap decisió de l'autor i sense provar-les a l'app: (1) el clic a una finestra de Warp només es demana uns 2 s després de començar, quan Warp ja ha pogut notar l'ajust (un clic fet abans no desa res), i fins que s'acaba l'espera; (2) després d'una ordre que acaba bé, obrir una pestanya i repetir l'ordre sense tocar Warp ja no diu «espera 1 minut», sinó que Warp no ha desat; (3) quan Warp ha desat i encara no quadra, l'editor diu «La foto de Warp no quadra amb el que hi ha obert…» i no «Warp no ha desat les finestres a temps…», que contradeia l'avís del menú; (4) un espai que faltava al text coreà; (5) «mentre l'app llegeix» en lloc de «mentre llegeix»; i (6) proves que faltaven. No canvien l'opció ni en donen cap per triada. Queda per a l'autor, a més del que ja hi havia, si vol com és el text de quan no se sap si Warp ha desat («…a temps», D22 d) i, amb la segona revisió (08/12/2026), si el menú ha de callar l'«espera 1 minut» quan Warp ha desat i no sobren terminals (també a D22 d). Detall: `docs/disseny.md`, secció 7, «Posar al dia amb Warp», «Si Warp no desa», i secció 1, «Bàners». |
| 12/12/2026 | **Pestanyes de Codex (l'autor, 12/12/2026).** «Avui he creat la primera pestanya de warp que corre amb Codex de Open AI. Vull que afegeixis la funcionalitat per gestionar pestanyes de codex a warp-launch.» Quatre decisions de l'autor, triades entre opcions de l'agent (la recomanada, excepte la 3): <br>1. **Reprendre la conversa:** l'app reconeix una pestanya de Codex en importar i, en obrir-la, en reprèn la conversa (`codex resume <id>`), com amb Claude. <br>2. **Sense una conversa segura, la més recent de la carpeta** que no sigui viva ni d'una altra pestanya, com D7 amb Claude. <br>3. **Sempre sense permisos:** totes les pestanyes de Codex s'obren amb `--dangerously-bypass-approvals-and-sandbox` (el `--yolo` amb què les obre l'autor), sense cap opció per pestanya. <br>4. **La versió 2 del fitxer de configuració, només quan hi ha alguna pestanya de Codex:** sense Codex, el fitxer queda a la versió 1, com ara; amb Codex, una còpia antiga de l'app diu que el fitxer és més nou i no el toca (regla 11). Fets: `docs/fets-verificats.md`, «Codex» (12/12/2026). |

## Propostes tècniques (acceptades i fetes; es conserven com a referència)

- **App de barra de menú, amb una finestra d'edició.**
  - Si s'obre des d'Apps o del Finder, mostra l'editor. Si no, només sortiria la icona de la barra de menú i
    semblaria que l'app no s'ha obert.
  - Mentre l'editor és obert, l'app surt al Dock i a ⌘⇥. Quan es tanca, només queda a la barra de menú.
  - Icona pròpia, perquè surti bé a Apps. Es pot fer amb `iconutil`, que ja és al sistema.
- **macOS 26 o posterior.**
- **Construcció:**
  - SwiftPM, amb el core, l'app i la CLI separats.
  - Proves amb `swift-testing` (`scripts/test.sh`).
  - `scripts/build-app.sh` empaqueta el `.app`, signat ad hoc (des del 04/11/2026, amb el certificat «Warp Launch Dev», D12).
- **VERSION 0.1.0** per a l'esquelet de Warp Launch. Tindrà un versionat nou, separat del del prototip.

## Decisions obertes (les pren en David; porta-hi una recomanació)

- **D3. Arrencada en iniciar sessió. Decidit per en David (06/11/2026): el full, i un clic.** En iniciar sessió, l'app s'obre
  sola i mostra el full de «Obre-ho tot a Warp…» amb les finestres que falten, totes marcades; no obre res fins que s'hi fa
  clic. Descartats: obrir-ho tot sense preguntar (desenes de Claude sols a cada inici de sessió) i només una notificació.
  - Warp pot obrir-se sol en iniciar sessió, o no: al reinici de prova es va obrir sol encara que no era als ítems d'inici de
    macOS i, segons en David, l'opció de Warp («Start Warp at login») era desactivada; no se sap per què (`fets-verificats.md`). L'app no l'espera: el
    full surt de seguida i, amb Warp tancat, diu que l'obrirà amb el clic (0.27.2).
  - S'activa amb un interruptor a la Configuració (regla 3). `docs/disseny.md`, secció 9 (0.27.0).
- **D4. Obertura escalonada. Decidit per en David (05/11/2026): totes de cop,** sense tandes ni pauses («Obre-ho tot», 0.25.0).
  Si una finestra no s'obre o no es reconeix, les altres continuen, i el resultat ho diu al final. Al full, una casella per
  finestra, totes marcades. Risc acceptat: desenes de Claude alhora (uns 0,5 GB per sessió), i les pestanyes només de terminal de finestres
  diferents a la mateixa carpeta es poden confondre.
- **D6. Què fer amb el que hi ha a Warp.**
  - **La restauració de Warp (`general.restore_session`): decidit per en David el 05/11/2026, desactivada a mà**, perquè
    «aquesta app substitueix la funcionalitat que he desactivat».
    - Se sincronitza al núvol: afecta totes les instal·lacions de Warp del compte.
    - Conseqüència: Warp ja no desa les finestres a `warp.sqlite` (fets-verificats), i l'app sap què hi ha obert pels
      processos. No en veu les finestres ni els títols; per importar i lligar, des de la 0.23.0 en fa una foto (D19).
    - Conseqüència: **una pestanya feta a mà a Warp que no sigui a la configuració no torna mai.** Queda obert com
      resoldre-ho (per exemple, que l'app avisi de les sessions de Claude vives que no són a la configuració).
    - **Es pot activar una estona (en David, 05/11/2026):** per llegir les finestres i els títols de Warp i tornar-la a
      desactivar. Claude ho pot fer amb `scripts/warp-restauracio.sh` i l'OK d'en David per a cada vegada (regla 7).
- **D19. Que l'app gestioni `restore_session` sola (en David, 05/11/2026).** «Amb l'aplicació en marxa, aquest ajustatge per
  defecte deshabilitat. Amb l'aplicació parada aquest ajustatge per defecte habilitat. L'aplicació l'habilita i el deshabilita
  per actualitzar de forma periodica la informació.» Fets a `fets-verificats.md`. Fet a la 0.23.0, amb la regla 7 ampliada (OK d'en David, 05/11/2026). **Precisada per la decisió A
  (ronda 4, 08/11/2026):** si `settings.toml` no té la línia, l'app l'afegeix (i la taula `[general]` o el fitxer, si no hi
  són), amb la mateixa excepció de la regla 7 (0.31.2). **I per la ronda 5:** el fitxer, només amb Warp obert (0.31.3). Decidit:
  - **Quan l'app s'atura (decidit per en David, 05/11/2026): sempre desactivat,** també amb «Surt» i en apagar el Mac; només l'activen els
    refrescos de l'app. Canvia la frase inicial («amb l'aplicació parada, habilitat»), perquè si no Warp restauraria les finestres sense Claude.
    Si en David deixa de fer servir l'app, Warp queda sense restauració fins que l'activi a mà. **Des de la 0.31.0,** «Restaura Warp
    i surt…» la torna com era (decisió 3 de la fila del 08/11/2026); si no hi havia la línia, hi queda a `true` (decisió A, 0.31.2).
  - **Cada quant: només quan en David ho demana (en David, 06/11/2026, 0.27.3).** Abans (05/11/2026), cada 5 minuts. En un reinici, Warp va
    restaurar la foto sol, sense Claude: ara només es refresca amb «Actualitza l'estat de Warp», importar i lligar. Història: «cada 5 minuts», activat fins que Warp desi i com a màxim 30 s. Warp només desa si passa alguna cosa, i cada canvi va al núvol. A la
    prova de 60 s, va desar en menys de 5 s (`fets-verificats.md`).
  - **Què se'n fa (en David, 05/11/2026): «només guardar-ho, per si un dia la vull importar. La funció tornar a llegir Warp llegeix d'aquesta informació si Warp està parat, i
    llegeix de Warp si Warp està en marxa».** No s'ensenya sola, i obrir finestres no en depèn. Importar i lligar la fan servir igual.
  - **Activat a mà amb l'app en marxa (en David, 05/11/2026):** l'app el torna a desactivar en 60 s, cosa que també cobreix un valor antic del núvol de Warp.
  - **Si Warp no desa en 30 s (criteri de Claude, a revisar si cal):** la lectura es mostra amb un avís que diu quantes pestanyes i terminals hi ha, i en David decideix.
    **Des de la 1.0.8,** l'avís diu també si Warp ha desat o no, i què cal fer en cada cas (D22).
- **D20. Un nom fix per a cada sessió (`--name`).** El nom d'una sessió, que és la seva adreça, canvia a cada arrencada, i un agent que
  recordi el d'abans no arriba. L'opció ja existeix a la configuració (`nom`, que la importació només omple si la sessió venia de `-n`), i al Mac
  de prova cap pestanya no la fa servir. Recomanació: sí, amb el nom de la carpeta, però després de provar-ho en una pestanya.
  Fins ara, els missatges que fallen per un nom o un socket d'una arrencada anterior són pocs (`fets-verificats.md`).
- **D21. «Actualitza l'estat de Warp» posa al dia la configuració (1.0.5): les tries que no són a les quatre decisions del
  29/11/2026.** Les ha fet l'agent; el codi de la 1.0.5 fa la que diu «ara». **La d i la e, l'autor les ha decidit el 29/11/2026: la 1, com
  ara** (fila del 29/11/2026, punt 5). Queden obertes la a, la b i la c. `docs/disseny.md`, secció 7, «Posar al dia amb Warp».
  - **a. Una pestanya d'una finestra tancada que segur que és en una altra finestra de Warp** (l'has arrossegada a una altra finestra
    de Warp i després n'has tancat la seva). Se sap segur per la marca del seu Claude, el pane o el shell
    d'`estat.json`. 1, ara: **passa a la finestra oberta**, i la tancada la perd; si era l'única, la tancada queda buida, amb el seu
    nom. 2: la tancada queda igual i la pestanya de Warp entra com a nova a la finestra oberta; la mateixa carpeta queda dues
    vegades a la configuració, i «Obre-ho tot», després d'un reinici, l'obriria dues vegades. **Recomanació: la 1**, perquè la
    configuració diu on és cada pestanya i cap no surt dues vegades; ⌘Z o la còpia la tornen. Ja fet, en tots dos casos: la
    conversa recordada sola (un `claude --continue` fet a mà en una pestanya nova) no treu res d'una finestra tancada.
  - **b. Els criteris febles (només el títol o només la carpeta), dins de la seva finestra:** ara la pestanya es queda, amb les
    seves opcions de Claude, com fa «Lliga amb Warp…» si no la desmarques; fora de la seva finestra, no valen. L'alternativa és
    donar-la per tancada i fer-ne una de nova amb les opcions de la importació. **Recomanació: com ara.**
  - **c. El botó «Actualitza l'estat de Warp» del peu del full d'importar** només refresca la previsualització, i no posa al dia
    la configuració (amb el full obert, el menú tampoc no la canvia). Es diu igual que l'ordre dels menús (regla de la 0.32.6) però
    no fa el mateix. 1, ara: es queda així. 2: un altre nom al botó («Torna a llegir Warp»). **Recomanació: la 1**: dins del full,
    llegir Warp és el que esperes, i el nom és el de la mateixa lectura.
  - **d. Una finestra de la configuració partida en dues a Warp** (per exemple, «Obre a Warp…» d'una finestra oberta en part, que
    obre les que falten en una finestra nova de Warp, amb l'avís «la finestra quedarà partida»). 1, ara: la finestra de Warp de
    més s'afegeix com a finestra nova, amb un nom posat per l'app («x»), i s'hi emporta aquelles pestanyes; després d'un reinici,
    la finestra s'obre partida. 2: si totes les pestanyes de la configuració d'aquella finestra de Warp són d'una mateixa finestra
    que ja té la seva, hi tornen al final; la finestra queda sencera, però no exactament com a Warp. Recomanació: la 2. **L'autor (29/11/2026): la 1.**
  - **e. Una finestra que has esborrat de la configuració torna a cada «Actualitza»** mentre és oberta a Warp (decisió 2: una
    finestra de Warp que no és de cap s'afegeix al final), i «Obre-ho tot» la tornaria a obrir. 1, ara: és així. 2: no afegir una
    finestra de Warp de la qual `estat.json` recorda totes les pestanyes com a esborrades de la configuració (`foraDesDe`, els 30
    dies que les guarda). 3: una opció per deixar fora una finestra. **Recomanació: la 2**: no demana res nou, i amb 30 dies n'hi
    ha prou perquè la tanquis a Warp. **L'autor (29/11/2026): la 1.**
- **D22. «Actualitza l'estat de Warp» quan Warp no desa (07/12/2026, 1.0.8).** Warp només desa les seves finestres quan hi fas
  alguna cosa (passar-hi des d'una altra app, canviar-hi de finestra). Si fas l'ordre i et quedes a l'editor, no desa, i l'app
  no pot saber quines finestres i pestanyes hi ha (fila del 07/12/2026). La 1.0.8 fa l'opció A, que ha triat l'agent: **l'autor
  ha provat que el gest funciona, però no ha triat entre les opcions.** Les correccions de la revisió del mateix dia també són
  de l'agent, dins de la A. Per decidir, totes quatre (la d, afegida amb la revisió):
  - **a. Com ha de funcionar l'ordre: A, B o C.**
    - **A, ara (1.0.8).** Mentre l'app llegeix, l'editor et demana un clic a una finestra de Warp. Des de la revisió, t'ho
      demana uns 2 s després de començar i no abans: Warp triga fins a 2 s a notar que l'app li demana que desi, i un clic fet
      abans el fa passar al davant sense desar res. Si el fas, la configuració queda al dia en uns segons (2,4 s a la prova de
      l'autor amb la 1.0.7, amb el clic fet tot seguit; esperant que l'editor t'ho demani, uns 2 s més). Si no, als 32 o 33 s
      et diu que Warp no ha desat i que ho tornis a provar passant a Warp. A Warp no s'obre, no es tanca ni es mou res.
      Continua depenent de tu: si no hi passes, falla, però dient per què. Quan surt la línia del clic, el bàner es fa més alt
      i la llista baixa una mica a mig llegir (no s'ha vist a l'app).
    - **B. L'ordre queda pendent fins que passis a Warp.** Si en 30 s no hi has passat, en lloc de l'error l'editor diu que
      queda pendent, i quan tornes a Warp l'app ho torna a provar sola. No has de recordar res. Però la configuració pot canviar
      minuts després, quan ja no mires l'editor; en tornar a Warp encara cal un altre gest, perquè el d'entrar-hi arriba abans
      que l'app hagi tornat a demanar el desat; la restauració de Warp queda activada més estones (uns 30 s per intent: si Warp
      es tanqués en una d'aquestes estones, en obrir-se restauraria les seves finestres, sense Claude); i l'app hauria de mirar
      quina app tens al davant, cosa que ara no fa mai (una excepció a la prova de guarda), i activar la restauració sense un
      clic teu (precisa D19, «només quan ho demana»). No s'ha escrit ni provat.
    - **C. L'app passa Warp al davant un instant i torna a l'editor.** Uns 2 s després de l'ordre, la finestra de Warp salta
      al davant i, unes dècimes després, torna l'editor; l'ordre acabaria en uns segons sense que facis res, i no s'obre ni es
      tanca res. És l'única que funciona sola. Però durant aquestes dècimes el teclat va a la pestanya activa de Warp, que pot
      ser una sessió de Claude: un Retorn o un ⌘W premuts en aquell moment hi arribarien. macOS no garanteix que l'editor torni
      al davant: si falla, et quedes a Warp. I cal una excepció teva a la prova de guarda (`NSRunningApplication`, avui prohibit
      a tot el codi de l'app: és la guarda que fa complir la regla 2, com l'excepció del SIGHUP del 14/11/2026) i una prova real
      teva abans de donar-la per bona: no obre cap finestra ni cap sessió, només l'ordre des de l'editor i des del menú de la
      icona, mirant que l'editor torni. No s'ha escrit ni provat.
    - **Recomanació: la A ara, i la C a part,** només després d'una prova real que mostri que l'editor torna sempre. La B, no:
      és la que té més coses a fallar i continua depenent que tornis a Warp.
  - **b. Quan Warp ja ha desat i encara sobra algun terminal** (per exemple, una pestanya tancada fa menys d'1 minut). 1, ara:
    l'app continua esperant fins al final (32 o 33 s), amb «Llegint Warp…» a l'editor (i, a sota, «Fes clic a una finestra de
    Warp.» fins al final, encara que ja l'hagis fet) i la restauració de Warp activada tota
    l'estona, i després et diu que esperis 1 minut. 2: surt uns segons després del desat i t'ho diu de seguida; la restauració
    queda activada menys estona, però una pestanya que s'estigués obrint just en aquell moment faria fallar una ordre que 2 s
    més tard hauria anat bé, i l'hauries de repetir. **Recomanació: la 2, amb un marge de 3 lectures** (uns 3 s) després del
    desat.
  - **c. «Substitueix» al full d'importar quan la foto de Warp no quadra amb el que hi ha obert.** 1, ara (codi llegit el
    07/12/2026): el full ensenya el que sortiria de la foto, amb l'avís a «Avisos de la lectura», i «Substitueix» queda actiu i
    és el botó de Retorn. Si el prems, la configuració passa a tenir les finestres de la foto: les pestanyes obertes que no hi
    són en queden fora (amb la foto del 07/12/2026, de 49 panes contra 56 terminals vius, les 7 obertes després). Abans de desar
    se'n fa una còpia, i ⌘Z ho desfà. 2: amb Warp obert i una foto que no quadra, «Substitueix» queda desactivat fins que
    quadri: cal «Actualitza l'estat de Warp» al peu del full i passar a Warp, o esperar 1 minut si acabes de tancar una
    pestanya. 3: queda actiu, i el text de sota diu quantes pestanyes obertes quedarien fora. **Recomanació: la 2** per a
    «Substitueix», perquè hi ha una configuració per perdre i Retorn el prem; «Crea», en una configuració nova, com ara, només
    amb l'avís. Amb Warp tancat, com ara: la foto és l'última que va desar, i el full ja ho diu.
  - **d. El text de l'editor quan no se sap si Warp ha desat** (afegida amb la revisió de la 1.0.8). Passa poc: quan la lectura
    s'ha tallat a mitges i Warp continua obert (per exemple, si Warp es tanca i es torna a obrir mentre l'app llegeix), i la
    foto no quadra amb el que hi ha obert. 1, ara: l'editor diu «Warp no ha desat les finestres a temps: la configuració no
    s'ha canviat.» (i, si hi ha més terminals que pestanyes desades, que esperis 1 minut), i el menú de la icona, «Warp no ha
    desat les finestres… torna-ho a provar i, mentre l'app llegeix, passa a Warp o canvia-hi de finestra.». Són dos textos
    diferents, i el de l'editor afirma una cosa que l'app no sap. 2: que l'editor hi doni el mateix consell que el menú
    (tornar-ho a provar passant a Warp), sense dir si Warp ha desat; seria un text nou en les 10 llengües. **Recomanació: la
    2**, sense pressa: és un cas rar, i el menú ja diu què cal fer. No s'ha canviat res.
    **També per decidir aquí** (afegit amb la segona revisió de la 1.0.8, 08/12/2026): quan Warp ha desat i no hi ha més terminals vius que
    pestanyes desades, el menú de la icona i els fulls d'importar i de lligar diuen igualment «Si acabes de tancar alguna
    pestanya o finestra a Warp, espera 1 minut i torna-ho a provar.», i l'editor no: allà esperar no arregla res, cal tornar
    a fer l'ordre passant a Warp. 1, ara: es queda així; si esperes el minut i ho tornes a provar, llavors el menú ja et
    demana que passis a Warp. 2: que el menú calli la frase quan no sobren terminals, com l'editor; seria un plural nou en
    les 10 llengües. **Recomanació: la 1** per ara, perquè és un cas rar i, passat el minut, el menú ja demana passar a
    Warp; la 2, només si es fa alhora que el text nou d'aquesta mateixa d. No s'ha canviat res.
- **D23. Pestanyes de Codex: les tries que no són a les quatre decisions de l'autor (12/12/2026).** Les ha pres l'agent, de
  manera provisional; s'apliquen per ara i les ha de confirmar l'autor:
  - **a. Revisada per l'autor el 14/12/2026 (1.1.10).** Abans (provisional, de la 1.1.0 a la 1.1.9): una pestanya que ja és
    a la configuració no canvia d'agent amb «Actualitza l'estat de Warp». L'autor, amb la 1.1.9 publicada: «He actualitzat i
    "actualitzar l'estat de warp" no llegeix be la configuració de les pestanyes de codex. Veuràs a la imatge que la pestanya
    de JDE CLI es de codex i a warp launch posa Claude després d'actualitzar.» (la pestanya era de Claude a la configuració i
    ara hi corria `codex --yolo`; el bàner deia «La configuració ja és igual que Warp»). **Ara:** una pestanya que ja és a la
    configuració i que es reconeix en una pestanya de Warp on el pane principal (`Importador.principal`, la b) té un agent
    viu passa a aquest agent. De Claude a Codex, el bloc `claude` es queda amb les seves opcions, desactivat, i Codex continua
    la conversa; de Codex a Claude, Claude s'activa amb les opcions que tenia (sense cap, les de sèrie; fins a la 1.1.11,
    les de la plantilla de pestanyes noves, que podien posar «Salta els permisos» sense que ningú ho triés), i les opcions de
    Codex es recorden a la memòria de l'editor (1.1.12). Compta com a canvi de la finestra («N pestanyes passades a un altre agent»), amb una nota a
    la pestanya, i el lligam desa a `estat.json` la conversa de l'agent nou (la de l'altre s'hi queda). Sense cap agent viu al
    pane principal (o només el terminal en diu un, sense la sessió), no canvia. «Lliga amb Warp…» no canvia l'agent (no toca
    la configuració): desa la conversa de l'agent que hi corre al costat de la de l'altre, i la posada al dia següent el
    canvia (`docs/disseny.md`, secció 2, «Importar, posar al dia i lligar pestanyes de Codex»).
    **Pregunta oberta a l'autor:** una pestanya «Només terminal» on ara corre un agent no canvia (com ja passava amb Claude
    des de la 1.0.5). 1, ara: es queda així; per tenir l'agent, «Obre-hi» a l'inspector. 2: que també passi a l'agent que hi
    corre. **Recomanació: la 1**, perquè «Només terminal» sovint és una tria (una pestanya on s'obre un agent a mà de tant en
    tant no ha de passar a obrir-lo sempre); la 2, si l'autor vol que l'ordre copiï sempre el que hi ha obert.
  - **b.** Una pestanya de Warp amb un pane de Claude i un de Codex: mana el primer pane, amb la nota de panes descartats.
  - **c.** Una pestanya de Codex pot triar «Continua la conversa» (si no, en comença una de nova), com Claude. No és cap opció
    de permisos: totes s'obren igualment sense permisos ni sandbox (decisió 3). A l'inspector des de la 1.1.6.
  - **d.** La plantilla de les pestanyes noves no pot ser de Codex: «Nova pestanya…» les fa de Claude (o només terminal), i
    després es pot triar Codex a «Obre-hi», a l'inspector (1.1.6).
  - **Totes quatre són al codi de la 1.1.0 a la 1.1.9** (12/12/2026), sense provar a l'app; la a, revisada per l'autor, a la
    1.1.10 (14/12/2026). Si l'autor en vol una altra, és un canvi petit: la a, a `PosadaAlDiaWarp.ambAgentViu`; la b, a
    `Importador.principal`; la c, el bloc de Codex de l'inspector; la d, la plantilla. **Recomanació: deixar la b, la c i la d
    com són** fins a la prova real, que dirà si fa falta canviar-ne cap.
  - **e. La prova real que falta (regla 1: només amb l'OK de l'autor, i mai en un repo de feina).** Res de Codex no s'ha obert
    mai des de l'app: l'ordre `codex resume --dangerously-bypass-approvals-and-sandbox <id>` (les opcions en aquest ordre),
    que la represa escrigui a la mateixa conversa guardada i no en comenci una altra, si Codex pregunta si confies en la carpeta
    en reprendre-la, i que el procés es lligui amb la seva conversa a 3 s o menys (el marge surt d'una sola observació).
    **Recomanació:** una sola prova L1 amb una carpeta de prova (`--config`) i una finestra d'**una pestanya de Codex en un repo
    personal** (1 finestra, 1 pestanya, 1 Codex; cap Claude): primer «Obre a Warp…» amb una conversa nova; després, tancar la
    pestanya a mà, fer «Actualitza l'estat de Warp» i tornar-la a obrir, que ha de reprendre la mateixa conversa; i
    `warp-launch diagnostica`, que ha de donar «codex-sessions» i «codex-version» bé. Si surt bé, `VersionsProvades.codex` es
    queda o s'hi afegeix la versió que hi hagi, i les decisions a–d es poden confirmar.
- **D9. Més control per pestanya.** Splits i panes, `--remote-control <nom>`, comandes prèvies, color.
- **D10. Com fem servir «el CLI de Warp»** (R8). Cap CLI de Warp no llista ni obre pestanyes: `oz` no ho fa,
  i `warpctrl` només és a les versions internes de Warp i no executa comandes (vegeu `fets-verificats.md`).
  - Recomanació: mentre no hi sigui, llegir els processos, o `warp.sqlite` (en només lectura) si Warp restaura la sessió, i
    obrir amb `warp://` (launch configurations).
  - Tornar-ho a mirar quan `warpctrl` arribi a Stable.
- **D12. Signatura i permís per llegir Warp.** A la prova 1 (04/11/2026), macOS 27 **va bloquejar** la lectura
  de les dades de Warp **sense preguntar**, i només va mostrar la notificació «Accés a les dades bloquejat»
  (fets-verificats, «Prova 1 de l'app»). El CLI hi pot llegir perquè macOS l'atribueix a Warp.
  - Opcions:
    1. **Permís només per a les dades de Warp:** a Configuració del Sistema › Privacitat i seguretat › Arxius i
       carpetes, activar l'accés de Warp Launch a les dades de Warp. Que hi surti l'interruptor no està verificat.
    2. **Accés complet al disc** per a Warp Launch: funciona segur, però l'app podria llegir tot el disc.
    3. **Certificat de signatura propi** (autosignat, al clauer d'en David, creat amb Accés a Claus): no fa res
       sol, però fa que el permís de l'opció 1 o la 2 no es perdi a cada compilació. Amb la signatura ad hoc,
       cada compilació és una app nova per a macOS i caldria tornar a donar el permís cada vegada.
  - Recomanació: la 3 i, un cop, la 1 (la 2 només si l'interruptor de la 1 no hi és). Es desfà esborrant el
    certificat a Accés a Claus, desactivant el permís i tornant `build-app.sh` a la signatura ad hoc.
  - **Decidit (en David, 04/11/2026): la 3 i la 1.** `scripts/build-app.sh` signa amb «Warp Launch Dev» si és al
    clauer (o amb `WARP_LAUNCH_IDENTITAT`), i si no, ad hoc amb un avís.

## Fases

1. **Lectura** (R1, R2, R8). **Feta: versió 0.2.0, 03/11/2026.** El que es va aprendre de la primera lectura real és a
   `fets-verificats.md`. La configuració inicial (R2) es crearà a partir d'aquesta lectura a la fase 2.
   - **Model de dades** a `WarpLaunchCore`, amb l'ordre `warp-launch llegeix [--json]`. Llegeix sempre en
     només lectura.
   - **Fonts:**
     - `warp.sqlite`: `windows`; `tabs` (títol i color); `pane_nodes` i `pane_leaves` (només
       `kind = 'terminal'`); `terminal_panes` (`uuid` i `cwd`); i `blocks.pwd`, de reserva quan el `cwd` és HOME.
       Els `id` de finestres i pestanyes canvien cada vegada que Warp desa: la clau és l'`uuid` del pane.
     - Sessions de Claude vives: `~/.claude/sessions/*.json`, més l'`argv` i l'entorn de cada procés.
       `WARP_TERMINAL_SESSION_UUID` lliga **només les sessions interactives** amb el seu pane; les `bg` hereten
       el del dimoni.
   - **Rutes:** abans de comparar-les, cal canonicalitzar-les totes (majúscules i symlinks).
2. **Editor** (R3, R4, R11).
   - Finestra SwiftUI per editar la configuració JSON, que es crea a partir de la lectura.
   - S'hi poden arrossegar pestanyes d'una finestra a una altra.
   - L'app s'instal·la a Aplicacions, amb l'OK d'en David. Per desinstal·lar-la, des de la 0.31.0: Configuració › General ›
     «Restaura Warp i surt…», esborrar-la i, si es vol, `~/.config/warp-launch/` (README.md, «Desinstal·lar»).
   - **Disseny i passos: `docs/disseny.md`** (03/11/2026).
   - **Feta el 06/11/2026:** passos 1 a 12 (la icona, a la 0.26.1) i prova 8 (0.26.0); en David dona per bona la icona.
3. **Llançaments** (R5–R7, R9, R10, R12). Es fa pas a pas, amb proves reals i l'OK d'en David a cada pas.
   1. Obrir a mà una finestra des de l'editor (R12). **Passos fets (0.15.0 a 0.24.0, 04 i 05/11/2026);** falten proves reals
      (L2, L5 i la del CLI `--obre`) i l'OK d'en David. Pla, passos i proves (L1 a L5) a `docs/disseny.md`, secció 7.
   2. Obrir tota la configuració. **Feta: 0.25.0 (D4), provada el 06/11/2026 amb la 0.26.0.** `docs/disseny.md`, secció 8.
   3. Arrencar sola en iniciar sessió, i substituir la restauració de Warp. **0.27.0 (D3), ara 0.27.3:** la restauració la gestiona
      l'app (D6, D19). **R7 encara no està comprovat:** en un reinici de prova, Warp es va obrir sol i va restaurar les
      pestanyes sense Claude, tot i que `settings.toml` deia `false`. Es mira al pròxim reinici, amb la 0.27.3. `docs/disseny.md`, secció 9.

## Pendents

- **Actualització automàtica (Sparkle), abans d'anunciar-la:** la primera actualització real, també amb Homebrew (amb la 0.34). **Fet l'11/11/2026:** pujar `main` i `auto_updates true` i `zap` a la recepta, publicar la 0.33.0 (l'autor) i treure del README que no és publicada.
  Les rondes de prova s'acaben a la C, en part (la D, la E i la F no es fan: fila del 10/11/2026). Fets: la clau de signatura (l'autor, 11/11/2026, amb còpia fora
  del Mac) i `Recursos/Actualitzacions.plist` amb l'adreça i la part pública (0.33.0). `docs/disseny.md`, secció 11.
- **Revisar tot el que es va fer abans:**
  - el codi i les proves del prototip (des del 07/11/2026, fora del repo: a l'historial, al commit 114c97d);
  - els fets marcats «(prototip)» a `fets-verificats.md`;
  - les configuracions de Warp que va generar.
- **Preguntes tècniques de la fase 1:**
  - Confirmar que l'`uuid` d'un pane es manté després d'un reinici (hi ha indicis forts). El reinici l'ha de
    fer en David.
  - Si `claude agents --json`, que la documentació presenta com la manera suportada de llegir l'estat de les
    sessions, és millor font que `~/.claude/sessions/`. Cal OK per provar-ho.
  - Si `claude --resume <id>` funciona des d'una altra carpeta. La documentació diu que sí; el prototip va
    veure que avisava.
  - Quins models admeten ultracode, perquè l'editor ho pugui validar.
  - ~~Si llegir el Group Container de Warp des de l'app fa sortir un avís de permisos de macOS.~~ **Resolt (04/11/2026):**
    no pregunta. macOS 27 denega l'accés i avisa un sol cop («Accés a les dades bloquejat», amb «Gestiona»); el permís es dona
    a mà a Privacitat i seguretat › Arxius i carpetes › Warp Launch.app (`fets-verificats.md`).
- **`--session-id <uuid>`:** permet crear una sessió nova amb un identificador triat per l'app. Pot ser la
  manera d'associar pestanya i conversa sense desar l'estat periòdicament.
- **Hook `SessionStart`:** dona el `session_id` a l'instant. Només es podria fer servir injectant-lo en cada
  llançament amb `--settings` (cal verificar-ho), mai escrivint a `~/.claude/settings.json`.
- **Pestanya d'un agent remot:** no té carpeta local (l'agent corre en un altre servidor). Potser ha de ser una pestanya amb `ssh`.

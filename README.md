# Frequenza

Simulatore tecnico-gestionale di operatore di telefonia mobile su mappa reale del mondo.
Godot 4.3 (GDScript, renderer GL Compatibility), per Windows, macOS e Linux.

## Il gioco

Fondi un operatore mobile in uno dei ~200 paesi del mondo, a partire dal 1995 (GSM), 2005 (3G),
2012 (4G) o 2020 (5G), e guidalo per 15, 25 o 35 anni, oppure senza fine.

- **Spettro**: GSM 900, DCS 1800, UMTS 2100, LTE 800/1800/2600, NR 700/3.6 GHz/26 GHz. Aste periodiche e refarming.
- **Rete radio**:
  - tralicci macro, siti su tetto e small cell;
  - propagazione Okumura-Hata sul terreno reale (ETOPO 2022) con morfologia e perdite indoor;
  - copertura calcolata sulla popolazione reale (GHSL 2020).
- **Capacità**:
  - TRX GSM dimensionati con Erlang B (2% di blocco);
  - portanti 3G/4G/5G;
  - sectorizzazione a 6 settori;
  - backhaul in ponte radio o fibra;
  - pianificazione automatica: capacità (con passaggio a fibra), copertura di città e zone popolate, sectorizzazione in blocco, densificazione accanto ai siti saturi, rollout per banda;
  - efficienza spettrale che evolve con l'epoca (R99→HSPA+, LTE→LTE-A, NR).
- **Mercato**:
  - tre segmenti (giovani, famiglie, business) con scelta logit su prezzo, minuti, dati, copertura, qualità e marchio;
  - penetrazione SIM storica, churn, rimodulazioni;
  - concorrenti con strategie diverse.
- **Operatori virtuali (MVNO)**: proposte di accordo all'ingrosso che portano ricavi ma occupano capacità; se la qualità crolla rescindono.
- **Economia**: conto economico realistico, con interconnessione a tariffe in calo, CAC, rete vendita, canoni, personale, IT, marketing, debito e dividendi.
- **Eventi storici**: ricaricabili, portabilità del numero, bolla dot-com, smartphone, crisi 2008, pandemia, crisi energetica. A questi si aggiungono eventi casuali come guasti, scioperi e maltempo.
- **Consiglio di amministrazione**: obiettivi annuali e fiducia; se arriva a zero vieni sostituito.
- **Fine mandato**: voto da E a S in base al rendimento annuo composto per l'azionista, più albo d'oro e 22 traguardi.
- **Espansione internazionale**: licenze in altri paesi, ciascuno con prezzi, costi e ritardo tecnologico propri.

## Scaricare e giocare (Release)

Dalla pagina **Releases** del repository scarica il pacchetto del tuo sistema e i dati del mondo (`Frequenza-…-data-world.zip`, circa 1,1 GB, uguale per tutti i sistemi).

| Sistema | Installazione |
|---|---|
| Windows | estrai `Frequenza-…-windows-x64.zip` in una cartella ed estrai lì anche i dati, così che accanto a `Frequenza.exe` ci sia `data/world/` |
| Linux | come sopra, accanto a `Frequenza.x86_64` (se serve: `chmod +x Frequenza.x86_64`) |
| macOS | estrai `Frequenza.app` e metti la cartella `data/world/` accanto all'app. Al primo avvio: tasto destro sull'app → Apri, perché la build non è firmata |

## Avvio dal sorgente

1. Genera i dati geografici, che non sono nel repository perché pesano circa 1 GB:
   ```
   python3 tools/worldgen/build_world.py
   ```
2. Apri il progetto con Godot 4.3, oppure da riga di comando:
   ```
   godot --path .
   ```

Comandi in gioco: spazio pausa, 1/2/3 velocità, F5 salvataggio rapido, F1 guida.

## Test automatici

| Comando | Cosa fa |
|---|---|
| `godot --headless --path . -- --simtest` | bilanciamento, Italia 1995→2001 |
| `godot --headless --path . -- --longtest --years 30` | partita completa automatica, fino al rapporto finale |
| `godot --headless --path . -- --perftest` | tempi della simulazione di rete |
| `xvfb-run godot --path . -- --autoshot --out shots` | scenario con screenshot di tutte le schermate |

## Build e pacchetti Steam

```
python3 tools/release/package.py            # Linux, Windows e macOS in build/
python3 tools/release/package.py --link     # come sopra, con i dati collegati invece che copiati
```

I dati del mondo vengono copiati accanto all'eseguibile (`data/world`); il pacchetto del gioco pesa circa 70-85 MB. Su macOS vanno in `Contents/Resources/data/world`.
Per la pubblicazione su macOS servono la firma e la notarizzazione Apple.
Se nella build è presente il plugin GodotSteam, i traguardi usano gli stessi identificativi di Steamworks.

## Fonti dei dati

ETOPO 2022 (NOAA) · GHSL 2020 (JRC, CC-BY 4.0) · Natural Earth · GeoNames (CC-BY 4.0).
I nomi degli operatori concorrenti sono inventati.

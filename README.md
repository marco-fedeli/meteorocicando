# MeteoRocicando

🇬🇧 [Read in English](README.en.md)

Un piccolo meteo per la **barra dei menu di macOS**, scritto in SwiftUI in un solo file.
Clic sull'icona: si apre un pannello con previsioni, radar e confronto storico, e si richiude da solo dopo 10 secondi (a meno che tu non interagisca).

<p align="center"><img src="docs/screenshot-it.png" alt="MeteoRocicando" width="380"></p>

Pensato per Busto Arsizio, ma puoi aggiungere altre città dal menu.

## Cosa fa

- **Barra dei menu:** icona e temperatura attuale. Colore azzurro sotto zero, arancione da 30°; puntino rosso se c'è un temporale o un rischio ghiaccio.
- **Adesso:** condizioni, temperatura percepita con etichetta di comfort, vento con direzione e raffiche, umidità, UV, qualità dell'aria (EAQI, PM2.5), alba e tramonto con conto alla rovescia, prossimo cambio di tempo.
- **Pioggia, polline, ieri:** una riga dice quando piove nelle prossime 24 ore e quanto (es. "Pioggia dalle 19 alle 23 · 4.8 mm"); accanto alla temperatura c'è il confronto con ieri alla stessa ora; se il polline è moderato o più alto compare la riga con i tipi più presenti (solo in Europa, in base ai dati di Open-Meteo; le soglie sono indicative).
- **Previsioni a 10 giorni:** pioggia, vento con direzione, umidità, gelo (minima ≤ 0°) e rischio ghiaccio (suolo ≤ 0,5° con umidità alta o pioggia), barra min–max, frecce di tendenza, festività italiane in blu. Clic su un giorno: dettaglio a fasce di 6 ore, numero della settimana.
- **Tre schede:** *Grafico* (24/48/72 ore, temperatura e pioggia con cambi di giorno), *Radar* (pioggia delle ultime 2 ore con zoom da ~600 a ~80 km) e *Confronto* (previsione contro lo stesso giorno dei 5 anni precedenti).
- **Più città:** menu a tendina in alto nel pannello, oppure clic destro sull'icona → Località.
- **Notifica serale:** dopo le 19, una volta al giorno, se domani c'è gelo, pioggia forte, vento forte, temporale o un grosso sbalzo di temperatura.
- **Offline:** senza rete mostra l'ultimo dato salvato.
- **Avvio al login:** clic destro → "Avvia al login".
- **Unità:** metriche (°C, km/h, mm, km) o anglosassoni (°F, mph, pollici, miglia). Partono in base alla regione del Mac; si cambiano con clic destro sull'icona → Unità.
- **Lingua:** italiano o inglese. Parte nella lingua del sistema; si cambia con clic destro sull'icona → Lingua.

## Requisiti

- macOS 13 o successivo
- Command Line Tools (`xcode-select --install`). Non serve Xcode.

## Compilare

```bash
git clone <questo repository>
cd meteorocicando
./build.sh
```

Crea `MeteoRocicando.app`. Per l'avvio al login copiala in `/Applications` (da altre cartelle macOS può rifiutare la registrazione).
L'app è firmata solo in modo provvisorio (ad hoc): se la scarichi già compilata, dovrai autorizzarla in Impostazioni di Sistema → Privacy e sicurezza.

## Opzioni da riga di comando (per provare)

```bash
MeteoRocicando.app/Contents/MacOS/MeteoRocicando --open --radar --zoom=7 --hours=48
```

`--open` apre il pannello da solo, `--radar` e `--compare` partono dalla scheda Radar o Confronto, `--zoom=N` (4–9) e `--hours=N` (24, 48, 72) scelgono zoom e intervallo.

## Fonti dei dati

- **[Open-Meteo](https://open-meteo.com/)**: previsioni, qualità dell'aria, storico e geocodifica. Gratuito per uso non commerciale, dati sotto licenza CC BY 4.0.
- **[RainViewer](https://www.rainviewer.com/)**: tessere del radar della pioggia.
- **Esri** (World Dark Gray Base e Reference): mappa di sfondo del radar. © Esri, HERE, Garmin, OpenStreetMap contributors. Verifica i termini d'uso di Esri prima di ridistribuire l'app o usarla in modo commerciale.

Le richieste di rete contengono le coordinate della città scelta (e il nome, per la ricerca). Non viene inviato altro.

## Licenza

[MIT](LICENSE)

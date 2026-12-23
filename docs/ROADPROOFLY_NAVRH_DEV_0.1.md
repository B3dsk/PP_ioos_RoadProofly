# RoadProofly – technický návrh (DEV 0.1)

> Stav: **NÁVRH / NEPROGRAMOVAŤ**. Tento repozitár je centrálnym miestom pre dokumentáciu a neskorší vývoj iOS aplikácie RoadProofly.

## Cieľ
iOS aplikácia pre bezpečné označovanie dopravných incidentov, získavanie záznamov z palubných kamier, archiváciu originálov a prípravu bezpečných kópií na zdieľanie. Prvá testovacia kamera: **70mai 3K**. Architektúra má podporovať ďalšie značky prostredníctvom oddelených konektorov. Kompatibilita jednotlivých funkcií sa musí reálne overiť.

## Potvrdené rozhodnutia
- Kombinovaný režim: značka incidentu + dostupné automatické rozpoznávanie + neskorší import videa.
- **Pripájanie ku kamere na začiatku jazdy.**
- Wi-Fi výpadok nesmie vymazať incident; lokálny záznam udalosti má prednosť.
- Počas jazdy minimálne ovládanie; sociálne zdieľanie a úpravy videí až po bezpečnom zastavení.
- Originál videa uchovať oddelene od zostrihaných a anonymizovaných kópií.
- Zatiaľ **bez implementácie a bez tvrdenia, že funkcie kamery sú overené**.

## 1. Wi-Fi správca
1. Na začiatku jazdy načítať profil zvolenej kamery, skontrolovať povolenia, GPS, úložisko a dostupnosť Wi-Fi.
2. Vyžiadať alebo obnoviť pripojenie len v medziach možností iOS; prvé pripojenie môže vyžadovať potvrdenie používateľa.
3. Po spojení overiť **odpoveď kamery**, nie iba prítomnosť Wi-Fi siete.
4. Zaznamenať stav: pripája sa / pripojená / obmedzené funkcie / odpojená / čaká na synchronizáciu.
5. Pri výpadku uložiť udalosti offline a obnovovať komunikáciu len keď to iOS umožní.
6. Žiadne garantované nepretržité Wi-Fi, prenosy či senzorové spracovanie na pozadí; fungovanie popri Waze vyžaduje testy na zariadení.

## 2. Trvalý rad incidentov
Každý incident musí byť **najprv lokálne uložený** s unikátnym ID, ID jazdy, UTC časom, lokálnym časom, GPS + presnosťou, zdrojom detekcie, kamerou, časovým posunom kamery a požadovaným video intervalom.

Stavy:
1. Zachytený.
2. Čaká na video.
3. Vyhľadáva súbory.
4. Sťahuje sa.
5. Overuje sa.
6. Bezpečne uložený / neúplný / chyba (s možnosťou opakovania).

Synchronizácia musí byť idempotentná: opakované pokusy nesmú duplikovať udalosti ani prepísať overený originál. Uchovávať dôvod chyby a čas posledného pokusu.

## 3. Získavanie videa
- Bežný incident: cieľový interval **20 s pred + 20 s po**; nehoda môže vyžadovať dlhší interval (napr. 120 s pred + 60 s po), ak ho záznam obsahuje.
- Vyhľadávať zdrojové súbory podľa času, počítať s delením videa na viac súborov.
- Najprv získať dostupné **nezmenené zdrojové súbory**, potom vytvoriť incidentný klip ako odvodenú kópiu.
- Overiť veľkosť, úplnosť, čitateľnosť a vypočítať SHA-256 uloženého originálu. Hash sám nedokazuje pravosť udalosti.
- Prerušený prenos neznačiť ako úspešný; pokračovanie od offsetu iba ak ho kamera podporuje.
- Ak zdroj nepokrýva celý interval, uviesť **neúplný záznam**.
- Nemažte jedinú existujúcu kópiu dôkazu; pred uvoľnením lokálneho miesta musí byť záloha preukázateľne dostupná.
- App nesmie tvrdiť, že vie chrániť záznam na SD karte kamery, pokiaľ konkrétna kamera takú funkciu nepodporuje.

## 4. Časovanie synchronizácie
- **Začiatok jazdy:** overiť kameru a schopnosti.
- **Počas jazdy:** uprednostniť záznam udalostí; minimalizovať prenosy a rušenie navigácie.
- **Po incidente:** založiť požiadavku na video; ochrana proti prepísaniu len ak ju kamera podporuje.
- **Po bezpečnom zastavení / po jazde:** stiahnuť čakajúce videá, overiť, pripraviť klipy.
- **Pri výpadku:** ponechať úlohy v rade.
- Potvrdené nehody majú vyššiu prioritu kvôli riziku prepísania karty.

**Otvorené rozhodnutie:** automatické sťahovanie po jazde vs. po potvrdení vs. hybrid podľa závažnosti.

## 5. Overenie 70mai 3K (nepotvrdené)
- Zistiť presné označenie modelu a verziu firmvéru.
- Otestovať zoznam súborov cez Wi-Fi a prístup bez oficiálnej aplikácie.
- Otestovať, či kamera pri prenose stále nahráva.
- Zistiť časovú presnosť, dĺžky a hranice segmentov.
- Otestovať prípadnú ochranu incidentného videa pred prepísaním.
- Pri nepodporovanom rozhraní zachovať plnohodnotný **manuálny import**.

## 6. Ďalšie plánované moduly (bez implementácie)
- Manuálne označenie incidentu, experimentálna detekcia prudkého brzdenia, nárazu a vyhýbacieho manévru.
- GPS, MapKit, časová os jázd a incidentov.
- Originálny dôkazový archív, incidentný report PDF, kontrola integrity.
- SOS režim po nehode; bez automatického volania na 112.
- Konfigurovateľná retencia a voliteľná súkromná cloudová záloha.
- Oddelená anonymizovaná verzia na zdieľanie; kontrola tvárí a ŠPZ, moderovanie a súhlas používateľa.
- Bezpečnostný režim počas jazdy: žiadne sociálne publikovanie ani editácia.
- Neskôr Android a konektory pre ďalšie kamery.

## 7. Akceptačné kritériá pre budúcu DEV implementáciu
- Incident je uložený aj bez Wi-Fi.
- Stav pripojenia odráža skutočnú komunikáciu s kamerou.
- Neúplný prenos nie je vykázaný ako dokončený.
- Originál zostáva nezmenený a jeho kontrolný súčet je zaznamenaný.
- Opakovaná synchronizácia nevytvára duplicity.
- Užívateľ vždy vidí, či video **naozaj existuje**.
- Správanie iOS na pozadí je zdokumentované podľa reálnych testov.

## 8. Najbližšie kroky – len plánovanie
1. Potvrdiť režim synchronizácie po jazde.
2. Spresniť model a firmvér 70mai 3K.
3. Navrhnúť databázové entity, stavový automat, bezpečnostný model a UX.
4. Pripraviť testovaciu maticu pre iPhone + Waze + kameru.
5. Až po výslovnom pokyne začať programovať.

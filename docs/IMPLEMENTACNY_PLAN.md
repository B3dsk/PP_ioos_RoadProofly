# RoadProofly – implementačné poradie a akceptácia

Stav: **AKTÍVNY VÝVOJ**, nie hotový produkt. Zdroj pravdy je funkčný kód a výsledky testov, nie iba prítomnosť tlačidiel.

## P0 – Stabilizácia
- [ ] Zostaviť aktuálny HEAD cez GitHub Actions, opraviť kompilátorové chyby.
- [ ] Zachovať import starých incidentov a originálov bez straty dát.
- [ ] Otestovať import, export, PDF a spustenie na iPhone.

## P1 – Viacznačkové kamery
- [x] Katalóg značiek a rozhranie konektorov.
- [x] Formulár Wi-Fi SSID a žiadosť iOS o pripojenie.
- [ ] Ukladať viacero profilov kamier; explicitný výber aktívnej kamery.
- [ ] Identifikácia modelu a overenie odpovede zariadenia; stav Wi-Fi != overená kamera.
- [ ] Pre každý konkrétny model zdokumentovať a implementovať podporovaný protokol, zoznam súborov, sťahovanie, časový offset a schopnosti.
- [ ] Fallback importu z Files/Photos pre nepodporované modely.
- [ ] Otestovať fyzickú kameru; 70mai 3K je prvý testovací model, nie jediný cieľ.

## P2 – Video incidentu
- [x] Import originálu a SHA-256.
- [x] Prvý export klipu s manuálne zadaným časovým offsetom (vyžaduje build a test).
- [ ] Automatické priradenie zdrojových segmentov podľa času incidentu.
- [ ] Korektne spracovať hranice viacerých nahrávok a neúplné úseky.
- [ ] Trvalý rad prenosov, opakovanie, overenie dokončenia a stavové hlásenia.

## P3 – Anonymizácia a zdieľanie
- [ ] Rozpoznanie tvárí a ŠPZ; rozmazávať všetky snímky odvodeného videa.
- [ ] Pred zdieľaním používateľovi ukázať výsledok a upozorniť na nezachytené objekty.
- [ ] Originál vždy ponechať oddelene a bez úprav.
- [x] Základ PDF reportu a exportu (vyžaduje build a test).
- [x] Blokovanie ShareLink počas aktívnej jazdy.

## P4 – Ochrana dát
- [ ] Nastaviteľná retencia so skutočným vykonaním, chránené incidenty nevymazávať.
- [ ] Prehľad obsadeného úložiska a bezpečné čistenie odvodených súborov.
- [ ] Používateľom vyvolaná záloha a obnova s kontrolou integrity; cloud až po výbere služby a povolení.
- [ ] Žiadne mazanie jediného originálu bez overenej zálohy.

## P5 – Detekcia a iOS na pozadí
- [x] Experimentálne kandidáty CoreMotion, potvrdenie používateľom (neoverené).
- [ ] Kalibrácia orientácie telefónu a falošných poplachov.
- [ ] Testy iPhone + Waze: foreground/background, Wi-Fi odpojenie, uzamknutá obrazovka, lokalizačné povolenia a batéria.
- [ ] Neprisľubovať systémové dvojité ťuknutie ani nepretržité získavanie videa na pozadí, ak ich iOS neumožňuje.

## P6 – Vydanie
- [ ] Úspešný build HEAD a IPA cez manuálny GitHub workflow.
- [ ] Reálne testy na iPhone; regresné testy uloženia, prehrania, ochrany originálu a zdieľania.
- [ ] Zdokumentovať presne podporované modely a obmedzenia.
- [ ] Až potom označiť verziu za hotovú.

## Pravidlá
- Značka v katalógu neznamená kompatibilitu jej kamier.
- Žiadne simulované úspešné pripojenie ani tvrdenie o overenom prenose bez testu.
- Nezverejňovať dôkazový materiál počas jazdy.
- IPA sa vytvára na vyžiadanie po integrácii; nie po každom commite.

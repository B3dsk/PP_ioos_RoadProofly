# RoadProofly

Natívna iOS aplikácia pre evidenciu dopravných incidentov a neskoršiu integráciu autokamier.

## Stav: DEV 0.1 – prvý zdrojový základ (neoverený build)

Implementované v zdrojovom kóde:
- SwiftUI rozhranie: spustenie/ukončenie jazdy, označenie incidentu, zoznam incidentov.
- Lokálne ukladanie incidentov do JSON (atomický zápis, ochrana súboru).
- Jedinečné identifikátory incidentov a jázd, čas, dostupná GPS poloha.
- Zreteľné označenie, že kamera zatiaľ nie je pripojená a video sa nestiahlo.

**Neimplementované:** priama integrácia 70mai, synchronizácia videí, import MP4, automatická detekcia, SHA-256 videa, PDF report, spoľahlivá prevádzka popri Waze a na pozadí. Žiadne z týchto funkcií nepovažujte za hotové.

## Ako zostaviť
1. Na Macu otvoriť Xcode a vytvoriť nový projekt typu iOS App (SwiftUI, Swift).
2. Do projektu pridať Swift súbory z priečinka `RoadProofly/`. Nahradiť predvolený súbor `App` naším `RoadProoflyApp.swift` (v targete smie byť len jedno `@main`).
3. V Info nastaveniach targetu pridať `Privacy - Location When In Use Usage Description` (`NSLocationWhenInUseUsageDescription`) napr. „RoadProofly používa polohu na zaznamenanie miesta dopravného incidentu.“
4. Vybrať iOS deployment target kompatibilný so `ContentUnavailableView` (iOS 17 alebo novší).
5. Zostaviť a otestovať na iPhone. **Tento kód zatiaľ nebol zostavený ani otestovaný na reálnom iPhone.**

## Dokumentácia
Pozri `docs/ROADPROOFLY_NAVRH_DEV_0.1.md`.

## Bezpečnosť
Počas jazdy nemanipulovať s telefónom. V tejto fáze nejde o aplikáciu garantujúcu uchovanie dôkazov z autokamery.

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

## Ako dnes spustiť DEV aplikáciu

### Možnosť A: Mac + iPhone (odporúčané pre reálny test)
1. Stiahnuť repozitár na Mac.
2. Nainštalovať Xcode z Mac App Store a XcodeGen (napr. `brew install xcodegen`).
3. V priečinku projektu spustiť `xcodegen generate`.
4. Otvoriť `RoadProofly.xcodeproj` v Xcode.
5. Pre target RoadProofly zapnúť **Signing & Capabilities → Automatically manage signing**, vybrať vlastný Apple Team a vypnúť projektové nastavenie `CODE_SIGNING_ALLOWED=NO` pre lokálny device build.
6. Pripojiť iPhone, vybrať ho ako cieľ a stlačiť Run. Pri prvom teste môže byť potrebné povoliť Developer Mode a dôverovať vývojárovi.
7. Pri štarte povoliť polohu. Testovať len na bezpečnom mieste, nie počas vedenia vozidla.

Na lokálne testovanie s bezplatným Apple ID môže stačiť osobný vývojársky tím v Xcode; dostupnosť a obmedzenia podpisovania určuje Apple. Distribúcia cez TestFlight typicky vyžaduje platené členstvo Apple Developer Program.

### Možnosť B: Mac + iOS simulátor
1. Otvoriť kartu GitHub **Actions → iOS build**.
2. Po úspešnom builde stiahnuť artifact **RoadProofly-Simulator-DEV**.
3. Rozbaliť `RoadProofly.app` a nainštalovať do spusteného iOS simulátora:
   `xcrun simctl install booted RoadProofly.app`
4. Spustiť aplikáciu cez ikonu v simulátore.

**Upozornenie:** balík pre simulátor nemožno nainštalovať priamo na fyzický iPhone. Workflow nevytvára podpísané IPA.

### Možnosť C: Len Windows
Zdrojový kód a GitHub Actions možno spravovať z Windows, ale natívne zostavenie a podpisovanie aplikácie pre fyzický iPhone vyžaduje macOS/Xcode alebo vhodnú vzdialenú Mac build službu. Bez podpisu nie je možné sľúbiť funkčné IPA.

## Čo testovať ako prvé
- Spustiť jazdu, označiť incident, ukončiť jazdu.
- Overiť, že sa incident zobrazí v histórii a zostane po reštarte aplikácie.
- Priradiť MP4 cez výber súboru a skontrolovať stav „Video priradené“.
- Otestovať import toho istého videa opakovane.
- Otestovať bez GPS a bez pripojenej kamery.

**Bezpečnostná poznámka:** v tejto fáze ide o lokálny DEV prototyp, nie o certifikovaný systém na uchovávanie dôkazov.

# RoadProofly pre iPhone

RoadProofly eviduje jazdy a incidenty a umožňuje priradiť video z autokamery. Vyžaduje iOS 17 alebo novší.

## Inštalácia cez Xcode

1. Na Macu s Xcode nainštaluj XcodeGen a CocoaPods.
2. V koreňovom priečinku spusti nasledujúce príkazy.

```sh
swift scripts/generate_app_icon.swift RoadProofly/Assets.xcassets/AppIcon.appiconset/AppIcon.png
xcodegen generate
pod install --repo-update
open RoadProofly.xcworkspace
```

3. V targete RoadProofly vyber v Signing & Capabilities svoj Apple Developer Team. Ak je identifikátor už obsadený, použi vlastný unikátny Bundle Identifier. Podpisový profil musí podporovať Hotspot Configuration a Access WiFi Information.
4. Pripoj iPhone, vyber ho ako cieľ a stlač Run. Ak si to iOS vyžiada, povoľ Developer Mode.

## Inštalácia cez Sideloadly

V GitHub Actions otvor úspešný beh **iPhone unsigned IPA (Sideloadly)**. Stiahni a rozbaľ artifact **RoadProofly-iPhone-DEV-unsigned-IPA**. Na počítači otvor IPA v Sideloadly, vyber pripojený iPhone a podpíš aplikáciu vlastným Apple účtom. Dostupnosť automatického pripojenia a čítania názvu Wi-Fi závisí od oprávnení výsledného podpisu.

## Prvá skúška

Na zaparkovanom vozidle spusti jazdu, označ incident a jazdu ukonči. Otvor incident, priraď MP4 zo Súborov a po opätovnom spustení skontroluj incident aj video. Pre spojenie s kamerou sa pripoj na jej Wi-Fi a povoľ aplikácii lokálnu sieť. Živý obraz vyžaduje dostupnú adresu streamu podporovanú konkrétnou kamerou. Zhoda názvu siete sama nepotvrdzuje prehrávanie.

## Priamy prenos z kamery

- **70mai CGI s potvrdením na kamere.** Na zaparkovanom vozidle pripoj iPhone k Wi-Fi kamery a povoľ lokálnu sieť. V Nastaveniach RoadProofly otvor **Spárovať a otvoriť album 70mai**, skontroluj IP adresu a potvrď párovanie fyzickým tlačidlom kamery. Pri ďalšom pripojení možno použiť párovanie z Kľúčenky. Album môže počas čítania pozastaviť nahrávanie. Po výpadku siete skontroluj stav nahrávania na kamere. Vyber video a incident, ku ktorému sa má originál uložiť. Aplikácia kontroluje počet prenesených bajtov voči údaju z kamery.
- **BlackVue s lokálnym indexom.** V časti **Album BlackVue alebo HTTP zoznam** vyber adresu albumu, prípadne oprav IP adresu podľa kamery. Načítaj nahrávky a priraď vybraný súbor k incidentu.
- **Živý obraz.** Na karte Jazda otvor živý obraz a zadaj lokálnu adresu RTSP, HLS alebo MJPEG uvedenú pre konkrétny model.
- **Kompatibilita.** Sprístupnené protokoly závisia od modelu a firmvéru. Komunikácia s fyzickou 70mai M310 Plus 3K ani s konkrétnou BlackVue zatiaľ nebola v tomto projekte potvrdená.

Referencie pre lokálne rozhrania: [70mai CGI](https://github.com/trunone/70mai_dashcam) a [BlackVue VOD](https://github.com/PhilRW/blackvue-download).

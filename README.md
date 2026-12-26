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

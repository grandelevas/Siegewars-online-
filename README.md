# SiegeWars Online

Grywalny prototyp natywnej gry iOS: gospodarka zamku, mapa 100×100, transport tragarzy, wojsko i oblężenie. Cały interfejs jest po polsku. Pełna specyfikacja znajduje się w [`docs/GDD.md`](docs/GDD.md).

## Co jest w prototypie

- Losowanie mapy 100×100 i postawienie zamku 6×6. Po postawieniu mapa zostaje na stałe.
- Katalog budynków z GDD, obrót o 90°, place budowy, ulepszenia, anulowanie i wyburzanie.
- 23 towary, osły, łańcuchy produkcji, magazyny, populacja, żywność i głód.
- Tragarze z wyszukiwaniem ścieżki A*, zapis JSON i nadrabianie offline.
- Baraki, szkolenie miecznika / włócznika / łucznika, zwiad, bitwa SpriteKit, ranking (miecz + 2 wieńce).
- Ukryte sterowanie prototypu w Ustawieniach: 1× / 10× / 60× oraz skok +1 h / +24 h.

Logika gry jest w pakiecie `Packages/SiegeWarsCore` (Foundation only) i działa na Linuxie oraz Apple.

## Uruchomienie lokalne

Wymagania: macOS, Xcode 16+, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
cd Packages/SiegeWarsCore && swift test
cd ../..
xcodegen generate
open SiegeWarsOnline.xcodeproj
```

Domyślne wartości:

- `BUNDLE_ID=com.grandelevas.siegewarsonline`
- `APPLE_TEAM_ID=4FKH5N5432`

## TestFlight przez GitHub Actions

1. W App Store Connect utwórz klucz API (Users and Access → Integrations → App Store Connect API) z rolą Admin albo App Manager. Zapisz Key ID, Issuer ID i plik `.p8`.
2. W repozytorium GitHub dodaj sekrety:
   - `ASC_KEY_ID`
   - `ASC_ISSUER_ID`
   - `ASC_PRIVATE_KEY` — pełna treść pliku `.p8`
   - `APPLE_TEAM_ID` — np. `4FKH5N5432`
   - `BUNDLE_ID` — np. `com.grandelevas.siegewarsonline`
   - `DISTRIBUTION_CERTIFICATE_P12_BASE64` — certyfikat Apple Distribution jako Base64
   - `DISTRIBUTION_CERTIFICATE_PASSWORD` — hasło pliku `.p12`
3. Opcjonalnie uruchom workflow **TestFlight** z akcją `bootstrap-signing`, aby utworzyć Bundle ID, certyfikat i profil.
4. Uruchom **TestFlight** z akcją `upload-testflight` albo wypchnij tag `v*`.
5. Po przetworzeniu builda w App Store Connect dodaj testerów TestFlight i zainstaluj aplikację na iPhonie.

Workflow CI uruchamia `swift test` na Linuxie i macOS oraz buduje aplikację na symulator iOS.

## Sterowanie

- Przeciąganie przesuwa kamerę, szczypanie przybliża mapę.
- Na starcie losuj mapę i wskaż miejsce zamku.
- **Buduj** otwiera katalog. Przed postawieniem można obrócić budynek.
- **Atakuj** uruchamia piaskownicę przeciwnika, zwiad i bitwę.

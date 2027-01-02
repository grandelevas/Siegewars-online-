# SiegeWars Online

Grywalny prototyp natywnej gry iOS: gospodarka zamku, mapa 100×100, transport tragarzy, wojsko i oblężenie. Cały interfejs jest po polsku. Pełna specyfikacja znajduje się w [`docs/GDD.md`](docs/GDD.md).

## Co jest w prototypie

- Losowanie mapy 100×100 i postawienie zamku 6×6. Po postawieniu mapa zostaje na stałe.
- Katalog budynków z GDD, obrót o 90°, place budowy, ulepszenia, anulowanie i wyburzanie.
- 23 towary, osły, łańcuchy produkcji, magazyny, populacja, żywność i głód.
- Tragarze z wyszukiwaniem ścieżki A*, wydeptywane ścieżki, brukowanie po ulepszeniu budynków, zapis JSON i nadrabianie offline. Nieużywane drogi z czasem zarastają; bruk niszczeje wolniej niż ziemia.
- Baraki, szkolenie miecznika / włócznika / łucznika, zwiad 3D z joystickiem i mgłą wojny, bitwa 3D, ranking (miecz + 2 wieńce).
- Doba wioski trwa 12 godzin: 6 h dnia i 6 h nocy, z zegarem, wiekiem wioski i oświetleniem 3D. W nocy cywile śpią: produkcja, transport i budowa stają, a animowane **Zzz** unosi się nad zamkiem i domami z mieszkańcami oraz nad cywilnymi miejscami pracy. Mury, bramy, wieże i baraki nie dostają dymka **Zzz**. Wojsko, zwiad i bitwy działają bez zmian.
- Pracownicy wychodzą z budynków do pracy: drwal rąbie tylko przy drzewie, rybak łowi przy brzegu, budowniczowie młotkują na placu, a tragarze i osły niosą widoczny towar.
- Ukryte sterowanie prototypu w Ustawieniach: 1× / 10× / 60× oraz skok +1 h / +6 h / +24 h.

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
2. App ID `com.grandelevas.siegewarsonline` i aplikacja w App Store Connect muszą już istnieć. Lane `bootstrap-signing` ich nie tworzy.
3. W repozytorium GitHub dodaj sekrety:
   - `ASC_KEY_ID`
   - `ASC_ISSUER_ID`
   - `ASC_PRIVATE_KEY` — pełna treść pliku `.p8` albo ten sam PEM zakodowany Base64
   - `APPLE_TEAM_ID` — np. `4FKH5N5432`
   - `BUNDLE_ID` — np. `com.grandelevas.siegewarsonline`
   - `DISTRIBUTION_CERTIFICATE_PASSWORD` — hasło, którym bootstrap zaszyfruje nowy plik `.p12`
   - `DISTRIBUTION_CERTIFICATE_P12_BASE64` — dodawany **po** bootstrapie
4. Uruchom workflow **TestFlight** z akcją `bootstrap-signing`. Lane tworzy **nowy** certyfikat Apple Distribution i nie unieważnia ani nie podmienia istniejących certyfikatów, w tym certyfikatu używanego przez Wakito. Pobierz artefakt `signing-bootstrap` i wklej zawartość `distribution.p12.base64.txt` do sekretu `DISTRIBUTION_CERTIFICATE_P12_BASE64`. Nie uruchamiaj bootstrapu drugi raz, gdy ten sekret już jest ustawiony.
5. Uruchom **TestFlight** z akcją `upload-testflight` albo wypchnij tag `v*`. Każdy upload dostaje `CFBundleVersion` wyższy od poprzedniego builda w App Store Connect.
6. Po przetworzeniu builda w App Store Connect dodaj testerów TestFlight i zainstaluj aplikację na iPhonie.

Workflow CI uruchamia `swift test` na Linuxie i macOS oraz buduje aplikację na symulator iOS.

## Sterowanie

- Przeciąganie przesuwa kamerę, szczypanie przybliża i oddala mapę. Dwa palce też przesuwają widok. Domyślna kamera jest odsunięta strategicznie, a pełne oddalenie pokazuje szeroki fragment mapy.
- Na starcie losuj mapę, ustaw podgląd zamku i zatwierdź miejsce. Puszczenie palca nic nie buduje.
- **Buduj** otwiera zakładki jak w przeglądarce i od razu pokazuje półprzezroczysty budynek. Złap zielony cień palcem i przesuń go; pusty teren przesuwa kamerę. **Obróć**, **Buduj** i **Anuluj** są na dolnym pasku. Przy każdej pozycji widać, ile takich budynków już stoi. **Kuźnia broni**, **Płatnerz** i **Łuczarz** są w zakładce **Wojsko**.
- **Mur** stawia się linią: wskaż początek i koniec albo przeciągnij palcem. Podgląd pokazuje cały ciąg, zielone wolne pola, czerwone zajęte oraz liczbę odcinków i koszt kamienia. **Buduj** kolejkuje wszystkie wolne segmenty naraz.
- Menu **Buduj**, **Kolejka**, **Zamek**, **Wojsko** i **Atakuj** jest pionowym paskiem przy lewej krawędzi. **Układ** i **Opcje** są w górnym HUD.
- **Edycja układu** jest jednym przyciskiem w HUD. Złap zamek, budynek albo mur palcem i przesuń za darmo, z obrotem i zatwierdzeniem. Po zaznaczeniu widać samą polską nazwę budynku.
- **Kolejka** pokazuje place budowy po lewej, a po prawej cztery kafelki: **Na start**, **Góra** (dokładnie o jedno miejsce), **Dół** i **Anuluj**. Plac na pozycji 1 dostaje materiały i budowniczych jako pierwszy.
- Ukończony budynek produkcyjny można **wstrzymać**. Pracownicy wracają do puli tragarzy, a nad budynkiem unosi się animowane **Zzz**. Gdy nie ma wolnych tragarzy, HUD i kolejka pokazują ostrzeżenie.
- Zaznacz zwiadowcę na własnej mapie, wskaż pole ruchu i włącz **Skradanie**. W lesie zwiadowca chowa się między drzewami.
- **Atakuj** uruchamia piaskownicę przeciwnika albo **Trening — Własna baza** (kopia wioski bez ruszania prawdziwego zamku), zwiad i bitwę. Odkrycia ze zwiadu zostają w bitwie jako przygaszona mgła. Edycja układu jest wtedy wstrzymana.
- W prawym górnym rogu jest minimapa terenu, budynków, jednostek i pola widzenia kamery. W zwiadzie i bitwie pokazuje też mgłę wojny.
- Nad placami budowy widać dostawy materiałów, procent ukończenia albo **Brak tragarzy**. Ukończone budynki bez pracownika albo surowca dostają małą plakietkę, a wstrzymane — animowane **Zzz**.
- Ranking w HUD to mały herb z pustymi miejscami na miecz i dwa wieńce. Zebrane elementy zapalają się złotem, a obok herbu widać liczbę zebranych znaków, także `0` na starcie.
- Ulepszenie zamku albo innego budynku od razu zmienia jego wygląd 3D. Panel budynku pokazuje, co da następny poziom.
- Wstrzymany budynek produkcyjny ma nad sobą animowane **Zzz**.
- Zaznaczona jednostka pokazuje polską nazwę roli i aktualne zadanie. Czerwony **×** zdejmuje zaznaczenie, a zielony znacznik ruchu znika po dojściu na miejsce. Budynki da się zaznaczyć także w nocy, gdy pracownicy śpią w środku.
- W fazie zwiadu lewy joystick prowadzi zwiadowcę po mapie przeciwnika, kamera podąża za nim, a mgła wojny odsłania teren. Prawe przyciski to Skradanie, Sprint, Zwiad i Powrót.
- Samouczek jest na razie wyłączony (`Catalog.tutorialEnabled = false`).
- Góry mają szlaki: wojsko i zwiadowca mogą nimi iść, a zasadzka w przełęczy daje premię do pierwszego ciosu.
- Magazyn nie ma limitu pojemności. Panel Zamku dzieli zapasy na zakładki **Surowce**, **Żywność**, **Transport**, **Wojsko** i **Statystyki**.

# Ustalenia dotyczące gry

## Założenia ogólne

- Gra ekonomiczna o zamku na Apple iOS.
- Tylko online, bez mapy świata.
- Rozgrywka w czasie rzeczywistym, bez tur.
- Ludzie i wojsko chodzą zwykłym krokiem, stawiają stopy na terenie i nie ślizgają się. Wolniejszy marsz wydłuża gospodarkę w naturalny sposób.
- Gracz buduje własną gospodarkę i prawdziwą armię na miarę możliwości swojej gospodarki.
- Każdy człowiek musi jeść i mieć kwaterę.
- Rozwój zamku ma trwać miesiące.

## Mapa i start gry

- Mapa gracza jest duża, wstępnie 100 na 100 pól.
- Każda mapa ma las, góry, wodę z rybami oraz złoża węgla, żelaza i złota.
- Losowy jest tylko układ mapy, a dostęp do zasobów jest taki sam dla każdego gracza.
- Zasoby są nieskończone, z wyjątkiem drzew. Po ścięciu drzewo znika, a leśniczy sadzi nowe.
- Przy pierwszym stawianiu zamku gracz może bez limitu losować nowy układ mapy.
- Gracz sam wybiera miejsce zamku i może postawić go dowolnie.
- Po postawieniu zamku mapa zostaje na stałe.
- Start gry ma samouczek, a gracz dostaje materiały potrzebne do jego ukończenia.

## Budynki i ustawianie

- Budynki gospodarcze można stawiać dowolnie, także poza murami.
- Odległość od źródła surowca zwiększa czas pozyskiwania.
- Drwal, leśniczy i myśliwy naturalnie stoją przy lesie. Kamień pozyskuje się z gór, a węgiel, żelazo i złoto z kopalni.
- Budynki mają rozmiary na siatce i można je obracać: małe 2 na 2, średnie 3 na 3, duże 4 na 4, zamek 6 na 6.
- Edycja układu ma jedno wejście w HUD. W tym trybie oraz przy stawianiu nowego budynku gracz łapie budynek palcem i przesuwa go po mapie. Zielony cień podąża za palcem, a na zajętym albo złym polu robi się czerwony. Przeciąganie pustego terenu nadal przesuwa kamerę. Obrót, potwierdzenie i anulowanie zostają na pasku.
- Segment muru zajmuje 1 na 1, brama 3 na 1, a wieża obronna 2 na 2.
- Mur stawia się linią od początku do końca. Podgląd pokazuje prosty albo narożny ciąg, wolne pola na zielono i zajęte na czerwono, a zatwierdzenie kolejkuje wszystkie wolne odcinki. Koszt kamienia rośnie z liczbą segmentów.
- Spichlerz, baraki, farma, hodowle i huty są dużymi budynkami. Większość budynków produkcyjnych jest średnia, a małe chaty i domy są małe.
- Robocza lista budynków ekonomicznych: zamek, spichlerz, budynki mieszkalne, baraki, leśniczówka, chata drwala, tartak, chata myśliwego, kamieniołom, kopalnia węgla, kopalnia żelaza, kopalnia złota, farma pszenicy, młyn, piekarnia, ujęcie wody, hodowla świń, rzeźnia, chata rybaka, huta żelaza, huta złota, mennica, kuźnia broni, płatnerz, łuczarz i hodowla osłów.
- Kuźnia broni robi miecze i włócznie. Płatnerz robi tarcze, zbroje i lekkie zbroje. Łuczarz robi łuki i strzały.

## Zasoby i produkcja

- Bazą jest wspólna lista towarów z The Settlers III, bez surowców rasowych, alkoholu i many.
- Nie ma tkanin, cegieł, wapna ani szkła.
- Narzędzia nie są osobnymi towarami, a pracownik nie potrzebuje konkretnego narzędzia.
- Towary to: kłody, deski, kamień, pszenica, mąka, chleb, woda, świnia, mięso, ryby, węgiel, ruda żelaza, ruda złota, żelazo, złoto, miecz, włócznia, łuk, tarcza, zbroja, lekka zbroja, strzały i pieniądze.
- Osioł jest osobnym zwierzęciem transportowym.
- Drzewo daje kłodę, kłoda daje dwie deski.
- Pszenica daje mąkę, a mąka i woda dają chleb.
- Świnia daje dwa mięsa. Mięso pochodzi też z polowania.
- Ruda i węgiel dają sztabkę żelaza albo złota.
- Złoto w mennicy daje pieniądze, wstępnie jedno złoto daje dziesięć pieniędzy.
- Hodowla świni zużywa cztery pszenice i cztery wody oraz trwa dziesięć minut.
- Produkcja osła zużywa cztery pszenice i cztery wody oraz trwa piętnaście minut.
- Podstawowe cykle produkcji trwają około jednej minuty, przetwarzanie jedną do dwóch minut, a broń i zbroje pięć do dziesięciu minut.
- Koszty wyposażenia wstępnie: miecz dwa żelaza i jeden węgiel, włócznia jedno żelazo, jeden węgiel i jedna deska, tarcza dwie deski i jedno żelazo, zbroja cztery żelaza i dwa węgle, lekka zbroja dwa żelaza i jeden węgiel, łuk dwie deski, paczka strzał jedna deska i jedno żelazo.

## Populacja, żywność i pracownicy

- Limit populacji cywilnej dają kwatery zamku oraz budynki mieszkalne.
- Zamek na poziomie 1 daje 6 miejsc, a kolejne poziomy 10, 14, 20 i 28. Mały dom daje 10 miejsc, średni 25, duży 50.
- Ulepszenie zamku zwiększa też HP w bitwie, załogę obronną i premię do produkcji wioski.
- Ukończony dom od razu zapełnia wolne miejsca mieszkalne nowymi mieszkańcami, aż do limitu pojemności.
- Nowi ludzie pojawiają się automatycznie jako wolni tragarze i budowniczowie.
- Pasek HUD **Ludzie X/Y** pokazuje liczbę osób przypisanych do budynków oraz całkowitą populację cywilną.
- Pracownik budynku zajmuje jedną osobę z limitu populacji.
- Przydział pracowników jest automatyczny według kolejności budowy.
- Automatyczny przydział wybiera wolną osobę z największym doświadczeniem w danym zawodzie.
- Pracownika nie można przenosić. Po zamknięciu albo wyburzeniu budynku wraca do wolnych ludzi z zachowanym doświadczeniem.
- Nieprzydzieleni ludzie automatycznie są tragarzami i budowniczymi.
- Budynek produkcyjny zwykle zaczyna z jednym pracownikiem, a ulepszenie dodaje kolejnych.
- Po dwóch pracowników na pierwszym poziomie mają farma pszenicy, hodowla świń, kopalnie, huty, kuźnia broni i tartak. Płatnerz i łuczarz zaczynają z jednym pracownikiem.
- Doświadczenie w zawodzie ma pięć poziomów i zwiększa szybkość pracy o 10% za każdy poziom powyżej pierwszego, maksymalnie o 40%.
- Doświadczenie rośnie z czasem pracy, także offline. Wstępne progi to drugi poziom po tygodniu pracy, trzeci po miesiącu, czwarty po trzech miesiącach i piąty po sześciu miesiącach.
- Każdy cywil i żołnierz zużywa na razie co dwie godziny jedną porcję żywności: chleb, mięso albo rybę, zamiennie.
- Woda jest tylko składnikiem produkcji, nie osobnym napojem.
- Żołnierze jedzą z tego samego zapasu co cywile. Utrzymanie żołnierza to tylko żywność, bez żołdu.
- Brak żywności obniża wydajność cywilów i wojska: po pierwszym pominiętym posiłku do 75%, po kolejnym do 50%, minimalnie do 25%. Nikt nie umiera ani nie odchodzi, a po nakarmieniu wydajność wraca od razu do 100%.
- Żywność jest głównym ograniczeniem utrzymania dużej armii.
- Skala na razie to 500 cywilów i 1000 żołnierzy, balans do sprawdzenia później.

## Transport i magazyny

- Towary są fizycznie noszone przez tragarzy z populacji.
- Tragarze, pracownicy, osły i zwiadowcy chodzą najkrótszą przejezdną trasą, z ruchem po skosie i omijaniem stromych gór. Stopy trzymają się terenu, a animacja kroków nadąża za prędkością ruchu.
- Ścieżki przyciągają ruch: bruk jest najtańszy w wyszukiwaniu trasy, potem wydeptana ścieżka i słaby ślad, a świeża trawa najdroższa. Wokół ukończonych budynków powstaje wydeptany fartuch, żeby sąsiednie budynki schodziły się na wspólną drogę.
- Farma pszenicy zajmuje 2×2. Starsze farmy 4×4 zostają na swoich polach. Rolnik sieje, uprawia i zbiera widoczne łany pszenicy wokół budynku, z pominięciem dróg, gór i wody.
- Ludzie wydeptują ścieżki: częsty ruch zostawia ślad w trawie, a stała ścieżka staje się `Wydeptaną ścieżką`. Gracz może ulepszyć odcinek ścieżki za kamień do `Brukowanej drogi`. Ulepszenie zamku brukuje ustalone ścieżki w promieniu około 7 pól, a ulepszenie innego budynku w promieniu około 4 pól. Ścieżka daje +10% prędkości, bruk +35%. Drogi nie powstają na stromych ścianach gór.
- Nieużywane drogi z czasem niszczeją: wydeptana ścieżka zarasta trawą, a bruk najpierw wraca do ziemi i dopiero potem znika. Ruch odświeża pole. Fartuch wokół budynku zostaje utrzymany, dopóki budynek stoi; po przesunięciu albo wyburzeniu zarasta jak zwykła ścieżka.
- Budynki, mury, las, góry i woda blokują przejście.
- Pracownicy surowcowi wchodzą do źródła: drwal, leśniczy i myśliwy do lasu, kamieniarz i górnicy w góry, a rybak i pracownik ujęcia wody nad brzeg. Pracownik chodzi do najbliższego drzewa, złoża albo brzegu i wraca z towarem do budynku. Na mapie 3D widać marsz i pracę: drwal rąbie tylko stojąc przy drzewie, rybak łowi przy brzegu, a budowniczowie pracują na placu po dostawie materiałów.
- W nocy (6 h) cywile śpią: produkcja, transport i budowa stają i wracają o świcie. Animowane Zzz unosi się nad zamkiem i domami z cywilnymi mieszkańcami oraz nad cywilnymi miejscami pracy, których pracownicy śpią. Mury, bramy, wieże i budynki wojskowe nie dostają dymka Zzz — wojsko nie śpi. Śpiący pracownicy nie przechwytują stuknięcia — budynek da się zaznaczyć dniem i nocą. Wojsko, zwiad i bitwy działają bez zmian.
- Gdy posadzone przez leśniczego drzewa dorosną, w nowym lesie pojawiają się jelenie i króliki, z limitem na skupisko.
- Tragarz bez osła niesie jeden towar. Tragarz z osłem niesie cztery towary i porusza się szybciej.
- Osły nie jedzą, nie mają limitu i są automatycznie przydzielane tragarzom.
- Hodowla osłów produkuje ciągle, aż każdy tragarz ma osła.
- Transport działa według kolejności zgłoszeń.
- Zamek jest początkowym centralnym magazynem. Towar trafia do budynku, który może go przyjąć, albo do spichlerza, a jeśli takiego budynku nie ma, trafia do zamku.
- Spichlerz przyjmuje wszystkie towary.
- Zamek, spichlerz i bufory budynków mają ograniczoną pojemność. Po zapełnieniu produkcja staje, także offline.
- Wszystkie towary zajmują wspólną pojemność magazynową.
- Wstępna pojemność to 1000 towarów w zamku, 1000 towarów w spichlerzu oraz bufor budynku 20 surowców i 20 gotowych towarów.
- Pojemność magazynów i buforów rośnie z ulepszeniem.
- Pieniądze są osobno w skarbcu zamku, a skarbiec nie ma limitu.

## Budowa i ulepszenia

- Budynki kosztują deski i kamień. Kłody służą tylko do produkcji desek.
- Wstępne koszty: mały budynek 20 desek i 10 kamieni, średni 50 desek i 30 kamieni, duży 100 desek i 60 kamieni, ulepszenia i zamek w setkach materiałów.
- Wolni ludzie stają się budowniczymi, a tragarze fizycznie donoszą materiały na plac budowy.
- Kolejka budowy ma priorytety. Gracz może przesunąć plac o jedno miejsce w górę albo w dół, wrzucić go na początek albo anulować. Budowniczowie i dostawy materiałów idą najpierw na plac o najwyższym priorytecie.
- Małe budynki budują się w minutach, duże i ulepszenia zamku w godzinach, a najwyższe poziomy nawet w dniach i tygodniach.
- Zwykłe budynki mają maksymalnie trzy poziomy. Domy to mały, średni i duży poziom. Zamek ma pięć poziomów.
- Ulepszać można wszystkie budynki. Panel budynku pokazuje dokładny przyrost następnego poziomu oraz koszt desek, kamienia i czas budowy.
- Leśniczy nigdy nie sadzi drzew na ustalonych, wydeptanych ścieżkach i brukowanych drogach.
- Ulepszenie budynku produkcyjnego zwiększa szybkość produkcji, pojemność buforów i liczbę pracowników.
- Ulepszenie domu zwiększa pojemność mieszkalną. Ulepszenie baraku zwiększa limit wojskowy. Ulepszenie spichlerza zwiększa pojemność magazynową. Ulepszenie zamku zwiększa pojemność magazynu i wytrzymałość w bitwie.
- Podczas ulepszenia budynek nie produkuje, a tragarze donoszą deski i kamień.
- Wyburzenie zwraca 50% desek i kamienia, trwa określony czas i wymaga budowniczych.
- Budowę albo ulepszenie można anulować i odzyskać doniesione materiały.
- Offline działają produkcja, budowa, ulepszenia, szkolenie, przyrost ludności, jedzenie, głód i doświadczenie pracowników, aż do osiągnięcia limitów albo zapełnienia magazynów.

## Wojsko i obrona

- Limit wojskowy tworzą baraki, osobno od limitu populacji cywilnej.
- Barak daje 50 miejsc wojskowych, a każde ulepszenie dodaje kolejne 50.
- Żołnierz powstaje w ramach limitu baraków i nie zabiera osoby z populacji cywilnej.
- Podstawowe jednostki to miecznik, włócznik i łucznik.
- Zestaw miecznika to miecz, tarcza i zbroja.
- Zestaw włócznika to włócznia, tarcza i zbroja.
- Zestaw łucznika to łuk, strzały i lekka zbroja.
- Szkolenie zużywa pieniądze i cały zestaw broni.
- Koszt szkolenia wstępnie to 50 pieniędzy i zestaw dla miecznika oraz włócznika, a 40 pieniędzy i zestaw dla łucznika.
- Szkolenie trwa pięć minut. W jednym baraku szkoli się jeden żołnierz naraz, a więcej baraków szkoli równolegle.
- Liczba jednostek w oblężeniu wynika z gospodarki. Wyszkolenie 100 łuczników daje 100 łuczników w oblężeniu.
- Segment muru kosztuje dwa kamienie, brama 20 desek i 20 kamieni, wieża 30 desek i 50 kamieni.
- Ulepszenie murów, bram i wież zwiększa wytrzymałość oraz liczbę miejsc dla obrońców i łuczników.
- Gracz wcześniej ustawia budynki, mury, wieże obronne i pozycje jednostek na własnej mapie, a układ jest przenoszony do meczu.

## Mecz i dobieranie przeciwnika

- Po naciśnięciu przycisku Atakuj gra szuka przeciwnika online.
- Obrońca musi zaakceptować mecz i zawsze może go odrzucić.
- Strony muszą się zmieniać: gracz raz atakuje, raz broni.
- Odrzucenie konkretnego meczu nie zmienia kolejności stron.
- Przeciwnik ma być online i nie może aktualnie walczyć. Wstępnie ma minąć co najmniej pięć minut od jego walki, dokładna zasada do doprecyzowania.

## Kamera i kierunek wizualny

- Gra łączy czytelną, stylizowaną grafikę 3D w duchu League of Legends: Wild Rift z widokiem strategicznym RTS.
- Kamera startuje dalej niż w MOBA, żeby gracz widział wioskę i okolicę bez mikroprecyzji.
- Przybliżenie i oddalenie, przesuwanie oraz obrót kamery w poziomie muszą być płynne i bezpieczne.
- Maksymalne oddalenie pokazuje szeroki, czytelny fragment mapy. Mgła i płaszczyzny odcinania są ustawione tak, żeby teren nie znikał przy pełnym oddaleniu.
- Sylwetki budynków i jednostek mają być ostre, a światło i kontrast czytelne na iPhonie w poziomie.

## Zwiad

- Zwiad jest osobną fazą przed atakiem.
- Mapa zwiadu jest mapą przeciwnika: zamek, mury, wieże, budynki i patrole, a nie stała arena MOBA.
- Gracz steruje zwiadowcą bezpośrednio, jak w League of Legends: Wild Rift.
- Lewy wirtualny joystick daje płynny ruch 360°. Kamera 3D płynnie podąża za zwiadowcą.
- Po prawej są okrągłe przyciski akcji pod kciuk w poziomie: Skradanie / ukrycie w lesie, Sprint, Zwiad / oznaczenie oraz Powrót z raportem.
- Nieodkryty teren mapy przeciwnika zaczyna w czystej mgle wojny. Ruch zwiadowcy odsłania teren w czasie rzeczywistym.
- Aktualny zasięg widzenia pokazuje żywe patrole i jednostki wroga. Wcześniej odkryty teren zostaje widoczny jako przygaszony, już zbadany obszar.
- Informacje ze zwiadu przechodzą do głównego ataku: odkryte budynki, mury, bramy i wieże zostają w przygaszonej mgle, a żywe jednostki wroga są ukryte, dopóki wojsko atakującego nie wejdzie w zasięg widzenia.
- W trybie solo można zrobić zwiad i atak na kopię własnej wioski (**Trening — Własna baza**) bez zmiany prawdziwego zamku.
- Zwiadowcy atakującego mogą przeniknąć do zamku. Po powrocie albo przekazaniu raportu ujawniają to, co zobaczyli.
- Obrońca obserwuje miasto i porusza tylko strażnikami.
- Złapani zwiadowcy tracą raport, a obrońca zdobywa częściowe informacje o atakującym.
- Umiejętności zwiadowców kupuje się za SP. Przykładowe umiejętności to gołąb albo kruk dający od razu mniejszą, częściową informację o mapie, przebranie, dodatkowe sterowanie i podwójny strażnik.
- Częściowy raport atakującego i informacje obrońcy mogą wystąpić jednocześnie.

## Tryb RTS

- Poza zwiadem zostaje budowa bazy, układ budynków, HUD zasobów / transportu / wojska oraz strategia armii.
- Zwiad i tryb RTS przełączają się czysto: baza zostaje na mapie gracza, a zwiad otwiera mapę przeciwnika.

## Bitwa

- Przygotowanie obrony odbywa się poza meczem.
- Atakujący stawia wcześniej wyszkolone jednostki podczas meczu, za darmo, poza murami w wyznaczonej strefie.
- Gracz może zaznaczać jedną albo kilka jednostek.
- Ludzie niebiorący udziału w walce chowają się w zamku.
- Wojsko maszeruje w tempie piechoty, z krokami zgodnymi z ruchem, a nie szybkim ślizgiem.
- Mecz kończy się po limicie czasu, po wyczerpaniu limitu jednostek albo po zniszczeniu wszystkich budynków.
- Po bitwie jednostki i budynki wracają do normalnego stanu. Zmieniają się tylko zasoby, pieniądze i doświadczenie.
- Zasoby są zabierane obrońcy, a ich ilość rośnie wraz z uszkodzeniami i zniszczeniami.
- Obrońca otrzymuje tylko doświadczenie, nie zasoby.
- Zniszczenie liczy się z całkowitego zdrowia: budynki, w tym mury i wieże, stanowią 75%, a jednostki obronne 25%.
- Dokładnie 50% zniszczenia się liczy.
- Żadna strona nie traci elementów rankingowych.

## Ranking

- Atakujący dostaje 0 elementów poniżej 50% zniszczenia, 1 element od 50% do poniżej 75%, 2 elementy od 75% do poniżej 100% i 3 elementy za 100%.
- Obrońca dostaje 3 elementy przy zniszczeniu od 0% do 25%, 2 elementy powyżej 25% do 50%, 1 element powyżej 50% do 75% i 0 elementów powyżej 75%.
- Pełny znak rankingowy to miecz i dwa wieńce laurowe.
- Pełny znak daje jeden punkt rankingowy.
- Ranking pokazuje ukończone znaki.
- Nadmiarowe elementy przechodzą na następny znak, który trzeba zebrać od nowa.

## Poziom gracza, SP i rozwój

- Obie strony zdobywają doświadczenie zależnie od wyniku bitwy.
- Doświadczenie podnosi poziom gracza.
- Gracz dostaje jeden SP za poziom.
- Gracz dostaje jeden SP tylko za zdobycie trzech elementów w jednym meczu.
- Jeden SP kupuje jedno rozwinięcie.
- Gracz może rozwijać ekonomię i pole bitwy swobodnie w obu kierunkach.
- Ocalone jednostki zdobywają własne doświadczenie, poprawiają zdolności bojowe i mają własne drzewko rozwoju.
- Szczegóły drzewek rozwoju są odłożone na później.

## Do doprecyzowania później

- Dokładna zasada pięciu minut przy dobieraniu przeciwnika.
- Dokładny przebieg i czasy akceptacji meczu oraz zwiadu.
- Zwycięzca po limicie czasu albo wyczerpaniu jednostek atakującego.
- Dokładny sposób liczenia łupu.
- Szczegóły drzewek rozwoju gracza, zwiadowców i jednostek.
- Technologia wykonania gry oraz ewentualne wersje poza Apple iOS.
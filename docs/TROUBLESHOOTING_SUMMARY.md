# Podsumowanie problemu z działaniem FinderNewFile

## Objaw
Po zainstalowaniu aplikacji za pomocą skryptu `./scripts/install.sh` w menu kontekstowym Findera (prawy przycisk myszy) nie pojawiało się podmenu **New File**, a rozszerzenie nie było widoczne na liście `pluginkit -m -v -p com.apple.FinderSync` ani w Ustawieniach systemowych.

## Przyczyna główna
Systemowy demon `pkd` (PlugInKit) odrzucał rozszerzenie Findera podczas rejestracji z powodu wyłączonego App Sandbox.

Komunikat z logów systemowych macOS (`pkd`):
```text
rejecting; Ignoring mis-configured plugin at [/Applications/FinderNewFile.app/Contents/PlugIns/FinderNewFileExtension.appex]: plug-ins must be sandboxed
```

### Dlaczego do tego doszło?
1. W pliku `Sources/FinderExtension/FinderExtension.entitlements` ustawiono:
   ```xml
   <key>com.apple.security.app-sandbox</key>
   <false/>
   ```
2. macOS wymaga, aby **każde** rozszerzenie typu App Extension (`.appex`), w tym rozszerzenia `FinderSync`, miało włączony App Sandbox (`com.apple.security.app-sandbox = true`). Bez tego `pkd` całkowicie ignoruje wtyczkę.
3. Skrypt `scripts/install.sh` nie zgłosił błędu, ponieważ polecenie `pluginkit -a` kończy się kodem wyjścia `0` nawet wtedy, gdy `pkd` odrzuci wtyczkę w tle.

## Wprowadzone poprawki

### 1. Włączenie App Sandbox i wyjątku zapisu dla rozszerzenia
Plik: `Sources/FinderExtension/FinderExtension.entitlements`

- Zmieniono `com.apple.security.app-sandbox` z `false` na `true`, aby `pkd` zaakceptował rozszerzenie.
- Dodano uprawnienie `com.apple.security.temporary-exception.files.absolute-path.read-write` ze ścieżką `/`, aby rozszerzenie działające w sandboxie (w dystrybucji lokalnej, poza Mac App Store) nadal mogło tworzyć pliki w dowolnych folderach otwartych w Finderze.

```xml
<dict>
	<key>com.apple.security.app-sandbox</key>
	<true/>
	<key>com.apple.security.temporary-exception.files.absolute-path.read-write</key>
	<array>
		<string>/</string>
	</array>
</dict>
```

### 2. Ujednolicenie ścieżki do folderu szablonów
Plik: `Packages/FinderNewFileCore/Sources/FinderNewFileCore/TemplateRepository.swift`

- W trybie sandbox wywołanie `FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)` zwraca katalog wewnątrz kontenera rozszerzenia (`~/Library/Containers/com.findernewfile.app.extension/Data/Library/Application Support/...`) zamiast rzeczywistego `~/Library/Application Support/FinderNewFile/Templates`, którego używa aplikacja główna.
- Zmieniono `defaultUserTemplatesDirectory()` tak, aby pobierała rzeczywisty katalog domowy użytkownika przez `getpwuid(getuid())` (z fallbackiem na `FileManager.default.homeDirectoryForCurrentUser`), dzięki czemu aplikacja główna i rozszerzenie Findera współdzielą ten sam folder szablonów.

## Weryfikacja po poprawce
1. Przebudowano projekt i uruchomiono testy jednostkowe (`./scripts/build.sh`) — wszystkie testy przeszły, a weryfikacja podpisu (`codesign --verify --deep --strict`) zakończyła się sukcesem.
2. Zainstalowano aplikację ponownie (`./scripts/install.sh`).
3. Potwierdzono rejestrację i aktywację wtyczki w `pluginkit -m -v -p com.apple.FinderSync`:
   ```text
   + com.findernewfile.app.extension(1.0.0) ... /Applications/FinderNewFile.app/Contents/PlugIns/FinderNewFileExtension.appex
   ```
4. Potwierdzono w logach systemowych, że Finder uruchomił rozszerzenie:
   ```text
   FinderNewFileExtension initialized; monitoring 2 root(s)
   ```

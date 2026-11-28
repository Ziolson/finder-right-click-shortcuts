# FinderNewFile — Product & Architecture Plan

## 1. Overview & Vision
**FinderNewFile** is a tiny, nearly invisible macOS utility that brings Windows-style **Right-Click → New File** creation to macOS Finder (Word `.docx`, PowerPoint `.pptx`, Excel `.xlsx`, Markdown `.md`, Text `.txt`, plus any user-added template).

**Core UX Principle ("Almost Invisible"):**
- **Zero Dock icon** (`LSUIElement = true`).
- **Zero Cmd+Tab presence**.
- **Zero menu bar clutter** — no persistent status bar icon, no always-running host process.
- Finder loads the lightweight `.appex` Finder Sync Extension on demand. Launching `FinderNewFile.app` manually is only needed for initial setup or quick access to the Templates folder, after which it exits cleanly.

---

## 2. Environment Findings
Inspected on the local Apple Silicon macOS development environment:

| Component | Detected Value |
| --- | --- |
| **OS** | macOS 27.2.1 (Build `26B131`) |
| **Architecture** | `arm64` (Apple Silicon) |
| **Xcode** | Xcode 27.2 (Build `27B52`) at `/Applications/Xcode.app/Contents/Developer` |
| **Swift** | Apple Swift 6.4.2 (`arm64-apple-macosx27.2.0`) |
| **XcodeGen** | `2.46.0` at `/opt/homebrew/bin/xcodegen` |
| **Python** | Python `3.15.0` at `/opt/homebrew/bin/python3` |
| **PluginKit** | `/usr/bin/pluginkit` |
| **Code Signing** | Local `Apple Development` identity (with ad-hoc `-` fallback) |
| **Workspace** | Initial project bootstrap |

**Implication:** We have the full native toolchain (`Xcode`, `xcodebuild`, `xcodegen`, `swift`, `python3`, `pluginkit`, and a valid `Apple Development` signing certificate). We can use `XcodeGen` (`project.yml`) for a clean, reproducible Xcode project, a local Swift Package for fast `swift test` unit tests, and Python stdlib for reproducible OOXML template generation.

---

## 3. User Stories & Acceptance Criteria

### US-1: Right-Click "New File" Submenu in Finder
> As a macOS user, I want to right-click inside any folder in Finder and see a **New File** submenu with common document types, so I can create files immediately without opening an app first.

**Acceptance Criteria:**
- Right-clicking empty space inside a Finder folder (or Desktop) displays a **New File** submenu.
- Right-clicking an existing item inside a folder also displays the **New File** submenu and creates the new file in that same containing folder.
- Default menu items include:
  1. Word Document (`.docx`)
  2. PowerPoint Presentation (`.pptx`)
  3. Excel Workbook (`.xlsx`)
  4. Markdown Document (`.md`)
  5. Text Document (`.txt`)
- Each menu item displays the native macOS file-type icon (16×16).

### US-2: Valid, Ready-to-Open Document Creation
> As a user, when I pick Word, PowerPoint, Excel, Markdown, or Text from the menu, I want a valid file created immediately in the current folder so I can open it with zero errors or repair warnings.

**Acceptance Criteria:**
- `.docx`, `.pptx`, and `.xlsx` files are valid OOXML ZIP archives containing the required XML parts and relationships, opening cleanly in Microsoft Office, Apple iWork, and LibreOffice without corruption warnings.
- `.md` and `.txt` files are valid UTF-8 text files.
- Newly created files are automatically selected in Finder so the user can immediately press `Return` to rename them.

### US-3: Safe Collision-Free Naming
> As a user, when I create multiple files of the same type in the same folder, I want automatic unique numbering so existing files are never overwritten.

**Acceptance Criteria:**
- First file is named e.g. `New Word Document.docx` (derived from template filename).
- Subsequent files in the same folder are named `New Word Document 2.docx`, `New Word Document 3.docx`, etc.
- Existing files are never overwritten or truncated (enforced atomically/safely).
- Read-only or non-writable directories fail gracefully without crashing Finder or the extension.

### US-4: User-Extensible Templates Folder
> As a user, I want to drop my own custom files (e.g., `Invoice.docx`, `Script.py`, `Notes.org`) into a Templates folder and see them appear automatically in the Finder right-click menu.

**Acceptance Criteria:**
- Templates live in `~/Library/Application Support/FinderNewFile/Templates`.
- The **New File** submenu includes a separator followed by **Open Templates Folder…**.
- Any non-hidden file placed in the Templates folder appears in the **New File** submenu on the very next right-click (no Finder restart required).
- Hidden files (e.g., `.DS_Store`) and subdirectories are ignored.
- Built-in default templates are seeded automatically on first use if the Templates folder is missing or empty, without ever overwriting user-modified templates.

### US-5: Almost-Invisible Background Presence
> As a user, I want the utility to stay completely out of my way—no Dock icon, no Cmd+Tab entry, and no menu bar icon.

**Acceptance Criteria:**
- Host app (`FinderNewFile.app`) sets `LSUIElement = true`.
- Host app does not need to remain running for the Finder Sync Extension to work.
- Manually launching `FinderNewFile.app` ensures default templates exist, displays a compact native dialog with **Open Templates Folder**, **Open Extension Settings**, and **Done**, and terminates cleanly once dismissed.

### US-6: One-Command Build, Install, and Uninstall
> As a developer/user, I want reproducible scripts to build, test, install, enable, and cleanly uninstall the app.

**Acceptance Criteria:**
- `scripts/build.sh` generates templates, generates the Xcode project via `xcodegen`, runs unit tests (`swift test`), and builds a Release `FinderNewFile.app`.
- `scripts/install.sh` installs to `/Applications/FinderNewFile.app`, registers and enables the extension via `pluginkit`, seeds templates, and restarts Finder cleanly.
- `scripts/uninstall.sh` disables/unregisters the extension via `pluginkit` and removes `/Applications/FinderNewFile.app` (preserving user templates unless `--purge` is passed).

---

## 4. Architecture & Directory Layout

### High-Level Architecture
```text
Finder.app (macOS)
  └── loads via pluginkit ──▶ FinderNewFileExtension.appex (FIFinderSync)
                                ├── links FinderNewFileCore (Swift Package)
                                ├── reads ~/Library/Application Support/FinderNewFile/Templates
                                ├── falls back to bundled Resources/Templates (auto-seeds on first run)
                                └── creates file in targetedURL() & selects it in Finder

FinderNewFile.app (Host App, LSUIElement = true)
  ├── Contents/PlugIns/FinderNewFileExtension.appex
  ├── Contents/Resources/Templates/  (.docx, .pptx, .xlsx, .md, .txt)
  └── links FinderNewFileCore (Swift Package)
      └── On manual launch: seeds templates, shows compact setup/status alert, quits on dismiss
```

### Key Architectural Decisions
1. **App Sandbox for `.appex` (`com.apple.security.app-sandbox = true`) + Local Read/Write Exception:**
   - macOS `pkd` (PlugInKit) **requires** all App Extensions (`.appex`), including Finder Sync Extensions, to enable App Sandbox (`com.apple.security.app-sandbox = true`); unsigned/unsandboxed plugins are silently rejected by `pkd`.
   - For local/direct distribution outside the Mac App Store, `FinderExtension.entitlements` includes `com.apple.security.temporary-exception.files.absolute-path.read-write` (`["/"]`) so the extension can create files in arbitrary Finder folders without repeated `NSOpenPanel` grants, and `TemplateRepository.defaultUserTemplatesDirectory()` resolves the real home directory via `getpwuid(getuid())` so both the Host App and sandboxed extension share `~/Library/Application Support/FinderNewFile/Templates`.
   - *(Note: Mac App Store distribution would instead use an App Group container for templates and Security-Scoped Bookmarks for user-granted folders.)*
2. **Monitored Directories:**
   - `FIFinderSyncController.default().directoryURLs` monitors `[URL(fileURLWithPath: "/")]` (plus `/Volumes` if present), ensuring the right-click menu works across local folders and external drives.
3. **Pure-Swift Core Package (`FinderNewFileCore`):**
   - Decoupled from `FinderSync` and `AppKit` so all core logic is fast and deterministic to unit test via `swift test`.
   - Swift 6 concurrency-clean (`Sendable` value types, zero warnings).
4. **Reproducible OOXML Templates (`scripts/generate_templates.py`):**
   - Generated using Python 3 stdlib `zipfile` (zero external dependencies) with deterministic timestamps/ordering.
   - Validated in tests (ZIP integrity + required OOXML entries + well-formed XML).

### Proposed Directory Layout
```text
MacOs-FinderRightClickShortcuts/
├── docs/
│   └── PLAN.md
├── project.yml                                  # XcodeGen spec (Host App + .appex)
├── Packages/
│   └── FinderNewFileCore/
│       ├── Package.swift
│       ├── Sources/FinderNewFileCore/
│       │   ├── TemplateItem.swift               # Model: displayName, extension, url, defaultBaseName
│       │   ├── TemplateRepository.swift         # Discovery, sorting, auto-seeding user templates
│       │   ├── FileNameGenerator.swift          # Unique collision-free naming
│       │   └── FileCreator.swift                # Safe atomic/non-overwriting file creation
│       └── Tests/FinderNewFileCoreTests/
│           ├── TemplateRepositoryTests.swift
│           ├── FileNameGeneratorTests.swift
│           ├── FileCreatorTests.swift
│           └── TemplateIntegrityTests.swift     # Validates generated OOXML ZIP/XML structure
├── Sources/
│   ├── HostApp/
│   │   ├── AppDelegate.swift                    # Minimal setup/status dialog, auto-seeds, exits cleanly
│   │   ├── main.swift
│   │   ├── Info.plist                           # LSUIElement = true
│   │   └── HostApp.entitlements                 # Non-sandboxed
│   └── FinderExtension/
│       ├── FinderSync.swift                     # FIFinderSync subclass, menu(for:), actions
│       ├── Info.plist                           # NSExtensionPointIdentifier = com.apple.FinderSync
│       └── FinderExtension.entitlements         # Sandboxed (required by pkd) + "/" rw exception for local distribution
├── Resources/
│   └── Templates/                               # Generated by scripts/generate_templates.py
│       ├── Word Document.docx
│       ├── PowerPoint Presentation.pptx
│       ├── Excel Workbook.xlsx
│       ├── Markdown Document.md
│       └── Text Document.txt
├── scripts/
│   ├── generate_templates.py                    # Reproducible OOXML + text template generator
│   ├── build.sh                                 # Generate templates -> xcodegen -> swift test -> xcodebuild
│   ├── install.sh                               # Copy to /Applications, pluginkit register/enable, restart Finder
│   └── uninstall.sh                             # pluginkit remove, delete app, optional --purge
└── README.md                                    # Quick start, usage, adding custom templates, troubleshooting
```

---

## 5. Build & Signing Strategy
- **Bundle Identifiers:**
  - Host App: `com.findernewfile.app`
  - Extension: `com.findernewfile.app.extension` (must be prefixed by the host app's bundle ID per macOS rules)
- **Deployment Target:** macOS `13.0` (universal-ready, builds `arm64` natively on this machine).
- **Swift Version:** `6.0` (compiled with installed Swift 6.4.2).
- **Code Signing:**
  - Both targets must share the same signing identity so `pluginkit` and Finder accept the extension.
  - Default in `project.yml`: ad-hoc (`-`) with empty `DEVELOPMENT_TEAM`; `scripts/build.sh` dynamically detects any local `Apple Development` identity & team (overridable via `CODE_SIGN_IDENTITY` / `DEVELOPMENT_TEAM` env vars), falling back cleanly to ad-hoc `-` if no cert is present.
- **Verification Commands:**
  - `swift test --package-path Packages/FinderNewFileCore`
  - `xcodegen generate`
  - `xcodebuild -project FinderNewFile.xcodeproj -scheme FinderNewFile -configuration Release -derivedDataPath build clean build`
  - `codesign --verify --deep --strict build/Build/Products/Release/FinderNewFile.app`

---

## 6. Implementation Task Breakdown

1. **Task 1 — Template Generator (`scripts/generate_templates.py`):**
   - Implement Python 3 stdlib script generating valid minimal `.docx`, `.pptx`, `.xlsx`, `.md`, and `.txt` files into `Resources/Templates/`.
   - Run it and verify each OOXML archive with `unzip -t` and XML parsing.
2. **Task 2 — Shared Core Package (`Packages/FinderNewFileCore`):**
   - Create `Package.swift` (macOS 13+, Swift 6).
   - Implement `TemplateItem`, `TemplateRepository`, `FileNameGenerator`, and `FileCreator`.
   - Write comprehensive unit tests covering discovery, sorting, hidden file filtering, seeding without overwriting, collision-free naming, safe creation, read-only directory errors, and OOXML template validity.
   - Verify `swift test` passes 100%.
3. **Task 3 — Host App (`Sources/HostApp`):**
   - Implement `Info.plist` (`LSUIElement = true`), non-sandboxed entitlements, `main.swift`, and `AppDelegate.swift`.
   - On launch: seed default templates, show compact `NSAlert` with **Open Templates Folder**, **Open Extension Settings**, and **Done**, then terminate cleanly.
4. **Task 4 — Finder Sync Extension (`Sources/FinderExtension`):**
   - Implement `Info.plist` (`com.apple.FinderSync`), non-sandboxed entitlements, and `FinderSync.swift`.
   - Monitor `/` (and `/Volumes` if present).
   - Build dynamic **New File** submenu for `.contextualMenuForContainer` and `.contextualMenuForItems` with native file-type icons, plus separator and **Open Templates Folder…**.
   - On click: create file via `FileCreator`, select newly created file in Finder via `NSWorkspace.shared.activateFileViewerSelecting([url])`, and log/handle errors gracefully via `os.Logger`.
5. **Task 5 — XcodeGen Spec & Build/Install Scripts:**
   - Create `project.yml` wiring `FinderNewFile` (Host App), `FinderNewFileExtension` (`.appex` embedded in `Contents/PlugIns`), `FinderNewFileCore` local package, and bundled `Resources/Templates`.
   - Create `scripts/build.sh`, `scripts/install.sh`, `scripts/uninstall.sh` (`chmod +x`).
   - Run full build + `codesign --verify --deep --strict`.
6. **Task 6 — Documentation (`README.md`):**
   - Concise usage, installation, enabling in System Settings, adding custom templates, and uninstall instructions.

---

## 7. QA & Code Review Checklist

- [ ] **OOXML Validity:** `.docx`, `.pptx`, `.xlsx` pass `unzip -t` and XML parsing (`xml.etree.ElementTree`) with all required `[Content_Types].xml`, `_rels/.rels`, and primary document parts present.
- [ ] **Unit Tests:** `swift test` passes with zero warnings and covers edge cases (existing file collisions, extensionless files, hidden files, read-only target dir, non-destructive seeding).
- [ ] **Zero Warnings Build:** `xcodebuild` Release build succeeds cleanly under Swift 6.
- [ ] **Bundle & Signing Integrity:**
  - `FinderNewFile.app/Contents/Info.plist` has `LSUIElement = true`.
  - `FinderNewFile.app/Contents/PlugIns/FinderNewFileExtension.appex` exists and has matching bundle ID prefix (`com.findernewfile.app.extension`) and `NSExtensionPointIdentifier = com.apple.FinderSync`.
  - `codesign --verify --deep --strict` passes on the built `.app`.
- [ ] **No Overwrites / Safe Errors:** Creating a file when target already exists never overwrites; non-writable directories return an error and do not crash the extension.
- [ ] **Script Safety:** `build.sh`, `install.sh`, and `uninstall.sh` use `set -euo pipefail`, quote all paths, and do not delete user templates on uninstall unless `--purge` is explicitly passed.

# FinderNewFile

A tiny, almost-invisible macOS Finder extension that adds a Windows-style **Right-Click → New File** submenu to Finder.

- **Zero Dock icon** (`LSUIElement = true`)
- **Zero Cmd+Tab presence**
- **Zero menu bar clutter** — Finder loads the extension on demand; no background host process stays running

## Default Templates

Right-click inside any Finder folder (or on the Desktop) and choose **New File**:

1. **Word Document** (`.docx`)
2. **PowerPoint Presentation** (`.pptx`)
3. **Excel Workbook** (`.xlsx`)
4. **Markdown Document** (`.md`)
5. **Text Document** (`.txt`)

Newly created files are automatically numbered on collision (`New Word Document.docx`, `New Word Document 2.docx`, …) and immediately selected in Finder so you can press `Return` to rename them.

## Quick Start

### Requirements
- macOS 13.0 or later
- Xcode + Command Line Tools
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- Python 3 (stdlib only, for generating the OOXML templates)

### Build & Install

```bash
./scripts/install.sh --build
```

Or run build and install separately:

```bash
./scripts/build.sh
./scripts/install.sh
```

> **Tip:** To override code signing, pass `DEVELOPMENT_TEAM=<TEAM_ID>` or `CODE_SIGN_IDENTITY="<Identity>"` when running `./scripts/build.sh`.
>
> **Sandbox Note:** macOS `pkd` requires all `.appex` Finder Sync Extensions to enable App Sandbox (`com.apple.security.app-sandbox = true`). For local/direct distribution, `FinderExtension.entitlements` grants a temporary read/write exception on `/` so new files can be created in any Finder folder. (Mac App Store distribution would instead use an App Group container and Security-Scoped Bookmarks.)

## Adding Custom Templates

Any file dropped into the Templates folder appears automatically in the **New File** submenu on the very next right-click (no Finder restart required):

```text
~/Library/Application Support/FinderNewFile/Templates
```

You can also open this folder directly from Finder via **Right-Click → New File → Open Templates Folder…** (or by launching `/Applications/FinderNewFile.app`).

- Hidden files (starting with `.`, such as `.DS_Store`) and subdirectories are ignored.
- User-modified templates are never overwritten.

## Troubleshooting

If **New File** does not appear in Finder's right-click menu:

1. Open **System Settings → General → Login Items & Extensions → Finder Extensions** (on older macOS: **Privacy & Security → Extensions → Added Extensions**).
2. Ensure **FinderNewFile** / **FinderNewFileExtension** is toggled **On**.
3. Restart Finder (`killall Finder`) or check registration status with:
   ```bash
   pluginkit -m -v -p com.apple.FinderSync | grep -i findernewfile
   ```

## Uninstall

Remove the app and unregister the extension while preserving your custom templates:

```bash
./scripts/uninstall.sh
```

To also delete `~/Library/Application Support/FinderNewFile`:

```bash
./scripts/uninstall.sh --purge
```

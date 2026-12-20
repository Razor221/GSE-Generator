# GSE-Generator

<p align="center">
  <a href="https://i.imgur.com/evuBfti.png"><img width="600" src="https://i.imgur.com/evuBfti.png" alt="GSE-Generator"></a>
  <br><br>
  <img src="https://img.shields.io/badge/PowerShell-Batch%20%2F%20HTA-5391FE?logo=powershell&logoColor=white&style=flat-square" alt="PowerShell / Batch / HTA">
  &nbsp;<img src="https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011-0078D6?logo=windows&logoColor=white&style=flat-square" alt="Windows 10 / 11">
  &nbsp;<a href="https://github.com/Detanup01/gbe_fork"><img src="https://img.shields.io/badge/Emulator-Detanup01%2Fgbe__fork-2ea44f?logo=github&style=flat-square" alt="Detanup01/gbe_fork"></a>
  &nbsp;<a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue?style=flat-square" alt="MIT License"></a>
</p>

**GSE-Generator** (Goldberg Steam Emulator Generator) is a Windows PowerShell automation tool with a `.bat` launcher and WinForms/HTA dialogs that generates ready-to-use `steam_settings` folders and configures the latest [Detanup01/gbe_fork](https://github.com/Detanup01/gbe_fork) emulator DLLs for Steam games. It uses the official Steam Store and Steam Web APIs as primary data sources, with an automatic SteamDB + FlareSolverr fallback for delisted games.

---

## Features

- **Steam-First Search & Multi-Result Preview GUI**: Search by game title (up to 200 characters) or numeric Steam AppID. Queries the official Steam Store APIs (`storesearch` and `search/results` filtered to full games via `category1=998`) with normalized, diacritic- and culture-invariant tiered matching. Displays matching titles in an interactive WinForms picker with debounced live header image previews and multi-CDN fallback.
- **Delisted Game & SteamDB Fallback**: Automatically falls back to SteamDB (via FlareSolverr) when the Steam Store returns no matching results or fails, and provides an on-demand **SEARCH STEAMDB (DELISTED GAMES)** button inside the selection dialog.
- **DLC Discovery (`configs.app.ini`)**: Fetches DLC AppIDs from the Steam Store API and resolves DLC names via `ISteamApps/GetAppList/v2/`. Falls back to SteamDB only if the Steam Store API request fails, avoiding redundant queries for games without DLCs.
- **Achievements, Icons & Game Stats**: Uses the official Steam Web API (`ISteamUserStats/GetSchemaForGame/v2/`) to generate localized `achievements.json`, download unlocked and locked (gray) icons into `steam_settings/images/` via multi-CDN fallback (`shared.akamai.steamstatic.com`, `shared.fastly.steamstatic.com`, `cdn.akamai.steamstatic.com`), and generate `stats.json` (with `int`/`float` types and default values). Falls back to SteamDB + Steam Community localization when no API key is configured or the Steam API fails.
- **Encrypted Steam API Key Storage (DPAPI)**: Reads `key.txt` on first run, encrypts it into `steam_api_key.clixml` using Windows DPAPI (`ConvertTo-SecureString` / `Export-Clixml`), and immediately deletes the plain-text `key.txt`.
- **Interactive User & Language Configuration**: Writes the game's supported Steam languages into `supported_languages.txt` (UTF-8 without BOM), then launches `Tools\GSE_user_configs.hta` (account name, Steam64 ID, language, optional IP country code, save folder name, and local save toggle) and `Tools\GSE_achievements_language.hta` (achievement localization language).
- **Automated Interface Extraction & Emulator Setup**: Validates the game's original `steam_api.dll` / `steam_api64.dll` via bundled 7-Zip (`Tools\7z\7z.exe`), detects PE architecture (`x86` vs `x64`, prompting if filename and binary architecture disagree), extracts Steam interfaces into `steam_interfaces.txt`, backs up the original DLL as `steam_api_o.dll` / `steam_api64_o.dll`, and downloads/caches the latest Windows experimental release (`emu-win-release`) from [Detanup01/gbe_fork](https://github.com/Detanup01/gbe_fork) into `Tools\GoldbergSteamEmulator\`.
- **Zero-Friction Launcher & Drag-and-Drop**: `GSE_Generator.bat` runs `GSE_Generator.ps1` with `-NoProfile -ExecutionPolicy Bypass`, supporting double-click execution, CLI arguments, and drag-and-drop.

---

## Requirements & Setup

### System Requirements

- **Windows 10 or Windows 11** (uses built-in Windows PowerShell, .NET WinForms, and `mshta.exe`).
- **7-Zip** is already bundled in `Tools\7z\`.

### 1. Steam Web API Key (Recommended)

A Steam Web API key is required to fetch achievement schemas and `stats.json` from the official Steam Web API. Without a key, achievement retrieval falls back to SteamDB via FlareSolverr and `stats.json` is skipped.

1. Obtain a Steam Web API key from https://steamcommunity.com/dev/apikey.
2. Create a plain-text file named `key.txt` in the project root folder (next to `GSE_Generator.ps1`) containing only your API key.
3. On the first run that queries achievements, GSE-Generator encrypts the key into `steam_api_key.clixml` using Windows DPAPI and deletes `key.txt`.

> [!NOTE]
> DPAPI encryption is tied to your current Windows user account and machine. Do not share `steam_api_key.clixml`, and recreate `key.txt` if you move the tool to another PC or user profile.

### 2. FlareSolverr (Optional — Required for Delisted Games / SteamDB Fallback)

FlareSolverr is only needed when searching or falling back to SteamDB (delisted games, clicking **SEARCH STEAMDB (DELISTED GAMES)**, Steam API failures, or running without a Steam Web API key).

1. Download [FlareSolverr](https://github.com/FlareSolverr/FlareSolverr).
2. Extract it into `Tools\FlareSolverr\` so that `Tools\FlareSolverr\flaresolverr.exe` exists.

GSE-Generator automatically checks `http://127.0.0.1:8191/` first (so an already running or Dockerized FlareSolverr instance on port `8191` also works) and otherwise launches `Tools\FlareSolverr\flaresolverr.exe` minimized on demand.

---

## Usage

### Interactive Mode (Recommended)

Double-click `GSE_Generator.bat` (or run `.\GSE_Generator.ps1` in PowerShell):

1. Enter a game name or numeric Steam AppID and click **SEARCH**.
2. Choose the game from the results list (with live header image preview) and click **CONTINUE** (or double-click). For delisted games not on the Steam Store, click **SEARCH STEAMDB (DELISTED GAMES)**.
3. GSE-Generator creates `steam_appid.txt` and searches for DLCs (`configs.app.ini`).
4. Fill in your user settings (`configs.user.ini`) in the **GSE USER CONFIGS** window and click **SAVE**.
5. Pick the achievement language in **GSE ACHIEVEMENTS LANGUAGE**; `achievements.json`, achievement icons (`images/`), and `stats.json` (when available) are generated.
6. Confirm an original `steam_api.dll` / `steam_api64.dll` placed in the project root, or click **Yes** to browse to the game's original DLL. GSE-Generator extracts `steam_interfaces.txt`, backs up the original DLL as `*_o.dll`, and extracts the matching `Detanup01/gbe_fork` DLL.
7. Copy the generated `steam_settings/` folder and emulator DLL from `<Game Name> (<AppID>)/` into the game's directory.

### Command-Line Options

Arguments work with both `GSE_Generator.bat <flag>` and `.\GSE_Generator.ps1 <flag>`.

| Command | Alias | Description |
| :--- | :--- | :--- |
| `GSE_Generator.bat -Help` | `-h` | Display command-line and drag-and-drop help. |
| `GSE_Generator.bat -Interfaces` | `-i` | Prompt for an original `steam_api*.dll` and generate `steam_interfaces.txt` in the root folder. |
| `GSE_Generator.bat -Emulator` | `-e` | Prompt for an original `steam_api*.dll`, back it up as `*_o.dll`, and extract the latest `Detanup01/gbe_fork` emulator DLL next to it. |
| `GSE_Generator.bat -ie` | — | Run both `-Interfaces` and `-Emulator` on a selected `steam_api*.dll`. |
| `GSE_Generator.bat -Toast` | `-t` | Open a file dialog to select an `achievements.json` file. |

### Drag-and-Drop / Direct File Arguments

Drag a file onto `GSE_Generator.bat` (or pass its path to `.\GSE_Generator.ps1 <path>`):

- **`steam_api.dll` or `steam_api64.dll`**: Validates the DLL, extracts `steam_interfaces.txt`, backs up the original as `*_o.dll`, and extracts the matching `Detanup01/gbe_fork` DLL (same as `-ie`).
- **`achievements.json`**: Validates JSON syntax and reports the achievement count.

---

## Generated Output Structure

```text
<Game Name> (<AppID>)/
├── steam_settings/
│   ├── images/                     # Achievement unlocked & locked icons (when achievements exist)
│   │   └── ...
│   ├── achievements.json           # Achievement definitions (when achievements exist)
│   ├── configs.app.ini             # DLC list with unlock_all=0 (when DLCs are found)
│   ├── configs.user.ini            # Account name, SteamID, language, country IP, save path
│   ├── stats.json                  # Game stats definitions (when available via Steam Web API)
│   ├── steam_appid.txt             # Game Steam AppID
│   ├── steam_interfaces.txt        # Extracted interfaces (when original steam_api*.dll is provided)
│   └── supported_languages.txt     # Supported Steam language codes (when reported by Steam)
├── steam_api.dll or steam_api64.dll        # Latest Detanup01/gbe_fork experimental DLL
└── steam_api_o.dll or steam_api64_o.dll    # Backup of the original game DLL
```

---

## Configuration & Optional Assets

### Pre-Filling User Configs (`Tools\GSE_force.ini`)

Edit `Tools\GSE_force.ini` to pre-populate fields in the **GSE USER CONFIGS** dialog:

- `force_account_name`
- `force_steamid`
- `force_savefoldername`
- `force_localsavefoldername`

When these fields are left empty, `GSE_user_configs.hta` automatically loads existing values from `%APPDATA%\Goldberg SteamEmu Saves\settings` if present, or falls back to your Windows username, default SteamID `76561197960287930`, and `GSE Saves`.

### Optional Overlay Templates (`Tools\ACHIVEMENTS\`)

Template assets for the Goldberg experimental overlay are bundled in `Tools\ACHIVEMENTS\` if you want to copy and customize them into `steam_settings/` manually:

- `Tools\ACHIVEMENTS\configs.overlay.ini`
- `Tools\ACHIVEMENTS\sounds\overlay_achievement_notification.wav`
- `Tools\ACHIVEMENTS\fonts\Roboto-Medium.ttf`

You can also run `Tools\FontsSelector.bat` to change the `Font_Override` setting in `Tools\ACHIVEMENTS\configs.overlay.ini` from any `.ttf` font placed in `Tools\ACHIVEMENTS\fonts\`.

---

## Companion Utilities (GreenLuma AppList)

Two standalone batch helpers for managing GreenLuma `AppList` folders are included alongside the generator:

- **`GreenLuma_Create_AppList.bat`**: Creates or appends numbered `.txt` files inside a GreenLuma `AppList` folder from `.ini` files (via drag-and-drop, file picker, or a `Database/` folder).
- **`GreenLuma_Check_AppList.bat`**: Inspects an existing `AppList` folder and resolves AppIDs to names using `Database/*.ini` or Steam APIs.

> [!NOTE]
> The `Database/` folder is used only by the GreenLuma batch helpers — `GSE_Generator.ps1` does not read from `Database/`.

### Custom `Database/*.ini` Format

```ini
Title = My GreenLuma list
; Game name comment
appid = name
other_appid = name
```

- `Title` sets the display name shown in the selection list.
- `;` starts a comment line.

---

## Credits & License

- Originally forked from [brunolee-GIT/GSE-Generator](https://github.com/brunolee-GIT/GSE-Generator) and rewritten in PowerShell into an independent project.
- Uses releases from [Detanup01/gbe_fork](https://github.com/Detanup01/gbe_fork) (Goldberg Steam Emulator fork).
- Optional SteamDB fallback powered by [FlareSolverr](https://github.com/FlareSolverr/FlareSolverr).

This project is licensed under the [MIT License](LICENSE).

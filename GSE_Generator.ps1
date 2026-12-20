<#
.SYNOPSIS
    Goldberg Steam Emulator Generator
.DESCRIPTION
    Generates steam_settings folder, DLC lists, achievements, validates interfaces, and downloads the Goldberg emulator with automated FlareSolverr integration.
#>

param (
    [Alias("t")][switch]$Toast,
    [Alias("i")][switch]$Interfaces,
    [Alias("e")][switch]$Emulator,
    [switch]$ie,
    [Alias("h")][switch]$Help,
    [Parameter(Position=0, ValueFromRemainingArguments=$true)]
    [string[]]$InputFile
)

$global:HOME_DIR = $PSScriptRoot
if (-not $global:HOME_DIR) { $global:HOME_DIR = (Get-Location).Path }
Set-Location -Path $global:HOME_DIR

$global:TITLE = "Goldberg Steam Emulator Generator"
$global:GameAppID = $null
$global:GameName = $null
$global:GameNameShow = $null
$global:SearchResults = @()
$global:LastSearchQuery = $null
$global:SearchUsedSteamDb = $false

# Load WinForms Assembly
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# -----------------------------------------------------------------------------
# FUNCTIONS - FLARESOLVERR
# -----------------------------------------------------------------------------

Function Invoke-FlareSolverr {
    param([string]$Url)
    $fsUrl = 'http://127.0.0.1:8191/v1'
    
    $isReady = $false
    try {
        $null = Invoke-WebRequest -Uri 'http://127.0.0.1:8191/' -UseBasicParsing -TimeoutSec 2 -ErrorAction Stop
        $isReady = $true
    } catch {}

    if (-not $isReady) {
        $exePath = Join-Path $global:HOME_DIR 'Tools\FlareSolverr\flaresolverr.exe'
        if (Test-Path $exePath) {
            Write-Host "  [ ] Starting FlareSolverr..." -ForegroundColor DarkGray
            Start-Process -FilePath $exePath -WorkingDirectory (Split-Path $exePath) -WindowStyle Minimized
            for ($i = 0; $i -lt 25; $i++) {
                Start-Sleep -Seconds 1
                try {
                    $null = Invoke-WebRequest -Uri 'http://127.0.0.1:8191/' -UseBasicParsing -TimeoutSec 1 -ErrorAction Stop
                    $isReady = $true
                    break
                } catch {}
            }
        }
    }

    if ($isReady) {
        $body = @{ cmd = 'request.get'; url = $Url; maxTimeout = 60000 } | ConvertTo-Json
        try {
            $res = Invoke-RestMethod -Uri $fsUrl -Method Post -ContentType 'application/json' -Body $body
            if ($res.status -eq 'ok') {
                return $res.solution.response
            }
        } catch {
            Write-Warning "FlareSolverr request failed."
        }
    }
    return $null
}

# -----------------------------------------------------------------------------
# FUNCTIONS - FILE CONTEXT & API VALIDATION
# -----------------------------------------------------------------------------

Function Get-FileContext {
    param([string]$WantedName, [string]$WantedExtension)
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.InitialDirectory = $global:HOME_DIR
    $dialog.Filter = "$WantedName (*.$WantedExtension) | *.$WantedExtension"
    $dialog.Title = "Select $WantedName"
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        return [PSCustomObject]@{
            FileDir  = Split-Path $dialog.FileName -Parent
            FileName = Split-Path $dialog.FileName -Leaf
            FullPath = $dialog.FileName
        }
    } else {
        [System.Windows.Forms.MessageBox]::Show("If it is more convenient:`nDrag-and-drop the $WantedName file into the GSE_Generator script!", "INFO", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information)
        return $null
    }
}

Function Test-SteamApiFile {
    param([string]$FilePath)
    $7zExe = Join-Path $global:HOME_DIR "Tools\7z\7z.exe"
    if (-not (Test-Path $7zExe)) { return [PSCustomObject]@{ Valid = $false } }

    $isPE = $false
    $isCorrectName = $false
    $apiBits = "x86"
    $apiName = "steam_api"

    $output = & $7zExe l $FilePath
    foreach ($line in $output) {
        if ($line -match "Type\s+=\s+PE") { $isPE = $true }
        if ($line -match "Name\s+=\s+steam_api\.dll") { $isCorrectName = $true }
        if ($line -match "CPU\s+=\s+x86") { $apiBits = "x86"; $apiName = "steam_api" }
        if ($line -match "CPU\s+=\s+x64") { $apiBits = "x64"; $apiName = "steam_api64" }
    }

    if ($isPE) {
        return [PSCustomObject]@{
            Valid   = $true
            ApiBits = $apiBits
            ApiName = $apiName
        }
    }
    return [PSCustomObject]@{ Valid = $false }
}

Function Get-SteamInterfaces {
    param([string]$FilePath)
    Write-Host "`n  [ ] Searching interfaces . . ." -ForegroundColor DarkGray
    
    $content = Get-Content -LiteralPath $FilePath -Raw -Encoding Default
    $pattern = 'SteamClient\d{3}|SteamGameServerStats\d{3}|SteamGameServer\d{3}|SteamMatchMakingServers\d{3}|SteamMatchMaking\d{3}|SteamUser\d{3}|SteamFriends\d{3}|SteamUtils\d{3}|STEAMUSERSTATS_INTERFACE_VERSION\d{3}|STEAMAPPS_INTERFACE_VERSION\d{3}|SteamNetworking\d{3}|STEAMREMOTESTORAGE_INTERFACE_VERSION\d{3}|STEAMSCREENSHOTS_INTERFACE_VERSION\d{3}|STEAMHTTP_INTERFACE_VERSION\d{3}|STEAMUNIFIEDMESSAGES_INTERFACE_VERSION\d{3}|STEAMCONTROLLER_INTERFACE_VERSION\d{3}|SteamController\d{3}|STEAMUGC_INTERFACE_VERSION\d{3}|STEAMAPPLIST_INTERFACE_VERSION\d{3}|STEAMMUSIC_INTERFACE_VERSION\d{3}|STEAMMUSICREMOTE_INTERFACE_VERSION\d{3}|STEAMHTMLSURFACE_INTERFACE_VERSION_\d{3}|STEAMINVENTORY_INTERFACE_V\d{3}|STEAMVIDEO_INTERFACE_V\d{3}|SteamMasterServerUpdater\d{3}'
    
    $matches = [regex]::Matches($content, $pattern) | ForEach-Object { $_.Value } | Sort-Object -Unique

    if ($matches -match "SteamUser0\d{2}") {
        $matches | Out-File -FilePath (Join-Path $global:HOME_DIR "steam_interfaces.txt") -Encoding ASCII
        Write-Host "  [x] Done!" -ForegroundColor Green
        return $true
    } else {
        [System.Windows.Forms.MessageBox]::Show("MUST BE AN ORIGINAL API FILE", $global:TITLE, [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error)
        if (Test-Path "steam_interfaces.txt") { Remove-Item "steam_interfaces.txt" -Force }
        Write-Host "  [x] Done!" -ForegroundColor Green
        return $false
    }
}

Function Invoke-GoldbergEmulatorFork {
    param([string]$FilePath, [string]$ApiName, [string]$ApiBits, [string]$DestinationDir = $null)
    
    $fileName = [System.IO.Path]::GetFileName($FilePath)
    $fileDir = [System.IO.Path]::GetDirectoryName($FilePath)

    if (-not $DestinationDir) {
        $DestinationDir = $fileDir
    }

    if (-not (Test-Path $DestinationDir)) {
        New-Item -ItemType Directory -Path $DestinationDir | Out-Null
    }

    $apiAnswer = $null
    $changeNameBits = $false
    $optApi = ""

    if ($fileName -ne "$ApiName.dll") {
        $msgText = ""
        if ($fileName -eq "steam_api.dll") {
            $msgText = "The steam api filename is 'steam_api.dll' but has been verified as being 64-bit`n`nPress YES: Continue with 64-bits`nPress NO: Continue with 32-bits"
        } elseif ($fileName -eq "steam_api64.dll") {
            $msgText = "The steam api filename is 'steam_api64.dll' but has been verified as being 32-bit`n`nPress YES: Continue with 32-bits`nPress NO: Continue with 64-bits"
        }
        
        if ($msgText) {
            $vbsMsg = [System.Windows.Forms.MessageBox]::Show($msgText, "INCONSISTENT STEAMAPI", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Information)
            if ($vbsMsg -eq [System.Windows.Forms.DialogResult]::Yes) { $apiAnswer = 6 }
            if ($vbsMsg -eq [System.Windows.Forms.DialogResult]::No) { $apiAnswer = 7 }
        }
    }

    if ($apiAnswer -eq 6) {
        if ($ApiName -eq "steam_api") { $changeNameBits = $true; $optApi = "64" }
        elseif ($ApiName -eq "steam_api64") { $changeNameBits = $true; $optApi = "32" }
    } elseif ($apiAnswer -eq 7) {
        if ($ApiName -eq "steam_api") { $ApiBits = "x64"; $ApiName = "steam_api64"; $optApi = "32" }
        elseif ($ApiName -eq "steam_api64") { $ApiBits = "x86"; $ApiName = "steam_api"; $optApi = "64" }
    }

    Write-Host "`n  [ ] Searching emulator . . ." -ForegroundColor DarkGray
    $latest = $null
    $emuDir = Join-Path $global:HOME_DIR "Tools\GoldbergSteamEmulator"
    if (-not (Test-Path $emuDir)) { New-Item -ItemType Directory -Path $emuDir | Out-Null }

    try {
        $release = Invoke-RestMethod -Uri "https://api.github.com/repos/Detanup01/gbe_fork/releases/latest" -ErrorAction Stop
        $gberelease = $release.name
        $gbefile = ($release.assets | Where-Object { $_.name -match "emu-win-release" } | Select-Object -First 1).name
        
        if ($gberelease -and $gbefile) {
            $latest = $gberelease + ($gbefile -replace "emu-win-release", "")
            $zipPath = Join-Path $emuDir $gbefile
            
            if (-not (Test-Path (Join-Path $emuDir $latest))) {
                Get-ChildItem $emuDir -Recurse | Remove-Item -Force -ErrorAction SilentlyContinue
                Invoke-WebRequest -Uri "https://github.com/Detanup01/gbe_fork/releases/latest/download/$gbefile" -OutFile $zipPath
                Set-Content -Path (Join-Path $emuDir $latest) -Value "downloaded"
            }

            $oDllName = "${ApiName}_o.dll"
            Copy-Item -Path $FilePath -Destination (Join-Path $DestinationDir $oDllName) -Force

            $7zExe = Join-Path $global:HOME_DIR "Tools\7z\7z.exe"
            if (Test-Path $7zExe) {
                & $7zExe e -y $zipPath "release\experimental\$ApiBits\$ApiName.dll" "-o$DestinationDir" | Out-Null
            }
        }
    } catch {}

    if (-not $latest) {
        $cachedArchive = Get-ChildItem -Path $emuDir -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^emu-win-release' } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($cachedArchive) {
            Write-Host "  [-] Failed to fetch latest Detanup01/gbe_fork release. Using cached archive: $($cachedArchive.Name)" -ForegroundColor Yellow
            $oDllName = "${ApiName}_o.dll"
            Copy-Item -Path $FilePath -Destination (Join-Path $DestinationDir $oDllName) -Force
            $7zExe = Join-Path $global:HOME_DIR "Tools\7z\7z.exe"
            if (Test-Path $7zExe) {
                & $7zExe e -y $cachedArchive.FullName "release\experimental\$ApiBits\$ApiName.dll" "-o$DestinationDir" | Out-Null
            }
        } else {
            Write-Host "  [-] Failed to download latest Detanup01/gbe_fork release and no cached archive was found." -ForegroundColor Red
        }
    }

    if ($changeNameBits) {
        if ($ApiName -eq "steam_api") {
            if (Test-Path (Join-Path $DestinationDir "steam_api.dll")) {
                Rename-Item -Path (Join-Path $DestinationDir "steam_api.dll") -NewName "steam_api64.dll" -Force
            }
            if (Test-Path (Join-Path $DestinationDir "steam_api_o.dll")) {
                Rename-Item -Path (Join-Path $DestinationDir "steam_api_o.dll") -NewName "steam_api64_o.dll" -Force
            }
        } elseif ($ApiName -eq "steam_api64") {
            if (Test-Path (Join-Path $DestinationDir "steam_api64.dll")) {
                Rename-Item -Path (Join-Path $DestinationDir "steam_api64.dll") -NewName "steam_api.dll" -Force
            }
            if (Test-Path (Join-Path $DestinationDir "steam_api64_o.dll")) {
                Rename-Item -Path (Join-Path $DestinationDir "steam_api64_o.dll") -NewName "steam_api_o.dll" -Force
            }
        }
    }

    if ($apiAnswer) {
        [System.Windows.Forms.MessageBox]::Show("If doesn't work, you need the api $optApi-bit version", "INCONSISTENT STEAMAPI INFORMATION", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Exclamation)
    }

    Write-Host "  [x] Done!" -ForegroundColor Green
}

# -----------------------------------------------------------------------------
# FUNCTIONS - UI & GENERATORS
# -----------------------------------------------------------------------------

Function Show-Banner {
    Clear-Host
    Write-Host ""
    Write-Host "                                                                                                                     " -BackgroundColor Blue -ForegroundColor White
    Write-Host "                                         GOLDBERG STEAM EMULATOR GENERATOR                                           " -BackgroundColor Blue -ForegroundColor White
    Write-Host "                                           generate steam_settings folder                                            " -BackgroundColor Blue -ForegroundColor Gray
    Write-Host "                                                                                                                     " -BackgroundColor Blue
    Write-Host ""
}

Function Show-Help {
    Write-Host "`n  ARGUMENTS " -BackgroundColor White -ForegroundColor Black
    Write-Host "`n    USAGE: " -NoNewline; Write-Host ".\GSE_Generator.ps1 " -ForegroundColor Green -NoNewline; Write-Host "[-argument]" -ForegroundColor Yellow
    Write-Host "`n`n    arguments:" -ForegroundColor Cyan
    Write-Host "        -Help or -h ------------------------------- Show this help."
    Write-Host "        -Toast or -t ------------------------------ Test achievements."
    Write-Host "        -Interfaces or -i ------------------------- Generate steam_interfaces.txt file."
    Write-Host "        -Emulator or -e --------------------------- Download last Goldberg Steam emulator."
    Write-Host "        -ie --------------------------------------- Execute both -i and -e."
    Write-Host "`n`n  DRAG-AND-DROP " -BackgroundColor White -ForegroundColor Black
    Write-Host "`n    You can pass a file directly as an argument:"
    Write-Host "        achievements.json ------------------------- Does the same as -Toast."
    Write-Host "        steam_api.dll or steam_api64.dll ---------- Does the same as -ie.`n"
}

Function Show-SearchInput {
    $form = New-Object Windows.Forms.Form -Property @{
        StartPosition = [Windows.Forms.FormStartPosition]::CenterScreen
        FormBorderStyle = [Windows.Forms.FormBorderStyle]::FixedDialog
        MaximizeBox = $false
        MinimizeBox = $false
        Size = New-Object Drawing.Size(400, 155)
        ForeColor = 'White'
        BackColor = '#282828'
        Text = $global:TITLE
        Topmost = $true
        Font = New-Object System.Drawing.Font('Consolas', 13)
    }

    $form.Controls.Add((New-Object Windows.Forms.Label -Property @{
        Location = New-Object Drawing.Point(10, 5)
        Size = New-Object Drawing.Size(380, 20)
        Text = 'Enter the name or ID of game:'
    }))

    $inputBox = New-Object Windows.Forms.TextBox -Property @{
        Location = New-Object Drawing.Point(10, 35)
        Size = New-Object Drawing.Size(360, 25)
        MaxLength = 200
    }
    $form.Controls.Add($inputBox)

    $searchBtn = New-Object Windows.Forms.Button -Property @{
        Location = New-Object Drawing.Point(100, 75)
        Size = New-Object Drawing.Size(190, 30)
        Text = 'SEARCH'
        DialogResult = [Windows.Forms.DialogResult]::OK
        Font = New-Object System.Drawing.Font('Microsoft Sans Serif', 13)
        ForeColor = 'Black'
    }
    $form.Controls.Add($searchBtn)
    $form.AcceptButton = $searchBtn

    if ($form.ShowDialog() -eq [Windows.Forms.DialogResult]::OK) {
        return $inputBox.Text.Trim()
    }
    return $null
}

Function Get-GameMatchTier {
    param(
        [string]$AppName,
        [string]$Query
    )

    if ([string]::IsNullOrWhiteSpace($AppName) -or [string]::IsNullOrWhiteSpace($Query)) {
        return 0
    }

    $cleanAppName = $AppName -replace '[™®©]', ''

    $foldText = {
        param([string]$Text)
        $decomposed = $Text.Normalize([System.Text.NormalizationForm]::FormD)
        $noMarks = [regex]::Replace($decomposed, '\p{Mn}+', '')
        $noMarks = $noMarks -replace '[™®©]', ''
        $noMarks = $noMarks -replace '&', ' and '
        $noMarks = $noMarks -replace '[''\u2019]', ''
        return $noMarks
    }

    $foldedAppName = & $foldText $AppName
    $foldedQuery = & $foldText $Query

    $normalizedAppName = $foldedAppName -replace '[^a-zA-Z0-9]', ''
    $normalizedQuery = $foldedQuery -replace '[^a-zA-Z0-9]', ''
    if (-not $normalizedQuery) { $normalizedQuery = $Query }

    if ($AppName.ToLowerInvariant() -eq $Query.ToLowerInvariant() -or $cleanAppName.ToLowerInvariant() -eq $Query.ToLowerInvariant()) {
        return 1
    }
    if ($normalizedAppName.ToLowerInvariant() -eq $normalizedQuery.ToLowerInvariant()) {
        return 2
    }
    if ([regex]::IsMatch($cleanAppName, "\b$([regex]::Escape($Query))\b", "IgnoreCase, CultureInvariant")) {
        return 3
    }
    if ([regex]::IsMatch($normalizedAppName, "$([regex]::Escape($normalizedQuery))", "IgnoreCase, CultureInvariant")) {
        return 4
    }

    $appTokens = @($foldedAppName.ToLowerInvariant() -split '[^a-z0-9]+' | Where-Object { $_ })
    $queryTokens = @($foldedQuery.ToLowerInvariant() -split '[^a-z0-9]+' | Where-Object { $_ })
    if ($queryTokens.Count -ge 2 -and $appTokens.Count -gt 0) {
        $appTokenSet = @{}
        foreach ($token in $appTokens) {
            $appTokenSet[$token] = $true
        }
        $allTokensMatch = $true
        foreach ($qToken in $queryTokens) {
            if (-not $appTokenSet.ContainsKey($qToken)) {
                $allTokensMatch = $false
                break
            }
        }
        if ($allTokensMatch) {
            return 4
        }
    }

    return 0
}

Function Get-SteamStoreResults {
    param([string]$Query)

    $results = @()
    $seenIds = @{}

    $encodedQuery = [uri]::EscapeDataString($Query)
    $headers = @{ "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)" }

    $searchRes = $null
    try {
        $searchRes = Invoke-RestMethod -Uri "https://store.steampowered.com/api/storesearch/?term=$encodedQuery&l=english&cc=US" -Headers $headers -TimeoutSec 5
    } catch {
        Write-Host "  [-] Steam Store API search failed or timed out. Falling back to SteamDB..." -ForegroundColor Yellow
        return $results
    }

    if (-not $searchRes -or $searchRes.total -le 0 -or -not $searchRes.items) {
        Write-Host "  [-] Steam Store search returned 0 results. Falling back to SteamDB..." -ForegroundColor Yellow
        return $results
    }

    $gamesRes = $null
    try {
        $gamesRes = Invoke-RestMethod -Uri "https://store.steampowered.com/search/results/?term=$encodedQuery&category1=998&l=english&cc=US&json=1" -Headers $headers -TimeoutSec 5
    } catch {}

    $gameIdSet = @{}
    $gamesList = @()
    $gamesListSeen = @{}
    if ($gamesRes -and $gamesRes.items) {
        foreach ($g in $gamesRes.items) {
            if ($g.logo -match '/apps/(\d+)/') {
                $gid = $matches[1]
                $gname = [System.Net.WebUtility]::HtmlDecode("$($g.name)".Trim())
                if ($gid -and $gname -and -not $gamesListSeen.ContainsKey($gid)) {
                    $gamesListSeen[$gid] = $true
                    $gameIdSet[$gid] = $true
                    $gamesList += [PSCustomObject]@{
                        Id   = $gid
                        Name = $gname
                    }
                }
            }
        }
    }

    # Pass 1: relevance-ordered storesearch matches filtered to Games (category1=998) and matching query name
    foreach ($item in $searchRes.items) {
        $appId = "$($item.id)".Trim()
        $appName = "$($item.name)".Trim()
        if (-not $appId -or -not $appName -or $seenIds.ContainsKey($appId)) {
            continue
        }
        if (($gameIdSet.Count -eq 0 -or $gameIdSet.ContainsKey($appId)) -and (Get-GameMatchTier -AppName $appName -Query $Query) -gt 0) {
            $seenIds[$appId] = $true
            $results += [PSCustomObject]@{
                Id   = $appId
                Name = $appName
            }
        }
    }

    # Pass 2: additional game matches beyond storesearch's 10-item cap
    foreach ($g in $gamesList) {
        if ($seenIds.ContainsKey($g.Id)) {
            continue
        }
        if ((Get-GameMatchTier -AppName $g.Name -Query $Query) -gt 0) {
            $seenIds[$g.Id] = $true
            $results += $g
        }
    }

    if ($results.Count -eq 0) {
        Write-Host "  [-] Steam Store search returned results but none matched well. Falling back to SteamDB..." -ForegroundColor Yellow
    }

    return $results
}

Function Get-SteamDbResults {
    param([string]$Query)

    $allResults = @()
    $tierBuckets = @{
        1 = @()
        2 = @()
        3 = @()
        4 = @()
    }
    $seenIds = @{}
    $encodedQuery = [uri]::EscapeDataString($Query)
    $dbSearchHtml = Invoke-FlareSolverr -Url "https://steamdb.info/search/?a=app&q=$encodedQuery&type=1&category=0"

    if ([string]::IsNullOrWhiteSpace($dbSearchHtml)) {
        return $allResults
    }

    $appRows = [regex]::Matches($dbSearchHtml, '(?i)<tr[^>]*data-appid="(\d+)"[^>]*>([\s\S]*?)</tr>')

    foreach ($row in $appRows) {
        $appId = $row.Groups[1].Value.Trim()
        if (-not $appId -or $seenIds.ContainsKey($appId)) {
            continue
        }

        $innerHtml = $row.Groups[2].Value
        $anchors = [regex]::Matches($innerHtml, '(?i)<a[^>]*href="/app/\d+[^"]*"[^>]*>([\s\S]*?)</a>')
        $appName = $null

        foreach ($anchor in $anchors) {
            $candidate = ($anchor.Groups[1].Value -replace '<[^>]+>', '').Trim()
            $candidate = [System.Net.WebUtility]::HtmlDecode($candidate).Trim()
            if (-not [string]::IsNullOrWhiteSpace($candidate) -and $candidate -ne $appId) {
                $appName = $candidate
                break
            }
        }

        if ($appName) {
            $seenIds[$appId] = $true
            $entry = [PSCustomObject]@{
                Id   = $appId
                Name = $appName
            }
            $allResults += $entry

            $tier = Get-GameMatchTier -AppName $appName -Query $Query
            if ($tier -ge 1 -and $tier -le 4) {
                $tierBuckets[$tier] += $entry
            }
        }
    }

    if ($appRows.Count -eq 0 -and $dbSearchHtml -match '(?i)href="/app/(\d+)/"') {
        $fallbackId = $matches[1]
        if ($dbSearchHtml -match '(?i)<h1[^>]*itemprop="name"[^>]*>([\s\S]*?)</h1>') {
            $fallbackName = [System.Net.WebUtility]::HtmlDecode(($matches[1] -replace '<[^>]+>', '').Trim())
            if (-not [string]::IsNullOrWhiteSpace($fallbackName)) {
                $entry = [PSCustomObject]@{
                    Id   = $fallbackId
                    Name = $fallbackName
                }
                $allResults += $entry

                $tier = Get-GameMatchTier -AppName $fallbackName -Query $Query
                if ($tier -ge 1 -and $tier -le 4) {
                    $tierBuckets[$tier] += $entry
                }
            }
        }
    }

    $matchedResults = @($tierBuckets[1] + $tierBuckets[2] + $tierBuckets[3] + $tierBuckets[4])
    if ($matchedResults.Count -gt 0) {
        return $matchedResults
    }

    return $allResults
}

Function Search-Game {
    param([string]$Query)
    Write-Host "`n  [ ] Searching game . . ." -ForegroundColor DarkGray

    $global:SearchResults = @()
    $global:LastSearchQuery = $Query
    $global:SearchUsedSteamDb = $false
    $global:GameAppID = $null
    $global:GameName = $null
    $global:GameNameShow = $null

    if ($Query -match '^\d+$') {
        $GameAppID = $Query
        $GameName = $null

        try {
            $headers = @{ "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)" }
            $appDetails = Invoke-RestMethod -Uri "https://store.steampowered.com/api/appdetails/?filters=basic&appids=$GameAppID" -Headers $headers -TimeoutSec 5
            if ($appDetails."$GameAppID".success) {
                $GameName = $appDetails."$GameAppID".data.name
            }
        } catch {}

        if (-not $GameName) {
            $html = Invoke-FlareSolverr -Url "https://steamdb.info/app/$GameAppID/"
            if ($html -match '(?i)<h1[^>]*itemprop="name"[^>]*>([\s\S]*?)</h1>') {
                $GameName = [System.Net.WebUtility]::HtmlDecode(($matches[1] -replace '<[^>]+>', '').Trim())
            }
        }

        if ($GameName) {
            $global:SearchResults = @([PSCustomObject]@{
                Id   = "$GameAppID"
                Name = $GameName.Trim()
            })
            $global:SearchUsedSteamDb = $true
        }
    } else {
        $results = @(Get-SteamStoreResults -Query $Query)
        if ($results.Count -eq 0) {
            $results = @(Get-SteamDbResults -Query $Query)
            $global:SearchUsedSteamDb = $true
        }
        $global:SearchResults = $results
    }

    if ($global:SearchResults.Count -eq 0) {
        Write-Host "    GAME NOT FOUND " -ForegroundColor Red
        Start-Sleep -Seconds 3
        return $false
    }

    return $true
}

Function Confirm-Game {
    if (-not $global:SearchResults -or $global:SearchResults.Count -eq 0) {
        return $false
    }

    $uiState = @{
        CurrentResults = @($global:SearchResults)
        ImgCache       = @{}
        ImageStreams   = [System.Collections.ArrayList]::new()
        PendingAppId   = $null
    }

    $form = New-Object Windows.Forms.Form -Property @{
        StartPosition   = [Windows.Forms.FormStartPosition]::CenterScreen
        FormBorderStyle = [Windows.Forms.FormBorderStyle]::FixedDialog
        MaximizeBox     = $false
        MinimizeBox     = $false
        ControlBox      = $false
        ClientSize      = New-Object Drawing.Size(494, 585)
        ForeColor       = 'White'
        BackColor       = '#282828'
        Text            = $global:TITLE
        Topmost         = $true
        Font            = New-Object System.Drawing.Font('Consolas', 13)
    }

    $headerLbl = New-Object Windows.Forms.Label -Property @{
        Location = New-Object Drawing.Point(17, 10)
        Size     = New-Object Drawing.Size(460, 22)
        Text     = "Select a game ($($uiState.CurrentResults.Count) results):"
    }
    $form.Controls.Add($headerLbl)

    $listBox = New-Object Windows.Forms.ListBox -Property @{
        Location            = New-Object Drawing.Point(17, 36)
        Size                = New-Object Drawing.Size(460, 190)
        BackColor           = '#1E1E1E'
        ForeColor           = 'White'
        Font                = New-Object System.Drawing.Font('Consolas', 11)
        HorizontalScrollbar = $true
        IntegralHeight      = $false
    }
    foreach ($item in $uiState.CurrentResults) {
        [void]$listBox.Items.Add("$($item.Name) ($($item.Id))")
    }
    $form.Controls.Add($listBox)

    $selectedTitleLbl = New-Object Windows.Forms.Label -Property @{
        Location     = New-Object Drawing.Point(17, 234)
        Size         = New-Object Drawing.Size(460, 24)
        ForeColor    = 'Gold'
        Font         = New-Object System.Drawing.Font('Consolas', 12, [System.Drawing.FontStyle]::Bold)
        AutoEllipsis = $true
    }
    $form.Controls.Add($selectedTitleLbl)

    $pic = New-Object Windows.Forms.PictureBox -Property @{
        Location  = New-Object Drawing.Point(17, 265)
        Size      = New-Object Drawing.Size(460, 215)
        SizeMode  = 'StretchImage'
        BackColor = '#1E1E1E'
        Visible   = $false
    }
    $form.Controls.Add($pic)

    $noImgLbl = New-Object Windows.Forms.Label -Property @{
        Location  = New-Object Drawing.Point(17, 265)
        Size      = New-Object Drawing.Size(460, 215)
        Text      = '(No header image available)'
        ForeColor = 'Gray'
        BackColor = '#1E1E1E'
        TextAlign = 'MiddleCenter'
        Visible   = $false
    }
    $form.Controls.Add($noImgLbl)

    $btnContinue = New-Object Windows.Forms.Button -Property @{
        Location                = New-Object Drawing.Point(17, 495)
        Size                    = New-Object Drawing.Size(220, 34)
        Text                    = 'CONTINUE'
        DialogResult            = [Windows.Forms.DialogResult]::Yes
        ForeColor               = 'Black'
        BackColor               = [System.Drawing.SystemColors]::Control
        UseVisualStyleBackColor = $true
    }
    $btnCancel = New-Object Windows.Forms.Button -Property @{
        Location                = New-Object Drawing.Point(257, 495)
        Size                    = New-Object Drawing.Size(220, 34)
        Text                    = 'CANCEL'
        DialogResult            = [Windows.Forms.DialogResult]::No
        ForeColor               = 'Black'
        BackColor               = [System.Drawing.SystemColors]::Control
        UseVisualStyleBackColor = $true
    }
    $btnSteamDb = New-Object Windows.Forms.Button -Property @{
        Location                = New-Object Drawing.Point(17, 537)
        Size                    = New-Object Drawing.Size(460, 32)
        Text                    = 'SEARCH STEAMDB (DELISTED GAMES)'
        Font                    = New-Object System.Drawing.Font('Consolas', 11)
        ForeColor               = 'Black'
        BackColor               = [System.Drawing.SystemColors]::Control
        UseVisualStyleBackColor = $true
        Enabled                 = (-not $global:SearchUsedSteamDb)
    }

    $form.Controls.Add($btnContinue)
    $form.Controls.Add($btnCancel)
    $form.Controls.Add($btnSteamDb)
    $form.AcceptButton = $btnContinue
    $form.CancelButton = $btnCancel

    $previewTimer = New-Object Windows.Forms.Timer -Property @{
        Interval = 150
    }

    $showPreviewImage = {
        param($imgObj)
        if ($imgObj) {
            $pic.Image = $imgObj
            $pic.Visible = $true
            $noImgLbl.Visible = $false
        } else {
            $pic.Image = $null
            $pic.Visible = $false
            $noImgLbl.Text = '(No header image available)'
            $noImgLbl.Visible = $true
        }
    }

    $previewTimer.Add_Tick({
        $previewTimer.Stop()
        $appId = $uiState.PendingAppId
        if (-not $appId) { return }

        if (-not $uiState.ImgCache.ContainsKey($appId)) {
            $tempImgFile = Join-Path ([System.IO.Path]::GetTempPath()) "gse_preview_$appId.jpg"
            $loadedImg = $null
            $candidateUrls = New-Object System.Collections.Generic.List[string]
            $headers = @{ "User-Agent" = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)" }
            try {
                $ad = Invoke-RestMethod -Uri "https://store.steampowered.com/api/appdetails/?filters=basic&appids=$appId" -Headers $headers -TimeoutSec 3 -ErrorAction Stop
                if ($ad -and $ad."$appId" -and $ad."$appId".success -and $ad."$appId".data.header_image) {
                    [void]$candidateUrls.Add("$($ad."$appId".data.header_image)")
                }
            } catch {}
            [void]$candidateUrls.Add("https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/$appId/header.jpg")
            [void]$candidateUrls.Add("https://cdn.akamai.steamstatic.com/steam/apps/$appId/header.jpg")

            foreach ($imgUrl in $candidateUrls) {
                try {
                    Invoke-WebRequest -Uri $imgUrl -OutFile $tempImgFile -UseBasicParsing -TimeoutSec 3 -ErrorAction Stop
                    if (Test-Path $tempImgFile) {
                        $bytes = [System.IO.File]::ReadAllBytes($tempImgFile)
                        if ($bytes -and $bytes.Length -gt 0) {
                            $ms = New-Object System.IO.MemoryStream(,$bytes)
                            try {
                                $loadedImg = [System.Drawing.Image]::FromStream($ms)
                                [void]$uiState.ImageStreams.Add($ms)
                                break
                            } catch {
                                $ms.Dispose()
                                $loadedImg = $null
                            }
                        }
                    }
                } catch {
                    $loadedImg = $null
                } finally {
                    Remove-Item -Path $tempImgFile -Force -ErrorAction SilentlyContinue
                }
            }
            $uiState.ImgCache[$appId] = $loadedImg
        }

        $idx = $listBox.SelectedIndex
        if ($idx -ge 0 -and $idx -lt $uiState.CurrentResults.Count -and $uiState.CurrentResults[$idx].Id -eq $appId) {
            & $showPreviewImage $uiState.ImgCache[$appId]
        }
    })

    $listBox.Add_SelectedIndexChanged({
        $idx = $listBox.SelectedIndex
        if ($idx -lt 0 -or $idx -ge $uiState.CurrentResults.Count) {
            $btnContinue.Enabled = $false
            $selectedTitleLbl.Text = ''
            $uiState.PendingAppId = $null
            $previewTimer.Stop()
            & $showPreviewImage $null
            return
        }

        $btnContinue.Enabled = $true
        $item = $uiState.CurrentResults[$idx]
        $selectedTitleLbl.Text = "$($item.Name) ($($item.Id))"
        $appId = $item.Id

        if ($uiState.ImgCache.ContainsKey($appId)) {
            $uiState.PendingAppId = $null
            $previewTimer.Stop()
            & $showPreviewImage $uiState.ImgCache[$appId]
        } else {
            $pic.Image = $null
            $pic.Visible = $false
            $noImgLbl.Text = 'Loading preview...'
            $noImgLbl.Visible = $true
            $uiState.PendingAppId = $appId
            $previewTimer.Stop()
            $previewTimer.Start()
        }
    })

    $listBox.Add_DoubleClick({
        if ($listBox.SelectedIndex -ge 0) {
            $form.DialogResult = [Windows.Forms.DialogResult]::Yes
            $form.Close()
        }
    })

    $btnSteamDb.Add_Click({
        $previewTimer.Stop()
        $btnSteamDb.Enabled = $false
        $btnContinue.Enabled = $false
        $listBox.Enabled = $false
        $btnSteamDb.Text = 'SEARCHING STEAMDB...'
        $form.Cursor = [Windows.Forms.Cursors]::WaitCursor
        [Windows.Forms.Application]::DoEvents()

        $dbResults = @(Get-SteamDbResults -Query $global:LastSearchQuery)

        $form.Cursor = [Windows.Forms.Cursors]::Default
        $listBox.Enabled = $true

        if ($dbResults.Count -gt 0) {
            $uiState.CurrentResults = $dbResults
            $listBox.Items.Clear()
            foreach ($item in $uiState.CurrentResults) {
                [void]$listBox.Items.Add("$($item.Name) ($($item.Id))")
            }
            $headerLbl.Text = "Select a game from SteamDB ($($dbResults.Count) results):"
            $listBox.SelectedIndex = 0
            $btnContinue.Enabled = $true
            $btnSteamDb.Text = 'STEAMDB RESULTS LOADED'
        } else {
            [System.Windows.Forms.MessageBox]::Show("No results found on SteamDB for '$($global:LastSearchQuery)'.", $global:TITLE, [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information)
            $btnContinue.Enabled = ($listBox.SelectedIndex -ge 0)
            $btnSteamDb.Text = 'NO STEAMDB RESULTS'
        }
    })

    if ($listBox.Items.Count -gt 0) {
        $listBox.SelectedIndex = 0
    } else {
        $btnContinue.Enabled = $false
    }

    $res = $form.ShowDialog()
    $selectedIndex = $listBox.SelectedIndex

    $previewTimer.Stop()
    $previewTimer.Dispose()
    $pic.Image = $null

    foreach ($cachedImg in $uiState.ImgCache.Values) {
        if ($cachedImg) {
            $cachedImg.Dispose()
        }
    }
    foreach ($ms in $uiState.ImageStreams) {
        if ($ms) {
            $ms.Dispose()
        }
    }
    $form.Dispose()

    if ($res -eq [Windows.Forms.DialogResult]::Yes -and $selectedIndex -ge 0 -and $selectedIndex -lt $uiState.CurrentResults.Count) {
        $chosen = $uiState.CurrentResults[$selectedIndex]
        $chosenName = "$($chosen.Name)".Trim()
        $chosenId = "$($chosen.Id)".Trim()

        $global:GameNameShow = $chosenName
        $global:GameAppID = $chosenId
        $global:GameName = "$chosenName ($chosenId)" -replace '[/:<>\\|?*]', ''

        Write-Host "    $($global:GameName)" -ForegroundColor DarkGray

        $settingsDir = Join-Path $global:HOME_DIR "$global:GameName\steam_settings"
        if (-not (Test-Path $settingsDir)) { New-Item -ItemType Directory -Path $settingsDir | Out-Null }
        Set-Content -Path (Join-Path $settingsDir "steam_appid.txt") -Value $global:GameAppID
        Write-Host "  [x] Done!" -ForegroundColor Green
        return $true
    } else {
        Write-Host "    CANCELED " -ForegroundColor Red
        Start-Sleep -Seconds 3
        return $false
    }
}

Function Get-Dlcs {
    Write-Host "`n  [ ] Searching downloadable content . . ." -ForegroundColor DarkGray
    $settingsDir = Join-Path $global:HOME_DIR "$global:GameName\steam_settings"
    if (-not (Test-Path $settingsDir)) { New-Item -ItemType Directory -Path $settingsDir | Out-Null }
    $configAppIni = Join-Path $settingsDir "configs.app.ini"

    $iniContent = @()
    $iniContent += "[app::dlcs]"
    $iniContent += "unlock_all=0"
    $dlcFound = $false
    $steamApiSuccess = $false

    # Try Steam API first
    try {
        $appDetails = Invoke-RestMethod -Uri "https://store.steampowered.com/api/appdetails/?filters=basic&appids=$global:GameAppID" -TimeoutSec 5
        if ($appDetails -and $appDetails."$global:GameAppID" -and $appDetails."$global:GameAppID".success) {
            $steamApiSuccess = $true
            if ($appDetails."$global:GameAppID".data.dlc) {
                $dlcList = $appDetails."$global:GameAppID".data.dlc
                $count = 0
                $total = $dlcList.Count
                if ($total -gt 0) {
                    $dlcFound = $true
                    $appListMap = @{}
                    try {
                        $appListRes = Invoke-RestMethod -Uri "https://api.steampowered.com/ISteamApps/GetAppList/v2/" -TimeoutSec 10
                        foreach ($app in $appListRes.applist.apps) {
                            $appListMap[$app.appid.ToString()] = $app.name
                        }
                    } catch {}
                    
                    foreach ($dlcId in $dlcList) {
                        $count++
                        $appName = $dlcId
                        if ($appListMap.ContainsKey($dlcId.ToString())) {
                            $appName = $appListMap[$dlcId.ToString()]
                        }
                        
                        Write-Host "  [$count/$total]  $dlcId  =  $appName" -ForegroundColor Green
                        $iniContent += "$dlcId=$appName"
                    }
                }
            }
        } else {
            Write-Host "  [-] Steam API failed. Falling back to SteamDB..." -ForegroundColor Yellow
        }
    } catch {
        Write-Host "  [-] Steam API failed. Falling back to SteamDB..." -ForegroundColor Yellow
    }

    # Only fall back to SteamDB if Steam API failed
    if (-not $steamApiSuccess) {
        $html = Invoke-FlareSolverr -Url "https://steamdb.info/app/$global:GameAppID/dlc/"
        $dlcRows = [regex]::Matches($html, '(?i)<tr[^>]*data-appid="(\d+)"[^>]*>([\s\S]*?)</tr>')
        
        if ($dlcRows.Count -gt 0) {
            $count = 0
            $total = $dlcRows.Count
            foreach ($row in $dlcRows) {
                $count++
                $dlcId = $row.Groups[1].Value
                $rowInnerHtml = $row.Groups[2].Value
                $appName = $dlcId 

                $cells = [regex]::Matches($rowInnerHtml, '(?i)<td[^>]*>([\s\S]*?)</td>')
                foreach ($cell in $cells) {
                    $cellText = $cell.Groups[1].Value -replace '<[^>]+>', ''
                    $cellText = [System.Net.WebUtility]::HtmlDecode($cellText).Trim()
                    if (-not [string]::IsNullOrWhiteSpace($cellText) -and $cellText -ne $dlcId -and $cellText -match '[a-zA-Z]') {
                        $appName = $cellText
                        break
                    }
                }

                if ($appName -eq $dlcId) {
                    $anchors = [regex]::Matches($rowInnerHtml, '(?i)<a[^>]*>([\s\S]*?)</a>')
                    foreach ($a in $anchors) {
                        $cleanText = $a.Groups[1].Value -replace '<[^>]+>', ''
                        $cleanText = [System.Net.WebUtility]::HtmlDecode($cleanText).Trim()
                        if ($cleanText -ne $dlcId -and -not [string]::IsNullOrWhiteSpace($cleanText)) {
                            $appName = $cleanText
                            break
                        }
                    }
                }

                Write-Host "  [$count/$total]  $dlcId  =  $appName" -ForegroundColor Green
                $iniContent += "$dlcId=$appName"
                $dlcFound = $true
            }
        }
    }

    if ($dlcFound) {
        $iniContent | Out-File -FilePath $configAppIni -Encoding UTF8
        Write-Host "  [x] Done!" -ForegroundColor Green
    } else {
        Write-Host "  [x] No DLCs found." -ForegroundColor Green
    }
}

Function Get-UserConfigs {
    Write-Host "`n  [ ] Searching supported languages and configuring user . . ." -ForegroundColor DarkGray
    $settingsDir = Join-Path $global:HOME_DIR "$global:GameName\steam_settings"
    $langFile = Join-Path $settingsDir "supported_languages.txt"

    try {
        $appDetails = Invoke-RestMethod -Uri "https://store.steampowered.com/api/appdetails/?filters=basic&appids=$global:GameAppID"
        if ($appDetails."$global:GameAppID".success -and $appDetails."$global:GameAppID".data.supported_languages) {
            $langs = $appDetails."$global:GameAppID".data.supported_languages -replace '(?i)<br\s*/?>.*$', '' -replace '<[^>]+>', '' -replace '\*', ''
            
            $langMap = @{
                "Arabic"="arabic"; "Bulgarian"="bulgarian"; "Simplified Chinese"="schinese";
                "Traditional Chinese"="tchinese"; "Czech"="czech"; "Danish"="danish";
                "Dutch"="dutch"; "English"="english"; "Finnish"="finnish";
                "French"="french"; "German"="german"; "Greek"="greek";
                "Hungarian"="hungarian"; "Indonesian"="indonesian"; "Italian"="italian";
                "Japanese"="japanese"; "Korean"="koreana"; "Norwegian"="norwegian";
                "Polish"="polish"; "Portuguese - Portugal"="portuguese"; "Portuguese - Brazil"="brazilian";
                "Romanian"="romanian"; "Russian"="russian"; "Spanish - Spain"="spanish";
                "Spanish - Latin America"="latam"; "Swedish"="swedish"; "Thai"="thai";
                "Turkish"="turkish"; "Ukrainian"="ukrainian"; "Vietnamese"="vietnamese"
            }

            $validLangs = @()
            $seenLangs = @{}
            foreach ($rawLang in ($langs -split ',')) {
                $l = [System.Net.WebUtility]::HtmlDecode($rawLang).Trim()
                if ($l -and $langMap.ContainsKey($l)) {
                    $code = $langMap[$l]
                    if (-not $seenLangs.ContainsKey($code)) {
                        $seenLangs[$code] = $true
                        $validLangs += $code
                    }
                }
            }
            if ($validLangs.Count -gt 0) {
                $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
                [System.IO.File]::WriteAllLines($langFile, [string[]]$validLangs, $utf8NoBom)
            } elseif (Test-Path $langFile) {
                Remove-Item -Path $langFile -Force -ErrorAction SilentlyContinue
            }
        }
    } catch {}

    $htaUser = Join-Path $global:HOME_DIR "Tools\GSE_user_configs.hta"
    if (Test-Path $htaUser) {
        $null = cmd.exe /c "mshta.exe `"$htaUser`" `"$langFile`""
    }

    $iniFile = Join-Path $global:HOME_DIR "configs.user.ini"
    if (Test-Path $iniFile) {
        Move-Item -Path $iniFile -Destination (Join-Path $settingsDir "configs.user.ini") -Force
    }
    Write-Host "  [x] Done!" -ForegroundColor Green
}

Function Save-AchievementImage {
    param(
        [string]$AppId,
        [string]$ImageName,
        [string]$DestinationPath,
        [string]$PreferredUrl = $null
    )

    if ([string]::IsNullOrWhiteSpace($ImageName)) {
        return $false
    }

    if ((Test-Path $DestinationPath) -and ((Get-Item $DestinationPath).Length -gt 0)) {
        return $true
    }

    $candidateUrls = New-Object System.Collections.Generic.List[string]
    $seenUrls = @{}
    foreach ($u in @(
        "https://shared.akamai.steamstatic.com/community_assets/images/apps/$AppId/$ImageName",
        "https://shared.fastly.steamstatic.com/community_assets/images/apps/$AppId/$ImageName",
        "https://cdn.akamai.steamstatic.com/steamcommunity/public/images/apps/$AppId/$ImageName",
        $PreferredUrl
    )) {
        if (-not [string]::IsNullOrWhiteSpace($u) -and -not $seenUrls.ContainsKey($u)) {
            $seenUrls[$u] = $true
            [void]$candidateUrls.Add($u)
        }
    }

    foreach ($url in $candidateUrls) {
        try {
            Invoke-WebRequest -Uri $url -OutFile $DestinationPath -UseBasicParsing -TimeoutSec 10 -ErrorAction Stop
            if ((Test-Path $DestinationPath) -and ((Get-Item $DestinationPath).Length -gt 0)) {
                return $true
            }
            Remove-Item -Path $DestinationPath -Force -ErrorAction SilentlyContinue
        } catch {
            Remove-Item -Path $DestinationPath -Force -ErrorAction SilentlyContinue
        }
    }

    return $false
}

Function Get-Achievements {
    Write-Host "`n  [ ] Searching achievements . . ." -ForegroundColor DarkGray
    $settingsDir = Join-Path $global:HOME_DIR "$global:GameName\steam_settings"
    $imgDir = Join-Path $settingsDir "images"
    $langFile = Join-Path $settingsDir "supported_languages.txt"
    
    $secureKeyFile = Join-Path $global:HOME_DIR "steam_api_key.clixml"
    $plainKeyFile = Join-Path $global:HOME_DIR "key.txt"
    $apiKey = $null

    if (Test-Path $secureKeyFile) {
        try {
            $secureString = Import-Clixml -Path $secureKeyFile
            $ptr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureString)
            $apiKey = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($ptr)
            [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
        } catch {
            Write-Host "  [-] Failed to decrypt secure API key. It may have been created on another machine or user account." -ForegroundColor Yellow
        }
    }

    if (-not $apiKey -and (Test-Path $plainKeyFile)) {
        $apiKey = (Get-Content $plainKeyFile).Trim()
        if (-not [string]::IsNullOrWhiteSpace($apiKey)) {
            try {
                $secureString = ConvertTo-SecureString $apiKey -AsPlainText -Force
                $secureString | Export-Clixml -Path $secureKeyFile
                Remove-Item $plainKeyFile -Force
                Write-Host "  [i] Automatically encrypted key.txt into secure steam_api_key.clixml and deleted the plain-text file." -ForegroundColor Cyan
            } catch {
                Write-Host "  [-] Failed to encrypt API key." -ForegroundColor Yellow
            }
        }
    }
    
    $htaAch = Join-Path $global:HOME_DIR "Tools\GSE_achievements_language.hta"
    $achLanguage = "en"
    $forceFix = $false
    
    if (Test-Path $htaAch) {
        $achLangOut = (cmd.exe /c "mshta.exe `"$htaAch`" `"$langFile`"") | Select-Object -Last 1
        if ($achLangOut) {
            $achLangOut = $achLangOut.Trim()
            if ($achLangOut -eq "ForceFix") {
                $forceFix = $true
            } else {
                $achLanguage = $achLangOut
            }
        }
    }

    $achievementsObj = @()
    $apiSuccess = $false
    $failedImageCount = 0

    if ($apiKey) {
        try {
            $apiUrl = "https://api.steampowered.com/ISteamUserStats/GetSchemaForGame/v2/?key=$apiKey&appid=$global:GameAppID&l=$achLanguage"
            $schema = Invoke-RestMethod -Uri $apiUrl -ErrorAction Stop
            
            if ($schema.game.availableGameStats.stats) {
                $statsJsonPath = Join-Path $settingsDir "stats.json"
                $statsArray = @()
                foreach ($stat in $schema.game.availableGameStats.stats) {
                    $type = "int"
                    if ($stat.defaultvalue -is [double] -or $stat.defaultvalue -match "\.") {
                        $type = "float"
                    }
                    $statsArray += [ordered]@{
                        name = $stat.name
                        type = $type
                        defaultvalue = $stat.defaultvalue
                    }
                }
                $statsArray | ConvertTo-Json -Depth 3 | Out-File -FilePath $statsJsonPath -Encoding UTF8
                Write-Host "  [x] Stats generated with $($statsArray.Count) stats in stats.json!" -ForegroundColor Green
            }
            
            if ($schema.game.availableGameStats.achievements) {
                if (-not (Test-Path $imgDir)) { New-Item -ItemType Directory -Path $imgDir | Out-Null }
                
                $count = 0
                $total = $schema.game.availableGameStats.achievements.Count
                
                foreach ($ach in $schema.game.availableGameStats.achievements) {
                    $count++
                    $finalName = $ach.displayName
                    $finalDesc = $ach.description
                    $iconUrl = $ach.icon
                    $grayUrl = $ach.icongray
                    $apiName = $ach.name
                    $isHidden = [bool]($ach.hidden)

                    Write-Host "   [$count/$total]   $finalName" -ForegroundColor Green

                    $iconName = ""
                    $grayName = ""
                    
                    if ($iconUrl) {
                        $iconName = ($iconUrl -split '/')[-1]
                        $iconDest = Join-Path $imgDir $iconName
                        if (-not (Save-AchievementImage -AppId $global:GameAppID -ImageName $iconName -DestinationPath $iconDest -PreferredUrl $iconUrl)) {
                            $failedImageCount++
                        }
                    }
                    if ($grayUrl) {
                        $grayName = ($grayUrl -split '/')[-1]
                        $grayDest = Join-Path $imgDir $grayName
                        if (-not (Save-AchievementImage -AppId $global:GameAppID -ImageName $grayName -DestinationPath $grayDest -PreferredUrl $grayUrl)) {
                            $failedImageCount++
                        }
                    }

                    $achievementsObj += [ordered]@{
                        description = if ($finalDesc) { $finalDesc } else { "" }
                        displayName = if ($finalName) { $finalName } else { "" }
                        hidden      = $isHidden
                        icon        = if ($iconName) { "images/$iconName" } else { "" }
                        icongray    = if ($grayName) { "images/$grayName" } else { "" }
                        name        = $apiName
                    }
                }
                $apiSuccess = $true
            } elseif ($schema.game -and -not $schema.game.availableGameStats) {
                Write-Host "  [x] No achievements." -ForegroundColor Green
                return
            }
        } catch {
            Write-Host "  [-] Steam API failed or rejected key. Falling back to SteamDB..." -ForegroundColor Yellow
        }
    } else {
        Write-Host "  [-] No valid API key found. Using SteamDB..." -ForegroundColor Yellow
    }

    if (-not $apiSuccess) {
        $dbHtml = Invoke-FlareSolverr -Url "https://steamdb.info/app/$global:GameAppID/stats/"
        if (-not $dbHtml) {
            Write-Host "  [-] No achievements found on SteamDB." -ForegroundColor Yellow
            return
        }
        
        $steamHtml = ""
        if (-not $forceFix) {
            try {
                $steamHtml = (Invoke-WebRequest -Uri "https://steamcommunity.com/stats/$global:GameAppID/achievements/" -Headers @{ "Accept-Language" = $achLanguage } -UseBasicParsing).Content
            } catch {}
        }
        
        $blocks = $dbHtml -split '<div class="achievement"'
        if ($blocks.Count -le 1) {
            Write-Host "  [x] No achievements." -ForegroundColor Green
            return
        }
        
        if (-not (Test-Path $imgDir)) { New-Item -ItemType Directory -Path $imgDir | Out-Null }
        
        $count = 0
        $total = $blocks.Count - 1
        
        foreach ($b in ($blocks | Select-Object -Skip 1)) {
            if ($b -match 'id="achievement-([^"]+)"') {
                $count++
                $apiName = $matches[1]
                $name = ""
                $desc = ""
                $iconUrl = ""
                $grayUrl = ""
                
                if ($b -match '<div class="achievement_name">([\s\S]*?)</div>') {
                    $name = $matches[1] -replace '<[^>]+>', ''
                    $name = $name.Trim() -replace '&quot;', '"' -replace '&amp;', '&' -replace '&#39;', "'"
                }
                if ($b -match '<div class="achievement_desc">([\s\S]*?)</div>') {
                    $desc = $matches[1] -replace '<[^>]+>', ''
                    $desc = $desc.Trim() -replace '&quot;', '"' -replace '&amp;', '&' -replace '&#39;', "'"
                }
                
                $imgs = [regex]::Matches($b, 'data-name="([^"]+\.(?:jpg|jpeg|png|webp))"')
                if ($imgs.Count -ge 2) {
                    $grayUrl = $imgs[0].Groups[1].Value
                    $iconUrl = $imgs[1].Groups[1].Value
                } elseif ($imgs.Count -eq 1) {
                    $grayUrl = $imgs[0].Groups[1].Value
                    $iconUrl = $grayUrl
                }
                
                $isHidden = [bool]($b -match 'text-muted|achievement_hidden')
                $iconName = ($iconUrl -split '/')[-1]
                $grayName = ($grayUrl -split '/')[-1]
                
                $finalName = $name
                $finalDesc = $desc
                
                if (-not $forceFix -and $steamHtml -and $iconName) {
                    $escIcon = [regex]::Escape($iconName)
                    $locPattern = '(?s)' + $escIcon + '.*?<h3>(?<lname>[^<]+)</h3>\s*<h5[^>]*>(?<ldesc>[^<]*)</h5>'
                    if ($steamHtml -match $locPattern) {
                        $finalName = $matches['lname'].Trim() -replace '&quot;', '"' -replace '&amp;', '&' -replace '&#39;', "'"
                        $finalDesc = $matches['ldesc'].Trim() -replace '&quot;', '"' -replace '&amp;', '&' -replace '&#39;', "'"
                    }
                }
                
                Write-Host "   [$count/$total]   $finalName" -ForegroundColor Green
                
                if ($iconName) {
                    $iconDest = Join-Path $imgDir $iconName
                    if (-not (Save-AchievementImage -AppId $global:GameAppID -ImageName $iconName -DestinationPath $iconDest)) {
                        $failedImageCount++
                    }
                }
                if ($grayName) {
                    $grayDest = Join-Path $imgDir $grayName
                    if (-not (Save-AchievementImage -AppId $global:GameAppID -ImageName $grayName -DestinationPath $grayDest)) {
                        $failedImageCount++
                    }
                }
                
                $achievementsObj += [ordered]@{
                    description = $finalDesc
                    displayName = $finalName
                    hidden      = $isHidden
                    icon        = if ($iconName) { "images/$iconName" } else { "" }
                    icongray    = if ($grayName) { "images/$grayName" } else { "" }
                    name        = $apiName
                }
            }
        }
    }

    if ($achievementsObj.Count -gt 0) {
        $jsonPath = Join-Path $settingsDir "achievements.json"
        $achievementsObj | ConvertTo-Json -Depth 4 | Out-File -FilePath $jsonPath -Encoding UTF8
        Write-Host "  [x] Achievements JSON generated with $($achievementsObj.Count) achievements!" -ForegroundColor Green
        if ($failedImageCount -gt 0) {
            Write-Host "  [-] Warning: Failed to download $failedImageCount achievement image(s)." -ForegroundColor Yellow
        }
    } else {
        Write-Host "  [-] Failed to parse achievements." -ForegroundColor Red
    }
}

Function Process-SteamApiInteractive {
    $gameDir = Join-Path $global:HOME_DIR $global:GameName
    $settingsDir = Join-Path $gameDir "steam_settings"
    if (-not (Test-Path $settingsDir)) { New-Item -ItemType Directory -Path $settingsDir | Out-Null }

    $apiFiles = Get-ChildItem -Path $global:HOME_DIR -Filter "*steam_api*.dll" -File
    $apiFileToProcess = $null

    foreach ($f in $apiFiles) {
        $check = Test-SteamApiFile -FilePath $f.FullName
        if ($check.Valid) {
            $res = [System.Windows.Forms.MessageBox]::Show("This '$($f.Name)' is from this game?", "STEAM_API", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Information)
            if ($res -eq [System.Windows.Forms.DialogResult]::Yes) {
                $apiFileToProcess = $f.FullName
                break
            }
        }
    }

    if (-not $apiFileToProcess) {
        $res = [System.Windows.Forms.MessageBox]::Show("Do you want to search the original steam_api of this game to continue?", "STEAM_API", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Information)
        if ($res -eq [System.Windows.Forms.DialogResult]::Yes) {
            $dialog = New-Object System.Windows.Forms.OpenFileDialog
            $dialog.InitialDirectory = $global:HOME_DIR
            $dialog.Filter = "steam_api (*.dll) | *.dll"
            $dialog.Title = "Select original steam_api.dll"
            if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                $apiFileToProcess = $dialog.FileName
            }
        }
    }

    if ($apiFileToProcess) {
        $check = Test-SteamApiFile -FilePath $apiFileToProcess
        if ($check.Valid) {
            if (Get-SteamInterfaces -FilePath $apiFileToProcess) {
                $interfacesTxt = Join-Path $global:HOME_DIR "steam_interfaces.txt"
                if (Test-Path $interfacesTxt) {
                    Move-Item -Path $interfacesTxt -Destination (Join-Path $settingsDir "steam_interfaces.txt") -Force
                }
                Invoke-GoldbergEmulatorFork -FilePath $apiFileToProcess -ApiName $check.ApiName -ApiBits $check.ApiBits -DestinationDir $gameDir
            }
        }
    }
}

# -----------------------------------------------------------------------------
# MAIN EXECUTION & ARGUMENT HANDLING
# -----------------------------------------------------------------------------

if ($Help -or $h) {
    Show-Help
    Read-Host "Press Enter to exit"
    exit
}

if ($Toast -or $t) {
    $ctx = Get-FileContext -WantedName "achievements" -WantedExtension "json"
    if ($ctx) {
        Write-Host "Achievement JSON selected: $($ctx.FullPath)" -ForegroundColor Green
    }
    Read-Host "Press Enter to exit"
    exit
}

if ($Interfaces -or $i) {
    $ctx = Get-FileContext -WantedName "steam_api" -WantedExtension "dll"
    if ($ctx) {
        $apiCheck = Test-SteamApiFile -FilePath $ctx.FullPath
        if ($apiCheck.Valid) {
            $null = Get-SteamInterfaces -FilePath $ctx.FullPath
        }
    }
    Read-Host "Press Enter to exit"
    exit
}

if ($Emulator -or $e) {
    $ctx = Get-FileContext -WantedName "steam_api" -WantedExtension "dll"
    if ($ctx) {
        $apiCheck = Test-SteamApiFile -FilePath $ctx.FullPath
        if ($apiCheck.Valid) {
            Invoke-GoldbergEmulatorFork -FilePath $ctx.FullPath -ApiName $apiCheck.ApiName -ApiBits $apiCheck.ApiBits
        }
    }
    Read-Host "Press Enter to exit"
    exit
}

if ($ie) {
    $ctx = Get-FileContext -WantedName "steam_api" -WantedExtension "dll"
    if ($ctx) {
        $apiCheck = Test-SteamApiFile -FilePath $ctx.FullPath
        if ($apiCheck.Valid) {
            if (Get-SteamInterfaces -FilePath $ctx.FullPath) {
                Invoke-GoldbergEmulatorFork -FilePath $ctx.FullPath -ApiName $apiCheck.ApiName -ApiBits $apiCheck.ApiBits
            }
        }
    }
    Read-Host "Press Enter to exit"
    exit
}

if ($InputFile) {
    $FilePath = $InputFile[0]
    if (Test-Path $FilePath) {
        $name = [System.IO.Path]::GetFileName($FilePath)
        
        if ($name -eq "achievements.json") {
            Write-Host "Achievement JSON dropped. Validating..."
            try {
                $json = Get-Content $FilePath | ConvertFrom-Json
                Write-Host "JSON is valid with $($json.Count) achievements." -ForegroundColor Green
            } catch {
                Write-Host "Invalid JSON syntax." -ForegroundColor Red
            }
            Read-Host "Press Enter to exit"
            exit
        } elseif ($name -match "steam_api") {
            $apiCheck = Test-SteamApiFile -FilePath $FilePath
            if ($apiCheck.Valid) {
                if (Get-SteamInterfaces -FilePath $FilePath) {
                    Invoke-GoldbergEmulatorFork -FilePath $FilePath -ApiName $apiCheck.ApiName -ApiBits $apiCheck.ApiBits
                }
            }
            Read-Host "Press Enter to exit"
            exit
        }
    }
}

while ($true) {
    Show-Banner
    $searchQuery = Show-SearchInput
    
    if (-not $searchQuery) { break }
    if (Search-Game -Query $searchQuery) {
        if (Confirm-Game) {
            Get-Dlcs
            Get-UserConfigs
            Get-Achievements
            Process-SteamApiInteractive
            
            Write-Host "`n`nPress any key to return to search . . ." -ForegroundColor Yellow
            $null = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        }
    }
}

Write-Host "Exiting..."

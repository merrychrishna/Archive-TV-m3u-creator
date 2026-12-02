#requires -Version 5.1
param(
    [switch]$ScheduledRefresh,
    [switch]$ProxyWorker,
    [int]$ProxyParentProcessId = 0,
    [ValidateSet('Register','Status','Pause','Resume','Remove','EnableAll','PauseAll','SetSourceSchedule','RefreshDue','RefreshAll','RefreshSelected','UpdateHierarchy')]
    [string]$SchedulerAction,
    [string]$RunTime = '03:00',
    [string[]]$SourceId,
    [ValidateSet('Daily','Weekly','Monthly','Manual')]
    [string]$Frequency
)

# V6.9.48: Prevent PowerShell network-request progress displays from flashing.
$ProgressPreference = 'SilentlyContinue'


<#
ARCHIVE TV SOURCE LIBRARY MANAGER - FRESH V6.9.65
- v6.9.65: raises default Archive.org metadata concurrency from 3 to 5. The 8-worker ceiling, 60-second per-item deadline, bounded proxy attempts, retry cap, 2,000 ms proxy eligibility, rate-limit backoff, adaptive concurrency reduction, checkpointing, pagination, and output rules remain unchanged. A saved setting of 3 (the previous default) migrates to 5; other valid custom values are retained.
- v6.9.63: removes full sequential proxy benchmarking from metadata-batch startup; metadata requests use at most three already-verified proxies and have a hard 60-second overall runspace deadline with timeout cancellation and dashboard reporting. Checkpoints, cursor pagination, proxy library contents, and import/output rules are preserved.
- v6.9.63: serializes manager/worker log appends with a named mutex and shared-read file access; log contention is non-fatal so it cannot terminate background proxy discovery.
- Starts with empty manager state unless a v4 state file already exists.
- Archive.org import options:
    Archive.org cursor-based Scraping API (default)
    Configurable custom HTTPS JSON API provider (GET; none/page/cursor pagination)
    Separate existing HTTPS M3U import
- Search URL auto-discovery tests plausible query interpretations using independent Advanced Search count-only requests.
- The /details/movies category URL is treated as mediatype:movies, not collection:movies.
- Full-search source M3Us are preserved separately from operational playlists.
- Programme and Commercial sources, collections and profiles are separate.
- Does not alter Docker, existing master playlists, or existing channel playlists.
- Never overwrites an existing M3U; new outputs receive unique names.
- Refuses to repeat an already-registered identical source query/type.
- Full-source imports have no maximum result/page cap; Scraping API cursor pagination runs to completion.
- Optional expected counts default to zero and are verification only.
- Parses Archive.org file extensions without treating metadata names as filesystem paths.
- Autosaves resumable Scrape API checkpoints and JSONL journals on D:.
- Resumes interrupted queries; final short page without cursor is treated as terminal.
- Aggregates no-video warnings on screen while retaining per-item details in the log.
- All interactive menus and data-entry prompts use 0=Back; the main menu uses 0=Exit. Blank input retains each promptâ€™s documented default/optional behavior.
- v5.5 workflow: complete source M3Us -> named Master Libraries with explicit source membership -> profiles from selected Master Libraries -> channel playlists.
- No separate Collections stage; legacy collections are migrated into Master Libraries.
- Scheduled source refreshes cascade to dependent Master Libraries, profiles and channels only after successful source validation.
- v5.6: source update management supports per-source enable/disable and manually selecting one or many sources to refresh; scheduled runs refresh enabled sources only.
- v5.7: source refresh selection is surfaced in Master Library Management; refresh one library's selected sources or all refreshable registered sources, then cascade to every dependent library/profile/channel.
- v5.8: language filtering is configured independently inside each Master Library; source M3Us remain complete and profiles inherit the filtered library output.
- v5.8.8: 500-item default Scrape API pages, configurable request timeouts/retries, Archive.org rate-limit cooldowns, progress watchdog, and single-manager-instance protection.
- v5.8.9: Master Libraries are stored under master_libraries by type/category; terminal checkpoint finalization recovers missing fields; optional manual ProxyScrape proxy selection (no rotation; direct connection default).
- v5.9.0: terminal checkpoints have a dedicated no-network recovery route, journal/output counts are verified with JSON discrepancy reports, and resume imports use the operation lock.
- v5.9.1: reconciles existing terminal outputs without rewriting or scraping; improves resume status reporting; validates ProxyScrape candidates before selection; persists proxy-test status; fixes settings initialization enumeration.
- v5.9.7: consolidates archive supporting data under archived_large_M3Us\_data and Master Library supporting data under master_libraries\_data. M3U outputs remain in their library folders; existing files are not automatically migrated.
- Language filters apply downstream; complete source imports and refreshes retain every language.
- Channel splits support genre/group, custom label, decade, and custom decade groups.
- v6.9.2: separates source and Master Library responsibilities; adds multiple hierarchy-aware merged Programme + Commercial Master Libraries; adds two-axis fluorescent menu gradients and clears each menu redraw.
- v6.9.3: adds a provider chooser with Archive.org cursor scraping as the default, configurable HTTPS JSON API search/pagination adapters, scheduled/manual refresh using the saved provider contract, and separate complete HTTPS M3U import.
- v6.9.4: adds bounded parallel Archive.org metadata requests, frequent live progress, elapsed-rate/ETA reporting, and more frequent checkpoint commits without changing cursor pagination.
- v6.9.6: replaces scrolling progress messages with a fixed live dashboard, gradient examined/playable counters, progress bars, and a refreshing status line; detailed events remain in the log.
- v6.9.7: verifies source unregistration after saving, protects shared checkpoints during deletion, and replaces silent duplicate-query rejection with an explicit review / refresh / independent-copy workflow.
- v6.9.8: standardizes navigation so entering 0 returns from the current menu or cancels the current prompt; displays 0=Back consistently, with 0=Exit on the main menu.
- v6.9.9: speed-tests every saved working proxy at startup and at safe import-batch boundaries, ranks passing proxies fastest-first, and persists the queue order.
- v6.9.10: adds live dashboard reporting for the last successfully used proxy endpoint, its speed/rank, automatic proxy changes and switch reasons; logs proxy changes without exposing credentials.
- v6.9.14: changes automatic proxy refresh to 5 minutes, adds bounded ProxyScrape free-list discovery, and retains API feeds and GeoNode.
- v6.9.17: reads ProxyScrape HTTPS-capable HTTP candidates from its structured public mirror; verifies each proxy with Archive.org Advanced Search plus metadata requests; records failure stage and detail; distinguishes discovered, tested and verified counts.
- v6.9.15: fixes PowerShell pipeline pollution from collection Add() methods and post-increment expressions in proxy discovery/testing; validates provider candidates; suppresses transient web-request progress UI; corrects log version label.
- v6.9.17: replaces brittle HTML-only proxy extraction with ProxyScrape structured HTTP proxy data (HTTPS-capable entries), verifies candidates through Archive.org Advanced Search and metadata endpoints, records failure stage/details, and exposes discovery/test/verification counts in the dashboard.
- v6.9.17: adds detailed proxy diagnostics with per-provider unique counts, duplicate totals, verification outcomes by stage, candidate-level failure reasons, active connection details, timestamps, and a persistent latest-run report under system\proxy-manager.
- v6.9.18: fixes PowerShell array enumeration in all three proxy discovery/verification functions so each endpoint is processed individually; adds defensive verification-result normalization to prevent missing properties from terminating discovery.
- v6.9.19: runs proxy discovery and verification in a separate PowerShell worker window so manager startup and import operations do not wait for the full candidate pool; a named mutex prevents overlapping workers.
- v6.9.50: Archive.org Scraping API and metadata requests rotate through the fastest verified proxies in sequential groups of five; failed proxies are retired from the active pool, request timeouts are bounded, and cursor/checkpoint behavior remains unlimited.
- v6.9.51: adds a persistent hidden ProxyScrape discovery worker that refreshes the existing API/mirror feeds on the configured interval, verifies and merges new candidates, and exits with its manager; Scraping API retries are limited to one five-proxy group per attempt with visible per-proxy timing and failover logs.
- v6.9.52: adds a whole-batch verification watchdog, asynchronous runspace cancellation/cleanup, explicit timeout results for unfinished candidates, and per-candidate progress logging so one stuck proxy test cannot freeze discovery progress.
- v6.9.11: automatically discovers HTTP proxy candidates from ProxyScrape and GeoNode, tests them against Archive.org, maintains a fastest-first verified queue, and refreshes discovery at startup and during long imports.- v6.9.53: runs Archive.org Scraping API POSTs in monitored background jobs so the dashboard refreshes during network waits; shows live elapsed/request/proxy/attempt status, immediately records proxy failover, adds a whole-request-attempt watchdog, and labels ETA as pending until the first successful page establishes a processing rate. - v6.9.54: keeps transient discovery and request failures recoverable, retries discovery sooner after errors, bounds additional request recovery rounds, preserves verified proxies/checkpoints, and stamps the dashboard with the running version.
- v6.9.55: removes console/dashboard and proxy-status file reads from the Scraping API wait loop; polls the request job and independent stopwatch only; dispatches stalled-job cancellation and cleanup asynchronously; makes dashboard refresh failures non-blocking and reports timeout/failover after each proxy.
- v6.9.56: serializes proxy-library writes with a named interprocess mutex, uses unique temporary files and atomic replacement with bounded retries, merges concurrent proxy metadata updates, and logs metadata-batch/checkpoint progress.
- v6.9.57: refreshes the Archive.org import dashboard once per second during asynchronous Scraping API waits, showing elapsed time, active proxy, and timeout/failover status while retaining stopwatch-based timeout enforcement.
- v6.9.58: increases sequential verified-proxy failover groups from five to twenty for Archive.org Scraping API and metadata requests; preserves rate-limit cooldowns, request watchdogs, and checkpoint behavior.
- v6.9.59: enforces a 1,500 ms maximum measured proxy response time; only recently confirmed, successful proxies at or below the threshold enter request queues; slow verification results are rejected and slow active proxies are removed from eligibility.
- v6.9.60: raises the maximum measured proxy response time to 2,000 ms; retains verified-only selection, twenty-proxy failover groups, and all checkpoint and rate-limit protections.

#>

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$ProjectRoot = 'D:\Archive-TV\Archive_TV_System'
$ArchiveRoot = Join-Path $ProjectRoot 'archived_large_M3Us'
$ProgrammeSources = Join-Path $ArchiveRoot 'programme-sources'
$CommercialSources = Join-Path $ArchiveRoot 'commercial-sources'
$OriginalSourceRoot = Join-Path $ArchiveRoot 'original-sources'
$ArchiveDataRoot = Join-Path $ArchiveRoot '_data'
$MasterLibraryRoot = Join-Path $ProjectRoot 'master_libraries'
$MasterDataRoot = Join-Path $MasterLibraryRoot '_data'
$CuratedMasterRoot = Join-Path $MasterLibraryRoot '_curated_from_large_sources'
$CuratedProfilesRoot = Join-Path $MasterLibraryRoot '_curated_profiles_and_channels'
$ProgrammeExtractRoot = Join-Path $CuratedMasterRoot 'programme\Source-Extracts'
$CommercialExtractRoot = Join-Path $CuratedMasterRoot 'commercial\Source-Extracts'
$ReviewRoot = Join-Path $MasterDataRoot 'review'
$ProgrammeMasterRoot = Join-Path $CuratedMasterRoot 'programme'
$CommercialMasterRoot = Join-Path $CuratedMasterRoot 'commercial'
$MergedMasterRoot = Join-Path $CuratedMasterRoot 'merged'
$ProgrammeMasterCategories = @('Movies','TV Shows','Cartoons','Custom')
$CommercialMasterCategories = @('Advertisements','Trailers','Both','Custom')
$ProfileLibraryRoot = Join-Path $CuratedProfilesRoot 'profiles'
$CheckpointRoot = Join-Path $ArchiveDataRoot 'checkpoints'
$LegacyCheckpointRoot = Join-Path $ArchiveRoot 'checkpoints'
$LegacyReviewRoot = Join-Path $MasterLibraryRoot 'review'
$PlaylistRoot = Join-Path $ProjectRoot 'channel-playlists'
$CommercialPlaylistRoot = Join-Path $ProjectRoot 'commercial-playlists'
$StateRoot = Join-Path $ProjectRoot 'system\source-library-manager-v4' # Preserve and migrate existing v4 state
$StateFile = Join-Path $StateRoot 'manager-state.json'
$LogRoot = Join-Path $ProjectRoot 'logs'
$LogFile = Join-Path $LogRoot ("Fresh-v6.9.51-{0}.log" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))

$ScrapeEndpoint = 'https://archive.org/services/search/v1/scrape'
$AdvancedEndpoint = 'https://archive.org/advancedsearch.php'
$MetadataEndpoint = 'https://archive.org/metadata/'
$BackupRoot = Join-Path $ArchiveDataRoot 'backups\source-refresh'
$MasterBackupRoot = Join-Path $MasterDataRoot 'backups'
$RefreshStaging = Join-Path $ArchiveDataRoot 'refresh-staging'
$RandomizedRoot = Join-Path $ProjectRoot 'live\randomized'
$RuntimePath = Join-Path $ProjectRoot 'scripts\playout_D_runtime_V4_20261117.py'
$ManagerLockPath = Join-Path $StateRoot 'manager-operation.lock'
$ManagerInstanceLockPath = Join-Path $StateRoot 'manager-instance.lock'
$ImportSettingsPath = Join-Path $StateRoot 'import-settings.json'
$ProxyLibraryRoot = Join-Path $ProjectRoot 'system\proxy-manager'
$ProxyLibraryPath = Join-Path $ProxyLibraryRoot 'working-proxies.json'
$script:ProxyDiscoveryPausePath = Join-Path $ProxyLibraryRoot 'proxy-discovery-paused-for-import.lock'
$VerifiedProxyListPath = Join-Path $ProxyLibraryRoot 'verified-proxies.json'
$script:MaxProxyResponseMs = 2000.0
$script:LastProxyBenchmarkAt = [datetime]::MinValue
$script:LastProxyDiscoveryAt = [datetime]::MinValue
$script:ProxyDiscoveryInProgress = $false
$script:LastProxyDiscoveryCandidateCount = 0
$script:LastProxyDiscoveryTestedCount = 0
$script:LastProxyDiscoveryVerifiedCount = 0
$script:LastProxyDiscoveryState = 'Not run'
$script:LastProxyProviderStats = @()
$script:LastProxyProviderRawCounts = @{}
$script:LastProxyProviderErrors = @{}
$script:LastProxyVerificationResults = @()
$script:LastProxyDiscoveryFinishedAt = $null
$script:LastProxyDiscoveryDurationMs = 0
$script:LastProxyDiscoveryDuplicateCount = 0
$script:LastProxyDiscoveryInvalidCount = 0
$script:LastProxyDiscoveryError = ''
$script:ProxyDiagnosticsPath = Join-Path $ProxyLibraryRoot 'last-discovery-diagnostics.json'
$script:ImportSettings = [pscustomobject]@{ PageSize=500; MetadataTimeoutSeconds=60; MaxRetries=2; RateLimitCooldownSeconds=300; NoProgressWarningMinutes=3; MetadataConcurrency=5; ProxyEnabled=$false; ProxyProtocol='http'; ProxyAddress=''; ProxyPort=0; ProxyLastTestStatus='not-tested'; ProxyLastTestAt=''; ProxyAutoEnabled=$true; ProxyAutoDiscoverEnabled=$true; ProxyRefreshMinutes=5; ProxyAutoDirectFallback=$false }
$script:ManagerInstanceLock = $null
$HierarchyStatusPath = Join-Path $StateRoot 'hierarchy-status.json'
$ScheduleConfigPath = Join-Path $StateRoot 'refresh-schedule.json'
$script:ExcludeNonEnglish = $false
$script:NoVideoSkipped = 0
$script:MetadataFailures = 0
$script:ArchiveImportDashboardActive = $false
$script:ProxyCandidates = @()
$script:ActiveProxy = $null
$script:ActiveProxyStatus = 'Not connected yet'
$script:LastProxySwitchAt = ''
$script:LastProxySwitchFrom = ''
$script:LastProxySwitchTo = ''
$script:LastProxySwitchReason = 'No proxy switch recorded'
$script:LastProxyFailureReason = ''


# v5.8.3 console colour layer. Explicit per-message colours remain respected.
function Get-ArchiveConsoleColor {
    param([string]$Text)

    # Operational states always take priority.
    if ($Text -match '(?i)\b(ERROR|FAILED|FAILURE|EXCEPTION)\b') { return [ConsoleColor]::Red }
    if ($Text -match '(?i)\b(WARNING|WARN|PENDING|SCHEDULED|AWAITING|DUE|STALE|IN PROGRESS|REFRESHING|UPDATING)\b') { return [ConsoleColor]::Yellow }
    if ($Text -match '(?i)\b(DISABLED|PAUSED|INACTIVE|NOT REGISTERED)\b') { return [ConsoleColor]::DarkGray }
    if ($Text -match '(?i)\b(SUCCESS|COMPLETE|COMPLETED|PASS|ACTIVE|ENABLED|UPDATED)\b') { return [ConsoleColor]::Green }

    # Consistent work-category colors across all menus.
    if ($Text -match '(?i)(SOURCE MANAGEMENT|SOURCE M3U|ARCHIVE\.ORG SOURCE|SOURCES:|REGISTER SOURCE|SOURCE REGISTRATION|SCRAP(E|ING)|QUERY(ING)?|SEARCH(ING)?|ARCHIVE\.ORG IMPORT)') { return [ConsoleColor]::Blue }
    if ($Text -match '(?i)(MASTER LIBRARY|MASTER LIBRARIES|MASTER \[)') { return [ConsoleColor]::Green }
    if ($Text -match '(?i)(PROFILE MANAGEMENT|PROFILES?:|PROFILES? FROM|PROFILE \[|LANGUAGE FILTER|GENRE FILTER|DECADE FILTER)') { return [ConsoleColor]::Magenta }
    if ($Text -match '(?i)(CHANNEL MANAGEMENT|CHANNEL PLAYLIST|CHANNELS:|LIVE PLAYBACK|PUBLISH CHANNEL)') { return [ConsoleColor]::DarkCyan }

    # General administration and navigation.
    if ($Text -match '(?i)(SCHEDUL|AUTOMATION|REFRESH STATUS|UPDATER|HIERARCHY UPDATE|RANDOMIZATION|RANDOMIZE|SHUFFLE|SYSTEM AND MAINTENANCE|DIAGNOSTIC|OVERVIEW|INITIAL CONTENT WORKFLOW|ONGOING MANAGEMENT)') { return [ConsoleColor]::Gray }
    if ($Text -match '^\s*[-=]{3,}') { return [ConsoleColor]::Gray }

    return [ConsoleColor]::Gray
}

function Initialize-ArchiveGradientSupport {
    if (Get-Variable -Name ArchiveGradientSupportChecked -Scope Script -ErrorAction SilentlyContinue) {
        return [bool]$script:ArchiveGradientSupportEnabled
    }

    $script:ArchiveGradientSupportChecked = $true
    $script:ArchiveGradientSupportEnabled = $false
    $script:ArchiveGradientEscape = [string][char]27

    # Windows PowerShell 5.1 requires a real ESC character.
    # Enable VT processing only when the native console supports it.
    if ($Host.Name -ne 'ConsoleHost') {
        return $false
    }

    try {
        if (-not ('ArchiveTvConsoleVTNative' -as [type])) {
            Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class ArchiveTvConsoleVTNative {
    [DllImport("kernel32.dll", SetLastError=true)]
    public static extern IntPtr GetStdHandle(int nStdHandle);

    [DllImport("kernel32.dll", SetLastError=true)]
    public static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);

    [DllImport("kernel32.dll", SetLastError=true)]
    public static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);
}
"@ -ErrorAction Stop
        }

        $handle = [ArchiveTvConsoleVTNative]::GetStdHandle(-11)
        [uint32]$mode = 0

        if ($handle -eq [IntPtr]::Zero) {
            return $false
        }

        if (-not [ArchiveTvConsoleVTNative]::GetConsoleMode($handle, [ref]$mode)) {
            return $false
        }

        [uint32]$vtFlag = 0x0004
        [uint32]$newMode = $mode -bor $vtFlag

        if (($mode -band $vtFlag) -eq 0) {
            if (-not [ArchiveTvConsoleVTNative]::SetConsoleMode($handle, $newMode)) {
                return $false
            }
        }

        $script:ArchiveGradientSupportEnabled = $true
        return $true
    }
    catch {
        $script:ArchiveGradientSupportEnabled = $false
        return $false
    }
}

function Write-ArchiveHost {
    [CmdletBinding()]
    param(
        [Parameter(Position=0,ValueFromRemainingArguments=$true)] [object[]]$Object,
        [ConsoleColor]$ForegroundColor,
        [ConsoleColor]$MenuSectionColor,
        [ConsoleColor]$MenuDescriptionColor,
        [ConsoleColor]$BackgroundColor,
        [switch]$NoNewline,
        [object]$Separator = ' '
    )

    $hasExplicitColor = $PSBoundParameters.ContainsKey('ForegroundColor')
    $isMenuGradient = $PSBoundParameters.ContainsKey('MenuSectionColor')
    $useAnsi = $false

    if ($isMenuGradient) {
        $useAnsi = Initialize-ArchiveGradientSupport
    }

    $palettes = @(
        @(@(190,0,255),@(255,0,190),@(255,0,70),@(255,130,0),@(255,240,0),@(0,255,80)),
        @(@(0,255,255),@(0,150,255),@(80,0,255),@(210,0,255),@(255,0,150)),
        @(@(255,0,100),@(255,40,0),@(255,180,0),@(180,255,0),@(0,255,120)),
        @(@(120,0,255),@(0,80,255),@(0,220,255),@(0,255,160)),
        @(@(255,0,220),@(160,0,255),@(40,80,255),@(0,220,255)),
        @(@(255,80,0),@(255,220,0),@(120,255,0),@(0,255,180))
    )

    $fallbackPalettes = @(
        @([ConsoleColor]::Magenta,[ConsoleColor]::DarkMagenta,[ConsoleColor]::Red,[ConsoleColor]::DarkYellow,[ConsoleColor]::Yellow,[ConsoleColor]::Green),
        @([ConsoleColor]::Cyan,[ConsoleColor]::Blue,[ConsoleColor]::DarkBlue,[ConsoleColor]::Magenta,[ConsoleColor]::DarkMagenta),
        @([ConsoleColor]::Red,[ConsoleColor]::DarkRed,[ConsoleColor]::Yellow,[ConsoleColor]::Green,[ConsoleColor]::DarkGreen),
        @([ConsoleColor]::Magenta,[ConsoleColor]::Blue,[ConsoleColor]::Cyan,[ConsoleColor]::Green),
        @([ConsoleColor]::Magenta,[ConsoleColor]::DarkMagenta,[ConsoleColor]::Blue,[ConsoleColor]::Cyan),
        @([ConsoleColor]::DarkYellow,[ConsoleColor]::Yellow,[ConsoleColor]::Green,[ConsoleColor]::Cyan)
    )

    # Keep operational statuses out of the decorative gradient.
    $statusPattern = '(?i)\b(ERROR|FAILED|FAILURE|EXCEPTION|WARNING|WARN|PENDING|SCHEDULED|AWAITING|DUE|STALE|IN PROGRESS|REFRESHING|UPDATING|DISABLED|PAUSED|INACTIVE|NOT REGISTERED|SUCCESS|COMPLETE|COMPLETED|PASS|ACTIVE|ENABLED|UPDATED)\b'

    foreach ($entry in @($Object)) {
        $value = [string]$entry
        $lines = $value -split '\\r?\\n', -1

        for ($i = 0; $i -lt $lines.Count; $i++) {
            $line = $lines[$i]
            $isStatusLine = $line -match $statusPattern

            if ($isMenuGradient -and
                -not [string]::IsNullOrWhiteSpace($line) -and
                -not $isStatusLine) {

                if (-not (Get-Variable -Name ArchiveMenuGradientLine -Scope Script -ErrorAction SilentlyContinue)) {
                    $script:ArchiveMenuGradientLine = 0
                }

                # Reset the two-dimensional gradient at the start of each menu.
                if ($line -match '^\\s*(--- STEP|--- MERGED|INITIAL CONTENT WORKFLOW)') {
                    $script:ArchiveMenuGradientLine = 0
                }
                $lineNumber = [int]$script:ArchiveMenuGradientLine
                $verticalSteps = 4
                $verticalPosition = ($lineNumber % ($palettes.Count * $verticalSteps)) / [double]$verticalSteps
                $paletteIndex = [int][math]::Floor($verticalPosition)
                $nextPaletteIndex = ($paletteIndex + 1) % $palettes.Count
                $verticalFraction = $verticalPosition - $paletteIndex
                $script:ArchiveMenuGradientLine = $lineNumber + 1

                if ($useAnsi -and $line.Length -gt 0) {
                    $palette = $palettes[$paletteIndex]
                    $nextPalette = $palettes[$nextPaletteIndex]
                    $segments = New-Object System.Collections.Generic.List[string]
                    $lastStop = $palette.Count - 1
                    $nextLastStop = $nextPalette.Count - 1
                    $esc = $script:ArchiveGradientEscape

                    for ($x = 0; $x -lt $line.Length; $x++) {
                        $horizontalFraction = 0.0
                        if ($line.Length -gt 1) {
                            $horizontalFraction = $x / [double]($line.Length - 1)
                        }
                        $position = $horizontalFraction * $lastStop
                        $nextPosition = $horizontalFraction * $nextLastStop
                        $left = [int][math]::Floor($position)
                        $right = [int][math]::Min($lastStop, $left + 1)
                        $nextLeft = [int][math]::Floor($nextPosition)
                        $nextRight = [int][math]::Min($nextLastStop, $nextLeft + 1)
                        $horizontalBlend = $position - $left
                        $nextHorizontalBlend = $nextPosition - $nextLeft

                        $rgb = @()
                        for ($channel = 0; $channel -lt 3; $channel++) {
                            $horizontalRgb = $palette[$left][$channel] * (1 - $horizontalBlend) +
                                $palette[$right][$channel] * $horizontalBlend
                            $nextHorizontalRgb = $nextPalette[$nextLeft][$channel] * (1 - $nextHorizontalBlend) +
                                $nextPalette[$nextRight][$channel] * $nextHorizontalBlend
                            $valueRgb = [int][math]::Round(
                                $horizontalRgb * (1 - $verticalFraction) +
                                $nextHorizontalRgb * $verticalFraction
                            )
                            $rgb += $valueRgb
                        }

                        $segments.Add(
                            $esc + '[38;2;' + $rgb[0] + ';' + $rgb[1] + ';' +
                            $rgb[2] + 'm' + [string]$line[$x]
                        )
                    }

                    [Console]::Write(($segments -join '') + $esc + '[0m')

                    if ($i -lt ($lines.Count - 1) -or
                        -not ($PSBoundParameters.ContainsKey('NoNewline') -and $NoNewline)) {
                        [Console]::WriteLine()
                    }
                    continue
                }
                elseif ($line.Length -gt 0) {
                    # Safe fallback for hosts that cannot enable VT processing.
                    $fallback = $fallbackPalettes[$paletteIndex]

                    for ($x = 0; $x -lt $line.Length; $x++) {
                        $colorIndex = [int][math]::Floor(
                            ($x / [math]::Max(1,$line.Length)) * $fallback.Count
                        )
                        $colorIndex = [int][math]::Min($fallback.Count - 1, $colorIndex)

                        Microsoft.PowerShell.Utility\Write-Host `
                            -Object ([string]$line[$x]) `
                            -ForegroundColor $fallback[$colorIndex] `
                            -NoNewline
                    }

                    if ($i -lt ($lines.Count - 1) -or
                        -not ($PSBoundParameters.ContainsKey('NoNewline') -and $NoNewline)) {
                        Microsoft.PowerShell.Utility\Write-Host ''
                    }
                    continue
                }
            }

            if ($hasExplicitColor) {
                $color = $ForegroundColor
            }
            else {
                $color = Get-ArchiveConsoleColor -Text $line
            }

            $writeArgs = @{ Object=$line; ForegroundColor=$color }

            if ($PSBoundParameters.ContainsKey('BackgroundColor')) {
                $writeArgs.BackgroundColor = $BackgroundColor
            }

            if ($PSBoundParameters.ContainsKey('NoNewline') -and
                $NoNewline -and $i -eq ($lines.Count - 1)) {
                $writeArgs.NoNewline = $true
            }

            Microsoft.PowerShell.Utility\Write-Host @writeArgs
        }
    }
}
function Initialize-ManagerFolders {
    foreach ($path in @($ProjectRoot,$ArchiveRoot,$ProgrammeSources,$CommercialSources,$OriginalSourceRoot,
        $CheckpointRoot,$ArchiveDataRoot,$MasterDataRoot,(Join-Path $ArchiveDataRoot 'manifests'),(Join-Path $MasterDataRoot 'manifests'),$PlaylistRoot,$CommercialPlaylistRoot,$MasterLibraryRoot,$ProgrammeMasterRoot,$CommercialMasterRoot,
        $ProgrammeExtractRoot,$CommercialExtractRoot,$MergedMasterRoot,$ReviewRoot,$ProfileLibraryRoot,$StateRoot,$LogRoot,$BackupRoot,$MasterBackupRoot,$RefreshStaging,$RandomizedRoot,$ProxyLibraryRoot)) {
        if (-not (Test-Path -LiteralPath $path)) {
            New-Item -ItemType Directory -Path $path -Force | Out-Null
        }
    }
    foreach ($category in $ProgrammeMasterCategories) {
        $categoryPath=Join-Path $ProgrammeMasterRoot $category
        if (-not (Test-Path -LiteralPath $categoryPath)) { New-Item -ItemType Directory -Path $categoryPath -Force | Out-Null }
    }
    foreach ($category in $CommercialMasterCategories) {
        $categoryPath=Join-Path $CommercialMasterRoot $category
        if (-not (Test-Path -LiteralPath $categoryPath)) { New-Item -ItemType Directory -Path $categoryPath -Force | Out-Null }
    }
}


function Initialize-ImportSettings {
    $defaults = [ordered]@{
        PageSize = 500
        MetadataTimeoutSeconds = 60
        MaxRetries = 2
        RateLimitCooldownSeconds = 300
        NoProgressWarningMinutes = 3
        MetadataConcurrency = 5
        ProxyEnabled = $false
        ProxyProtocol = 'http'
        ProxyAddress = ''
        ProxyPort = 0
        ProxyLastTestStatus = 'not-tested'
        ProxyLastTestAt = ''
        ProxyAutoEnabled = $true
        ProxyAutoDiscoverEnabled = $true
        ProxyRefreshMinutes = 5
        ProxyAutoDirectFallback = $false
    }
    if (-not (Test-Path -LiteralPath $ImportSettingsPath)) {
        $defaults | ConvertTo-Json | Set-Content -LiteralPath $ImportSettingsPath -Encoding UTF8
        $script:ImportSettings = [pscustomobject]$defaults
        return
    }
    try {
        $saved = Get-Content -LiteralPath $ImportSettingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($key in @($defaults.Keys)) {
            $value = Get-OptionalPropertyValue -Object $saved -Name $key -Default $defaults[$key]
            if ($key -eq 'ProxyEnabled') { $defaults[$key] = ([string]$value -match '^(?i:true|1|yes)$'); continue }
            if ($key -eq 'ProxyProtocol') { if ([string]$value -match '^(?i:https?)$') { $defaults[$key] = ([string]$value).ToLowerInvariant() }; continue }
            if ($key -eq 'ProxyAddress') { $defaults[$key] = [string]$value; continue }
            if ($key -eq 'ProxyLastTestStatus') { if ([string]$value -in @('passed','failed','not-tested')) { $defaults[$key] = [string]$value }; continue }
            if ($key -eq 'ProxyLastTestAt') { $defaults[$key] = [string]$value; continue }
            if ($key -in @('ProxyAutoEnabled','ProxyAutoDiscoverEnabled','ProxyAutoDirectFallback')) { $defaults[$key] = ([string]$value -match '^(?i:true|1|yes)$'); continue }
            $number = 0
            if (-not [int]::TryParse([string]$value,[ref]$number)) { $number = [int]$defaults[$key] }
            switch ($key) {
                'PageSize' { if ($number -lt 1 -or $number -gt 1000) { $number = 500 } }
                'MetadataTimeoutSeconds' { if ($number -lt 10 -or $number -gt 600) { $number = 60 } }
                'MaxRetries' { if ($number -lt 0 -or $number -gt 5) { $number = 2 } }
                'RateLimitCooldownSeconds' { if ($number -lt 30 -or $number -gt 3600) { $number = 300 } }
                'NoProgressWarningMinutes' { if ($number -lt 1 -or $number -gt 60) { $number = 3 } }
                'MetadataConcurrency' { if ($number -lt 1 -or $number -gt 8) { $number = 5 }; if ($number -eq 3) { $number = 5 } }
                'ProxyRefreshMinutes' { if ($number -eq 20) { $number = 5 }; if ($number -lt 5 -or $number -gt 240) { $number = 5 } }
                'ProxyPort' { if ($number -lt 1 -or $number -gt 65535) { $number = 0 } }
            }
            $defaults[$key] = $number
        }
        $script:ImportSettings = [pscustomobject]$defaults
    } catch {
        Write-Log "Import settings file could not be read; using safe defaults. $($_.Exception.Message)" 'WARN'
        $script:ImportSettings = [pscustomobject]$defaults
    }
}

function Add-ArchiveLogLineSafe {
    param([Parameter(Mandatory=$true)][string]$Line)

    # The manager and its hidden discovery worker share one log file. Serialize
    # appends across processes and permit readers to inspect the log concurrently.
    $mutex = $null
    $ownsMutex = $false
    $stream = $null
    $writer = $null
    try {
        $mutex = New-Object System.Threading.Mutex($false, 'Local\ArchiveTV_SharedLogWriter')
        try { $ownsMutex = $mutex.WaitOne(15000) }
        catch [System.Threading.AbandonedMutexException] { $ownsMutex = $true }
        if (-not $ownsMutex) { return $false }

        $stream = New-Object System.IO.FileStream(
            $LogFile,
            [System.IO.FileMode]::Append,
            [System.IO.FileAccess]::Write,
            [System.IO.FileShare]::ReadWrite
        )
        $encoding = New-Object System.Text.UTF8Encoding($false)
        $writer = New-Object System.IO.StreamWriter($stream,$encoding)
        $writer.WriteLine($Line)
        $writer.Flush()
        return $true
    }
    catch {
        # Logging is deliberately non-fatal: a transient disk/file contention
        # must not terminate proxy discovery or return control from the menu.
        return $false
    }
    finally {
        if ($null -ne $writer) { try { $writer.Dispose() } catch {} }
        elseif ($null -ne $stream) { try { $stream.Dispose() } catch {} }
        if ($ownsMutex -and $null -ne $mutex) { try { $mutex.ReleaseMutex() } catch {} }
        if ($null -ne $mutex) { try { $mutex.Dispose() } catch {} }
    }
}

function Write-Log {
    param([string]$Message,[string]$Level='INFO')
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Level,$Message
    if (-not $script:ArchiveImportDashboardActive) { Write-ArchiveHost $line }
    [void](Add-ArchiveLogLineSafe -Line $line)
}

function Write-LogFileOnly {
    param([string]$Message,[string]$Level='WARN')
    $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$Level,$Message
    [void](Add-ArchiveLogLineSafe -Line $line)
}

function Get-CheckpointArtifactPath {
    param([Parameter(Mandatory=$true)][string]$BaseName,[Parameter(Mandatory=$true)][string]$Suffix)
    $leaf = $BaseName + $Suffix
    $newPath = Join-Path $CheckpointRoot $leaf
    $legacyPath = Join-Path $LegacyCheckpointRoot $leaf
    if (Test-Path -LiteralPath $newPath -PathType Leaf) { return $newPath }
    if (Test-Path -LiteralPath $legacyPath -PathType Leaf) { return $legacyPath }
    return $newPath
}

function Get-CheckpointFiles {
    $files = @()
    foreach ($root in @($CheckpointRoot,$LegacyCheckpointRoot)) {
        if (Test-Path -LiteralPath $root -PathType Container) {
            $files += @(
                Get-ChildItem -LiteralPath $root -Filter '*.checkpoint.json' -File -Recurse -Force -ErrorAction SilentlyContinue
            )
        }
    }
    return @($files | Sort-Object FullName -Unique)
}

function Write-CheckpointJson {
    param([string]$Path,$Value)
    $temp = $Path + '.tmp'
    $Value | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $temp -Encoding UTF8
    Move-Item -LiteralPath $temp -Destination $Path -Force
}

function Add-CheckpointLine {
    param([string]$Path,[string]$Value)
    $encoding = New-Object System.Text.UTF8Encoding -ArgumentList $false
    [System.IO.File]::AppendAllText($Path,$Value + [Environment]::NewLine,$encoding)
}

function Read-Default {
    param([string]$Prompt,[string]$Default)
    $answer = Read-Host "$Prompt [$Default] [0=Back]"
    if ([string]::IsNullOrWhiteSpace($answer)) { return $Default }
    return $answer.Trim()
}

function Get-SafeFileName {
    param([string]$Value)
    $name = [regex]::Replace($Value,'[^\w.-]+','_').Trim('._')
    if ([string]::IsNullOrWhiteSpace($name)) { $name = 'archive-search' }
    if ($name.Length -gt 100) { $name = $name.Substring(0,100) }
    return $name
}

function Get-UniqueOutputPath {
    param([string]$Directory,[string]$BaseName,[string]$Extension)
    $path = Join-Path $Directory ($BaseName + $Extension)
    $n = 1
    while (Test-Path -LiteralPath $path) {
        $path = Join-Path $Directory ("{0}_{1:000}{2}" -f $BaseName,$n,$Extension)
        $n++
    }
    return $path
}

function Save-State {
    $temp = $StateFile + '.tmp'
    $script:State | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $temp -Encoding UTF8
    Move-Item -LiteralPath $temp -Destination $StateFile -Force
}

function Load-State {
    if (Test-Path -LiteralPath $StateFile) {
        try {
            $s = Get-Content -LiteralPath $StateFile -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($property in @('sources','collections','profiles','channels','masterLibraries','mergedMasterLibraries')) {
                if ($null -eq $s.PSObject.Properties[$property]) { $s | Add-Member -NotePropertyName $property -NotePropertyValue @() }
            }
            foreach ($source in @($s.sources)) {
                $defaults = @{ expectedCount=0; languageFilterEnabled=$false; endpointMode='Scrape'; refreshable=([bool](-not [string]::IsNullOrWhiteSpace([string]$source.query))); pendingRefreshBase=''; lastRefresh=''; lastRefreshStatus=''; updateEnabled=$true; included=$true; refreshGroupId=''; scheduleFrequency='Weekly'; scheduleEnabled=$true; lastScheduledRefresh=''; nextScheduledRefresh='' }
                foreach ($key in $defaults.Keys) { if ($null -eq $source.PSObject.Properties[$key]) { $source | Add-Member -NotePropertyName $key -NotePropertyValue $defaults[$key] } }
            }
            # One-time migration: each legacy collection becomes a named Master Library.
            if (@($s.masterLibraries).Count -eq 0 -and @($s.collections).Count -gt 0) {
                foreach ($legacy in @($s.collections)) {
                    $type = [string]$legacy.type
                    if ($type -ieq 'Programme') {
                        $type = 'Programme'
                        $libraryRoot = $ProgrammeMasterRoot
                        $validCategories = @('Movies','TV Shows','Cartoons','Custom')
                    }
                    elseif ($type -ieq 'Commercial') {
                        $type = 'Commercial'
                        $libraryRoot = $CommercialMasterRoot
                        $validCategories = @('Advertisements','Trailers','Both','Custom')
                    }
                    else {
                        throw "Legacy collection '$($legacy.name)' has an unsupported type '$type'. Migration stopped to prevent misclassification."
                    }

                    $category = 'Custom'
                    $categoryProperty = $legacy.PSObject.Properties['category']
                    if ($null -ne $categoryProperty -and
                        -not [string]::IsNullOrWhiteSpace([string]$categoryProperty.Value)) {
                        $candidateCategory = [string]$categoryProperty.Value
                        if ($validCategories -contains $candidateCategory) {
                            $category = $candidateCategory
                        }
                    }

                    $libraryDirectory = Join-Path $libraryRoot $category
                    $safeName = Get-SafeFileName ([string]$legacy.name)
                    $path = Join-Path $libraryDirectory ($safeName + '.m3u')

                    $suffix = 2
                    while (Test-Path -LiteralPath $path) {
                        $path = Join-Path $libraryDirectory ($safeName + '-' + $suffix + '.m3u')
                        $suffix++
                    }

                    $s.masterLibraries = @($s.masterLibraries) + @([pscustomobject]@{id=[string]$legacy.id;name=[string]$legacy.name;type=$type;category=$category;sourceIds=@($legacy.sourceIds);path=$path;created=(Get-Date).ToString('o');updated='';status='stale';itemCount=0;languageSettings=[pscustomobject]@{mode='All available languages';selected=@()}})
                }
                foreach ($profile in @($s.profiles)) {
                    if ($null -eq $profile.PSObject.Properties['masterLibraryIds']) { $profile | Add-Member -NotePropertyName masterLibraryIds -NotePropertyValue @($profile.collectionIds) }
                }
                Write-ArchiveHost 'Migrated legacy collections into Master Libraries; original collection data remains in the state file for recovery.' -ForegroundColor Yellow
            }
            foreach ($library in @($s.masterLibraries)) {
                if ($null -eq $library.PSObject.Properties['languageSettings']) { $library | Add-Member -NotePropertyName languageSettings -NotePropertyValue ([pscustomobject]@{ mode='All available languages'; selected=@() }) }
            }
            foreach ($profile in @($s.profiles)) {
                if ($null -eq $profile.PSObject.Properties['masterLibraryIds']) { $profile | Add-Member -NotePropertyName masterLibraryIds -NotePropertyValue @() }
                if ($null -eq $profile.PSObject.Properties['lastBuildStatus']) { $profile | Add-Member -NotePropertyName lastBuildStatus -NotePropertyValue 'stale' }
            }
            if ($null -eq $s.PSObject.Properties['languageSettings']) { $s | Add-Member -NotePropertyName languageSettings -NotePropertyValue ([pscustomobject]@{ mode='All available languages'; selected=@() }) }
            if ($null -eq $s.PSObject.Properties['masterPublishSelections']) { $s | Add-Member -NotePropertyName masterPublishSelections -NotePropertyValue @() }
            return $s
        } catch { throw ("Existing manager state could not be loaded or migrated: {0}" -f $_.Exception.Message) }
    }
    return [pscustomobject]@{ sources=@(); collections=@(); masterLibraries=@(); mergedMasterLibraries=@(); profiles=@(); channels=@(); languageSettings=[pscustomobject]@{ mode='All available languages'; selected=@() }; masterPublishSelections=@() }
}

function Get-ArchiveRetryDelay {
    param($ErrorRecord,[int]$Attempt,[int]$StatusCode=0)
    $defaultDelay = [int][Math]::Min(60,[Math]::Pow(2,$Attempt))
    if ($StatusCode -in @(403,429,503) -or $StatusCode -ge 500) {
        $cooldown = [int]$script:ImportSettings.RateLimitCooldownSeconds
        try {
            $response = $ErrorRecord.Exception.Response
            if ($null -ne $response -and $null -ne $response.Headers) {
                $retryAfter = [string]$response.Headers['Retry-After']
                $seconds = 0
                if ([int]::TryParse($retryAfter,[ref]$seconds) -and $seconds -gt 0) {
                    return [Math]::Min(3600,[Math]::Max($cooldown,$seconds))
                }
                $retryDate = [datetime]::MinValue
                if ([datetime]::TryParse($retryAfter,[ref]$retryDate)) {
                    $remaining = [int][Math]::Ceiling(($retryDate.ToUniversalTime()-(Get-Date).ToUniversalTime()).TotalSeconds)
                    if ($remaining -gt 0) { return [Math]::Min(3600,[Math]::Max($cooldown,$remaining)) }
                }
            }
        } catch { }
        return $cooldown
    }
    return $defaultDelay
}

function Save-ImportSettings {
    $script:ImportSettings | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $ImportSettingsPath -Encoding UTF8
}
function Get-WorkingProxyLibrary {
    if (-not (Test-Path -LiteralPath $ProxyLibraryPath)) { return @() }
    try {
        $raw = Get-Content -LiteralPath $ProxyLibraryPath -Raw -Encoding UTF8
        if ([string]::IsNullOrWhiteSpace($raw)) { return @() }
        $data = ConvertFrom-Json -InputObject $raw
        return @($data.proxies | Where-Object { $_.address -and [int]$_.port -gt 0 -and $_.protocol -in @('http','https') })
    } catch { Write-Log "Working proxy library could not be read: $($_.Exception.Message)" 'WARN'; return @() }
}
function Save-WorkingProxyLibrary {
    param([object[]]$Proxies)
    if (-not (Test-Path -LiteralPath $ProxyLibraryRoot)) { New-Item -ItemType Directory -Path $ProxyLibraryRoot -Force | Out-Null }

    # One named mutex coordinates the manager and its separate proxy worker.
    $mutex = New-Object System.Threading.Mutex($false,'Local\ArchiveTV_WorkingProxyLibrary_Write')
    $lockTaken = $false
    $temp = Join-Path $ProxyLibraryRoot ('working-proxies.{0}.{1}.tmp' -f $PID,[guid]::NewGuid().ToString('N'))
    try {
        try { $lockTaken = $mutex.WaitOne([TimeSpan]::FromSeconds(20)) }
        catch [System.Threading.AbandonedMutexException] { $lockTaken = $true }
        if (-not $lockTaken) { throw 'Timed out waiting 20 seconds for the proxy-library write lock.' }

        # Merge by endpoint so metadata added by discovery is not discarded by
        # a concurrent health/status update that began with an older snapshot.
        $merged = @{}
        if (Test-Path -LiteralPath $ProxyLibraryPath) {
            try {
                $existingRaw = Get-Content -LiteralPath $ProxyLibraryPath -Raw -Encoding UTF8
                if (-not [string]::IsNullOrWhiteSpace($existingRaw)) {
                    $existingDoc = ConvertFrom-Json -InputObject $existingRaw
                    foreach ($entry in @($existingDoc.proxies)) {
                        if ($null -eq $entry -or -not $entry.address -or -not $entry.port) { continue }
                        $key = ('{0}|{1}|{2}' -f ([string]$entry.protocol).ToLowerInvariant(),([string]$entry.address).ToLowerInvariant(),[int]$entry.port)
                        $merged[$key] = $entry
                    }
                }
            } catch { Write-Log ("Existing proxy library could not be merged before save: {0}" -f $_.Exception.Message) 'WARN' }
        }
        foreach ($entry in @($Proxies)) {
            if ($null -eq $entry -or -not $entry.address -or -not $entry.port) { continue }
            $key = ('{0}|{1}|{2}' -f ([string]$entry.protocol).ToLowerInvariant(),([string]$entry.address).ToLowerInvariant(),[int]$entry.port)
            if ($merged.ContainsKey($key)) {
                $combined = [ordered]@{}
                foreach ($property in $merged[$key].PSObject.Properties) { $combined[$property.Name] = $property.Value }
                foreach ($property in $entry.PSObject.Properties) { $combined[$property.Name] = $property.Value }
                $merged[$key] = [pscustomobject]$combined
            } else { $merged[$key] = $entry }
        }
        $payload = [pscustomobject]@{ schemaVersion=1; updated=(Get-Date).ToString('o'); proxies=@($merged.Values) }
        $json = $payload | ConvertTo-Json -Depth 8
        Set-Content -LiteralPath $temp -Value $json -Encoding UTF8 -ErrorAction Stop

        $saved = $false
        for ($writeAttempt=1; $writeAttempt -le 4 -and -not $saved; $writeAttempt++) {
            try {
                if (Test-Path -LiteralPath $ProxyLibraryPath) {
                    try { [System.IO.File]::Replace($temp,$ProxyLibraryPath,$null,$true) }
                    catch { Move-Item -LiteralPath $temp -Destination $ProxyLibraryPath -Force -ErrorAction Stop }
                } else {
                    [System.IO.File]::Move($temp,$ProxyLibraryPath)
                }
                $saved = $true
            } catch [System.IO.IOException] {
                if ($writeAttempt -ge 4) { throw }
                Start-Sleep -Milliseconds (150 * $writeAttempt)
            }
        }
        if (-not $saved) { throw 'Proxy-library atomic replacement did not complete.' }
    } finally {
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue }
        if ($lockTaken) { try { $mutex.ReleaseMutex() } catch { } }
        $mutex.Dispose()
    }
}
function Add-WorkingProxy {
    param([string]$Address,[int]$Port,[string]$Protocol='http',[double]$ResponseMs=0)
    $items = New-Object System.Collections.Generic.List[object]
    foreach ($item in @(Get-WorkingProxyLibrary)) { $items.Add($item) }
    $key = ('{0}|{1}|{2}' -f $Protocol.ToLowerInvariant(),$Address.ToLowerInvariant(),$Port)
    $existing = @($items | Where-Object { ('{0}|{1}|{2}' -f $_.protocol,$_.address.ToLowerInvariant(),[int]$_.port) -eq $key }) | Select-Object -First 1
    if ($null -eq $existing) {
        $existing = [pscustomobject]@{ address=$Address;port=$Port;protocol=$Protocol.ToLowerInvariant();status='verified';lastVerified=(Get-Date).ToString('o');responseMs=$ResponseMs;successCount=1;failureCount=0;lastFailure='';cooldownUntil='' }
        $items.Add($existing)
    } else {
        $existing.status='verified';$existing.lastVerified=(Get-Date).ToString('o');$existing.responseMs=$ResponseMs
        $existing.successCount=[int]$existing.successCount+1;$existing.lastFailure='';$existing.cooldownUntil=''
    }
    Save-WorkingProxyLibrary -Proxies $items.ToArray()
}
function Set-WorkingProxyFailure {
    param([string]$ProxyUri,[string]$Reason='Connection failed')

    if ([string]::IsNullOrWhiteSpace($ProxyUri)) {
        return
    }

    $items = @(Get-WorkingProxyLibrary)
    $wasActive = ($script:ActiveProxy -eq $ProxyUri)

    foreach ($item in $items) {
        $uri = '{0}://{1}:{2}' -f $item.protocol,$item.address,[int]$item.port

        if ($uri -eq $ProxyUri) {
            $item.failureCount = [int]$item.failureCount + 1
            $item.status = 'inactive'
            $item.lastFailure = (Get-Date).ToString('o')
            $item.cooldownUntil = (Get-Date).AddMinutes(10).ToString('o')
            $item | Add-Member -MemberType NoteProperty -Name lastFailureReason -Value $Reason -Force
            $script:LastProxyFailureReason = 'Connection failure at {0}: {1}' -f $ProxyUri,$Reason
        }
    }

    Save-WorkingProxyLibrary -Proxies $items

    if ($wasActive) {
        $fallbacks = @(
            $items |
                Where-Object {
                    $latency=0.0
                    $verifiedAt=[datetime]::MinValue
                    $_.status -eq 'verified' -and
                    [double]::TryParse([string]$_.responseMs,[ref]$latency) -and
                    $latency -gt 0 -and $latency -le [double]$script:MaxProxyResponseMs -and
                    [datetime]::TryParse([string]$_.lastVerified,[ref]$verifiedAt)
                } |
                Sort-Object { [double]$_.responseMs }
        )

        if ($fallbacks.Count -gt 0) {
            $fallback = $fallbacks[0]
            $fallbackUri = '{0}://{1}:{2}' -f $fallback.protocol,$fallback.address,$fallback.port
            Set-WorkingProxySuccess -ProxyUri $fallbackUri -ResponseMs ([double]$fallback.responseMs)
            $script:LastProxySwitchReason = 'Immediate failover after active proxy failure: {0}' -f $ProxyUri
        }
        else {
            $script:ActiveProxyStatus = 'Failover unavailable - no verified fallback'
            $script:LastProxySwitchReason = $script:LastProxyFailureReason
        }
    }
}
function Set-WorkingProxySuccess {
    param([string]$ProxyUri,[double]$ResponseMs=0,[switch]$PreserveMeasuredLatency)
    if ([string]::IsNullOrWhiteSpace($ProxyUri)) { return }
    $items=@(Get-WorkingProxyLibrary)
    foreach ($item in $items) {
        $uri='{0}://{1}:{2}' -f $item.protocol,$item.address,[int]$item.port
        if ($uri -eq $ProxyUri) {
            $measuredResponseMs = if ($PreserveMeasuredLatency) { [double]$item.responseMs } else { $ResponseMs }
            if (-not $PreserveMeasuredLatency) { $item.responseMs=$ResponseMs }
            if ($measuredResponseMs -le 0 -or $measuredResponseMs -gt [double]$script:MaxProxyResponseMs) {
                $item.status='inactive'
                $item.lastFailure=(Get-Date).ToString('o')
                $item | Add-Member -MemberType NoteProperty -Name lastFailureReason -Value ('Measured verification response {0:N0} ms is outside the 1-{1:N0} ms allowed range.' -f $measuredResponseMs,$script:MaxProxyResponseMs) -Force
                $script:LastProxyFailureReason='Proxy verification latency is not eligible: {0:N0} ms (maximum {1:N0} ms).' -f $measuredResponseMs,$script:MaxProxyResponseMs
            } else {
                $item.status='verified';$item.lastVerified=(Get-Date).ToString('o');$item.successCount=[int]$item.successCount+1;$item.lastFailure='';$item.cooldownUntil=''
            }
        }
    }
    Save-WorkingProxyLibrary -Proxies $items
    if ($measuredResponseMs -le 0 -or $measuredResponseMs -gt [double]$script:MaxProxyResponseMs) {
        if ([string]$script:ActiveProxy -eq $ProxyUri) { $script:ActiveProxy=$null }
        $script:ActiveProxyStatus = 'Rejected - response exceeds 2,000 ms limit'
        Write-Log ('Proxy {0} excluded: measured verification response {1:N0} ms is outside the 1-{2:N0} ms allowed range.' -f $ProxyUri,$measuredResponseMs,$script:MaxProxyResponseMs) 'WARN'
        return
    }
    $previousProxy = [string]$script:ActiveProxy
    if ($previousProxy -ne $ProxyUri) {
        $script:LastProxySwitchAt = (Get-Date).ToString('HH:mm:ss')
        $script:LastProxySwitchFrom = if ($previousProxy) { $previousProxy } else { 'None / startup' }
        $script:LastProxySwitchTo = $ProxyUri
        $script:LastProxySwitchReason = if ($script:LastProxyFailureReason) { $script:LastProxyFailureReason } elseif ($previousProxy) { 'Automatic fastest-available selection' } else { 'Initial automatic selection' }
        $switchLabel = if ($previousProxy) { $previousProxy } else { 'none' }
        Write-Log ("PROXY SWITCH: {0} -> {1}; reason: {2}; response: {3:N0} ms." -f $switchLabel,$ProxyUri,$script:LastProxySwitchReason,$ResponseMs) 'INFO'
        $script:LastProxyFailureReason = ''
    }
    $script:ActiveProxy = $ProxyUri
    $script:ActiveProxyStatus = 'Connected'
}
function Set-ActiveProxyDirect {
    $previousProxy = [string]$script:ActiveProxy
    if ($previousProxy -or $script:ActiveProxyStatus -ne 'Direct connection') {
        $script:LastProxySwitchAt = (Get-Date).ToString('HH:mm:ss')
        $script:LastProxySwitchFrom = if ($previousProxy) { $previousProxy } else { 'None / startup' }
        $script:LastProxySwitchTo = 'DIRECT CONNECTION'
        $script:LastProxySwitchReason = if ($script:LastProxyFailureReason) { $script:LastProxyFailureReason } else { 'No verified proxy available; direct fallback' }
        Write-Log ("PROXY SWITCH: {0} -> DIRECT CONNECTION; reason: {1}." -f $script:LastProxySwitchFrom,$script:LastProxySwitchReason) 'WARN'
        $script:LastProxyFailureReason = ''
    }
    $script:ActiveProxy = $null
    $script:ActiveProxyStatus = 'Direct connection'
}
function Get-ProxyDashboardStatus {
    $library = @(Get-WorkingProxyLibrary)
    $verified = @(Get-VerifiedProxyUris)
    $activeItem = $null

    if (-not [string]::IsNullOrWhiteSpace([string]$script:ActiveProxy)) {
        $activeItem = $library |
            Where-Object {
                ('{0}://{1}:{2}' -f $_.protocol,$_.address,[int]$_.port) -eq [string]$script:ActiveProxy
            } |
            Select-Object -First 1
        $latency = if ($null -ne $activeItem -and $null -ne $activeItem.responseMs) {
            '{0:N0} ms' -f [double]$activeItem.responseMs
        } else { 'latency pending' }
        $verification = if ($null -ne $activeItem -and $activeItem.status -eq 'verified') {
            'verified'
        } else { 'not in current verified library' }
        $proxyLine = 'ACTIVE PROXY: {0} | {1} | {2} | verified library: {3}' -f
            $script:ActiveProxy,$script:ActiveProxyStatus,$latency,$verified.Count
        if ($verification -ne 'verified') { $proxyLine += ' | ' + $verification }
    } else {
        $proxyLine = 'ACTIVE CONNECTION: DIRECT | {0} | verified proxies available: {1}' -f
            $script:ActiveProxyStatus,$verified.Count
    }

    $switchLine = if ($script:LastProxySwitchAt) {
        'LAST PROXY CHANGE {0}: {1} -> {2} ({3})' -f
            $script:LastProxySwitchAt,$script:LastProxySwitchFrom,$script:LastProxySwitchTo,$script:LastProxySwitchReason
    } else { 'LAST PROXY CHANGE: none recorded this session' }

    $workerStatusLine = 'PROXY DISCOVERY: no recent worker status'
    try {
        $workerStatusPath = Join-Path $ProxyLibraryRoot 'proxy-worker-status.json'
        if (Test-Path -LiteralPath $workerStatusPath -PathType Leaf) {
            $workerStatus = Get-Content -LiteralPath $workerStatusPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $updatedAt = [datetime]::MinValue
            $hasTimestamp = [datetime]::TryParse([string]$workerStatus.Updated,[ref]$updatedAt)
            $isFresh = $hasTimestamp -and ((Get-Date) - $updatedAt).TotalMinutes -lt 30
            if ($isFresh) {
                $workerState = if ($workerStatus.State) { [string]$workerStatus.State } else { 'running' }
                $workerStatusLine = 'PROXY DISCOVERY: {0} | discovered {1} | tested {2} | passed {3} | failed {4} | remaining {5}' -f
                    $workerState,$workerStatus.Discovered,$workerStatus.Tested,$workerStatus.Passed,$workerStatus.Failed,$workerStatus.Remaining
            } elseif ($hasTimestamp) {
                $workerStatusLine = 'PROXY DISCOVERY: last status {0} (stale)' -f $updatedAt.ToString('HH:mm:ss')
            } else {
                $workerStatusLine = 'PROXY DISCOVERY: status timestamp invalid'
            }
        }
    } catch {
        $workerStatusLine = 'PROXY DISCOVERY: status unavailable'
    }

    return @($proxyLine,$switchLine,$workerStatusLine)
}
function Get-VerifiedProxyUris {
    # Build the separate fast-proxy list inside this manager. The source
    # working-proxies.json is read-only here and is never rewritten by this
    # list-building step.
    $now = Get-Date
    $seen = @{}
    $items = @(
        Get-WorkingProxyLibrary | Where-Object {
            $until = [datetime]::MinValue
            $verifiedAt = [datetime]::MinValue
            $cooling = ([datetime]::TryParse([string]$_.cooldownUntil,[ref]$until) -and $until -gt $now)
            $hasVerifiedTime = [datetime]::TryParse([string]$_.lastVerified,[ref]$verifiedAt)
            $latency = 0.0
            $hasLatency = ([double]::TryParse([string]$_.responseMs,[ref]$latency) -and $latency -gt 0 -and $latency -le [double]$script:MaxProxyResponseMs)
            (-not $cooling) -and $_.status -eq 'verified' -and $hasVerifiedTime -and $hasLatency
        } | Sort-Object { [double]$_.responseMs } | Where-Object {
            $key = ('{0}|{1}|{2}' -f ([string]$_.protocol).ToLowerInvariant(),([string]$_.address).ToLowerInvariant(),[int]$_.port)
            if ($seen.ContainsKey($key)) { $false } else { $seen[$key] = $true; $true }
        }
    )

    # Write the generated list atomically. A failed list write is logged, but
    # the already-filtered in-memory list remains usable for this request.
    try {
        if (-not (Test-Path -LiteralPath $ProxyLibraryRoot)) {
            New-Item -ItemType Directory -Path $ProxyLibraryRoot -Force | Out-Null
        }
        $payload = [pscustomobject]@{
            schemaVersion = 1
            generated = (Get-Date).ToString('o')
            source = 'working-proxies.json'
            maxResponseMs = [double]$script:MaxProxyResponseMs
            count = $items.Count
            proxies = @($items)
        }
        $tempPath = Join-Path $ProxyLibraryRoot ('verified-proxies.{0}.{1}.tmp' -f $PID,[guid]::NewGuid().ToString('N'))
        try {
            $payload | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $tempPath -Encoding UTF8 -ErrorAction Stop
            Move-Item -LiteralPath $tempPath -Destination $VerifiedProxyListPath -Force -ErrorAction Stop
        } finally {
            if (Test-Path -LiteralPath $tempPath) { Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue }
        }
    } catch {
        Write-Log ("Could not refresh generated verified-proxy list: {0}" -f $_.Exception.Message) 'WARN'
    }

    return @($items | ForEach-Object { '{0}://{1}:{2}' -f $_.protocol,$_.address,[int]$_.port })
}
function Get-ArchiveProxyParameters {
    if ([bool]$script:ImportSettings.ProxyAutoEnabled) {
        $verified=@(Get-VerifiedProxyUris)
        if ($verified.Count -gt 0) { return @{ Proxy=$verified[0] } }
    }
    if ($script:ImportSettings.ProxyEnabled -and $script:ImportSettings.ProxyAddress -and [int]$script:ImportSettings.ProxyPort -gt 0) {
        $manualUri='{0}://{1}:{2}' -f $script:ImportSettings.ProxyProtocol,$script:ImportSettings.ProxyAddress,$script:ImportSettings.ProxyPort
        if (@(Get-VerifiedProxyUris) -contains $manualUri) { return @{ Proxy=$manualUri } }
        Write-Log ('Configured proxy {0} was not selected because it has not passed verification within the {1:N0} ms speed limit.' -f $manualUri,$script:MaxProxyResponseMs) 'WARN'
    }
    return @{}
}
function Test-ProxyEndpoint {
    param([string]$Address,[int]$Port,[string]$Protocol='http',[int]$TimeoutSec=8)
    if ([string]::IsNullOrWhiteSpace($Address) -or $Port -lt 1 -or $Port -gt 65535) { return $false }
    $proxyArgs = @{ Proxy = ('{0}://{1}:{2}' -f $Protocol,$Address,$Port) }
    $clock=[Diagnostics.Stopwatch]::StartNew()
    try {
        Invoke-WebRequest -Method Get -Uri 'https://archive.org/robots.txt' -TimeoutSec $TimeoutSec -UseBasicParsing @proxyArgs | Out-Null
        $clock.Stop()
        if ($clock.Elapsed.TotalMilliseconds -gt [double]$script:MaxProxyResponseMs) {
            $uri='{0}://{1}:{2}' -f $Protocol,$Address,$Port
            Set-WorkingProxyFailure -ProxyUri $uri -Reason ('Verification response {0:N0} ms exceeded the {1:N0} ms maximum.' -f $clock.Elapsed.TotalMilliseconds,$script:MaxProxyResponseMs)
            return $false
        }
        Add-WorkingProxy -Address $Address -Port $Port -Protocol $Protocol -ResponseMs $clock.Elapsed.TotalMilliseconds
        return $true
    } catch { return $false }
}
function Benchmark-WorkingProxyLibrary {
    param([int]$TimeoutSec=5,[switch]$Quiet)
    $saved=@(Get-WorkingProxyLibrary | Where-Object { $_.status -in @('verified','inactive') })
    if($saved.Count -eq 0){$script:LastProxyBenchmarkAt=Get-Date;return}
    if(-not $Quiet){Write-Log ("Speed-testing all {0} saved proxy endpoints against Archive.org; active scraper requests are not interrupted." -f $saved.Count)}
    $tested=0
    foreach($item in $saved){
        $uri='{0}://{1}:{2}' -f $item.protocol,$item.address,[int]$item.port
        $ok=Test-ProxyEndpoint -Address ([string]$item.address) -Port ([int]$item.port) -Protocol ([string]$item.protocol) -TimeoutSec $TimeoutSec
        if(-not $ok){Set-WorkingProxyFailure -ProxyUri $uri -Reason 'Proxy speed test or Archive.org connectivity test failed'}
        $tested++
    }
    $all=@(Get-WorkingProxyLibrary)
    $ranked=@($all | Where-Object { $_.status -eq 'verified' -and [double]$_.responseMs -gt 0 -and [double]$_.responseMs -le [double]$script:MaxProxyResponseMs -and -not [string]::IsNullOrWhiteSpace([string]$_.lastVerified) } | Sort-Object { [double]$_.responseMs })
    for($i=0;$i -lt $ranked.Count;$i++){
        $ranked[$i] | Add-Member -NotePropertyName queueRank -NotePropertyValue ($i+1) -Force
        $ranked[$i] | Add-Member -NotePropertyName lastSpeedTest -NotePropertyValue (Get-Date).ToString('o') -Force
    }
    Save-WorkingProxyLibrary -Proxies $all
    $script:LastProxyBenchmarkAt=Get-Date
    if(-not $Quiet){
        if($ranked.Count -gt 0){
            Write-Log ("Proxy speed test complete: {0} passed; fastest queued first ({1:N0} ms)." -f $ranked.Count,[double]$ranked[0].responseMs)
        } else { Write-Log 'Proxy speed test complete: no saved proxies passed. Direct connection remains available.' 'WARN' }
    }
}
function Reverify-WorkingProxyLibrary {
    Benchmark-WorkingProxyLibrary -TimeoutSec 5
}
function Test-ProxyCandidatesParallel {
    param(
        [string[]]$Candidates,
        [string]$Protocol = 'http',
        [int]$TimeoutSec = 8,
        [int]$Concurrency = 12
    )

    $validCandidates = New-Object System.Collections.Generic.List[object]

    foreach ($candidate in @($Candidates)) {
        $candidateText = [string]$candidate
        $match = [regex]::Match(
            $candidateText,
            '^\s*((?:[0-9]{1,3}\.){3}[0-9]{1,3}):([0-9]{1,5})\s*$'
        )

        if (-not $match.Success) { continue }

        $address = [string]$match.Groups[1].Value
        $port = 0

        if (-not [int]::TryParse([string]$match.Groups[2].Value, [ref]$port)) {
            continue
        }

        if ($port -lt 1 -or $port -gt 65535) { continue }

        [void]$validCandidates.Add([pscustomobject]@{
            Address = $address
            Port = $port
            Text = $candidateText
        })
    }

    if ($validCandidates.Count -eq 0) { return @() }

    $workerLimit = [Math]::Max(
        1,
        [Math]::Min(12, [Math]::Min($Concurrency, $validCandidates.Count))
    )

    # Both Archive.org requests have their own HTTP timeout. Each worker also
    # has an individual deadline, while the complete five-proxy batch has a
    # separate watchdog so a stuck runspace cannot hold discovery indefinitely.
    $hardDeadlineSeconds = [Math]::Max(20, ($TimeoutSec * 2) + 8)
    $batchDeadlineSeconds = [Math]::Max(35, ($TimeoutSec * 2) + 15)
    $batchStartedUtc = [datetime]::UtcNow

    $pool = $null
    $jobs = New-Object System.Collections.ArrayList
    $deferredDisposals = New-Object System.Collections.ArrayList
    $results = New-Object System.Collections.Generic.List[object]
    $nextIndex = 0
    $completed = 0
    $passed = 0
    $failed = 0
    $total = $validCandidates.Count

    $statusPath = Join-Path $ProxyLibraryRoot 'proxy-worker-status.json'

    function Write-ProxyProgressStatus {
        param([string]$State, [string]$ErrorText = '')

        try {
            $status = [pscustomobject]@{
                State = $State
                PID = $PID
                Discovered = $total
                Tested = $completed
                Passed = $passed
                Failed = $failed
                Remaining = [Math]::Max(0, $total - $completed)
                Updated = (Get-Date).ToString('o')
                Error = $ErrorText
            }

            $json = $status | ConvertTo-Json -Depth 4
            $statusTemp = $statusPath + '.' + $PID + '.tmp'

            [System.IO.File]::WriteAllText(
                $statusTemp,
                $json,
                (New-Object System.Text.UTF8Encoding($false))
            )

            Move-Item -LiteralPath $statusTemp -Destination $statusPath -Force
        } catch {
            # Status reporting must never stop proxy verification.
        }
    }

    $worker = {
        param($Address, $Port, $Protocol, $TimeoutSec)

        $ProgressPreference = 'SilentlyContinue'
        $clock = [Diagnostics.Stopwatch]::StartNew()
        $stage = 'advanced-search'

        try {
            $proxy = @{
                Proxy = ('{0}://{1}:{2}' -f $Protocol, $Address, $Port)
            }

            $searchUri = 'https://archive.org/advancedsearch.php?q=mediatype%3Amovies&fl%5B%5D=identifier&rows=1&page=1&output=json'

            $search = Invoke-RestMethod `
                -Method Get `
                -Uri $searchUri `
                -TimeoutSec $TimeoutSec `
                -UseBasicParsing @proxy

            $identifier = ''

            if (
                $null -ne $search -and
                $null -ne $search.response -and
                @($search.response.docs).Count -gt 0
            ) {
                $identifier = [string]$search.response.docs[0].identifier
            }

            if ([string]::IsNullOrWhiteSpace($identifier)) {
                throw 'Archive.org Advanced Search returned no identifier.'
            }

            $stage = 'metadata'
            $metadataUri = 'https://archive.org/metadata/' +
                [uri]::EscapeDataString($identifier)

            $metadata = Invoke-RestMethod `
                -Method Get `
                -Uri $metadataUri `
                -TimeoutSec $TimeoutSec `
                -UseBasicParsing @proxy

            if (
                $null -eq $metadata -or
                [string]::IsNullOrWhiteSpace([string]$metadata.metadata.identifier)
            ) {
                throw 'Archive.org metadata response was empty or invalid.'
            }

            $clock.Stop()

            [pscustomobject]@{
                Success = $true
                Address = [string]$Address
                Port = [int]$Port
                ResponseMs = [double]$clock.Elapsed.TotalMilliseconds
                Stage = 'complete'
                Detail = 'Advanced Search and metadata succeeded'
            }
        }
        catch {
            $clock.Stop()
            $detail = [string]$_.Exception.Message

            if ($detail.Length -gt 220) {
                $detail = $detail.Substring(0, 220)
            }

            [pscustomobject]@{
                Success = $false
                Address = [string]$Address
                Port = [int]$Port
                ResponseMs = 0.0
                Stage = [string]$stage
                Detail = $detail
            }
        }
    }

    try {
        $pool = [RunspaceFactory]::CreateRunspacePool(1, $workerLimit)
        $pool.Open()

        Write-ProxyProgressStatus -State 'Starting verification'

        while ($completed -lt $total) {

            # Fill available worker slots without exceeding the limit.
            while (
                $nextIndex -lt $total -and
                $jobs.Count -lt $workerLimit
            ) {
                $candidate = $validCandidates[$nextIndex]
                $nextIndex++

                $ps = [PowerShell]::Create()
                $ps.RunspacePool = $pool

                [void]$ps.AddScript($worker.ToString())
                [void]$ps.AddArgument([string]$candidate.Address)
                [void]$ps.AddArgument([int]$candidate.Port)
                [void]$ps.AddArgument([string]$Protocol)
                [void]$ps.AddArgument([int]$TimeoutSec)

                $async = $ps.BeginInvoke()

                [void]$jobs.Add([pscustomobject]@{
                    PS = $ps
                    Async = $async
                    Started = [datetime]::UtcNow
                    Address = [string]$candidate.Address
                    Port = [int]$candidate.Port
                })
            }

            for ($i = $jobs.Count - 1; $i -ge 0; $i--) {
                $job = $jobs[$i]
                $result = $null
                $isTimedOut = $false

                if ($job.Async.IsCompleted) {
                    try {
                        $output = @($job.PS.EndInvoke($job.Async))

                        foreach ($entry in $output) {
                            if (
                                $null -ne $entry -and
                                $null -ne $entry.PSObject.Properties['Success'] -and
                                $null -ne $entry.PSObject.Properties['Address'] -and
                                $null -ne $entry.PSObject.Properties['Port'] -and
                                $null -ne $entry.PSObject.Properties['ResponseMs']
                            ) {
                                $result = [pscustomobject]@{
                                    Success = [bool]$entry.Success
                                    Address = [string]$entry.Address
                                    Port = [int]$entry.Port
                                    ResponseMs = [double]$entry.ResponseMs
                                    Stage = [string]$entry.Stage
                                    Detail = [string]$entry.Detail
                                }
                                break
                            }
                        }

                        if ($null -eq $result) {
                            $detail = 'Worker returned no valid result object.'

                            if ($job.PS.Streams.Error.Count -gt 0) {
                                $detail = [string]$job.PS.Streams.Error[0].Exception.Message
                            }

                            $result = [pscustomobject]@{
                                Success = $false
                                Address = $job.Address
                                Port = $job.Port
                                ResponseMs = 0.0
                                Stage = 'worker'
                                Detail = $detail
                            }
                        }
                    }
                    catch {
                        $result = [pscustomobject]@{
                            Success = $false
                            Address = $job.Address
                            Port = $job.Port
                            ResponseMs = 0.0
                            Stage = 'worker'
                            Detail = [string]$_.Exception.Message
                        }
                    }
                }
                elseif (
                    ([datetime]::UtcNow - $job.Started).TotalSeconds -ge $hardDeadlineSeconds -or
                    ([datetime]::UtcNow - $batchStartedUtc).TotalSeconds -ge $batchDeadlineSeconds
                ) {
                    $isTimedOut = $true
                    $elapsedBatch = [int]([datetime]::UtcNow - $batchStartedUtc).TotalSeconds
                    $reason = if ($elapsedBatch -ge $batchDeadlineSeconds) {
                        "Five-proxy batch watchdog expired after $batchDeadlineSeconds seconds."
                    } else {
                        "Worker exceeded its $hardDeadlineSeconds-second individual deadline."
                    }

                    $result = [pscustomobject]@{
                        Success = $false
                        Address = $job.Address
                        Port = $job.Port
                        ResponseMs = 0.0
                        Stage = 'hard-timeout'
                        Detail = $reason
                    }
                }

                if ($null -ne $result) {
                    if ($isTimedOut) {
                        # BeginStop is asynchronous: never block the discovery
                        # coordinator while cancelling a wedged runspace.
                        try {
                            $stopAsync = $job.PS.BeginStop($null, $null)
                            if ($stopAsync.AsyncWaitHandle.WaitOne(750)) {
                                try { $job.PS.EndStop($stopAsync) } catch {}
                                try { $job.PS.Dispose() } catch {}
                            } else {
                                [void]$deferredDisposals.Add([pscustomobject]@{ PS = $job.PS; StopAsync = $stopAsync })
                            }
                        } catch {
                            [void]$deferredDisposals.Add([pscustomobject]@{ PS = $job.PS; StopAsync = $null })
                        }
                    } else {
                        try { $job.PS.Dispose() } catch {}
                    }

                    [void]$results.Add($result)

                    if ($result.Success) {
                        $passed++
                    } else {
                        $failed++
                    }

                    $completed++

                    $jobs.RemoveAt($i)

                    Write-ProxyProgressStatus -State 'Verifying candidates'
                    Write-Log (
                        'Proxy verification result {0}/{1}: {2}:{3} | {4} | {5} | {6} ms | {7}' -f
                        $completed,$total,$result.Address,$result.Port,
                        $(if ($result.Success) { 'VERIFIED' } else { 'FAILED' }),
                        $result.Stage,[int]$result.ResponseMs,$result.Detail
                    ) $(if ($result.Success) { 'INFO' } else { 'WARN' })

                    Write-ArchiveHost (
                        'Proxy verification: {0}/{1} tested; {2} passed; {3} failed; {4} remaining.' -f
                        $completed, $total, $passed, $failed, ($total - $completed)
                    ) -ForegroundColor Cyan
                }
            }

            if ($jobs.Count -gt 0) {
                Start-Sleep -Milliseconds 150
            }
        }

        Write-ProxyProgressStatus -State 'Verification complete'

        return $results.ToArray()
    }
    finally {
        foreach ($job in @($jobs)) {
            try {
                $stopAsync = $job.PS.BeginStop($null, $null)
                if ($stopAsync.AsyncWaitHandle.WaitOne(500)) {
                    try { $job.PS.EndStop($stopAsync) } catch {}
                    try { $job.PS.Dispose() } catch {}
                } else {
                    [void]$deferredDisposals.Add([pscustomobject]@{ PS = $job.PS; StopAsync = $stopAsync })
                }
            } catch {
                [void]$deferredDisposals.Add([pscustomobject]@{ PS = $job.PS; StopAsync = $null })
            }
        }

        foreach ($deferred in @($deferredDisposals)) {
            try {
                if ($null -ne $deferred.StopAsync -and $deferred.StopAsync.AsyncWaitHandle.WaitOne(1000)) {
                    try { $deferred.PS.EndStop($deferred.StopAsync) } catch {}
                    try { $deferred.PS.Dispose() } catch {}
                }
            } catch {}
        }

        if ($null -ne $pool) {
            # Closing a runspace pool synchronously can itself hang if a proxy
            # request is wedged. Use BeginClose and a bounded wait instead.
            try {
                $closeAsync = $pool.BeginClose($null, $null)
                if ($closeAsync.AsyncWaitHandle.WaitOne(2000)) {
                    try { $pool.EndClose($closeAsync) } catch {}
                    try { $pool.Dispose() } catch {}
                } else {
                    Write-Log 'Proxy verification runspace pool did not close within 2 seconds; coordinator is releasing it without waiting.' 'WARN'
                }
            } catch {
                Write-Log ('Proxy verification runspace pool cleanup warning: ' + $_.Exception.Message) 'WARN'
            }
        }
    }
}
function Get-ProxyScrapeWebsiteCandidates {
    param([int]$PerProviderLimit=40,[int]$MaxPages=60,[int]$MaxDepth=2)
    $ProgressPreference='SilentlyContinue'
    $found=New-Object System.Collections.Generic.List[object]
    $seen=@{}
    $pageFailures=0
    # Visit the requested public webpage so reachability and country-page links are observable.
    try {
        $page=Invoke-WebRequest -Method Get -Uri 'https://proxyscrape.com/free-proxy-list' -TimeoutSec 25 -UseBasicParsing -Headers @{'User-Agent'='Mozilla/5.0 (compatible; ArchiveTVProxyDiscovery/6.9.18)'}
        $html=[string]$page.Content
        $countryLinks=[regex]::Matches($html,'(?i)href\s*=\s*["'']([^"'']+)["'']')
        Write-Log ("ProxyScrape website page reached; HTML size {0:N0} bytes; {1} links inspected. Proxy rows are dynamically rendered, so candidates are read from its published machine-readable mirror." -f $html.Length,$countryLinks.Count) 'INFO'
    } catch {
        $pageFailures++
        $script:LastProxyProviderErrors['ProxyScrape-Website-Page']=[string]$_.Exception.Message
        Write-Log ("ProxyScrape website page request failed: {0}" -f $_.Exception.Message) 'WARN'
    }
    # The official ProxyScrape free-proxy-list project publishes the same list as structured JSON.
    # Its protocol/http shard contains HTTP proxies; ssl=true means they support HTTPS CONNECT.
    $dataUri='https://cdn.jsdelivr.net/gh/ProxyScrape/free-proxy-list@main/proxies/protocols/http/data.json'
    try {
        $response=Invoke-RestMethod -Method Get -Uri $dataUri -TimeoutSec 35 -UseBasicParsing -Headers @{'User-Agent'='ArchiveTVProxyDiscovery/6.9.18'}
        $entries=@($response)
        $total=0;$sslCapable=0
        foreach($entry in $entries) {
            $total++
            $address=[string]$entry.ip;$port=0
            if($address -notmatch '^(?:25[0-5]|2[0-4][0-9]|1?[0-9]{1,2})(?:\.(?:25[0-5]|2[0-4][0-9]|1?[0-9]{1,2})){3}$'){continue}
            if(-not [int]::TryParse([string]$entry.port,[ref]$port) -or $port -lt 1 -or $port -gt 65535){continue}
            if($entry.ssl -ne $true){continue}
            $sslCapable++
            $key=('{0}:{1}' -f $address,$port)
            if(-not $seen.ContainsKey($key)) {
                $seen[$key]=$true
                [void]$found.Add([pscustomobject]@{Address=$address;Port=$port;Protocol='http';Provider='ProxyScrape-Website-Mirror';SslCapable=$true;CountryCode=[string]$entry.country_code;LatencyMs=$entry.latency_ms;UptimePercent=$entry.uptime_percent})
            }
            if($found.Count -ge $PerProviderLimit){break}
        }
        Write-Log ("ProxyScrape structured website mirror: {0} HTTP entries inspected; {1} HTTPS-capable candidates found before limit; {2} retained (limit {3})." -f $total,$sslCapable,$found.Count,$PerProviderLimit) 'INFO'
    } catch {
        $script:LastProxyProviderErrors['ProxyScrape-Website-Mirror']=[string]$_.Exception.Message
        Write-Log ("ProxyScrape structured website mirror unavailable: {0}" -f $_.Exception.Message) 'WARN'
    }
    Write-Log ("ProxyScrape website discovery: 1 page attempted; {0} page failures; {1} unique HTTPS-capable HTTP proxy candidates extracted; configured crawl bounds page {2}, depth {3}." -f $pageFailures,$found.Count,$MaxPages,$MaxDepth) 'INFO'
    return $found.ToArray()
}
function Get-AutomaticProxyCandidates {
    param([int]$PerProviderLimit=40,[scriptblock]$OnBatch)
    $ProgressPreference = 'SilentlyContinue'
    $found = New-Object System.Collections.Generic.List[object]
   $emittedCount = 0
    $seen = @{}
    $script:LastProxyProviderRawCounts = @{'ProxyScrape-v4-API'=0;'ProxyScrape-Website-Mirror'=0;'ProxyScrape-v2-API'=0;'GeoNode'=0}
    $script:LastProxyProviderErrors = @{}
    # Provider 1: current ProxyScrape v4 public feed.
    try {
        $uri = 'https://api.proxyscrape.com/v4/free-proxy-list/get?request=display_proxies&proxy_format=protocolipport&format=text&protocol=http'
        $response = Invoke-WebRequest -Method Get -Uri $uri -TimeoutSec 30 -UseBasicParsing -Headers @{ 'User-Agent'='ArchiveTV-Proxy-Library/6.9.18' }
        $lines = @(([string]$response.Content -split '\r?\n') | Where-Object { $_ -match '(?i)(?:(?:https?|http)://)?\s*((?:[0-9]{1,3}\.){3}[0-9]{1,3}):\d{1,5}\s*$' } | Select-Object -First $PerProviderLimit)
        foreach ($line in $lines) {
            $match = [regex]::Match([string]$line,'(?i)(?:(?:https?|http)://)?\s*((?:[0-9]{1,3}\.){3}[0-9]{1,3}):(\d{1,5})')
            if (-not $match.Success) { continue }
            $address = [string]$match.Groups[1].Value; $port = 0
            if ([int]::TryParse([string]$match.Groups[2].Value,[ref]$port) -and $port -ge 1 -and $port -le 65535) {
                $script:LastProxyProviderRawCounts['ProxyScrape-v4-API']++
                $key = ('{0}:{1}' -f $address,$port)
                if (-not $seen.ContainsKey($key)) { $seen[$key]=$true; [void]$found.Add([pscustomobject]@{Address=$address;Port=$port;Protocol='http';Provider='ProxyScrape-v4-API'}) }
            }
        }
        Write-Log ("Proxy discovery: ProxyScrape v4 API supplied {0} unique candidates." -f $lines.Count) 'INFO'
    } catch { $script:LastProxyProviderErrors['ProxyScrape-v4-API']=[string]$_.Exception.Message; Write-Log ("Proxy discovery: ProxyScrape v4 API unavailable: {0}" -f $_.Exception.Message) 'WARN' }

       if ($null -ne $OnBatch -and $found.Count -gt $emittedCount) {
       $newCandidates = @($found.ToArray() | Select-Object -Skip $emittedCount)
       $emittedCount = $found.Count
       if ($newCandidates.Count -gt 0) {
           & $OnBatch $newCandidates
       }
   }
# Provider 1b: inspect the public ProxyScrape free-list page and its structured country/protocol mirror.
    try {
        $websiteCandidates = @(Get-ProxyScrapeWebsiteCandidates -PerProviderLimit $PerProviderLimit -MaxPages 60 -MaxDepth 2)
        foreach ($candidate in $websiteCandidates) {
            if ($null -eq $candidate) { continue }
            $addressProperty = $candidate.PSObject.Properties['Address']
            $portProperty = $candidate.PSObject.Properties['Port']
            if ($null -eq $addressProperty -or $null -eq $portProperty) { continue }
            $address = [string]$addressProperty.Value
            $port = 0
            if ($address -notmatch '^(?:25[0-5]|2[0-4][0-9]|1?[0-9]{1,2})(?:\.(?:25[0-5]|2[0-4][0-9]|1?[0-9]{1,2})){3}$' -or -not [int]::TryParse([string]$portProperty.Value,[ref]$port) -or $port -lt 1 -or $port -gt 65535) { continue }
            $key = ('{0}:{1}' -f $address,$port)
            $script:LastProxyProviderRawCounts['ProxyScrape-Website-Mirror']++
            if (-not $seen.ContainsKey($key)) {
                $seen[$key]=$true
                [void]$found.Add([pscustomobject]@{Address=$address;Port=$port;Protocol='http';Provider='ProxyScrape-Website-Mirror';SslCapable=$candidate.SslCapable;CountryCode=$candidate.CountryCode;LatencyMs=$candidate.LatencyMs;UptimePercent=$candidate.UptimePercent})
            }
            if ($found.Count -ge ($PerProviderLimit * 2)) { break }
        }
        Write-Log ("Proxy discovery: ProxyScrape website crawler contributed {0} additional candidates." -f $websiteCandidates.Count) 'INFO'
    } catch { $script:LastProxyProviderErrors['ProxyScrape-Website-Mirror']=[string]$_.Exception.Message; Write-Log ("Proxy discovery: ProxyScrape website crawler failed: {0}" -f $_.Exception.Message) 'WARN' }

       if ($null -ne $OnBatch -and $found.Count -gt $emittedCount) {
       $newCandidates = @($found.ToArray() | Select-Object -Skip $emittedCount)
       $emittedCount = $found.Count
       if ($newCandidates.Count -gt 0) {
           & $OnBatch $newCandidates
       }
   }
# Provider 2: retain the legacy ProxyScrape feed as a fallback source.
    try {
        $uri = 'https://api.proxyscrape.com/v2/?request=getproxies&protocol=http&timeout=10000&country=all&ssl=all&anonymity=all'
        $response = Invoke-WebRequest -Method Get -Uri $uri -TimeoutSec 25 -UseBasicParsing -Headers @{ 'User-Agent'='ArchiveTV-Proxy-Library/6.9.18' }
        $lines = @(([string]$response.Content -split '\r?\n') | Where-Object { $_ -match '^\s*([0-9]{1,3}\.){3}[0-9]{1,3}:\d{1,5}\s*$' } | Select-Object -First $PerProviderLimit)
        foreach ($line in $lines) {
            $parts = ([string]$line).Trim().Split(':'); $port = 0
            if ([int]::TryParse($parts[1],[ref]$port) -and $port -ge 1 -and $port -le 65535) {
                $script:LastProxyProviderRawCounts['ProxyScrape-v2-API']++
                $key = ('{0}:{1}' -f $parts[0],$port)
                if (-not $seen.ContainsKey($key)) { $seen[$key]=$true; [void]$found.Add([pscustomobject]@{Address=$parts[0];Port=$port;Protocol='http';Provider='ProxyScrape-v2-API'}) }
            }
        }
        Write-Log ("Proxy discovery: legacy ProxyScrape API supplied {0} unique candidates." -f $lines.Count) 'INFO'
    } catch { $script:LastProxyProviderErrors['ProxyScrape-v2-API']=[string]$_.Exception.Message; Write-Log ("Proxy discovery: legacy ProxyScrape API unavailable: {0}" -f $_.Exception.Message) 'WARN' }

       if ($null -ne $OnBatch -and $found.Count -gt $emittedCount) {
       $newCandidates = @($found.ToArray() | Select-Object -Skip $emittedCount)
       $emittedCount = $found.Count
       if ($newCandidates.Count -gt 0) {
           & $OnBatch $newCandidates
       }
   }
# Provider 3: GeoNode public proxy-list API. SOCKS endpoints remain excluded.
    try {
        $uri = 'https://proxylist.geonode.com/api/proxy-list?limit=100&page=1&sort_by=lastChecked&sort_type=desc&protocols=http'
        $response = Invoke-RestMethod -Method Get -Uri $uri -TimeoutSec 25 -Headers @{ 'User-Agent'='ArchiveTV-Proxy-Library/6.9.18' }
        $entries = @($response.data | Select-Object -First $PerProviderLimit)
        foreach ($entry in $entries) {
            $address = [string]$entry.ip; $port = 0
            if ($address -match '^(?:[0-9]{1,3}\.){3}[0-9]{1,3}$' -and [int]::TryParse([string]$entry.port,[ref]$port) -and $port -ge 1 -and $port -le 65535) {
                $script:LastProxyProviderRawCounts['GeoNode']++
                $key = ('{0}:{1}' -f $address,$port)
                if (-not $seen.ContainsKey($key)) { $seen[$key]=$true; [void]$found.Add([pscustomobject]@{Address=$address;Port=$port;Protocol='http';Provider='GeoNode'}) }
            }
        }
        Write-Log ("Proxy discovery: GeoNode supplied {0} unique candidates." -f $entries.Count) 'INFO'
    } catch { $script:LastProxyProviderErrors['GeoNode']=[string]$_.Exception.Message; Write-Log ("Proxy discovery: GeoNode provider unavailable: {0}" -f $_.Exception.Message) 'WARN' }
       if ($null -ne $OnBatch -and $found.Count -gt $emittedCount) {
       $newCandidates = @($found.ToArray() | Select-Object -Skip $emittedCount)
       $emittedCount = $found.Count
       if ($newCandidates.Count -gt 0) {
           & $OnBatch $newCandidates
       }
   }
return $found.ToArray()
}
function Save-ProxyDiagnosticsReport {
    try {
        if (-not (Test-Path -LiteralPath $ProxyLibraryRoot)) { New-Item -ItemType Directory -Path $ProxyLibraryRoot -Force | Out-Null }
        $report = [pscustomobject]@{
            schemaVersion = 1
            generatedAt = (Get-Date).ToString('o')
            state = [string]$script:LastProxyDiscoveryState
            startedAt = if ($script:LastProxyDiscoveryAt -and $script:LastProxyDiscoveryAt -ne [datetime]::MinValue) { $script:LastProxyDiscoveryAt.ToString('o') } else { '' }
            finishedAt = if ($script:LastProxyDiscoveryFinishedAt) { $script:LastProxyDiscoveryFinishedAt.ToString('o') } else { '' }
            durationMs = [double]$script:LastProxyDiscoveryDurationMs
            discovered = [int]$script:LastProxyDiscoveryCandidateCount
            tested = [int]$script:LastProxyDiscoveryTestedCount
            verified = [int]$script:LastProxyDiscoveryVerifiedCount
            duplicates = [int]$script:LastProxyDiscoveryDuplicateCount
            invalid = [int]$script:LastProxyDiscoveryInvalidCount
            providerStats = @($script:LastProxyProviderStats)
            results = @($script:LastProxyVerificationResults)
            error = [string]$script:LastProxyDiscoveryError
        }
        $temp = $script:ProxyDiagnosticsPath + '.tmp'
        $report | ConvertTo-Json -Depth 9 | Set-Content -LiteralPath $temp -Encoding UTF8
        Move-Item -LiteralPath $temp -Destination $script:ProxyDiagnosticsPath -Force
    } catch { Write-Log ("Could not save proxy diagnostics report: {0}" -f $_.Exception.Message) 'WARN' }
}
function Show-AutomaticProxyDiagnostics {
    if ($script:LastProxyDiscoveryState -eq 'Not run' -and (Test-Path -LiteralPath $script:ProxyDiagnosticsPath)) {
        try { $savedReport=Get-Content -LiteralPath $script:ProxyDiagnosticsPath -Raw -Encoding UTF8 | ConvertFrom-Json; $script:LastProxyDiscoveryState=[string]$savedReport.state; $script:LastProxyDiscoveryCandidateCount=[int]$savedReport.discovered; $script:LastProxyDiscoveryTestedCount=[int]$savedReport.tested; $script:LastProxyDiscoveryVerifiedCount=[int]$savedReport.verified; $script:LastProxyDiscoveryDuplicateCount=[int]$savedReport.duplicates; $script:LastProxyDiscoveryInvalidCount=[int]$savedReport.invalid; $script:LastProxyProviderStats=@($savedReport.providerStats); $script:LastProxyVerificationResults=@($savedReport.results); $script:LastProxyDiscoveryError=[string]$savedReport.error; $savedStart=[datetime]::MinValue; if([datetime]::TryParse([string]$savedReport.startedAt,[ref]$savedStart)){$script:LastProxyDiscoveryAt=$savedStart}; $savedFinish=[datetime]::MinValue; if([datetime]::TryParse([string]$savedReport.finishedAt,[ref]$savedFinish)){$script:LastProxyDiscoveryFinishedAt=$savedFinish}; $script:LastProxyDiscoveryDurationMs=[double]$savedReport.durationMs } catch { Write-Log ("Saved proxy diagnostics could not be loaded: {0}" -f $_.Exception.Message) 'WARN' }
    }
    $results = @($script:LastProxyVerificationResults)
    $library = @(Get-WorkingProxyLibrary)
    $verifiedLibrary = @($library | Where-Object { $_.status -eq 'verified' })
    Write-ArchiveHost "`n========== AUTOMATIC PROXY DIAGNOSTICS ==========" -ForegroundColor Cyan
    Write-ArchiveHost ("Discovery state: {0}" -f $script:LastProxyDiscoveryState) -ForegroundColor $(if($script:LastProxyDiscoveryState -eq 'Verified proxies available'){'Green'}elseif($script:LastProxyDiscoveryState -eq 'Not run'){'DarkGray'}else{'Yellow'})
    Write-ArchiveHost ("Last discovery started: {0}" -f $(if($script:LastProxyDiscoveryAt -and $script:LastProxyDiscoveryAt -ne [datetime]::MinValue){$script:LastProxyDiscoveryAt.ToString('yyyy-MM-dd HH:mm:ss')}else{'Never'}))
    Write-ArchiveHost ("Last discovery finished: {0}" -f $(if($script:LastProxyDiscoveryFinishedAt){$script:LastProxyDiscoveryFinishedAt.ToString('yyyy-MM-dd HH:mm:ss')}else{'Not completed this session'}))
    Write-ArchiveHost ("Duration: {0:N1} seconds | discovered: {1} | tested: {2} | newly verified: {3} | saved verified: {4}" -f ($script:LastProxyDiscoveryDurationMs/1000),$script:LastProxyDiscoveryCandidateCount,$script:LastProxyDiscoveryTestedCount,$script:LastProxyDiscoveryVerifiedCount,$verifiedLibrary.Count) -ForegroundColor White
    Write-ArchiveHost ("Duplicate endpoints removed across feeds: {0} | invalid/rejected: not separately counted by providers" -f $script:LastProxyDiscoveryDuplicateCount)
    Write-ArchiveHost "`n--- PROVIDER BREAKDOWN (unique candidates contributed) ---" -ForegroundColor Cyan
    if (@($script:LastProxyProviderStats).Count -eq 0) { Write-ArchiveHost 'No provider breakdown recorded in this session.' -ForegroundColor DarkGray }
    else { foreach($stat in $script:LastProxyProviderStats){ Write-ArchiveHost ("{0,-29} raw {1,4} | unique {2,4} | duplicate {3,4}" -f $stat.Provider,$stat.Raw,$stat.Unique,$stat.DuplicatesWithinOrAcrossFeeds) -ForegroundColor $(if($stat.Unique -gt 0){'Green'}else{'Yellow'}); if($stat.Note -ne 'feed reachable; valid endpoints read'){Write-ArchiveHost ("  Provider note: {0}" -f $stat.Note) -ForegroundColor Yellow} } }
    Write-ArchiveHost "`n--- VERIFICATION RESULTS ---" -ForegroundColor Cyan
    if ($results.Count -eq 0) { Write-ArchiveHost 'No candidate verification results recorded in this session.' -ForegroundColor DarkGray }
    else {
        $passed = @($results | Where-Object {$_.Success}).Count
        $failed = $results.Count - $passed
        Write-ArchiveHost ("Passed: {0} | Failed: {1}" -f $passed,$failed) -ForegroundColor $(if($passed -gt 0){'Green'}else{'Yellow'})
        foreach($group in ($results | Group-Object { if($_.Success){'PASS'}elseif($_.Stage){[string]$_.Stage}else{'unknown'} })) {
            Write-ArchiveHost ("{0,-20} {1,4}" -f $group.Name,$group.Count) -ForegroundColor $(if($group.Name -eq 'PASS'){'Green'}else{'Yellow'})
        }
        Write-ArchiveHost "`n--- CANDIDATE DETAIL (most recent run) ---" -ForegroundColor Cyan
        foreach($item in ($results | Select-Object -First 30)) {
            $provider = if($item.Provider){[string]$item.Provider}else{'unknown provider'}
            $status = if($item.Success){'PASS'}else{'FAIL'}
            $detail = if($item.Success){('{0:N0} ms' -f [double]$item.ResponseMs)}else{('{0}: {1}' -f $item.Stage,$item.Detail)}
            $country = if($item.CountryCode){[string]$item.CountryCode}else{'country n/a'}
            $ssl = if($item.SslCapable -eq $true){'HTTPS CONNECT=yes'}elseif($item.SslCapable -eq $false){'HTTPS CONNECT=no'}else{'HTTPS CONNECT=unreported'}
            $sourceLatency = if($null -ne $item.SourceLatencyMs -and [string]$item.SourceLatencyMs -ne ''){('feed latency {0} ms' -f $item.SourceLatencyMs)}else{'feed latency n/a'}
            Write-ArchiveHost ("{0}:{1} | {2} | {3} | {4} | {5} | {6} | {7}" -f $item.Address,$item.Port,$provider,$country,$ssl,$sourceLatency,$status,$detail) -ForegroundColor $(if($item.Success){'Green'}else{'Red'})
        }
        if($results.Count -gt 30){Write-ArchiveHost ("... {0} additional candidates are in the diagnostics report and log." -f ($results.Count-30)) -ForegroundColor DarkGray}
    }
    Write-ArchiveHost "`n--- ACTIVE CONNECTION ---" -ForegroundColor Cyan
    if($script:ActiveProxy){Write-ArchiveHost ("Active proxy: {0} ({1})" -f $script:ActiveProxy,$script:ActiveProxyStatus) -ForegroundColor Green}
    else{Write-ArchiveHost ("Active connection: DIRECT CONNECTION ({0})" -f $script:ActiveProxyStatus) -ForegroundColor Yellow}
    Write-ArchiveHost ("Last switch: {0}" -f $(if($script:LastProxySwitchAt){"$($script:LastProxySwitchAt) | $($script:LastProxySwitchFrom) -> $($script:LastProxySwitchTo) | $($script:LastProxySwitchReason)"}else{'None recorded'}))
    Write-ArchiveHost ("Automatic selection: {0} | discovery: {1} | refresh interval: {2} minutes" -f $script:ImportSettings.ProxyAutoEnabled,$script:ImportSettings.ProxyAutoDiscoverEnabled,$script:ImportSettings.ProxyRefreshMinutes)
    Write-ArchiveHost ("Persistent report: {0}" -f $script:ProxyDiagnosticsPath) -ForegroundColor DarkGray
    $pauseChoice=Read-Host 'Press Enter to return or 0=Back'
}
function Start-ProxyBackgroundWorker {
    if (-not [bool]$script:ImportSettings.ProxyAutoDiscoverEnabled) { return }
    try {
        $powershell = Join-Path $PSHOME 'powershell.exe'
        $scriptPath = $PSCommandPath
        if (-not (Test-Path -LiteralPath $powershell -PathType Leaf)) { throw "Windows PowerShell executable not found: $powershell" }
        if (-not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) { throw "Manager script path is unavailable: $scriptPath" }
        $workerArgs = '-NoLogo -NoProfile -ExecutionPolicy Bypass -File "' + $scriptPath + '" -ProxyWorker -ProxyParentProcessId ' + [string]$PID
        $worker = Start-Process -FilePath $powershell -ArgumentList $workerArgs -WindowStyle Hidden -PassThru -ErrorAction Stop
        Write-Log ("Persistent hidden proxy discovery worker launched (PID {0}); ProxyScrape refresh interval is {1} minutes." -f $worker.Id,[int]$script:ImportSettings.ProxyRefreshMinutes) 'INFO'
    }
    catch {
        Write-Log ("Could not launch background proxy discovery worker: {0}. Existing verified proxies remain available." -f $_.Exception.Message) 'WARN'
    }
}
function Refresh-AutomaticProxyLibrary {
    param([switch]$Force,[switch]$Quiet)

    if (-not [bool]$script:ImportSettings.ProxyAutoDiscoverEnabled) {
        return
    }

    if (-not $script:IsProxyWorker) {
        if ($Force) { Start-ProxyBackgroundWorker }
        return
    }

    $interval = [int](Get-OptionalPropertyValue -Object $script:ImportSettings -Name 'ProxyRefreshMinutes' -Default 5)
    if (-not $Force -and ((Get-Date) - $script:LastProxyDiscoveryAt).TotalMinutes -lt $interval) {
        return
    }

    if ($script:ProxyDiscoveryInProgress) {
        if (-not $Quiet) {
            Write-Log 'Proxy discovery already running; overlapping refresh skipped.' 'WARN'
        }
        return
    }

    $script:LastProxyDiscoveryAt = Get-Date
    $script:ProxyDiscoveryInProgress = $true
    Write-Log 'V6.9.51: Background proxy discovery cycle started; ProxyScrape feeds are refreshed and candidates are verified incrementally.' 'INFO'
    $script:LastProxyDiscoveryCandidateCount = 0
    $script:LastProxyDiscoveryTestedCount = 0
    $script:LastProxyDiscoveryVerifiedCount = 0
    $script:LastProxyDiscoveryError = ''
    $script:LastProxyDiscoveryState = 'Discovering candidates'

    $statusPath = Join-Path $ProxyLibraryRoot 'proxy-worker-status.json'
    $state = [pscustomobject]@{
        Discovered = 0
        Tested = 0
        Passed = 0
        Failed = 0
        Batch = 0
        Pending = New-Object 'System.Collections.Generic.List[object]'
        TestedResults = New-Object 'System.Collections.Generic.List[object]'
    }

    $writeStatus = {
        param([string]$CurrentState)

        try {
            $library = @(Get-WorkingProxyLibrary)
            $verified = @(
                $library |
                    Where-Object { $_.status -eq 'verified' } |
                    Sort-Object { [double]$_.responseMs }
            )
            $active = $null

            if (-not [string]::IsNullOrWhiteSpace([string]$script:ActiveProxy)) {
                $active = $library |
                    Where-Object {
                        ('{0}://{1}:{2}' -f $_.protocol,$_.address,$_.port) -eq [string]$script:ActiveProxy
                    } |
                    Select-Object -First 1
            }

            $status = [ordered]@{
                State = $CurrentState
                PID = $PID
                Discovered = $state.Discovered
                Tested = $state.Tested
                Passed = $state.Passed
                Failed = $state.Failed
                Remaining = 'Unknown - discovery is still running'
                Updated = (Get-Date).ToString('o')
                ActiveProxy = [string]$script:ActiveProxy
                ActiveStatus = [string]$script:ActiveProxyStatus
                ActiveResponseMs = if ($null -ne $active) { $active.responseMs } else { $null }
                FastestProxy = if ($verified.Count -gt 0) {
                    '{0}:{1}' -f $verified[0].address,$verified[0].port
                } else { '' }
                FastestResponseMs = if ($verified.Count -gt 0) { $verified[0].responseMs } else { $null }
                VerifiedCount = $verified.Count
                Verified = @(
                    foreach ($item in $verified) {
                        [pscustomobject]@{
                            Address = $item.address
                            Port = $item.port
                            ResponseMs = $item.responseMs
                            Status = $item.status
                            QueueRank = $item.queueRank
                        }
                    }
                )
                Providers = $script:LastProxyProviderRawCounts
                ProviderErrors = $script:LastProxyProviderErrors
                Error = [string]$script:LastProxyDiscoveryError
            }

            $temp = "$statusPath.tmp"
            $json = $status | ConvertTo-Json -Depth 8
            [System.IO.File]::WriteAllText(
                $temp,
                $json,
                (New-Object System.Text.UTF8Encoding($true))
            )
            Move-Item -LiteralPath $temp -Destination $statusPath -Force
        }
        catch {
            # Dashboard reporting must never stop proxy discovery.
        }
    }

    $processBatch = {
        param([object[]]$Batch)

        if (Test-Path -LiteralPath $script:ProxyDiscoveryPausePath) {
            throw 'ARCHIVE_TV_IMPORT_PAUSE_DISCOVERY'
        }
        if ($null -eq $Batch -or $Batch.Count -eq 0) {
            return
        }

        $state.Batch++
        $candidateStrings = @(
            foreach ($candidate in $Batch) {
                '{0}:{1}' -f $candidate.Address,$candidate.Port
            }
        )

        $batchResults = @(
            Test-ProxyCandidatesParallel `
                -Candidates $candidateStrings `
                -Protocol 'http' `
                -TimeoutSec 10 `
                -Concurrency 12
        )

        foreach ($result in $batchResults) {
            [void]$state.TestedResults.Add($result)
            $state.Tested++
            $candidate = $Batch |
                Where-Object {
                    [string]$_.Address -eq [string]$result.Address -and
                    [int]$_.Port -eq [int]$result.Port
                } |
                Select-Object -First 1

            if ($result.Success -and [double]$result.ResponseMs -gt [double]$script:MaxProxyResponseMs) {
                $result.Success = $false
                $result.Stage = 'speed-limit'
                $result.Detail = 'Verification response {0:N0} ms exceeded the {1:N0} ms maximum.' -f [double]$result.ResponseMs,[double]$script:MaxProxyResponseMs
            }
            if (-not $result.Success -and -not $Quiet) {
                Write-Log ('Proxy candidate {0}:{1} failed at {2}: {3}' -f $result.Address,$result.Port,$result.Stage,$result.Detail) 'WARN'
            }

            if ($result.Success) {
                $state.Passed++

                Add-WorkingProxy `
                    -Address ([string]$result.Address) `
                    -Port ([int]$result.Port) `
                    -Protocol 'http' `
                    -ResponseMs ([double]$result.ResponseMs)

                $libraryNow = @(Get-WorkingProxyLibrary)
                foreach ($saved in $libraryNow) {
                    if (
                        [string]$saved.address -eq [string]$result.Address -and
                        [int]$saved.port -eq [int]$result.Port
                    ) {
                        if ($null -ne $candidate) {
                            $saved | Add-Member NoteProperty provider ([string]$candidate.Provider) -Force
                            foreach ($field in @('CountryCode','SslCapable','LatencyMs','UptimePercent')) {
                                $property = $candidate.PSObject.Properties[$field]
                                if ($null -ne $property) {
                                    $saved | Add-Member NoteProperty $field $property.Value -Force
                                }
                            }
                        }
                        $saved | Add-Member NoteProperty lastDiscovered (Get-Date).ToString('o') -Force
                    }
                }
                Save-WorkingProxyLibrary -Proxies $libraryNow
            } else { $state.Failed++ }
        }

        # Preserve every library record. Verified proxies are ranked first;
        # inactive, failed and cooldown entries are retained after them.
        $allEntries = @(Get-WorkingProxyLibrary)
        $ordered = @(
            $allEntries |
                Sort-Object `
                    @{ Expression = { if ($_.status -eq 'verified') { 0 } else { 1 } } },
                    @{ Expression = { if ($null -eq $_.responseMs) { [double]::MaxValue } else { [double]$_.responseMs } } }
        )

        $rank = 1
        foreach ($entry in $ordered) {
            if ($entry.status -eq 'verified') {
                $entry | Add-Member NoteProperty queueRank $rank -Force
                $rank++
            }
        }
        Save-WorkingProxyLibrary -Proxies $ordered

        $verifiedNow = @(
            $ordered |
                Where-Object {
                    $latency=0.0
                    $verifiedAt=[datetime]::MinValue
                    $_.status -eq 'verified' -and
                    [double]::TryParse([string]$_.responseMs,[ref]$latency) -and
                    $latency -gt 0 -and $latency -le [double]$script:MaxProxyResponseMs -and
                    [datetime]::TryParse([string]$_.lastVerified,[ref]$verifiedAt)
                } |
                Sort-Object { [double]$_.responseMs }
        )

        if ($verifiedNow.Count -gt 0) {
            $fastest = $verifiedNow[0]
            $activeRecord = $null

            if (-not [string]::IsNullOrWhiteSpace([string]$script:ActiveProxy)) {
                $activeRecord = $verifiedNow |
                    Where-Object {
                        ('{0}://{1}:{2}' -f $_.protocol,$_.address,$_.port) -eq [string]$script:ActiveProxy
                    } |
                    Select-Object -First 1
            }

            $promote = $false
            if ($null -eq $activeRecord) {
                $promote = $true
            }
            elseif ([double]$fastest.responseMs -lt [double]$activeRecord.responseMs) {
                $promote = $true
            }

            if ($promote) {
                $uri = 'http://{0}:{1}' -f $fastest.address,$fastest.port
                Set-WorkingProxySuccess -ProxyUri $uri -ResponseMs ([double]$fastest.responseMs)
            }
        }

        $script:LastProxyDiscoveryTestedCount = $state.Tested
        $script:LastProxyDiscoveryVerifiedCount = $state.Passed
        $script:LastProxyDiscoveryCandidateCount = $state.Discovered
        & $writeStatus 'Testing discovered candidates'

        if (-not $Quiet) {
            Write-Log (
                'Proxy batch {0}: {1} tested; {2} passed; {3} failed. {4} discovered so far.' -f
                $state.Batch,$state.Tested,$state.Passed,$state.Failed,$state.Discovered
            ) 'INFO'
        }
    }

    $onCandidates = {
        param([object[]]$NewCandidates)

        foreach ($candidate in $NewCandidates) {
            [void]$state.Pending.Add($candidate)
            $state.Discovered++
        }

        $script:LastProxyDiscoveryCandidateCount = $state.Discovered
        & $writeStatus 'Discovering and testing'

        while ($state.Pending.Count -ge 5) {
            $batch = @($state.Pending.GetRange(0,5).ToArray())
            $state.Pending.RemoveRange(0,5)
            & $processBatch $batch
        }
    }

    try {
        if (-not $Quiet) {
            Write-Log 'Incremental proxy discovery started. Candidates are tested in groups of five and verified against Archive.org Advanced Search and metadata.' 'INFO'
        }

        $null = Get-AutomaticProxyCandidates -PerProviderLimit 40 -OnBatch $onCandidates

        if ($state.Pending.Count -gt 0) {
            $finalBatch = @($state.Pending.ToArray())
            $state.Pending.Clear()
            & $processBatch $finalBatch
        }

        $script:LastProxyDiscoveryTestedCount = $state.Tested
        $script:LastProxyDiscoveryVerifiedCount = $state.Passed
        $script:LastProxyDiscoveryCandidateCount = $state.Discovered

        if ($state.Passed -gt 0) {
            $script:LastProxyDiscoveryState = 'Complete'
        }
        else {
            $script:LastProxyDiscoveryState = 'NoWorkingProxies'
        }

        & $writeStatus 'Complete'

        if (-not $Quiet) {
            Write-Log (
                'Proxy discovery complete: {0} discovered, {1} tested, {2} passed, {3} failed.' -f
                $state.Discovered,$state.Tested,$state.Passed,$state.Failed
            ) 'INFO'
        }

        Save-ProxyDiagnosticsReport
    }
    catch {
        if ((Test-Path -LiteralPath $script:ProxyDiscoveryPausePath) -and ([string]$_.Exception.Message -like '*ARCHIVE_TV_IMPORT_PAUSE_DISCOVERY*')) {
            $script:LastProxyDiscoveryState = 'Paused for Archive.org import'
            $script:LastProxyDiscoveryFinishedAt = Get-Date
            $script:LastProxyDiscoveryDurationMs = [Math]::Max(0,((Get-Date)-$script:LastProxyDiscoveryAt).TotalMilliseconds)
            & $writeStatus 'Paused for Archive.org import; verified library retained'
            Write-Log 'Proxy discovery paused at a safe batch boundary for the active Archive.org import; existing verified proxies were retained.' 'INFO'
        } else {
            $script:LastProxyDiscoveryError = [string]$_.Exception.Message
            $script:LastProxyDiscoveryState = 'Discovery error'
            $script:LastProxyDiscoveryFinishedAt = Get-Date
            $script:LastProxyDiscoveryDurationMs = [Math]::Max(0,((Get-Date)-$script:LastProxyDiscoveryAt).TotalMilliseconds)
            # A provider or candidate batch can fail without invalidating the
            # previously verified library. Record the error and let the worker
            # schedule a short recovery cycle instead of terminating its loop.
            & $writeStatus 'Discovery error - verified library retained; retry scheduled'
            Save-ProxyDiagnosticsReport
            Write-Log ("Proxy discovery cycle failed but remains recoverable; existing verified proxies were retained: {0}" -f $_.Exception.Message) 'WARN'
        }
    }
    finally {
        $script:ProxyDiscoveryInProgress = $false
    }
}
function Test-ArchiveProxy {
    if (-not $script:ImportSettings.ProxyAddress -or [int]$script:ImportSettings.ProxyPort -lt 1) { Write-Log 'Configure a proxy address and port before testing.' 'WARN'; return }
    $passed = Test-ProxyEndpoint -Address ([string]$script:ImportSettings.ProxyAddress) -Port ([int]$script:ImportSettings.ProxyPort) -Protocol ([string]$script:ImportSettings.ProxyProtocol) -TimeoutSec 15
    $script:ImportSettings.ProxyLastTestAt = (Get-Date).ToString('o')
    $script:ImportSettings.ProxyLastTestStatus = if ($passed) {'passed'} else {'failed'}
    Save-ImportSettings
    if ($passed) { Write-Log 'Configured proxy test succeeded against Archive.org and was added to the working proxy library.' }
    else { Write-Log 'Configured proxy test failed against Archive.org.' 'ERROR' }
}
function Set-ArchiveProxySettings {
    do {
        $enabled = [bool]$script:ImportSettings.ProxyEnabled
        $state = if ($enabled) {'ENABLED'} else {'DISABLED'}
        $proxyAddress = if ($script:ImportSettings.ProxyAddress -and [int]$script:ImportSettings.ProxyPort -gt 0) { '{0}://{1}:{2}' -f $script:ImportSettings.ProxyProtocol,$script:ImportSettings.ProxyAddress,$script:ImportSettings.ProxyPort } else { 'Not configured' }
        $testState = [string](Get-OptionalPropertyValue -Object $script:ImportSettings -Name 'ProxyLastTestStatus' -Default 'not-tested')
        $testAt = [string](Get-OptionalPropertyValue -Object $script:ImportSettings -Name 'ProxyLastTestAt' -Default '')
        Write-ArchiveHost "`n--- AUTOMATIC PROXY LIBRARY SETTINGS ---" -ForegroundColor Cyan
        Write-ArchiveHost ('Detailed diagnostics report: ' + $script:ProxyDiagnosticsPath) -ForegroundColor DarkGray
        Write-ArchiveHost "Proxy status: $state"
        Write-ArchiveHost "Configured proxy: $proxyAddress"
        Write-ArchiveHost "Last test: $testState $(if($testAt){'at '+$testAt}else{'(no test recorded)'})"
        if ($enabled -and $testState -eq 'failed') { Write-ArchiveHost 'WARNING: Proxy is enabled but its last Archive.org test failed.' -ForegroundColor Red }
        elseif ($enabled -and $testState -ne 'passed') { Write-ArchiveHost 'WARNING: Proxy is enabled but has not passed a recorded Archive.org test.' -ForegroundColor Yellow }
        Write-ArchiveHost ('Automatic proxy selection: ' + $(if($script:ImportSettings.ProxyAutoEnabled){'ON'}else{'OFF'}))
        Write-ArchiveHost ('Automatic proxy discovery: ' + $(if($script:ImportSettings.ProxyAutoDiscoverEnabled){'ON'}else{'OFF'}) + ' | refresh every ' + [string]$script:ImportSettings.ProxyRefreshMinutes + ' minutes')
        Write-ArchiveHost ('Verified working proxies: ' + @((Get-VerifiedProxyUris)).Count)
        Write-ArchiveHost 'Imports automatically select the fastest verified proxy and fail over on connection failures; HTTP 403/429/503 rate limits do not trigger proxy rotation.'
        Write-ArchiveHost 'Public proxies are untrusted and are not a way to bypass Archive.org rate limits.' -ForegroundColor Yellow
        Write-ArchiveHost '1 Enable / disable proxy'
        Write-ArchiveHost '2 Set protocol (HTTP / HTTPS)'
        Write-ArchiveHost '3 Enter proxy address and port manually'
        Write-ArchiveHost '4 Discover and test fresh proxies now (ProxyScrape website/structured mirror + APIs + GeoNode)'
        Write-ArchiveHost '5 Test configured proxy'
        Write-ArchiveHost '6 Toggle automatic proxy selection'
        Write-ArchiveHost '7 Show verified proxy library'
        Write-ArchiveHost '8 Toggle automatic proxy discovery'
        Write-ArchiveHost '9 Detailed discovery / verification diagnostics'
        Write-ArchiveHost '0 Back'
        $choice = Read-Host 'Select [0=Back]'; if ([string]$choice -ceq '0') { return }
        if ($choice -match '^[1-9]$') { Show-ArchiveHelpDialog -Title ('Proxy Settings - Option ' + $choice) -Message (Get-ArchiveMenuHelp -Menu 'Proxy' -Choice $choice) }
        switch ($choice) {
            '1' {
                $script:ImportSettings.ProxyEnabled = -not [bool]$script:ImportSettings.ProxyEnabled
                Save-ImportSettings
            }
            '2' {
                $p=Read-Default 'Protocol: HTTP or HTTPS [0=Back]' ([string]$script:ImportSettings.ProxyProtocol); if ([string]$p -ceq '0') { return }
                if ($p -match '^(?i:https?)$') {$script:ImportSettings.ProxyProtocol=$p.ToLowerInvariant();Save-ImportSettings}
                else {Write-Log 'Protocol must be HTTP or HTTPS.' 'WARN'}
            }
            '3' {
                $hostName = Read-Host 'Proxy host or IP address [0=Back]'; if ([string]$hostName -ceq '0') { return }
                $portText = Read-Host 'Proxy port [0=Back]'; if ([string]$portText -ceq '0') { return }
                $port=0
                if (-not [string]::IsNullOrWhiteSpace($hostName) -and [int]::TryParse($portText,[ref]$port) -and $port -ge 1 -and $port -le 65535) {
                    $script:ImportSettings.ProxyAddress=$hostName.Trim();$script:ImportSettings.ProxyPort=$port
                    $script:ImportSettings.ProxyEnabled=$false
                    $script:ImportSettings.ProxyLastTestStatus='not-tested';$script:ImportSettings.ProxyLastTestAt=''
                    Save-ImportSettings
                } else {Write-Log 'Invalid proxy host or port; no changes saved.' 'WARN'}
            }
            '4' {
                Refresh-AutomaticProxyLibrary -Force
                $script:ImportSettings.ProxyAutoEnabled = $true
                Save-ImportSettings
            }
            '5' {Test-ArchiveProxy}
            '6' {$script:ImportSettings.ProxyAutoEnabled=-not [bool]$script:ImportSettings.ProxyAutoEnabled;Save-ImportSettings}
            '7' { $list=@(Get-WorkingProxyLibrary); if($list.Count -eq 0){Write-ArchiveHost 'No verified proxies saved yet.' -ForegroundColor Yellow}else{foreach($item in ($list | Sort-Object {[double]$_.responseMs})){ $provider=if($item.provider){[string]$item.provider}else{'provider unknown'}; $country=if($item.countryCode){[string]$item.countryCode}else{'country n/a'}; Write-ArchiveHost ('{0}://{1}:{2} | {3} | {4:N0} ms | {5} | {6} | successes {7} / failures {8}' -f $item.protocol,$item.address,$item.port,$item.status,$item.responseMs,$provider,$country,$item.successCount,$item.failureCount) }};$pauseChoice=Read-Host 'Press Enter to return or 0=Back'; if ($pauseChoice -ceq '0') { return }}
            '8' {
                $script:ImportSettings.ProxyAutoDiscoverEnabled = -not [bool]$script:ImportSettings.ProxyAutoDiscoverEnabled
                Save-ImportSettings
                Write-Log ('Automatic proxy discovery ' + $(if($script:ImportSettings.ProxyAutoDiscoverEnabled){'enabled.'}else{'disabled.'}))
            }
            '9' { Show-AutomaticProxyDiagnostics }
            '0' {}
            default {Write-ArchiveHost 'Invalid selection.'}
        }
    } while ($choice -ne '0')
}

function Invoke-GetWithRetry {
    param([string]$Uri,[int]$Retries=-1,[int]$TimeoutSec=-1,[string]$RequestPurpose='Archive.org GET')
    if ($Retries -lt 0) { $Retries=[int]$script:ImportSettings.MaxRetries }
    if ($TimeoutSec -lt 1) { $TimeoutSec=[int]$script:ImportSettings.MetadataTimeoutSeconds }
    for ($attempt=1; $attempt -le ($Retries+1); $attempt++) {
        $proxyUris=@(Get-VerifiedProxyUris)
        if ($proxyUris.Count -eq 0) { $proxyUris=@('') }
        $lastError=$null
        foreach ($proxyUri in $proxyUris) {
            $clock=[Diagnostics.Stopwatch]::StartNew()
            try {
                $args=@{Method='Get';Uri=$Uri;TimeoutSec=$TimeoutSec;Headers=@{'User-Agent'='ArchiveTV-Source-Library-Manager/6.9.19'}}
                if($proxyUri){$args.Proxy=$proxyUri}
                $result=Invoke-RestMethod @args
                $clock.Stop();if($proxyUri){Set-WorkingProxySuccess -ProxyUri $proxyUri -PreserveMeasuredLatency}else{Set-ActiveProxyDirect}
                return $result
            } catch {
                $lastError=$_; $statusCode=0
                try{if($null -ne $_.Exception.Response){$statusCode=[int]$_.Exception.Response.StatusCode}}catch{}
                if($proxyUri -and $statusCode -notin @(403,429,503) -and $statusCode -lt 500){Set-WorkingProxyFailure -ProxyUri $proxyUri -Reason $_.Exception.Message;Write-Log "${RequestPurpose}: proxy $proxyUri failed; automatically trying the next verified proxy." 'WARN';continue}
                if($proxyUri -and $statusCode -ge 500 -and $statusCode -notin @(503)){Set-WorkingProxyFailure -ProxyUri $proxyUri -Reason $_.Exception.Message;continue}
                if($statusCode -in @(403,429,503)){break}
                if(-not $proxyUri){break}
            }
        }
        if($null -eq $lastError){throw "$RequestPurpose failed: no verified proxy was available. Checkpoint preserved."}
        $statusCode=0;try{if($null -ne $lastError.Exception.Response){$statusCode=[int]$lastError.Exception.Response.StatusCode}}catch{}
        if($attempt -ge ($Retries+1)){Write-Log "$RequestPurpose failed after $attempt attempts. Checkpoint preserved. $($lastError.Exception.Message)" 'ERROR';throw $lastError}
        $delay=Get-ArchiveRetryDelay -ErrorRecord $lastError -Attempt $attempt -StatusCode $statusCode
        if($statusCode -in @(403,429,503) -or $statusCode -ge 500){Write-Log "$RequestPurpose received HTTP $statusCode; pausing $delay seconds. Respecting Archive.org rate limits." 'WARN'}else{Write-Log "$RequestPurpose failed; retrying in $delay seconds after proxy failover. $($lastError.Exception.Message)" 'WARN'}
        Start-Sleep -Seconds $delay
    }
}
$script:ArchiveRequestCleanupHandles = New-Object System.Collections.ArrayList
function Start-ArchiveRequestJobCleanupAsync {
    param([object]$RequestJob)
    if ($null -eq $RequestJob) { return }
    $cleanupPowerShell = $null
    if ($null -eq $script:ArchiveRequestCleanupHandles) {
        $script:ArchiveRequestCleanupHandles = New-Object System.Collections.ArrayList
    }
    try {
        $cleanupPowerShell = [System.Management.Automation.PowerShell]::Create()
        $null = $cleanupPowerShell.AddScript({
            param($targetJob)
            try { Stop-Job -Job $targetJob -ErrorAction SilentlyContinue } catch {}
            try { Remove-Job -Job $targetJob -Force -ErrorAction SilentlyContinue } catch {}
        }).AddArgument($RequestJob)
        $cleanupAsync = $cleanupPowerShell.BeginInvoke()
        $null = $script:ArchiveRequestCleanupHandles.Add([pscustomobject]@{
            PowerShell = $cleanupPowerShell
            Async = $cleanupAsync
        })
    } catch {
        # Never let cleanup scheduling block or terminate the import.
        try { if ($null -ne $cleanupPowerShell) { $cleanupPowerShell.Dispose() } } catch {}
        Write-Log ("Could not schedule asynchronous cleanup for a timed-out request job: {0}" -f $_.Exception.Message) 'WARN'
    }
}
function Complete-ArchiveRequestJobCleanup {
    if ($null -eq $script:ArchiveRequestCleanupHandles) { return }
    for ($cleanupIndex = $script:ArchiveRequestCleanupHandles.Count - 1; $cleanupIndex -ge 0; $cleanupIndex--) {
        $cleanupHandle = $script:ArchiveRequestCleanupHandles[$cleanupIndex]
        if ($null -ne $cleanupHandle -and $cleanupHandle.Async.IsCompleted) {
            try { $null = $cleanupHandle.PowerShell.EndInvoke($cleanupHandle.Async) } catch {}
            try { $cleanupHandle.PowerShell.Dispose() } catch {}
            $script:ArchiveRequestCleanupHandles.RemoveAt($cleanupIndex)
        }
    }
}
function Invoke-ScrapePostWithRetry {
    param([string]$Uri,[int]$Retries=-1,[int]$TimeoutSec=30,[System.Diagnostics.Stopwatch]$ImportClock=$null)
    if($Retries -lt 0){$Retries=[int]$script:ImportSettings.MaxRetries}
    if($TimeoutSec -lt 1){$TimeoutSec=30}

    # V6.9.57: Keep the asynchronous request and stopwatch-based timeout checks,
    # but refresh the visible dashboard at one-second intervals while the job runs.
    # Timeout conditions are checked before and immediately after rendering so a
    # slow console refresh cannot silently extend the configured request watchdog.
    $attemptWatchdogSeconds = [Math]::Max(60,[Math]::Min(120,($TimeoutSec * 4)))
    $perProxyTimeoutSeconds = [Math]::Max(10,[Math]::Min($TimeoutSec,30))
    $configuredAttempts = $Retries + 1
    $recoveryRounds = 3
    $maxAttempts = $configuredAttempts + $recoveryRounds

    for($attempt=1;$attempt -le $maxAttempts;$attempt++){
        Complete-ArchiveRequestJobCleanup
        $attemptClock=[Diagnostics.Stopwatch]::StartNew()
        $proxyUris=@(Get-VerifiedProxyUris)
        if($proxyUris.Count -eq 0){$proxyUris=@('')}
        $lastError=$null
        $rateLimited=$false
        $groupNumber=0
        $watchdogExpired=$false

        for($batchStart=0;$batchStart -lt $proxyUris.Count;$batchStart+=20){
            $groupNumber++
            $batchEnd=[Math]::Min($proxyUris.Count-1,$batchStart+19)
            $batch=@($proxyUris[$batchStart..$batchEnd])
            Write-Log ("Archive.org Scraping API request attempt {0}/{1}: starting twenty-proxy group {2}, ranks {3}-{4} ({5} proxies); per-proxy timeout {6}s; whole-attempt watchdog {7}s." -f $attempt,$maxAttempts,$groupNumber,($batchStart+1),($batchEnd+1),$batch.Count,$perProxyTimeoutSeconds,$attemptWatchdogSeconds) 'INFO'

            for($proxyIndex=0;$proxyIndex -lt $batch.Count;$proxyIndex++){
                if($attemptClock.Elapsed.TotalSeconds -ge $attemptWatchdogSeconds){
                    $watchdogExpired=$true
                    $lastError=[System.Exception]::new("Whole Scraping API request-attempt watchdog expired after $attemptWatchdogSeconds seconds.")
                    Write-Log $lastError.Message 'WARN'
                    break
                }

                $proxyUri=[string]$batch[$proxyIndex]
                $proxyClock=[Diagnostics.Stopwatch]::StartNew()
                $proxyLabel=if($proxyUri){$proxyUri}else{'DIRECT'}
                Write-Log ("Scraping API attempt {0}, group {1}: starting proxy {2}/{3} = {4}." -f $attempt,$groupNumber,($proxyIndex+1),$batch.Count,$proxyLabel) 'INFO'

                $job = $null
                $jobOutput = $null
                $jobError = ''
                $timedOut = $false
                try {
                    $script:ArchiveDashboardStatus = ("Starting API attempt {0}/{1} | group {2} | proxy {3}/{4}: {5} | timeout {6}s." -f $attempt,$maxAttempts,$groupNumber,($proxyIndex+1),$batch.Count,$proxyLabel,$perProxyTimeoutSeconds)
                    $job = Start-Job -ScriptBlock {
                        param($RequestUri,$RequestProxy,$RequestTimeout)
                        $requestArgs=@{
                            Method='Post'
                            Uri=$RequestUri
                            TimeoutSec=$RequestTimeout
                            Headers=@{
                                'User-Agent'='ArchiveTV-Source-Library-Manager/6.9.58'
                                'Cache-Control'='no-cache'
                                'Pragma'='no-cache'
                            }
                            ErrorAction='Stop'
                        }
                        if(-not [string]::IsNullOrWhiteSpace([string]$RequestProxy)){
                            $requestArgs.Proxy=[string]$RequestProxy
                        }
                        Invoke-RestMethod @requestArgs
                    } -ArgumentList $Uri,$proxyUri,$perProxyTimeoutSeconds -ErrorAction Stop

                    $lastDashboardRefresh = [datetime]::MinValue
                    while($job.State -eq 'Running'){
                        # Check both watchdogs on every poll, independent of display work.
                        if($attemptClock.Elapsed.TotalSeconds -ge $attemptWatchdogSeconds){
                            $watchdogExpired=$true
                            $timedOut=$true
                            $jobError="Whole API request-attempt watchdog reached $attemptWatchdogSeconds seconds."
                            break
                        }
                        if($proxyClock.Elapsed.TotalSeconds -ge $perProxyTimeoutSeconds){
                            $timedOut=$true
                            $jobError="Proxy request exceeded its $perProxyTimeoutSeconds-second timeout."
                            break
                        }

                        $now = Get-Date
                        if(($now - $lastDashboardRefresh).TotalSeconds -ge 1){
                            $elapsedText = if($null -ne $ImportClock){$ImportClock.Elapsed.ToString('hh\:mm\:ss')}else{$attemptClock.Elapsed.ToString('hh\:mm\:ss')}
                            $requestStatus = ("API REQUEST RUNNING | {0} | proxy {1}/{2} | {3:N0}s elapsed / {4}s proxy timeout | attempt {5}/{6}, group {7}" -f $proxyLabel,($proxyIndex+1),$batch.Count,$proxyClock.Elapsed.TotalSeconds,$perProxyTimeoutSeconds,$attempt,$maxAttempts,$groupNumber)
                            Update-ArchiveImportDashboard -Elapsed $elapsedText -Status $requestStatus
                            $lastDashboardRefresh = Get-Date

                            # Rendering and proxy-status refresh are allowed to take time,
                            # but never bypass the request watchdog after they return.
                            if($attemptClock.Elapsed.TotalSeconds -ge $attemptWatchdogSeconds){
                                $watchdogExpired=$true
                                $timedOut=$true
                                $jobError="Whole API request-attempt watchdog reached $attemptWatchdogSeconds seconds."
                                break
                            }
                            if($proxyClock.Elapsed.TotalSeconds -ge $perProxyTimeoutSeconds){
                                $timedOut=$true
                                $jobError="Proxy request exceeded its $perProxyTimeoutSeconds-second timeout."
                                break
                            }
                        }
                        Start-Sleep -Milliseconds 250
                    }

                    if($null -ne $job -and $job.State -eq 'Completed' -and -not $timedOut){
                        $jobOutput=@(Receive-Job -Job $job -ErrorAction Stop)
                        if($jobOutput.Count -eq 0){throw 'Archive.org Scraping API returned an empty response.'}
                        $result=$jobOutput[-1]
                        $proxyClock.Stop()
                        if($proxyUri){Set-WorkingProxySuccess -ProxyUri $proxyUri -PreserveMeasuredLatency}else{Set-ActiveProxyDirect}
                        Write-Log ("Archive.org Scraping API connected successfully using {0} in {1:N1}s." -f $proxyLabel,$proxyClock.Elapsed.TotalSeconds) 'INFO'
                        Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
                        return $result
                    }

                    if($null -ne $job -and $job.State -eq 'Failed'){
                        try{
                            $received=@(Receive-Job -Job $job -ErrorAction SilentlyContinue)
                            if($received.Count -gt 0){$jobError=[string]$received[-1]}
                            if(-not $jobError){$reason=$job.ChildJobs[0].JobStateInfo.Reason;if($reason){$jobError=$reason.Message}}
                        }catch{}
                        if(-not $jobError){$jobError='Background Archive.org request failed.'}
                    }
                }
                catch{
                    $jobError=$_.Exception.Message
                }
                finally{
                    if($null -ne $job){
                        if($job.State -eq 'Running'){
                            # Do not synchronously Stop-Job here: a hung worker must
                            # not hold the import's foreground timeout/failover path.
                            Start-ArchiveRequestJobCleanupAsync -RequestJob $job
                        } else {
                            try { Remove-Job -Job $job -Force -ErrorAction SilentlyContinue } catch {}
                        }
                    }
                }

                $proxyClock.Stop()
                if(-not $jobError){$jobError='Archive.org request did not complete successfully.'}
                $lastError=[System.Exception]::new($jobError)
                $statusCode=0
                if($jobError -match '(?i)HTTP\s*(403|429|503)'){
                    $statusCode=[int]$Matches[1]
                }
                if($statusCode -in @(403,429,503)){
                    $rateLimited=$true
                    Write-Log ("Scraping API returned HTTP {0} through {1}; stopping proxy rotation and respecting Archive.org rate limits." -f $statusCode,$proxyLabel) 'WARN'
                    break
                }

                if($proxyUri){
                    Set-WorkingProxyFailure -ProxyUri $proxyUri -Reason $jobError
                    Write-Log ("Scraping API proxy {0} failed after {1:N1}s: {2}. Moving to the next proxy." -f $proxyUri,$proxyClock.Elapsed.TotalSeconds,$jobError) 'WARN'
                } else {
                    Write-Log ("Direct Scraping API request failed after {0:N1}s: {1}." -f $proxyClock.Elapsed.TotalSeconds,$jobError) 'WARN'
                }

                $script:ArchiveDashboardStatus = ("TIMEOUT/FAILOVER: {0} | {1:N0}s | attempt {2}/{3}, group {4}; switching proxy." -f $proxyLabel,$proxyClock.Elapsed.TotalSeconds,$attempt,$maxAttempts,$groupNumber)

                if($watchdogExpired){break}
            }

            if($rateLimited -or $watchdogExpired){break}
            if($batchStart+$batch.Count -lt $proxyUris.Count){
                Write-Log ("All proxies in group {0} failed; continuing with the next group of up to twenty. The import checkpoint remains active." -f $groupNumber) 'WARN'
            }
        }

        if($null -eq $lastError){throw 'Scrape request failed: no verified proxy was available. Checkpoint preserved.'}
        $statusCode=0
        if($rateLimited -and $lastError.Message -match '(?i)HTTP\s*(403|429|503)'){$statusCode=[int]$Matches[1]}

        if($attempt -ge $maxAttempts){
            Write-Log ("Scrape POST ended after {0} request attempts and {1} twenty-proxy groups in the final attempt. Checkpoint preserved. {2}" -f $attempt,$groupNumber,$lastError.Message) 'ERROR'
            throw $lastError
        }

        if($rateLimited){
            $delay=[int]$script:ImportSettings.RateLimitCooldownSeconds
            Write-Log ("Archive.org rate limit detected. Waiting {0}s before retrying; no proxy rotation is being used to bypass the limit." -f $delay) 'WARN'
        } elseif($watchdogExpired){
            $delay=[int][Math]::Min(15,(Get-ArchiveRetryDelay -ErrorRecord $lastError -Attempt $attempt -StatusCode $statusCode))
            Write-Log ("Whole Scraping API request-attempt watchdog expired. Retrying in {0}s; the import checkpoint remains active." -f $delay) 'WARN'
        } else {
            $delay=Get-ArchiveRetryDelay -ErrorRecord $lastError -Attempt $attempt -StatusCode $statusCode
            if($attempt -gt $configuredAttempts){
                $recoveryIndex = $attempt - $configuredAttempts
                $delay = [int][Math]::Min(60,([Math]::Pow(2,$recoveryIndex) * 10))
                Write-Log ("Bounded recovery round {0}/{1}: all currently verified proxy groups failed. Retrying in {2}s; checkpoint and verified-proxy library remain intact." -f $recoveryIndex,$recoveryRounds,$delay) 'WARN'
            } else {
                Write-Log ("The verified proxy groups in this request attempt failed. Retrying after {0}s; the import checkpoint remains active." -f $delay) 'WARN'
            }
        }
        Start-Sleep -Seconds $delay
    }
}

function Encode-Value {
    param([string]$Value)
    return [uri]::EscapeDataString($Value)
}

function ConvertFrom-ArchiveSearchUrl {
    param([string]$SearchUrl)
    $uri = $null
    if (-not [uri]::TryCreate($SearchUrl,[System.UriKind]::Absolute,[ref]$uri)) {
        throw 'Enter a valid absolute Archive.org search-results URL.'
    }
    if ($uri.Scheme -ne 'https' -or $uri.Host -notin @('archive.org','www.archive.org')) {
        throw 'Search URL mode accepts HTTPS URLs from archive.org only.'
    }
    $values = @{}
    foreach ($pair in ($uri.Query.TrimStart('?') -split '&')) {
        if (-not $pair) { continue }
        $parts = $pair -split '=',2
        $key = [uri]::UnescapeDataString($parts[0].Replace('+',' '))
        $value = ''
        if ($parts.Count -gt 1) { $value = [uri]::UnescapeDataString($parts[1].Replace('+',' ')) }
        $values[$key] = $value
    }
    $query = $values['query']
    if ([string]::IsNullOrWhiteSpace($query)) { $query = $values['q'] }
    if ([string]::IsNullOrWhiteSpace($query)) {
        throw 'No query= or q= parameter was found. Paste a search-results URL, not an item details URL.'
    }

    # /details/movies is an Archive.org browse/category page, not a collection
    # identifier. Preserve candidates so the Scraping API can identify the
    # interpretation matching the user's expected result count.
    $segments = @($uri.AbsolutePath.Trim('/') -split '/')
    $script:ArchiveAutoCandidates = @()
    $script:ArchiveAutoDiscovery = $false
    if ($segments.Count -ge 2 -and $segments[0] -ieq 'details' -and
        $values['tab'] -ieq 'collection') {
        $contextId = [uri]::UnescapeDataString($segments[1])
        if ($contextId -ieq 'movies') {
            $script:ArchiveAutoDiscovery = $true
            $script:ArchiveAutoCandidates = @(
                ('({0}) AND mediatype:movies' -f $query),
                ('({0}) AND mediatype:collection' -f $query),
                ('collection:movies AND ({0})' -f $query),
                $query
            ) | Select-Object -Unique
            Write-ArchiveHost "Archive.org movie-category context detected: $contextId"
            Write-ArchiveHost 'The URL tab is collection-oriented, so automatic discovery will compare movie items, collection records, the movies collection filter, and the unfiltered query.'
        } else {
            if ($contextId -notmatch '^[A-Za-z0-9._-]+$') {
                throw "The collection identifier '$contextId' contains unsupported characters; refusing to guess the collection filter."
            }
            $query = 'collection:{0} AND ({1})' -f $contextId,$query
            Write-ArchiveHost "Collection context detected from URL: $contextId"
            Write-ArchiveHost "Translated Archive.org query: $query"
        }
    }
    return $query
}

function Add-Source {
    param([string]$Name,[string]$Type,[string]$Path,[string]$Query,[int]$Count,
        [long]$ExpectedCount=0,[bool]$LanguageFilterEnabled=$false,[string]$EndpointMode='Scrape',[bool]$Refreshable=$true,[string]$RefreshGroupId='')
    $script:State.sources = @($script:State.sources) + @([pscustomobject]@{
        id=[guid]::NewGuid().ToString()
        name=$Name; type=$Type; path=$Path; query=$Query; itemCount=$Count
        expectedCount=$ExpectedCount; languageFilterEnabled=$LanguageFilterEnabled
        endpointMode=$EndpointMode; refreshable=$Refreshable
        pendingRefreshBase=''; lastRefresh=''; lastRefreshStatus=''; updateEnabled=$true; included=$true
        refreshGroupId=$RefreshGroupId; scheduleFrequency='Weekly'; scheduleEnabled=$true; lastScheduledRefresh=''; nextScheduledRefresh=''
        created=(Get-Date).ToString('o')
    })
    Save-State
}

function Get-OptionalPropertyValue {
    param($Object,[string]$Name,$Default=$null)
    if ($null -eq $Object) { return $Default }
    $property = $Object.PSObject.Properties[$Name]
    if ($null -eq $property -or $null -eq $property.Value) { return $Default }
    return $property.Value
}

function Get-PlayableArchiveFile {
    param($Metadata)
    $extensions = @('.mp4','.m4v','.mkv','.webm','.avi','.mov','.mpeg','.mpg','.ogv','.wmv')
    $candidates = New-Object System.Collections.Generic.List[object]
    $filesValue = Get-OptionalPropertyValue -Object $Metadata -Name 'files' -Default @()
    foreach ($file in @($filesValue)) {
        $fileName = [string](Get-OptionalPropertyValue -Object $file -Name 'name' -Default '')
        if ([string]::IsNullOrWhiteSpace($fileName)) { continue }
        # Archive.org filenames are untrusted metadata and may contain characters
        # that .NET considers illegal in filesystem paths. Determine the extension
        # lexically from the final URL path segment instead of calling GetExtension.
        $leafName = @($fileName -split '[\\/]')[-1]
        $extensionMatch = [regex]::Match($leafName,'(\.[A-Za-z0-9]{1,10})$')
        if (-not $extensionMatch.Success) { continue }
        $ext = $extensionMatch.Groups[1].Value.ToLowerInvariant()
        if ($ext -notin $extensions) { continue }
        $sourceValue = [string](Get-OptionalPropertyValue -Object $file -Name 'source' -Default '')
        if ($sourceValue -eq 'metadata') { continue }
        # Archive.org omits the private flag on many public file records. Missing means not explicitly private.
        $privateValue = Get-OptionalPropertyValue -Object $file -Name 'private' -Default $null
        if ($null -ne $privateValue -and ([string]$privateValue -eq 'true' -or [string]$privateValue -eq '1')) { continue }
        $size = 0L
        $sizeValue = Get-OptionalPropertyValue -Object $file -Name 'size' -Default $null
        if ($null -ne $sizeValue) { [void][long]::TryParse([string]$sizeValue,[ref]$size) }
        $rank = if ($ext -eq '.mp4') { 1 } else { 0 }
        $candidates.Add([pscustomobject]@{ file=$file; size=$size; rank=$rank })
    }
    if ($candidates.Count -eq 0) { return $null }
    return ($candidates.ToArray() | Sort-Object @{Expression={$_.rank};Descending=$true},@{Expression={$_.size};Descending=$true} | Select-Object -First 1).file
}

function Get-ArchiveLanguage {
    param($Item,$Metadata)
    $value = Get-OptionalPropertyValue -Object $Item -Name 'language' -Default $null
    if ($null -eq $value -or [string]::IsNullOrWhiteSpace([string]$value)) {
        $metaObject = Get-OptionalPropertyValue -Object $Metadata -Name 'metadata' -Default $null
        $value = Get-OptionalPropertyValue -Object $metaObject -Name 'language' -Default $null
    }
    if ($null -eq $value) { return '' }
    if ($value -is [System.Array]) { return (@($value | ForEach-Object { [string]$_ }) -join ', ') }
    return ([string]$value).Trim()
}

function Test-ExplicitNonEnglishLanguage {
    param([string]$Language)
    if ([string]::IsNullOrWhiteSpace($Language)) { return $false }
    $tokens = @($Language -split '[,;|/]+' | ForEach-Object { ($_.Trim().ToLowerInvariant() -replace '\s*\([^)]*\)$','').Trim() } | Where-Object { $_ })
    if ($tokens.Count -eq 0) { return $false }
    $english = @('en','eng','english','en-us','en-gb','en-ca','en-au','en-uk','english (united states)','english (united kingdom)')
    $unknown = @('unknown','und','mul','zxx','mis','n/a','na','none','unspecified','not specified','not known','null','')
    $knownNonEnglish = @('es','spa','spanish','espanol','fr','fre','fra','french','francais','de','ger','deu','german','it','ita','italian','pt','por','portuguese','br','pt-br','ru','rus','russian','ja','jpn','japanese','zh','chi','zho','chinese','ko','kor','korean','nl','dut','nld','dutch','sv','swe','swedish','no','nor','norwegian','da','dan','danish','fi','fin','finnish','pl','pol','polish','ar','ara','arabic','hi','hin','hindi','he','heb','hebrew','el','gre','ell','greek','tr','tur','turkish','uk','ukr','ukrainian','vi','vie','vietnamese','th','tha','thai')
    foreach ($token in $tokens) {
        if ($token -in $english -or $token -in $unknown) { continue }
        if ($token -in $knownNonEnglish) { return $true }
        # Unknown descriptive values are retained; recognized ISO language codes are excluded.
        if ($token -match '^[a-z]{2,3}(-[a-z]{2})?$') { return $true }
    }
    return $false
}

function ConvertTo-ArchiveDashboardGradient {
    param([string]$Text,[ValidateSet('Purple','Green')][string]$Palette='Purple')
    $esc = [string][char]27
    $parts = New-Object System.Collections.Generic.List[string]
    for ($i=0; $i -lt $Text.Length; $i++) {
        $fraction = if ($Text.Length -gt 1) { $i / [double]($Text.Length-1) } else { 0.0 }
        if ($Palette -eq 'Purple') {
            $r = [int](181 + (255-181)*$fraction); $g = [int](70 + (0-70)*$fraction); $b = [int](255 + (190-255)*$fraction)
        } else {
            $r = [int](40 + (255-40)*$fraction); $g = [int](220 + (245-220)*$fraction); $b = [int](110 + (0-110)*$fraction)
        }
        $parts.Add($esc + '[38;2;' + $r + ';' + $g + ';' + $b + 'm' + [string]$Text[$i])
    }
    return (($parts -join '') + $esc + '[0m')
}

function Update-ArchiveImportDashboard {
    param(
        [int]$Examined = -1,[int]$Playable = -1,[int]$Skipped = -1,[int]$Failures = -1,
        [long]$Target = -1,[double]$Rate = -1,[string]$Elapsed = '',[string]$Eta = '',[string]$Status = ''
    )
    if ($Examined -ge 0) { $script:ArchiveDashboardExamined = $Examined }
    if ($Playable -ge 0) { $script:ArchiveDashboardPlayable = $Playable }
    if ($Skipped -ge 0) { $script:ArchiveDashboardSkipped = $Skipped }
    if ($Failures -ge 0) { $script:ArchiveDashboardFailures = $Failures }
    if ($Target -ge 0) { $script:ArchiveDashboardTarget = $Target }
    if ($Rate -ge 0) { $script:ArchiveDashboardRate = $Rate }
    if ($Elapsed) { $script:ArchiveDashboardElapsed = $Elapsed }
    if ($Eta) { $script:ArchiveDashboardEta = $Eta }
    if ($Status) { $script:ArchiveDashboardStatus = $Status }

    if ($Host.Name -ne 'ConsoleHost') {
        # V6.9.48: Host progress display suppressed; custom Archive TV dashboard remains.
        return
    }
    try {
        $width = [Console]::BufferWidth
        if ($width -lt 50) { $width = 50 }
        if (-not $script:ArchiveImportDashboardActive) {
            $script:ArchiveDashboardTop = [Console]::CursorTop
            if (($script:ArchiveDashboardTop + 11) -ge [Console]::BufferHeight) { [Console]::WriteLine(); $script:ArchiveDashboardTop = [Console]::CursorTop }
            $script:ArchiveImportDashboardActive = $true
            for ($n=0; $n -lt 10; $n++) { [Console]::WriteLine() }
        }
        $savedTop = [Console]::CursorTop
        $savedLeft = [Console]::CursorLeft
        $examined = [long]$script:ArchiveDashboardExamined
        $playable = [long]$script:ArchiveDashboardPlayable
        $target = [long]$script:ArchiveDashboardTarget
        $examPct = if ($target -gt 0) { [Math]::Min(100.0,100.0*$examined/$target) } else { 0.0 }
        $playPct = if ($examined -gt 0) { [Math]::Min(100.0,100.0*$playable/$examined) } else { 0.0 }
        $barWidth = [Math]::Max(10,[Math]::Min(34,$width-18))
        $examFill = [int][Math]::Round($barWidth*$examPct/100.0)
        $playFill = [int][Math]::Round($barWidth*$playPct/100.0)
        $examBar = ('#' * $examFill) + ('-' * ($barWidth-$examFill))
        $playBar = ('#' * $playFill) + ('-' * ($barWidth-$playFill))
        $proxyDashboardLines = @(Get-ProxyDashboardStatus)
        $lines = @(
            '  ARCHIVE.ORG IMPORT  |  LIVE DASHBOARD  |  V6.9.65',
            ('  EXAMINED  {0:N0} / {1:N0}  ({2:N1}%)' -f $examined,$target,$examPct),
            ('  [' + $examBar + ']'),
            ('  PLAYABLE  {0:N0}  ({1:N1}% of examined)' -f $playable,$playPct),
            ('  [' + $playBar + ']'),
            ('  Skipped: {0:N0}   Metadata failures: {1:N0}   Speed: {2:N2}/sec   Elapsed: {3}   {4}' -f $script:ArchiveDashboardSkipped,$script:ArchiveDashboardFailures,$script:ArchiveDashboardRate,$script:ArchiveDashboardElapsed,$script:ArchiveDashboardEta),
            ('  STATUS: ' + $script:ArchiveDashboardStatus),
            ('  ' + $proxyDashboardLines[0]),
            ('  ' + $proxyDashboardLines[1]),
            ('  ' + $proxyDashboardLines[2])
        )
        [Console]::SetCursorPosition(0,[int]$script:ArchiveDashboardTop)
        for ($row=0; $row -lt $lines.Count; $row++) {
            $line = [string]$lines[$row]
            if ($line.Length -ge ($width-1)) { $line = $line.Substring(0,$width-2) }
            $line = $line.PadRight($width-1)
            [Console]::SetCursorPosition(0,[int]$script:ArchiveDashboardTop+$row)
            if ($row -eq 1) { [Console]::Write((ConvertTo-ArchiveDashboardGradient -Text $line -Palette Purple)) }
            elseif ($row -eq 3) { [Console]::Write((ConvertTo-ArchiveDashboardGradient -Text $line -Palette Green)) }
            elseif ($row -eq 2) { [Console]::Write(([string][char]27 + '[38;2;190;70;255m' + $line + [string][char]27 + '[0m')) }
            elseif ($row -eq 4) { [Console]::Write(([string][char]27 + '[38;2;40;220;110m' + $line + [string][char]27 + '[0m')) }
            else { [Console]::Write($line) }
        }
        $restoreTop = [Math]::Max([int]$script:ArchiveDashboardTop+10,$savedTop)
        [Console]::SetCursorPosition([Math]::Min($savedLeft,$width-1),[Math]::Min($restoreTop,[Console]::BufferHeight-1))
    } catch {
        # If the host does not expose a writable console buffer, retain a concise fallback.
        # V6.9.48: Host progress display suppressed; custom Archive TV dashboard remains.
    }
}

function Get-ArchiveMetadataBatch {
    param([object[]]$Items,[int]$Concurrency=5)

    if ($Concurrency -lt 1) { $Concurrency = 1 }
    if ($Concurrency -gt 8) { $Concurrency = 8 }
    $results = New-Object 'object[]' $Items.Count
    if ($Items.Count -eq 0) { return ,$results }

    # Metadata batches must not trigger a full sequential benchmark of the proxy
    # library. Use the already-ranked verified queue; the background worker owns discovery.
    Refresh-AutomaticProxyLibrary -Quiet
    $proxyUris = @(Get-VerifiedProxyUris)
    $metadataDeadlineSeconds = [Math]::Max(10,[Math]::Min(60,[int]$script:ImportSettings.MetadataTimeoutSeconds))

    $worker = {
        param($Uri,$TimeoutSec,$Retries,$ProxyUris)
        $failedProxyUris = New-Object System.Collections.Generic.List[string]
        $proxyChoices = @($ProxyUris)
        $maxAttempts = [Math]::Max(1,[Math]::Min(3,([int]$Retries + 1)))
        if ($proxyChoices.Count -eq 0) {
            $proxyChoices = @('')
        } else {
            $proxyChoices = @($proxyChoices | Select-Object -First $maxAttempts)
        }
        $lastMessage = 'Metadata request exceeded its bounded proxy attempts.'
        $sawRateLimit = $false
        $requestTimeout = [Math]::Max(1,[Math]::Min(20,[int]$TimeoutSec))

        foreach ($proxyChoice in $proxyChoices) {
            try {
                $request = @{ Method='Get'; Uri=$Uri; TimeoutSec=$requestTimeout; Headers=@{ 'User-Agent'='ArchiveTV-Source-Library-Manager/6.9.65' }; ErrorAction='Stop' }
                if (-not [string]::IsNullOrWhiteSpace([string]$proxyChoice)) { $request.Proxy = [string]$proxyChoice }
                $metadata = Invoke-RestMethod @request
                return [pscustomobject]@{ Success=$true; Metadata=$metadata; Error=''; RateLimited=$sawRateLimit; ProxyUsed=[string]$proxyChoice; FailedProxyUris=@($failedProxyUris.ToArray()) }
            } catch {
                $lastMessage=$_.Exception.Message
                $statusCode=0
                try { if ($null -ne $_.Exception.Response) { $statusCode=[int]$_.Exception.Response.StatusCode } } catch { }
                if ($statusCode -in @(403,429,503)) {
                    $sawRateLimit=$true
                    $lastMessage = "Archive.org rate-limited metadata request (HTTP $statusCode)."
                    break
                }
                if (-not [string]::IsNullOrWhiteSpace([string]$proxyChoice) -and -not $failedProxyUris.Contains([string]$proxyChoice)) {
                    $failedProxyUris.Add([string]$proxyChoice)
                }
            }
        }
        return [pscustomobject]@{ Success=$false; Metadata=$null; Error=$lastMessage; RateLimited=$sawRateLimit; ProxyUsed=''; FailedProxyUris=@($failedProxyUris.ToArray()) }
    }

    $pool = [RunspaceFactory]::CreateRunspacePool(1,$Concurrency)
    $pool.Open()
    $active = New-Object System.Collections.ArrayList
    $nextIndex = 0
    $lastNotice = Get-Date
    try {
        while ($nextIndex -lt $Items.Count -or $active.Count -gt 0) {
            while ($nextIndex -lt $Items.Count -and $active.Count -lt $Concurrency) {
                $item = $Items[$nextIndex]
                $identifier = [string](Get-OptionalPropertyValue -Object $item -Name 'identifier' -Default '')
                $ps = [PowerShell]::Create()
                $ps.RunspacePool = $pool
                [void]$ps.AddScript($worker.ToString()).AddArgument(($MetadataEndpoint + (Encode-Value $identifier))).AddArgument($metadataDeadlineSeconds).AddArgument([int]$script:ImportSettings.MaxRetries).AddArgument($proxyUris)
                $async = $ps.BeginInvoke()
                [void]$active.Add([pscustomobject]@{ Index=$nextIndex; Identifier=$identifier; PowerShell=$ps; Async=$async; StartedAt=(Get-Date) })
                $nextIndex++
            }

            for ($j=$active.Count-1; $j -ge 0; $j--) {
                $job = $active[$j]
                if ($job.Async.IsCompleted) {
                    try {
                        $output = @($job.PowerShell.EndInvoke($job.Async))
                        if ($output.Count -gt 0) {
                            $results[$job.Index] = $output[0]
                            foreach($failedProxy in @($output[0].FailedProxyUris)){Set-WorkingProxyFailure -ProxyUri ([string]$failedProxy) -Reason 'Metadata request connection failed'}
                            if ($output[0].Success -and $output[0].ProxyUsed) { Set-WorkingProxySuccess -ProxyUri ([string]$output[0].ProxyUsed) -PreserveMeasuredLatency }
                        } else { $results[$job.Index] = [pscustomobject]@{Success=$false;Metadata=$null;Error='Metadata worker returned no result.';RateLimited=$false} }
                    } catch {
                        $results[$job.Index] = [pscustomobject]@{Success=$false;Metadata=$null;Error=$_.Exception.Message;RateLimited=$false}
                    } finally {
                        $job.PowerShell.Dispose()
                        $active.RemoveAt($j)
                    }
                } elseif (((Get-Date)-$job.StartedAt).TotalSeconds -ge $metadataDeadlineSeconds) {
                    try { $job.PowerShell.Stop() } catch { }
                    $results[$job.Index] = [pscustomobject]@{Success=$false;Metadata=$null;Error="Metadata lookup exceeded the $metadataDeadlineSeconds-second overall deadline.";RateLimited=$false;ProxyUsed='';FailedProxyUris=@()}
                    Write-Log "Metadata lookup for '$($job.Identifier)' exceeded its $metadataDeadlineSeconds-second deadline; worker stopped and import will continue." 'WARN'
                    try { $job.PowerShell.Dispose() } catch { }
                    $active.RemoveAt($j)
                }
            }
            if ($active.Count -gt 0 -and ((Get-Date)-$lastNotice).TotalSeconds -ge 1) {
                Update-ArchiveImportDashboard -Status ("Waiting for metadata responses: {0}/{1} workers active; {2}s overall deadline; checkpoint protected." -f $active.Count,$Concurrency,$metadataDeadlineSeconds)
                $lastNotice = Get-Date
            }
            if ($active.Count -gt 0) { Start-Sleep -Milliseconds 250 }
        }
    } finally {
        foreach ($job in @($active)) {
            try { if (-not $job.Async.IsCompleted) { $job.PowerShell.Stop() } } catch { }
            try { $job.PowerShell.Dispose() } catch { }
        }
        $pool.Close()
        $pool.Dispose()
    }
    return ,$results
}

function Get-ArchiveRecord {
    param($Item,$Metadata=$null)
    $identifier = [string](Get-OptionalPropertyValue -Object $Item -Name 'identifier' -Default '')
    if ([string]::IsNullOrWhiteSpace($identifier)) { return $null }
    if ($null -eq $Metadata) { $Metadata = Invoke-GetWithRetry -Uri ($MetadataEndpoint + (Encode-Value $identifier)) -RequestPurpose ("Metadata lookup for '{0}'" -f $identifier) }
    $metadata = $Metadata
    $language = Get-ArchiveLanguage -Item $Item -Metadata $metadata
    if ($script:ExcludeNonEnglish -and (Test-ExplicitNonEnglishLanguage -Language $language)) {
        $script:NonEnglishSkipped++
        Write-LogFileOnly "Explicit non-English language '$language' for item '$identifier'; excluded by language filter." 'INFO'
        return $null
    }
    $mediaFile = Get-PlayableArchiveFile -Metadata $metadata
    if ($null -eq $mediaFile) {
        $script:NoVideoSkipped++
        Write-LogFileOnly "No eligible public video file for item '$identifier'; skipped." 'WARN'
        if (($script:NoVideoSkipped % 100) -eq 0) {
            Write-Log "Skipped $($script:NoVideoSkipped) identifiers without eligible public video files so far; individual identifiers are recorded in the detailed log." 'WARN'
        }
        return $null
    }
    $fileParts = @(([string]$mediaFile.name -split '/') | ForEach-Object { Encode-Value $_ })
    $filePath = $fileParts -join '/'
    $url = 'https://archive.org/download/{0}/{1}' -f (Encode-Value $identifier),$filePath
    $title = [string](Get-OptionalPropertyValue -Object $Item -Name 'title' -Default '')
    if ([string]::IsNullOrWhiteSpace($title)) { $title = $identifier }
    $year = ''
    $itemYear = Get-OptionalPropertyValue -Object $Item -Name 'year' -Default $null
    $metadataObject = Get-OptionalPropertyValue -Object $metadata -Name 'metadata' -Default $null
    $metadataYear = Get-OptionalPropertyValue -Object $metadataObject -Name 'year' -Default $null
    if ($itemYear) { $year = [string]$itemYear }
    elseif ($metadataYear) { $year = [string]$metadataYear }
    $description = [string](Get-OptionalPropertyValue -Object $metadataObject -Name 'description' -Default '')
    $subjects = @(Get-OptionalPropertyValue -Object $metadataObject -Name 'subject' -Default @()) -join ' '
    $collection = @(Get-OptionalPropertyValue -Object $metadataObject -Name 'collection' -Default @()) -join ' '
    $creator = [string](Get-OptionalPropertyValue -Object $metadataObject -Name 'creator' -Default '')
    $fileName = [string](Get-OptionalPropertyValue -Object $mediaFile -Name 'name' -Default '')
    $evidence = (($title + ' ' + $description + ' ' + $subjects + ' ' + $collection + ' ' + $creator + ' ' + $fileName) -replace '\s+',' ').Trim()
    $strongAd = '(?i)(\b(tv|television|radio)\s*(commercial|advert)|\bcommercial\s*(spot|break|reel)|\badvert(ising|isement)\s*(film|spot|clip)|\b(advert|commercial)\s*reel\b|\bpublic service announcement\b|\bPSA\b|\bpromo(tional)?\s*(spot|trailer|clip)\b|\badvertising\s*agency\b)'
    $weakAd = '(?i)(\bcommercial\b|\badvertis(ing|ement)\b|\bTV spot\b|\bad break\b|\bpromo\b|\bsponsored\b)'
    $classification='Programme'; $classificationReason='No strong commercial indicators found.'
    if ($evidence -match $strongAd) { $classification='Commercial'; $classificationReason='Strong commercial/advertising indicator in metadata or filename.' }
    elseif ($evidence -match $weakAd) { $classification='Review'; $classificationReason='Possible commercial indicator; retained for manual review.' }
    return [pscustomobject]@{
        identifier=$identifier; title=$title; year=$year; url=$url; group='Archive.org'; language=$language
        classification=$classification; classificationReason=$classificationReason
        description=$description; subjects=$subjects; collection=$collection; creator=$creator; sourceFileName=$fileName
    }
}

function Get-M3UManifestPath {
    param([Parameter(Mandatory=$true)][string]$M3UPath)
    $full = [IO.Path]::GetFullPath($M3UPath)
    $archivePrefix = [IO.Path]::GetFullPath($ArchiveRoot).TrimEnd('\') + '\'
    $masterPrefix = [IO.Path]::GetFullPath($MasterLibraryRoot).TrimEnd('\') + '\'
    $leaf = [IO.Path]::GetFileName($M3UPath) + '.manifest.json'
    if ($full.StartsWith($archivePrefix,[StringComparison]::OrdinalIgnoreCase)) {
        $dir = Join-Path $ArchiveDataRoot 'manifests'
    } elseif ($full.StartsWith($masterPrefix,[StringComparison]::OrdinalIgnoreCase)) {
        $dir = Join-Path $MasterDataRoot 'manifests'
    } else {
        # Operational playlists outside the two library roots retain their existing sidecar convention.
        return [IO.Path]::ChangeExtension($M3UPath,'.manifest.json')
    }
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    return (Join-Path $dir $leaf)
}

function Get-M3UManifestExistingPath {
    param([Parameter(Mandatory=$true)][string]$M3UPath)
    $newPath = Get-M3UManifestPath -M3UPath $M3UPath
    if (Test-Path -LiteralPath $newPath -PathType Leaf) { return $newPath }
    $full = [IO.Path]::GetFullPath($M3UPath)
    $archivePrefix = [IO.Path]::GetFullPath($ArchiveRoot).TrimEnd('\') + '\'
    $masterPrefix = [IO.Path]::GetFullPath($MasterLibraryRoot).TrimEnd('\') + '\'
    if ($full.StartsWith($archivePrefix,[StringComparison]::OrdinalIgnoreCase) -or $full.StartsWith($masterPrefix,[StringComparison]::OrdinalIgnoreCase)) {
        $legacyPath = [IO.Path]::ChangeExtension($M3UPath,'.manifest.json')
        if (Test-Path -LiteralPath $legacyPath -PathType Leaf) { return $legacyPath }
    }
    return $newPath
}

function Write-M3UFile {
    param([string]$Path,[object[]]$Records,[string]$Description)
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('#EXTM3U')
    foreach ($record in $Records) {
        $id = ([string]$record.identifier).Replace('"','')
        $title = ([string]$record.title).Replace('"','')
        $group = ([string]$record.group).Replace('"','')
        $language = ([string](Get-OptionalPropertyValue -Object $record -Name 'language' -Default '')).Replace('"','')
        $languageTag = if (-not [string]::IsNullOrWhiteSpace($language)) { ' tvg-language="' + $language + '"' } else { '' }
        $year = [string](Get-OptionalPropertyValue -Object $record -Name 'year' -Default '')
        $yearValue = if ($year -match '((?:19|20)\d{2})') { $Matches[1] } else { '' }
        $yearTag = if ($yearValue) { ' tvg-year="' + $yearValue + '"' } else { '' }
        $lines.Add(('#EXTINF:-1 tvg-id="{0}" tvg-name="{1}" group-title="{2}"{3}{4},{1}' -f $id,$title,$group,$languageTag,$yearTag))
        $lines.Add([string]$record.url)
    }
    Set-Content -LiteralPath $Path -Value $lines.ToArray() -Encoding UTF8
    [pscustomobject]@{
        description=$Description; created=(Get-Date).ToString('o')
        entries=$Records.Count; playlist=$Path
        caveat='Archive.org search results can change while a scrape is running; entries is the number actually retrieved and accepted.'
    } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath ((Get-M3UManifestPath -M3UPath $Path)) -Encoding UTF8
}

function Assert-M3UEntryCount {
    param([string]$Path,[int]$ExpectedCount)
    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Master/source M3U output is missing: $Path"
    }
    $actual = 0
    foreach ($line in [System.IO.File]::ReadLines($Path)) {
        if ($line -match '^https?://') { $actual++ }
    }
    if ($actual -ne $ExpectedCount) {
        throw "M3U validation failed for '$Path': expected $ExpectedCount URL entries, found $actual. Checkpoint and JSONL records are preserved for recovery."
    }
    return $actual
}

function Get-AdvancedSearchCount {
    param([string]$Query)
    # Independent count source: Advanced Search returns response.numFound. Used for query interpretation and optional verification, never as an import cap.
    # rows=0 requests no item documents and avoids relying on Scrape total_only,
    # whose cached responses can repeat counts from a different q value.
    $countUri = $AdvancedEndpoint + '?q=' + (Encode-Value $Query) + '&rows=0&output=json'
    $countResponse = Invoke-GetWithRetry -Uri $countUri
    $responseProperty = $countResponse.PSObject.Properties['response']
    if ($null -eq $responseProperty -or $null -eq $responseProperty.Value) {
        throw "Advanced Search count request for '$Query' did not return a response object."
    }
    $totalProperty = $responseProperty.Value.PSObject.Properties['numFound']
    if ($null -eq $totalProperty -or $null -eq $totalProperty.Value) {
        throw "Advanced Search count request for '$Query' did not return response.numFound."
    }
    return [long]$totalProperty.Value
}

function Resolve-AutoScrapeQuery {
    param([string[]]$Candidates,[long]$ExpectedCount=0)
    $candidateResults = New-Object System.Collections.Generic.List[object]
    Write-ArchiveHost ''
    Write-ArchiveHost 'QUERY INTERPRETATION CHECK - count-only checks; no metadata or playlists are being downloaded.'
    $candidateNumber = 0
    foreach ($candidate in @($Candidates | Select-Object -Unique)) {
        $candidateNumber++
        $candidateCount = $null
        try {
            $candidateCount = Get-AdvancedSearchCount -Query $candidate
            Write-ArchiveHost ("  {0}. {1}  =>  {2} results" -f $candidateNumber,$candidate,$candidateCount)
        } catch {
            Write-ArchiveHost ("  {0}. {1}  =>  count unavailable ({2})" -f $candidateNumber,$candidate,$_.Exception.Message) -ForegroundColor Yellow
        }
        $candidateResults.Add([pscustomobject]@{ number=$candidateNumber; query=[string]$candidate; count=$candidateCount })
    }

    if ($ExpectedCount -gt 0) {
        $matches = @($candidateResults | Where-Object { $_.count -eq $ExpectedCount })
        if ($matches.Count -eq 1) {
            Write-ArchiveHost ''
            Write-ArchiveHost "Selected the only query matching the optional verification count: $($matches[0].query)" -ForegroundColor Green
            return [string]$matches[0].query
        }
        if ($matches.Count -gt 1) {
            Write-ArchiveHost "More than one interpretation matches $ExpectedCount; choose the intended one below." -ForegroundColor Yellow
        } else {
            Write-ArchiveHost "No candidate exactly matches the optional count $ExpectedCount. Choose the interpretation that matches the Archive.org results page, or cancel and rerun with expected count 0 if you do not want count verification." -ForegroundColor Yellow
        }
    } else {
        Write-ArchiveHost 'No expected count is being enforced. Choose the interpretation that matches the Archive.org results page.'
    }

    while ($true) {
        $selection = Read-Host 'Select query interpretation number [0=Back]'; if ($selection.Trim() -ceq '0') { return '' }

        $number = 0
        if ([int]::TryParse($selection,[ref]$number)) {
            $selected = @($candidateResults | Where-Object { $_.number -eq $number })
            if ($selected.Count -eq 1) {
                Write-ArchiveHost ''
                Write-ArchiveHost "SELECTED QUERY: $($selected[0].query)" -ForegroundColor Green
                return [string]$selected[0].query
            }
        }
        Write-ArchiveHost ("Enter a number from 1 to {0}, or 0 to go back." -f $candidateResults.Count) -ForegroundColor Yellow
    }
}

function Write-ImportOutputVerificationReport {
    param(
        [string]$Query,
        [string]$Checkpoint,
        [string]$BaseName,
        [object[]]$Targets,
        [int]$IdentifiersExamined,
        [int]$PlayableRecords
    )
    $checks = New-Object System.Collections.Generic.List[object]
    foreach ($target in @($Targets)) {
        $actual = 0
        if (-not [string]::IsNullOrWhiteSpace([string]$target.path) -and
            (Test-Path -LiteralPath ([string]$target.path) -PathType Leaf)) {
            foreach ($line in [System.IO.File]::ReadLines([string]$target.path)) {
                if ($line -match '^https?://') { $actual++ }
            }
        }
        $expected = [int]$target.expected
        $checks.Add([pscustomobject]@{
            label=[string]$target.label
            path=[string]$target.path
            expected=$expected
            actual=[int]$actual
            status=if ($actual -eq $expected) {'verified'} else {'DISCREPANCY'}
        })
    }
    $reportPath = Get-CheckpointArtifactPath -BaseName $BaseName -Suffix '.verification.json'
    $failures = @($checks | Where-Object { $_.status -ne 'verified' })
    $report = [pscustomobject]@{
        created=(Get-Date).ToString('o')
        query=$Query
        checkpoint=$Checkpoint
        identifiersExamined=$IdentifiersExamined
        playableRecords=$PlayableRecords
        status=if ($failures.Count -eq 0) {'verified'} else {'DISCREPANCY'}
        checks=@($checks.ToArray())
    }
    $report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $reportPath -Encoding UTF8
    if ($failures.Count -gt 0) {
        Write-Log "Output verification discrepancy. Report: $reportPath" 'ERROR'
        foreach ($failure in $failures) {
            Write-Log ("{0}: expected {1} URL entries, found {2}: {3}" -f $failure.label,$failure.expected,$failure.actual,$failure.path) 'ERROR'
        }
        throw "Output verification failed. Checkpoint and JSONL records are preserved. Review $reportPath before retrying."
    }
    Write-Log "All published M3U output counts verified. Report: $reportPath" 'INFO'
    return $reportPath
}

function Import-ScrapeApi {
    param([string]$Query,[string]$OutputDirectory,[string]$BaseName,[long]$ExpectedCount=0,[switch]$SplitCommercials,[switch]$RecoveryOnly)

    $pauseDiscovery = (-not $RecoveryOnly)
    $markerCreated = $false
    if ($pauseDiscovery) {
        try {
            $markerDirectory = Split-Path -Parent $script:ProxyDiscoveryPausePath
            if (-not (Test-Path -LiteralPath $markerDirectory -PathType Container)) {
                New-Item -ItemType Directory -Path $markerDirectory -Force | Out-Null
            }
            [System.IO.File]::WriteAllText($script:ProxyDiscoveryPausePath, ("PID={0}; Started={1}" -f $PID,(Get-Date).ToString('o')), (New-Object System.Text.UTF8Encoding($true)))
            $markerCreated = $true
            Write-Log 'Automatic proxy discovery paused for the active Archive.org import; existing verified proxies remain available.' 'INFO'
        } catch {
            Write-Log ("Could not create proxy-discovery pause marker; import will continue with existing behavior: {0}" -f $_.Exception.Message) 'WARN'
        }
    }
    try {
        return Invoke-ImportScrapeApiCore @PSBoundParameters
    } finally {
        if ($markerCreated) {
            try {
                Remove-Item -LiteralPath $script:ProxyDiscoveryPausePath -Force -ErrorAction Stop
                Write-Log 'Archive.org import ended; automatic proxy discovery may resume.' 'INFO'
            } catch {
                Write-Log ("Could not remove proxy-discovery pause marker: {0}" -f $_.Exception.Message) 'WARN'
            }
        }
    }
}

function Invoke-ImportScrapeApiCore {
    param([string]$Query,[string]$OutputDirectory,[string]$BaseName,[long]$ExpectedCount=0,[switch]$SplitCommercials,[switch]$RecoveryOnly)

    $checkpoint = Get-CheckpointArtifactPath -BaseName $BaseName -Suffix '.checkpoint.json'
    $seenFile = Get-CheckpointArtifactPath -BaseName $BaseName -Suffix '.seen.txt'
    $recordsFile = Get-CheckpointArtifactPath -BaseName $BaseName -Suffix '.records.jsonl'
    $partialM3U = Get-CheckpointArtifactPath -BaseName $BaseName -Suffix '.partial.m3u'
    $meta = $null
    $cursor = $null
    $page = 0
    $seen = @{}
    $recordSeen = @{}
    $records = New-Object System.Collections.Generic.List[object]
    $reportedTotal = $null
    $resumeTerminal = $false
    $script:NoVideoSkipped = 0
    $script:MetadataFailures = 0
    $script:NonEnglishSkipped = 0

    # A completed checkpoint is reused if the process stopped after writing the
    # full M3U but before registering it in manager-state.json.
    if (Test-Path -LiteralPath $checkpoint) {
        try { $meta = Get-Content -LiteralPath $checkpoint -Raw -Encoding UTF8 | ConvertFrom-Json }
        catch { throw "Checkpoint '$checkpoint' is unreadable. It has been preserved; no new import was started. $($_.Exception.Message)" }
                # LEGACY_ARRAY_CHECKPOINT_MIGRATION_V1
        # Convert the older inline-array checkpoint into the current journals.
        $legacyProperties = @($meta.PSObject.Properties | ForEach-Object { $_.Name })
        $isLegacyArrayCheckpoint = (
            $legacyProperties -contains 'identifiers' -and
            $legacyProperties -contains 'records' -and
            $legacyProperties -contains 'cursor' -and
            $legacyProperties -notcontains 'requestCursor'
        )

        if ($isLegacyArrayCheckpoint) {
            if ([string]$meta.query -ne $Query) {
                throw "Legacy checkpoint query does not match the requested import. Original checkpoint preserved."
            }

            $legacyIdentifiers = @($meta.identifiers)
            $legacyRecords = @($meta.records)
            $legacyCursor = [string]$meta.cursor
            $legacyPage = [int](Get-OptionalPropertyValue -Object $meta -Name 'page' -Default 0)

            if ([string]::IsNullOrWhiteSpace($legacyCursor) -or $legacyPage -lt 1) {
                throw "Legacy checkpoint is missing a valid cursor or page. Original checkpoint preserved."
            }
            try {
                $cursorJson = [System.Text.Encoding]::UTF8.GetString(
                    [Convert]::FromBase64String($legacyCursor)
                )
                $null = $cursorJson | ConvertFrom-Json -ErrorAction Stop
            } catch {
                throw "Legacy checkpoint cursor is not valid Base64 JSON. Original checkpoint preserved."
            }

            $legacySeen = @{}
            $seenLines = New-Object System.Collections.Generic.List[string]
            foreach ($entry in $legacyIdentifiers) {
                $legacyId = ''
                if ($entry -is [string]) {
                    $legacyId = [string]$entry
                } else {
                    $legacyId = [string](Get-OptionalPropertyValue -Object $entry -Name 'identifier' -Default '')
                }
                if ([string]::IsNullOrWhiteSpace($legacyId)) {
                    throw "Legacy identifier array contains an empty or invalid entry. Original checkpoint preserved."
                }
                if (-not $legacySeen.ContainsKey($legacyId)) {
                    $legacySeen[$legacyId] = $true
                    $seenLines.Add($legacyId)
                }
            }

            $legacyRecordSeen = @{}
            $recordLines = New-Object System.Collections.Generic.List[string]
            foreach ($record in $legacyRecords) {
                $recordId = [string](Get-OptionalPropertyValue -Object $record -Name 'identifier' -Default '')
                $recordUrl = [string](Get-OptionalPropertyValue -Object $record -Name 'url' -Default '')
                if ([string]::IsNullOrWhiteSpace($recordId) -or
                    [string]::IsNullOrWhiteSpace($recordUrl)) {
                    throw "Legacy record array contains a record without identifier or URL. Original checkpoint preserved."
                }
                if (-not $legacySeen.ContainsKey($recordId)) {
                    throw "Legacy record '$recordId' is absent from the saved identifier list. Original checkpoint preserved."
                }
                if (-not $legacyRecordSeen.ContainsKey($recordId)) {
                    $legacyRecordSeen[$recordId] = $true
                    if ($SplitCommercials) {
                        if ($record.PSObject.Properties['classification']) {
                            $record.classification = 'Commercial'
                        } else {
                            $record | Add-Member -NotePropertyName classification -NotePropertyValue 'Commercial'
                        }
                    }
                    $recordLines.Add(($record | ConvertTo-Json -Compress -Depth 10))
                }
            }

            if ($seenLines.Count -eq 0 -or $recordLines.Count -eq 0) {
                throw "Legacy checkpoint has no usable saved identifiers or records. Original checkpoint preserved."
            }

            if ((Test-Path -LiteralPath $seenFile) -or (Test-Path -LiteralPath $recordsFile)) {
                throw "Current-format journals already exist beside this legacy checkpoint. Automatic conversion stopped to avoid overwriting them."
            }

            $checkpointBackupRoot = 'D:\Archive-TV\Archive_TV_System\backups\checkpoint_backups'
            $checkpointBackupDir = Join-Path $checkpointBackupRoot ("legacy-conversion-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))
            New-Item -ItemType Directory -Path $checkpointBackupDir -Force | Out-Null
            $checkpointBackup = Join-Path $checkpointBackupDir ([IO.Path]::GetFileName($checkpoint))
            Copy-Item -LiteralPath $checkpoint -Destination $checkpointBackup -ErrorAction Stop

            $sourceCheckpointHash = (Get-FileHash -LiteralPath $checkpoint -Algorithm SHA256).Hash
            $backupCheckpointHash = (Get-FileHash -LiteralPath $checkpointBackup -Algorithm SHA256).Hash
            if ($sourceCheckpointHash -ne $backupCheckpointHash) {
                throw "Legacy checkpoint backup hash verification failed. No journal conversion was performed."
            }

            $seenTemp = "$seenFile.legacy.tmp"
            $recordsTemp = "$recordsFile.legacy.tmp"
            if ((Test-Path -LiteralPath $seenTemp) -or (Test-Path -LiteralPath $recordsTemp)) {
                throw "Legacy conversion temporary file already exists. No conversion was performed."
            }

            try {
                [System.IO.File]::WriteAllLines(
                    $seenTemp, $seenLines.ToArray(), (New-Object System.Text.UTF8Encoding($false))
                )
                [System.IO.File]::WriteAllLines(
                    $recordsTemp, $recordLines.ToArray(), (New-Object System.Text.UTF8Encoding($false))
                )

                Move-Item -LiteralPath $seenTemp -Destination $seenFile -ErrorAction Stop
                Move-Item -LiteralPath $recordsTemp -Destination $recordsFile -ErrorAction Stop
            } catch {
                throw "Legacy journal conversion failed. Original checkpoint backup is at '$checkpointBackup'. Review the journal files before retrying. $($_.Exception.Message)"
            }

            $meta | Add-Member -NotePropertyName baseName -NotePropertyValue $BaseName -Force
            $meta | Add-Member -NotePropertyName outputDirectory -NotePropertyValue $OutputDirectory -Force
            $meta | Add-Member -NotePropertyName requestCursor -NotePropertyValue $legacyCursor -Force
            $meta | Add-Member -NotePropertyName page -NotePropertyValue $legacyPage -Force
            $meta | Add-Member -NotePropertyName examinedCount -NotePropertyValue $seenLines.Count -Force
            $meta | Add-Member -NotePropertyName playableCount -NotePropertyValue $recordLines.Count -Force
            $meta | Add-Member -NotePropertyName reportedTotal -NotePropertyValue $null -Force
            $meta | Add-Member -NotePropertyName status -NotePropertyValue 'running' -Force
            $meta | Add-Member -NotePropertyName updated -NotePropertyValue (Get-Date).ToString('o') -Force
            Write-CheckpointJson -Path $checkpoint -Value $meta

            Write-Log "Legacy checkpoint converted and verified: $($seenLines.Count) identifiers; $($recordLines.Count) saved records; page $legacyPage. Backup: $checkpointBackup" 'INFO'
        }
        if ([string]$meta.query -ne $Query -or [string]$meta.baseName -ne $BaseName) {
            throw "Checkpoint name collision: '$checkpoint' belongs to a different query. Existing checkpoint was preserved."
        }
        if ([string]$meta.status -eq 'complete' -and (Test-Path -LiteralPath ([string]$meta.outputPath))) {
            $savedProgrammePath = [string](Get-OptionalPropertyValue -Object $meta -Name 'programmeOutputPath' -Default '')
            $savedCommercialPath = [string](Get-OptionalPropertyValue -Object $meta -Name 'commercialOutputPath' -Default '')
            $savedProgrammeCount = [int](Get-OptionalPropertyValue -Object $meta -Name 'programmeCount' -Default 0)
            $savedCommercialCount = [int](Get-OptionalPropertyValue -Object $meta -Name 'commercialCount' -Default 0)
            $savedTargets = @()
            if ($savedProgrammePath -or $savedCommercialPath -or $savedProgrammeCount -gt 0 -or $savedCommercialCount -gt 0) {
                if ($savedProgrammePath -or $savedProgrammeCount -gt 0) { $savedTargets += [pscustomobject]@{label='Programme';path=$savedProgrammePath;expected=$savedProgrammeCount} }
                if ($savedCommercialPath -or $savedCommercialCount -gt 0) { $savedTargets += [pscustomobject]@{label='Commercial';path=$savedCommercialPath;expected=$savedCommercialCount} }
            } else {
                $savedTargets += [pscustomobject]@{label='Source';path=[string]$meta.outputPath;expected=[int]$meta.playableCount}
            }
            $savedVerificationPath = Write-ImportOutputVerificationReport -Query $Query -Checkpoint $checkpoint -BaseName $BaseName -Targets $savedTargets -IdentifiersExamined ([int]$meta.examinedCount) -PlayableRecords ([int]$meta.playableCount)
            Write-Log "Found a completed autosave for this query; verified and reusing $($meta.outputPath)."
            return [pscustomobject]@{path=[string]$meta.outputPath;count=[int]$meta.playableCount;programmePath=$savedProgrammePath;programmeCount=$savedProgrammeCount;commercialPath=$savedCommercialPath;commercialCount=$savedCommercialCount;reviewPath=[string](Get-OptionalPropertyValue -Object $meta -Name 'reviewPath' -Default '');reviewCount=[int](Get-OptionalPropertyValue -Object $meta -Name 'reviewCount' -Default 0);verificationReportPath=$savedVerificationPath}
        }
        if ([string]$meta.status -eq 'terminal') { $resumeTerminal = $true }
        if ($RecoveryOnly -and -not $resumeTerminal) { throw "Recovery-only mode requires a terminal checkpoint. Current status: $($meta.status). Checkpoint preserved." }
        Write-Log "Resuming saved import checkpoint for '$Query'. Previously examined: $($meta.examinedCount); playable records saved: $($meta.playableCount)."
        if (Test-Path -LiteralPath $seenFile) {
            foreach ($idLine in (Get-Content -LiteralPath $seenFile -Encoding UTF8)) {
                $id = [string]$idLine
                if (-not [string]::IsNullOrWhiteSpace($id)) { $seen[$id] = $true }
            }
        }
        if (Test-Path -LiteralPath $recordsFile) {
            $loadedRecordIds = @{}
            foreach ($recordLine in (Get-Content -LiteralPath $recordsFile -Encoding UTF8)) {
                if ([string]::IsNullOrWhiteSpace($recordLine)) { continue }
                try {
                    $recordObject = $recordLine | ConvertFrom-Json
                    $recordId = [string](Get-OptionalPropertyValue -Object $recordObject -Name 'identifier' -Default '')
                    if (-not [string]::IsNullOrWhiteSpace($recordId) -and -not $loadedRecordIds.ContainsKey($recordId)) {
                        $loadedRecordIds[$recordId] = $true
                        $recordSeen[$recordId] = $true
                        $records.Add($recordObject)
                    }
                } catch { Write-LogFileOnly "Ignoring an unreadable checkpoint record line: $($_.Exception.Message)" 'WARN' }
            }
        }
        $cursorValue = Get-OptionalPropertyValue -Object $meta -Name 'requestCursor' -Default ''
        if (-not [string]::IsNullOrWhiteSpace([string]$cursorValue)) { $cursor = [string]$cursorValue }
        $page = [int](Get-OptionalPropertyValue -Object $meta -Name 'page' -Default 0)
        $reportedValue = Get-OptionalPropertyValue -Object $meta -Name 'reportedTotal' -Default $null
        if ($null -ne $reportedValue) { $reportedTotal = [long]$reportedValue }
        if ($RecoveryOnly) {
            $expectedSeen = [int](Get-OptionalPropertyValue -Object $meta -Name 'examinedCount' -Default 0)
            $expectedRecords = [int](Get-OptionalPropertyValue -Object $meta -Name 'playableCount' -Default 0)
            $journalReportPath = Get-CheckpointArtifactPath -BaseName $BaseName -Suffix '.recovery-journal-verification.json'
            $journalChecks = @(
                [pscustomobject]@{item='unique identifiers';expected=$expectedSeen;actual=[int]$seen.Count},
                [pscustomobject]@{item='saved playable JSONL records';expected=$expectedRecords;actual=[int]$records.Count}
            )
            $journalFailures = @($journalChecks | Where-Object { $_.expected -ne $_.actual })
            [pscustomobject]@{
                created=(Get-Date).ToString('o');query=$Query;checkpoint=$checkpoint
                status=if ($journalFailures.Count -eq 0) {'verified'} else {'DISCREPANCY'}
                checks=$journalChecks
            } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $journalReportPath -Encoding UTF8
            if ($journalFailures.Count -gt 0) {
                foreach ($failure in $journalFailures) {
                    Write-Log ("Terminal checkpoint journal discrepancy: {0}; expected={1}; actual={2}" -f $failure.item,$failure.expected,$failure.actual) 'ERROR'
                }
                throw "Terminal checkpoint recovery stopped because the saved journal counts do not match checkpoint metadata. Nothing was re-scraped or published. Review $journalReportPath."
            }
            Write-Log "Terminal checkpoint journal verified: $($seen.Count) identifiers and $($records.Count) saved playable records. Report: $journalReportPath"
        }
    } else {
        if ($RecoveryOnly) { throw "Recovery-only mode cannot create a new checkpoint. Existing terminal checkpoint was not found: $checkpoint" }
        $meta = [pscustomobject]@{
            version=1; query=$Query; baseName=$BaseName; outputDirectory=$OutputDirectory; expectedCount=$ExpectedCount
            requestCursor=''; page=0; reportedTotal=$null; examinedCount=0; playableCount=0
            status='running'; outputPath=''; created=(Get-Date).ToString('o'); updated=(Get-Date).ToString('o')
        }
        if (Test-Path -LiteralPath $seenFile) { Remove-Item -LiteralPath $seenFile -Force }
        if (Test-Path -LiteralPath $recordsFile) { Remove-Item -LiteralPath $recordsFile -Force }
        Write-CheckpointJson -Path $checkpoint -Value $meta
        Write-Log "Created autosave checkpoint on D: $checkpoint"
    }

    # Terminal checkpoint recovery uses only the saved JSONL journal. It must
    # not make another network request or restart cursor pagination.
    $preflightTotal = $null
    if ($resumeTerminal -and $RecoveryOnly) {
        $savedPreflight = Get-OptionalPropertyValue -Object $meta -Name 'preflightTotal' -Default $null
        if ($null -ne $savedPreflight -and [string]$savedPreflight -ne '') { $preflightTotal = [long]$savedPreflight }
        Write-Log "Terminal checkpoint recovery: reusing $($records.Count) saved JSONL records and $($seen.Count) saved identifiers. No scrape or Advanced Search request will be made."
    } else {
        # Independent count is informational. Scrape API cursor exhaustion is the
        # pagination authority; Advanced Search can differ slightly as its index updates.
        try {
            $preflightTotal = Get-AdvancedSearchCount -Query $Query
            Write-Log "Independent Advanced Search count-only check: $preflightTotal matching items for '$Query'. Verification only; it is never an import cap."
        } catch {
            Write-Log "Advanced Search count-only check unavailable: $($_.Exception.Message). Continuing with unlimited Scraping API cursor pagination." 'WARN'
            if ($ExpectedCount -gt 0) { throw 'An expected count was entered, but Advanced Search could not verify it. Set expected count to 0 to proceed without count verification.' }
        }
        if ($ExpectedCount -gt 0 -and $null -ne $preflightTotal -and $preflightTotal -ne $ExpectedCount) {
            throw "Expected $ExpectedCount identifiers but Advanced Search reports $preflightTotal. Import stopped before further processing; checkpoint preserved."
        }
    }

    $pageSize = [int]$script:ImportSettings.PageSize
    $lastIdentifierProgress = Get-Date
    $watchdogWarned = $false
    $metadataConcurrency = [int](Get-OptionalPropertyValue -Object $script:ImportSettings -Name 'MetadataConcurrency' -Default 5)
    if ($metadataConcurrency -lt 1 -or $metadataConcurrency -gt 8) { $metadataConcurrency = 5 }
    $runStartSeenCount = [int]$seen.Count
    $importClock = [System.Diagnostics.Stopwatch]::StartNew()
    Write-Log "Scrape page size: $pageSize identifiers. Metadata workers: $metadataConcurrency (bounded maximum 8); timeout: $($script:ImportSettings.MetadataTimeoutSeconds)s; retries: $($script:ImportSettings.MaxRetries); rate-limit cooldown: $($script:ImportSettings.RateLimitCooldownSeconds)s. Cursor pagination remains unlimited."
    $dashboardTarget = if ($null -ne $preflightTotal -and [long]$preflightTotal -gt 0) { [long]$preflightTotal } elseif ($null -ne $reportedTotal -and [long]$reportedTotal -gt 0) { [long]$reportedTotal } else { 0 }
    $script:ArchiveDashboardExamined = [int]$seen.Count
    $script:ArchiveDashboardPlayable = [int]$records.Count
    $script:ArchiveDashboardSkipped = [int]$script:NoVideoSkipped
    $script:ArchiveDashboardFailures = [int]$script:MetadataFailures
    $script:ArchiveDashboardTarget = $dashboardTarget
    $script:ArchiveDashboardRate = 0.0
    $script:ArchiveDashboardElapsed = '00:00:00'
    $script:ArchiveDashboardEta = 'ETA pending first successful page'
    $script:ArchiveDashboardStatus = 'Starting asynchronous Archive.org Scraping API request'
    Update-ArchiveImportDashboard
    $terminal = $resumeTerminal
    while (-not $terminal) {
        $requestCursor = $cursor
        $requestPage = $page + 1
        $request = 'q={0}&fields=identifier,title,mediatype,year&count={1}' -f (Encode-Value $Query),$pageSize
        if (-not [string]::IsNullOrWhiteSpace([string]$requestCursor)) { $request += '&cursor=' + (Encode-Value ([string]$requestCursor)) }
        $response = Invoke-ScrapePostWithRetry -Uri ($ScrapeEndpoint + '?' + $request) -ImportClock $importClock
        if ($null -eq $response) { throw "Archive.org Scraping API returned an empty response on page $requestPage. Autosave checkpoint preserved." }

        $responseProperties = @($response.PSObject.Properties | ForEach-Object { $_.Name })
        if ($responseProperties -notcontains 'items') {
            $detail = ($responseProperties -join ', ')
            if ([string]::IsNullOrWhiteSpace($detail)) { $detail = 'no readable response properties' }
            throw "Unexpected Archive.org Scraping API response on page $requestPage. Expected 'items'; found: $detail. Autosave checkpoint preserved."
        }
        $itemsProperty = $response.PSObject.Properties['items']
        $items = @()
        if ($null -ne $itemsProperty -and $null -ne $itemsProperty.Value) { $items = @($itemsProperty.Value) }

        $totalProperty = $response.PSObject.Properties['total']
        if ($null -eq $reportedTotal -and $null -ne $totalProperty -and $null -ne $totalProperty.Value) {
            $reportedTotal = [long]$totalProperty.Value
        }
        $cursorProperty = $response.PSObject.Properties['cursor']
        $next = ''
        if ($null -ne $cursorProperty -and $null -ne $cursorProperty.Value) { $next = [string]$cursorProperty.Value }

        Write-Log "Scrape page $requestPage returned $($items.Count) items."
        if ($items.Count -eq 0) {
            if ($seen.Count -eq 0) { throw "Archive.org Scraping API returned zero results for '$Query'. Check the query. Checkpoint preserved." }
            if (-not [string]::IsNullOrWhiteSpace($next)) {
                throw "Archive.org returned an empty page with a continuation cursor on page $requestPage. Refusing to skip a page; checkpoint preserved."
            }
            if ($null -ne $reportedTotal -and [long]$reportedTotal -gt $seen.Count) {
                throw "Archive.org returned an empty terminal page after $($seen.Count) identifiers, but its reported total is $reportedTotal. Checkpoint preserved; no complete M3U published."
            }
            $terminal = $true
            $page = $requestPage
            $meta.status = 'terminal'
            $meta.requestCursor = ''
            $meta.page = $page
            $meta.reportedTotal = $reportedTotal
            $meta.examinedCount = $seen.Count
            $meta.playableCount = $records.Count
            $meta.updated = (Get-Date).ToString('o')
            Write-CheckpointJson -Path $checkpoint -Value $meta
            break
        }

        $pageItems = New-Object System.Collections.Generic.List[object]
        foreach ($candidate in $items) {
            $candidateId = [string](Get-OptionalPropertyValue -Object $candidate -Name 'identifier' -Default '')
            if (-not [string]::IsNullOrWhiteSpace($candidateId) -and -not $seen.ContainsKey($candidateId)) { $pageItems.Add($candidate) }
        }

        for ($batchStart=0; $batchStart -lt $pageItems.Count; $batchStart += $metadataConcurrency) {
            $batchEnd = [Math]::Min($pageItems.Count-1,$batchStart+$metadataConcurrency-1)
            $batchItems = @($pageItems.GetRange($batchStart,($batchEnd-$batchStart+1)).ToArray())
            $batchStartedAt = Get-Date
            Write-Log ("Metadata batch starting: {0} identifiers; concurrency {1}; examined {2}; playable {3}." -f $batchItems.Count,$metadataConcurrency,$seen.Count,$records.Count) 'INFO'
            $batchResults = Get-ArchiveMetadataBatch -Items $batchItems -Concurrency $metadataConcurrency
            Write-Log ("Metadata batch completed: {0} identifiers in {1:N1}s; successful metadata {2}; failed metadata {3}." -f $batchItems.Count,((Get-Date)-$batchStartedAt).TotalSeconds,@($batchResults | Where-Object { $null -ne $_ -and $_.Success }).Count,@($batchResults | Where-Object { $null -eq $_ -or -not $_.Success }).Count) 'INFO' 
            if (@($batchResults | Where-Object { $null -ne $_ -and [bool]$_.RateLimited }).Count -gt 0 -and $metadataConcurrency -gt 1) {
                $metadataConcurrency = [Math]::Max(1,$metadataConcurrency-1)
                Write-Log "Archive.org rate limiting detected. Reducing metadata concurrency to $metadataConcurrency for the remainder of this import; cursor and checkpoint state are unchanged." 'WARN'
            }

            for ($batchIndex=0; $batchIndex -lt $batchItems.Count; $batchIndex++) {
                $item = $batchItems[$batchIndex]
                $id = [string](Get-OptionalPropertyValue -Object $item -Name 'identifier' -Default '')
                if ([string]::IsNullOrWhiteSpace($id) -or $seen.ContainsKey($id)) { continue }
                $record = $null
                try {
                    $metadataResult = $batchResults[$batchIndex]
                    if ($null -eq $metadataResult -or -not [bool]$metadataResult.Success) {
                        $failureText = if ($null -ne $metadataResult) { [string]$metadataResult.Error } else { 'Metadata worker returned an empty result.' }
                        throw $failureText
                    }
                    $record = Get-ArchiveRecord -Item $item -Metadata $metadataResult.Metadata
                } catch {
                    Write-LogFileOnly "Metadata failure for '$id': $($_.Exception.Message)" 'WARN'
                    $script:MetadataFailures++
                }
                if ($null -ne $record -and -not $recordSeen.ContainsKey($id)) {
                    Add-CheckpointLine -Path $recordsFile -Value ($record | ConvertTo-Json -Compress -Depth 10)
                    $records.Add($record)
                    $recordSeen[$id] = $true
                }
                Add-CheckpointLine -Path $seenFile -Value $id
                $seen[$id] = $true
                $lastIdentifierProgress = Get-Date
                $watchdogWarned = $false

                if (($seen.Count % 10) -eq 0) {
                    Write-Log ("Import checkpoint progress: examined {0}; playable {1}; metadata failures {2}; current page {3}." -f $seen.Count,$records.Count,$script:MetadataFailures,$page) 'INFO'
                    $elapsedSeconds = [Math]::Max(1,$importClock.Elapsed.TotalSeconds)
                    $runExamined = [Math]::Max(0,($seen.Count-$runStartSeenCount))
                    $rate = [Math]::Round(($runExamined / $elapsedSeconds),2)
                    $targetCount = if ($null -ne $reportedTotal -and [long]$reportedTotal -gt 0) { [long]$reportedTotal } elseif ($null -ne $preflightTotal -and [long]$preflightTotal -gt 0) { [long]$preflightTotal } else { 0 }
                    $etaText = 'ETA unavailable'
                    if ($targetCount -gt $seen.Count -and $rate -gt 0) {
                        $remainingSeconds = [int][Math]::Ceiling(($targetCount-$seen.Count)/$rate)
                        $etaText = 'ETA ' + ([TimeSpan]::FromSeconds($remainingSeconds).ToString('d\.hh\:mm\:ss'))
                    }
                    $dashboardTarget = if ($null -ne $reportedTotal -and [long]$reportedTotal -gt 0) { [long]$reportedTotal } elseif ($null -ne $preflightTotal -and [long]$preflightTotal -gt 0) { [long]$preflightTotal } else { 0 }
                    Update-ArchiveImportDashboard -Examined $seen.Count -Playable $records.Count -Skipped $script:NoVideoSkipped -Failures $script:MetadataFailures -Target $dashboardTarget -Rate $rate -Elapsed $importClock.Elapsed.ToString('hh\:mm\:ss') -Eta $etaText -Status ("Processing Archive.org page $requestPage; cursor pagination active.")
                }
                if (($seen.Count % 10) -eq 0) {
                    $meta.requestCursor = [string]$requestCursor
                    $meta.page = $requestPage - 1
                    $meta.reportedTotal = $reportedTotal
                    $meta.examinedCount = $seen.Count
                    $meta.playableCount = $records.Count
                    $meta.updated = (Get-Date).ToString('o')
                    Write-CheckpointJson -Path $checkpoint -Value $meta
                }
            }
        }

        $page = $requestPage
        if ([string]::IsNullOrWhiteSpace($next)) {
            # Archive.org may omit cursor on the final short page. A short page
            # with no cursor is the terminal signal; a full page with
            # no cursor is ambiguous and must not be certified as complete.
            if ($items.Count -ge $pageSize) {
                $meta.requestCursor = [string]$requestCursor
                $meta.page = $requestPage - 1
                $meta.examinedCount = $seen.Count
                $meta.playableCount = $records.Count
                $meta.updated = (Get-Date).ToString('o')
                Write-CheckpointJson -Path $checkpoint -Value $meta
                throw "Archive.org returned a full $pageSize-item page $requestPage without a continuation cursor. Completeness cannot be verified; checkpoint preserved."
            }
            if ($null -ne $reportedTotal -and [long]$reportedTotal -gt $seen.Count) {
                $meta.requestCursor = [string]$requestCursor
                $meta.page = $requestPage - 1
                $meta.examinedCount = $seen.Count
                $meta.playableCount = $records.Count
                $meta.updated = (Get-Date).ToString('o')
                Write-CheckpointJson -Path $checkpoint -Value $meta
                throw "Archive.org cursor ended after $($seen.Count) identifiers, but its reported total is $reportedTotal. Checkpoint preserved; no complete M3U published."
            }
            $terminal = $true
        } else {
            if (-not [string]::IsNullOrWhiteSpace([string]$requestCursor) -and $next -eq [string]$requestCursor) {
                throw "Archive.org returned the same cursor again on page $requestPage. Checkpoint preserved to prevent an infinite loop."
            }
            $cursor = $next
        }

        # Page boundary checkpoint: next request cursor is committed only after
        # every identifier in the current page has been processed.
        $meta.requestCursor = [string]$cursor
        $meta.page = $page
        $meta.status = if ($terminal) { 'terminal' } else { 'running' }
        $meta.reportedTotal = $reportedTotal
        $meta.examinedCount = $seen.Count
        $meta.playableCount = $records.Count
        $meta.updated = (Get-Date).ToString('o')
        Write-CheckpointJson -Path $checkpoint -Value $meta

        # Keep a clearly marked partial M3U snapshot in checkpoints, never in the
        # source-library folders. The JSONL journal remains the resume authority.
        if (($seen.Count % 5000) -lt $items.Count -and $records.Count -gt 0) {
            Write-M3UFile -Path $partialM3U -Records $records.ToArray() -Description ("INCOMPLETE CHECKPOINT - " + $Query)
            $partialManifest = [pscustomobject]@{status='in-progress';query=$Query;identifiersExamined=$seen.Count;playableEntries=$records.Count;updated=(Get-Date).ToString('o')}
            $partialManifest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath ((Get-M3UManifestPath -M3UPath $partialM3U)) -Encoding UTF8
        }
        $dashboardTarget = if ($null -ne $reportedTotal -and [long]$reportedTotal -gt 0) { [long]$reportedTotal } elseif ($null -ne $preflightTotal -and [long]$preflightTotal -gt 0) { [long]$preflightTotal } else { 0 }
        $pageElapsedSeconds = [Math]::Max(1,$importClock.Elapsed.TotalSeconds)
        $pageRunExamined = [Math]::Max(0,($seen.Count-$runStartSeenCount))
        $pageRate = if ($pageRunExamined -gt 0) { [Math]::Round(($pageRunExamined / $pageElapsedSeconds),2) } else { 0.0 }
        $pageEta = 'ETA unavailable'
        if ($dashboardTarget -gt $seen.Count -and $pageRate -gt 0) {
            $pageRemainingSeconds = [int][Math]::Ceiling(($dashboardTarget-$seen.Count)/$pageRate)
            $pageEta = 'ETA ' + ([TimeSpan]::FromSeconds($pageRemainingSeconds).ToString('d\.hh\:mm\:ss'))
        }
        Update-ArchiveImportDashboard -Examined $seen.Count -Playable $records.Count -Skipped $script:NoVideoSkipped -Failures $script:MetadataFailures -Target $dashboardTarget -Rate $pageRate -Elapsed $importClock.Elapsed.ToString('hh\:mm\:ss') -Eta $pageEta -Status ("Page $requestPage saved; preparing next cursor page.")
        Write-LogFileOnly "Progress: $($seen.Count) identifiers examined; $($records.Count) playable files collected; elapsed $($importClock.Elapsed.ToString('hh\:mm\:ss'))."
    }

    Update-ArchiveImportDashboard -Status 'Scrape complete; validating and publishing the source M3U.'
    $script:ArchiveImportDashboardActive = $false
    Write-Host ''

    if ($ExpectedCount -gt 0 -and $seen.Count -ne $ExpectedCount) {
        throw "Expected $ExpectedCount identifiers but the Scraping API returned $($seen.Count). Checkpoint preserved; no complete M3U published."
    }
    if ($seen.Count -eq 0) { throw "Scrape completed without retrieving identifiers for '$Query'. Checkpoint preserved." }
    if ($records.Count -eq 0) { throw "Scrape retrieved $($seen.Count) identifiers but none had eligible public video files. Checkpoint preserved." }

    if ($null -ne $preflightTotal -and [long]$preflightTotal -ne $seen.Count) {
        Write-Log "Terminal cursor received after $($seen.Count) identifiers; independent Advanced Search currently reports $preflightTotal. This cross-endpoint count difference is recorded for review; Scrape API supplied no continuation cursor on its final short page." 'WARN'
    }
    if ($script:NoVideoSkipped -gt 0) { Write-Log "Import skipped $($script:NoVideoSkipped) identifiers without eligible public video files; full per-item details are in $LogFile." 'WARN' }
    if ($script:MetadataFailures -gt 0) { Write-Log "Import encountered $($script:MetadataFailures) metadata failures; per-item details are in $LogFile." 'WARN' }
    if ($script:NonEnglishSkipped -gt 0) { Write-Log "Language filter excluded $($script:NonEnglishSkipped) explicitly non-English items." 'INFO' }

    $output = ''
    $programmeOutput = ''
    $commercialOutput = ''
    $reviewPath = ''
    $programmeRecords = @($records.ToArray() | Where-Object { (Get-OptionalPropertyValue -Object $_ -Name 'classification' -Default 'Programme') -eq 'Programme' })
    $commercialRecords = @($records.ToArray() | Where-Object { (Get-OptionalPropertyValue -Object $_ -Name 'classification' -Default 'Programme') -eq 'Commercial' })
    $reviewRecords = @($records.ToArray() | Where-Object { (Get-OptionalPropertyValue -Object $_ -Name 'classification' -Default 'Programme') -eq 'Review' })
    if ($SplitCommercials) {
        # The complete source inventory is an immutable archive output. Derived
        # classification extracts are kept under master_libraries, never beside
        # or in place of the original source M3Us.
        if ($OutputDirectory -ne $RefreshStaging) {
            $candidateRawSources = @(
                (Join-Path $OriginalSourceRoot ($BaseName + '.m3u')),
                (Join-Path $ProgrammeSources ($BaseName + '.m3u'))
            )
            $reusableRawSource = ''
            if ($RecoveryOnly) {
                foreach ($candidateRawSource in $candidateRawSources) {
                    if ((Get-M3UUrlCount -Path $candidateRawSource) -eq $records.Count) { $reusableRawSource=$candidateRawSource; break }
                }
            }
            if ($reusableRawSource) {
                $output = $reusableRawSource
            } else {
                $output = Get-UniqueOutputPath -Directory $OriginalSourceRoot -BaseName $BaseName -Extension '.m3u'
                Write-M3UFile -Path $output -Records $records.ToArray() -Description ($Query+' [complete original source inventory]')
            }
        }
        $programmeDirectory = if ($OutputDirectory -eq $RefreshStaging) { $RefreshStaging } else { $ProgrammeExtractRoot }
        $commercialDirectory = if ($OutputDirectory -eq $RefreshStaging) { $RefreshStaging } else { $CommercialExtractRoot }
        if ($programmeRecords.Count -gt 0) { $programmeOutput = Get-UniqueOutputPath -Directory $programmeDirectory -BaseName ('Programme_'+$BaseName) -Extension '.m3u'; Write-M3UFile -Path $programmeOutput -Records $programmeRecords -Description ($Query+' [Programme classification extract]') }
        if ($commercialRecords.Count -gt 0) { $commercialOutput = Get-UniqueOutputPath -Directory $commercialDirectory -BaseName ('Commercial_'+$BaseName) -Extension '.m3u'; Write-M3UFile -Path $commercialOutput -Records $commercialRecords -Description ($Query+' [Commercial classification extract]') }
        if ($reviewRecords.Count -gt 0) {
            $reviewPath = Join-Path $ReviewRoot ($BaseName+'.review.jsonl')
            $reviewTemp = $reviewPath + '.tmp'
            if (Test-Path -LiteralPath $reviewPath -PathType Leaf) {
                $reviewBackupDirectory = Join-Path $MasterBackupRoot 'review'
                if (-not (Test-Path -LiteralPath $reviewBackupDirectory)) { New-Item -ItemType Directory -Path $reviewBackupDirectory -Force | Out-Null }
                $reviewBackup = Join-Path $reviewBackupDirectory ((Split-Path -Leaf $reviewPath)+'.'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff')+'.bak')
                Copy-Item -LiteralPath $reviewPath -Destination $reviewBackup -ErrorAction Stop
            }
            if (Test-Path -LiteralPath $reviewTemp) { Remove-Item -LiteralPath $reviewTemp -Force }
            foreach ($reviewRecord in $reviewRecords) {
                Add-CheckpointLine -Path $reviewTemp -Value ($reviewRecord | ConvertTo-Json -Compress -Depth 10)
            }
            Move-Item -LiteralPath $reviewTemp -Destination $reviewPath -Force
        }
        if (-not $programmeOutput -and -not $commercialOutput) { throw 'No classified programme or commercial video records were eligible; review records and checkpoint were preserved.' }
        if ([string]::IsNullOrWhiteSpace($output)) { $output = if ($programmeOutput) { $programmeOutput } else { $commercialOutput } }
    } else {
        $output = Get-UniqueOutputPath -Directory $OutputDirectory -BaseName $BaseName -Extension '.m3u'
        Write-M3UFile -Path $output -Records $records.ToArray() -Description $Query
    }
    # Verify every published output and persist an explicit discrepancy report
    # before marking the checkpoint complete. The terminal checkpoint remains
    # recoverable if any output fails validation.
    $verificationTargets = @()
    if ($SplitCommercials) {
        if ($output -and $OutputDirectory -ne $RefreshStaging) { $verificationTargets += [pscustomobject]@{label='Complete original source archive';path=$output;expected=[int]$records.Count} }
        if ($programmeOutput -or $programmeRecords.Count -gt 0) { $verificationTargets += [pscustomobject]@{label='Programme extract';path=$programmeOutput;expected=[int]$programmeRecords.Count} }
        if ($commercialOutput -or $commercialRecords.Count -gt 0) { $verificationTargets += [pscustomobject]@{label='Commercial extract';path=$commercialOutput;expected=[int]$commercialRecords.Count} }
    } else {
        $verificationTargets += [pscustomobject]@{label='Source';path=$output;expected=[int]$records.Count}
    }
    $verificationReportPath = Write-ImportOutputVerificationReport -Query $Query -Checkpoint $checkpoint -BaseName $BaseName -Targets $verificationTargets -IdentifiersExamined $seen.Count -PlayableRecords $records.Count
    # Older terminal checkpoints may lack these note properties. Add them
    # explicitly before assignment (PSCustomObject cannot set absent members).
    $finalFields = [ordered]@{
        status='complete'; outputPath=$output; programmeOutputPath=$programmeOutput
        commercialOutputPath=$commercialOutput; reviewPath=$reviewPath
        programmeCount=$programmeRecords.Count; commercialCount=$commercialRecords.Count
        reviewCount=$reviewRecords.Count; examinedCount=$seen.Count
        playableCount=$records.Count; reportedTotal=$reportedTotal; verificationReportPath=$verificationReportPath
    }
    foreach ($field in $finalFields.Keys) {
        if ($null -eq $meta.PSObject.Properties[$field]) {
            $meta | Add-Member -NotePropertyName $field -NotePropertyValue $finalFields[$field]
        } else { $meta.$field = $finalFields[$field] }
    }
    if ($null -eq $meta.PSObject.Properties['preflightTotal']) {
        $meta | Add-Member -NotePropertyName preflightTotal -NotePropertyValue $preflightTotal
    } else {
        $meta.preflightTotal = $preflightTotal
    }
    # Older checkpoints may not contain a 'completed' property. Add it
    # explicitly before assignment so resumed imports complete on Windows
    # PowerShell 5.1 as well as newly created checkpoints.
    $completedStamp = (Get-Date).ToString('o')
    if ($null -eq $meta.PSObject.Properties['completed']) {
        $meta | Add-Member -NotePropertyName completed -NotePropertyValue $completedStamp
    } else {
        $meta.completed = $completedStamp
    }
    $updatedStamp = (Get-Date).ToString('o')
    if ($null -eq $meta.PSObject.Properties['updated']) {
        $meta | Add-Member -NotePropertyName updated -NotePropertyValue $updatedStamp
    } else {
        $meta.updated = $updatedStamp
    }
    Write-CheckpointJson -Path $checkpoint -Value $meta
    if (Test-Path -LiteralPath $partialM3U) { Remove-Item -LiteralPath $partialM3U -Force }
    if (Test-Path -LiteralPath ((Get-M3UManifestPath -M3UPath $partialM3U))) { Remove-Item -LiteralPath ((Get-M3UManifestPath -M3UPath $partialM3U)) -Force }
    if ($SplitCommercials -and $OutputDirectory -ne $RefreshStaging) { Write-Log "FULL SOURCE M3U AUTOSAVED: $output" }
    elseif ($SplitCommercials) { Write-Log 'Refresh classification extracts staged; original source M3Us were not modified.' }
    else { Write-Log "SOURCE M3U AUTOSAVED: $output" }
    Write-Log "Scrape complete. Examined=$($seen.Count); playable=$($records.Count); API total=$reportedTotal; Advanced Search count=$preflightTotal."
    return [pscustomobject]@{path=$output;count=$records.Count;programmePath=$programmeOutput;programmeCount=$programmeRecords.Count;commercialPath=$commercialOutput;commercialCount=$commercialRecords.Count;reviewPath=$reviewPath;reviewCount=$reviewRecords.Count;verificationReportPath=$verificationReportPath}
}

function Import-AdvancedApi {
    param([string]$Query,[string]$OutputDirectory,[string]$BaseName)
    $script:NonEnglishSkipped = 0
    $script:NoVideoSkipped = 0
    $script:MetadataFailures = 0
    $pageSize = 500
    $page = 1
    $total = $null
    $seen = @{}
    $records = New-Object System.Collections.Generic.List[object]
    do {
        $request = 'q={0}&fl[]=identifier&fl[]=title&fl[]=year&fl[]=mediatype&rows={1}&page={2}&output=json' -f (Encode-Value $Query),$pageSize,$page
        $response = Invoke-GetWithRetry -Uri ($AdvancedEndpoint + '?' + $request)
        $docs = @($response.response.docs)
        if ($null -eq $total) { $total = [int]$response.response.numFound }
        if ($docs.Count -eq 0) { break }
        foreach ($item in $docs) {
            $id = [string]$item.identifier
            if (-not $id -or $seen.ContainsKey($id)) { continue }
            $seen[$id] = $true
            try {
                $record = Get-ArchiveRecord -Item $item
                if ($null -ne $record) { $records.Add($record) }
            } catch { Write-Log "Metadata failure for '$id': $($_.Exception.Message)" 'WARN' }
        }
        Write-Log "Advanced Search page ${page}: examined $($seen.Count) of $total."
        $page++
    } while ($seen.Count -lt $total)
    if ($script:NonEnglishSkipped -gt 0) { Write-Log "Language filter excluded $($script:NonEnglishSkipped) explicitly non-English items." 'INFO' }

    $output = Get-UniqueOutputPath -Directory $OutputDirectory -BaseName $BaseName -Extension '.m3u'
    Write-M3UFile -Path $output -Records $records.ToArray() -Description $Query
    return [pscustomobject]@{path=$output;count=$records.Count}
}

function Import-CustomM3U {
    param([string]$Endpoint,[string]$OutputDirectory,[string]$BaseName)
    if ($Endpoint -notmatch '^https://') { throw 'Custom endpoint must use HTTPS.' }
    $response = Invoke-WebRequest -Uri $Endpoint -Method Get -TimeoutSec 120
    if ([string]$response.Content -notmatch '(?m)^#EXTM3U') {
        throw 'Custom endpoint did not return a complete M3U body.'
    }
    $output = Get-UniqueOutputPath -Directory $OutputDirectory -BaseName $BaseName -Extension '.m3u'
    Set-Content -LiteralPath $output -Value ([string]$response.Content) -Encoding UTF8
    $entryCount = 0
    foreach ($line in ([string]$response.Content -split "`r?`n")) { if ($line -match '^https?://') { $entryCount++ } }
    if ($entryCount -lt 1) { Remove-Item -LiteralPath $output -Force -ErrorAction SilentlyContinue; throw 'HTTPS M3U contained no URL entries; it was not registered.' }
    return [pscustomobject]@{path=$output;count=$entryCount}
}


function Get-CustomApiValueByPath {
    param($Object,[string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return $null }
    $current = $Object
    foreach ($part in ($Path -split '\.')) {
        if ($null -eq $current) { return $null }
        if ($current -is [System.Collections.IDictionary]) {
            if (-not $current.Contains($part)) { return $null }
            $current = $current[$part]
        } elseif ($current -is [System.Array] -and $part -match '^\d+$') {
            $index = [int]$part
            if ($index -ge $current.Count) { return $null }
            $current = $current[$index]
        } else {
            $property = $current.PSObject.Properties[$part]
            if ($null -eq $property) { return $null }
            $current = $property.Value
        }
    }
    return ,$current
}

function Import-CustomSearchApi {
    param(
        [string]$ProviderName,[string]$EndpointTemplate,[string]$Query,[string]$QueryParameter,
        [ValidateSet('None','Page','Cursor')][string]$PaginationMode,
        [string]$ItemsPath,[string]$TitlePath,[string]$UrlPath,[string]$IdPath,
        [string]$NextCursorPath,[string]$PageParameter,[string]$CursorParameter,
        [string]$GroupPath,[string]$YearPath,[string]$LanguagePath,[int]$PageSize=100,
        [string]$OutputDirectory,[string]$BaseName,[string]$SourceType
    )
    if ($EndpointTemplate -notmatch '^https://') { throw 'Custom API endpoints must use HTTPS.' }
    if ([string]::IsNullOrWhiteSpace($ItemsPath) -or [string]::IsNullOrWhiteSpace($UrlPath)) {
        throw 'A JSON results-array path and a media URL field path are required.'
    }
    $records = New-Object System.Collections.Generic.List[object]
    $seen = @{}
    $page = 1
    $cursor = ''
    $requestCount = 0
    $maxRequests = 10000
    do {
        $requestCount++
        if ($requestCount -gt $maxRequests) { throw "Custom API exceeded the safety limit of $maxRequests requests. No complete source was published." }
        $hasQueryPlaceholder = $EndpointTemplate.Contains('{query}')
        $hasPagePlaceholder = $EndpointTemplate.Contains('{page}')
        $hasCursorPlaceholder = $EndpointTemplate.Contains('{cursor}')
        $uri = $EndpointTemplate.Replace('{query}',[Uri]::EscapeDataString($Query)).Replace('{page}',[string]$page).Replace('{cursor}',[Uri]::EscapeDataString($cursor))
        if (-not $hasQueryPlaceholder) {
            $separator = if ($uri.Contains('?')) {'&'} else {'?'}
            $uri += $separator + [Uri]::EscapeDataString($QueryParameter) + '=' + [Uri]::EscapeDataString($Query)
        }
        if ($PaginationMode -eq 'Page' -and -not $hasPagePlaceholder) {
            $separator = if ($uri.Contains('?')) {'&'} else {'?'}
            $uri += $separator + [Uri]::EscapeDataString($PageParameter) + '=' + $page
        }
        if ($PaginationMode -eq 'Cursor' -and -not $hasCursorPlaceholder) {
            if ([string]::IsNullOrWhiteSpace($CursorParameter)) { throw 'Cursor pagination requires a cursor parameter or {cursor} in the endpoint template.' }
            if ($cursor) {
                $separator = if ($uri.Contains('?')) {'&'} else {'?'}
                $uri += $separator + [Uri]::EscapeDataString($CursorParameter) + '=' + [Uri]::EscapeDataString($cursor)
            }
        }
        Write-Log "Custom API '$ProviderName': requesting page $page (request $requestCount)."
        $response = Invoke-RestMethod -Uri $uri -Method Get -TimeoutSec 120 -ErrorAction Stop
        $items = Get-CustomApiValueByPath -Object $response -Path $ItemsPath
        if ($null -eq $items) { throw "Custom API response did not contain the configured results path '$ItemsPath'. The operation is incomplete; no source was published." }
        $items = @($items)
        if ($items.Count -eq 0) { break }
        foreach ($item in $items) {
            $mediaUrl = [string](Get-CustomApiValueByPath -Object $item -Path $UrlPath)
            if ($mediaUrl -notmatch '^https://') { continue }
            if ($seen.ContainsKey($mediaUrl)) { continue }
            $seen[$mediaUrl] = $true
            $title = [string](Get-CustomApiValueByPath -Object $item -Path $TitlePath)
            if ([string]::IsNullOrWhiteSpace($title)) { $title = [string](Get-CustomApiValueByPath -Object $item -Path $IdPath) }
            if ([string]::IsNullOrWhiteSpace($title)) { $title = "Custom API item $($records.Count + 1)" }
            $identifier = [string](Get-CustomApiValueByPath -Object $item -Path $IdPath)
            if ([string]::IsNullOrWhiteSpace($identifier)) { $identifier = $mediaUrl }
            $group = [string](Get-CustomApiValueByPath -Object $item -Path $GroupPath)
            $year = [string](Get-CustomApiValueByPath -Object $item -Path $YearPath)
            $language = [string](Get-CustomApiValueByPath -Object $item -Path $LanguagePath)
            $records.Add([pscustomobject]@{identifier=$identifier;title=$title;url=$mediaUrl;group=$group;year=$year;language=$language})
        }
        if ($PaginationMode -eq 'None') { break }
        if ($PaginationMode -eq 'Page') {
            if ($items.Count -lt $PageSize) { break }
            $page++
            continue
        }
        $next = [string](Get-CustomApiValueByPath -Object $response -Path $NextCursorPath)
        if ([string]::IsNullOrWhiteSpace($next) -or $next -eq $cursor) { break }
        $cursor = $next
    } while ($true)
    if ($records.Count -eq 0) { throw "Custom API '$ProviderName' returned no usable HTTPS media URLs. No source was published." }
    $output = Get-UniqueOutputPath -Directory $OutputDirectory -BaseName $BaseName -Extension '.m3u'
    Write-M3UFile -Path $output -Records $records.ToArray() -Description ("Custom API provider: {0}; query: {1}" -f $ProviderName,$Query)
    $actual = Assert-M3UEntryCount -Path $output -ExpectedCount $records.Count
    return [pscustomobject]@{path=$output;count=$actual;requestCount=$requestCount}
}

function Import-CustomApiSource {
    $providerName = Read-Host 'Provider name (e.g. YouPorn) [0=Back]'; if ([string]$providerName -ceq '0') { return }
    if ([string]::IsNullOrWhiteSpace($providerName)) { return }
    $endpoint = Read-Host 'HTTPS API URL/template (supports {query}, {page}, {cursor}) [0=Back]'; if ([string]$endpoint -ceq '0') { return }
    if ([string]::IsNullOrWhiteSpace($endpoint)) { return }
    if ($endpoint -notmatch '^https://') { Write-Log 'Custom API must use HTTPS.' 'ERROR'; return }
    $query = Read-Host 'Search query [0=Back]'; if ([string]$query -ceq '0') { return }
    if ([string]::IsNullOrWhiteSpace($query)) { return }
    $queryParameter = Read-Default 'Query parameter name (used when URL has no {query}) [0=Back]' 'q'; if ([string]$queryParameter -ceq '0') { return }
    Write-ArchiveHost 'Pagination: 1=None, 2=Page number, 3=Cursor'
    $paginationChoice = Read-Default 'Pagination mode [0=Back]' '1'; if ([string]$paginationChoice -ceq '0') { return }
    $pagination = switch ($paginationChoice) {'2' {'Page'} '3' {'Cursor'} default {'None'}}
    $itemsPath = Read-Default 'JSON results array path (example: data.items) [0=Back]' 'items'; if ([string]$itemsPath -ceq '0') { return }
    $titlePath = Read-Default 'Title field path [0=Back]' 'title'; if ([string]$titlePath -ceq '0') { return }
    $urlPath = Read-Default 'Direct HTTPS media URL field path [0=Back]' 'url'; if ([string]$urlPath -ceq '0') { return }
    $idPath = Read-Default 'ID field path (optional; Enter to skip) [0=Back]' ''; if ([string]$idPath -ceq '0') { return }
    $groupPath = Read-Default 'Group/category field path (optional) [0=Back]' ''; if ([string]$groupPath -ceq '0') { return }
    $yearPath = Read-Default 'Year field path (optional) [0=Back]' ''; if ([string]$yearPath -ceq '0') { return }
    $languagePath = Read-Default 'Language field path (optional) [0=Back]' ''; if ([string]$languagePath -ceq '0') { return }
    $pageParameter = 'page'; $cursorParameter = 'cursor'; $nextCursorPath = ''; $pageSize = 100
    if ($pagination -eq 'Page') {
        $pageParameter = Read-Default 'Page parameter name [0=Back]' 'page'; if ([string]$pageParameter -ceq '0') { return }
        $pageSizeText = Read-Default 'Results per page (must match API limit) [0=Back]' '100'; if ([string]$pageSizeText -ceq '0') { return }
        if (-not [int]::TryParse($pageSizeText,[ref]$pageSize) -or $pageSize -lt 1) { Write-Log 'Invalid page size; import cancelled.' 'ERROR'; return }
    }
    if ($pagination -eq 'Cursor') {
        $cursorParameter = Read-Default 'Cursor parameter name (unless URL uses {cursor}) [0=Back]' 'cursor'; if ([string]$cursorParameter -ceq '0') { return }
        $nextCursorPath = Read-Host 'Next-cursor field path in response (example: next_cursor) [0=Back]'; if ([string]$nextCursorPath -ceq '0') { return }
        if ([string]::IsNullOrWhiteSpace($nextCursorPath)) { Write-Log 'Cursor mode requires a next-cursor response field. Import cancelled.' 'ERROR'; return }
    }
    Write-ArchiveHost 'Save results as: 1 Programme source, 2 Commercial source'
    $typeChoice = Read-Default 'Source type [0=Back]' '1'; if ([string]$typeChoice -ceq '0') { return }
    $type = if ($typeChoice -eq '2') {'Commercial'} else {'Programme'}
    $outputDirectory = if ($type -eq 'Commercial') {$CommercialSources} else {$ProgrammeSources}
    $safeBase = Get-SafeFileName ($providerName+'_'+$query)
    $lock = Enter-ManagerOperationLock
    try {
        $result = Import-CustomSearchApi -ProviderName $providerName -EndpointTemplate $endpoint -Query $query -QueryParameter $queryParameter -PaginationMode $pagination -ItemsPath $itemsPath -TitlePath $titlePath -UrlPath $urlPath -IdPath $idPath -NextCursorPath $nextCursorPath -PageParameter $pageParameter -CursorParameter $cursorParameter -GroupPath $groupPath -YearPath $yearPath -LanguagePath $languagePath -PageSize $pageSize -OutputDirectory $outputDirectory -BaseName $safeBase -SourceType $type
    } catch {
        Write-Log "Custom API import failed; no source was registered as complete. $($_.Exception.Message)" 'ERROR'
        return
    } finally { Exit-ManagerOperationLock -LockStream $lock }
    Add-Source -Name ([IO.Path]::GetFileNameWithoutExtension($result.path)) -Type $type -Path $result.path -Query $query -Count $result.count -EndpointMode 'CustomApi' -Refreshable $true
    $registered = $State.sources | Where-Object { [string]$_.path -eq [string]$result.path } | Select-Object -Last 1
    if ($registered) {
        $registered | Add-Member -NotePropertyName customApi -NotePropertyValue ([pscustomobject]@{
            providerName=$providerName;endpointTemplate=$endpoint;queryParameter=$queryParameter;paginationMode=$pagination
            itemsPath=$itemsPath;titlePath=$titlePath;urlPath=$urlPath;idPath=$idPath;nextCursorPath=$nextCursorPath
            pageParameter=$pageParameter;cursorParameter=$cursorParameter;pageSize=$pageSize;groupPath=$groupPath;yearPath=$yearPath;languagePath=$languagePath
        }) -Force
        Save-State
    }
    Write-Log "Custom API import registered: provider='$providerName'; entries=$($result.count); requests=$($result.requestCount). The saved provider contract will be reused for scheduled and manual refreshes." 'INFO'
}

function Register-ExistingSource {
    $path = $null
    $dialog = $null
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $dialog = New-Object System.Windows.Forms.OpenFileDialog
        $dialog.Title = 'Select an existing Archive TV source M3U'
        $dialog.Filter = 'M3U playlists (*.m3u;*.m3u8)|*.m3u;*.m3u8|All files (*.*)|*.*'
        $dialog.FilterIndex = 1
        $dialog.Multiselect = $false
        $dialog.CheckFileExists = $true
        $archiveRoot = 'D:\Archive-TV\Archive_TV_System\archived_large_M3Us'
        if (Test-Path -LiteralPath $archiveRoot -PathType Container) {
            $dialog.InitialDirectory = $archiveRoot
        }

        $dialogResult = $dialog.ShowDialog()
        if ($dialogResult -ne [System.Windows.Forms.DialogResult]::OK) {
            Write-Log 'Source registration cancelled; no file was registered.' 'INFO'
            return
        }
        $path = $dialog.FileName
    }
    catch {
        Write-Log "File picker unavailable; use manual path entry. $($_.Exception.Message)" 'WARN'
        $path = Read-Host 'Full path to existing source M3U [0=Back]'; if ([string]$path -ceq '0') { return }
    }
    finally {
        if ($null -ne $dialog) {
            $dialog.Dispose()
        }
    }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { Write-Log 'File not found.' 'WARN'; return }
    if ([IO.Path]::GetExtension($path).ToLowerInvariant() -notin @('.m3u','.m3u8')) {
        Write-Log 'Select an .m3u or .m3u8 file.' 'WARN'; return
    }
    $typeChoice = Read-Default '1=Programme, 2=Commercial [0=Back]' '1'; if ([string]$typeChoice -ceq '0') { return }
    $type = if ($typeChoice -eq '2') { 'Commercial' } else { 'Programme' }
    $name = Read-Default 'Source name [0=Back]' ([IO.Path]::GetFileNameWithoutExtension($path)); if ([string]$name -ceq '0') { return }
    Add-Source -Name $name -Type $type -Path $path -Query '' -Count 0 -Refreshable $false
    Write-Log "Registered source '$name'; original was not changed."
}

function Get-NormalizedArchiveQuery {
    param([string]$Query)
    if ($null -eq $Query) { return '' }
    return ([regex]::Replace($Query.Trim(),'\s+',' ')).ToLowerInvariant()
}

function Get-M3UUrlCount {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return -1 }
    $count = 0
    foreach ($line in [System.IO.File]::ReadLines($Path)) { if ($line -match '^https?://') { $count++ } }
    return $count
}

function Repair-TerminalCheckpointFinalization {
    param([string]$CheckpointPath,$Meta)
    $baseName = [string]$Meta.baseName
    $outputDirectory = [string]$Meta.outputDirectory
    $recordsPath = Get-CheckpointArtifactPath -BaseName $baseName -Suffix '.records.jsonl'
    $seenPath = Get-CheckpointArtifactPath -BaseName $baseName -Suffix '.seen.txt'
    if (-not (Test-Path -LiteralPath $recordsPath -PathType Leaf) -or -not (Test-Path -LiteralPath $seenPath -PathType Leaf)) { return $false }

    $records = New-Object System.Collections.Generic.List[object]
    foreach ($line in [System.IO.File]::ReadLines($recordsPath)) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try { $records.Add(($line | ConvertFrom-Json)) } catch { return $false }
    }
    $seenCount = 0
    foreach ($line in [System.IO.File]::ReadLines($seenPath)) { if (-not [string]::IsNullOrWhiteSpace($line)) { $seenCount++ } }
    $expectedExamined = [int](Get-OptionalPropertyValue -Object $Meta -Name 'examinedCount' -Default 0)
    $expectedPlayable = [int](Get-OptionalPropertyValue -Object $Meta -Name 'playableCount' -Default 0)
    if ($seenCount -ne $expectedExamined -or $records.Count -ne $expectedPlayable -or $records.Count -eq 0) { return $false }

    $programmeRecords = @($records.ToArray() | Where-Object { (Get-OptionalPropertyValue -Object $_ -Name 'classification' -Default 'Programme') -eq 'Programme' })
    $commercialRecords = @($records.ToArray() | Where-Object { (Get-OptionalPropertyValue -Object $_ -Name 'classification' -Default 'Programme') -eq 'Commercial' })
    $reviewRecords = @($records.ToArray() | Where-Object { (Get-OptionalPropertyValue -Object $_ -Name 'classification' -Default 'Programme') -eq 'Review' })
    $targets = @()
    $programmePath = ''
    $commercialPath = ''
    $outputPath = ''

    if ($outputDirectory -eq $ProgrammeSources) {
        # v5.9.7 archive layout: complete raw source under original-sources;
        # classified extracts under master_libraries. Recognize v5.9.1 legacy
        # paths too, but never move, rename, or rewrite those existing files.
        $rawCandidates = @(
            (Join-Path $OriginalSourceRoot ($baseName + '.m3u')),
            (Join-Path $ProgrammeSources ($baseName + '.m3u'))
        )
        foreach ($candidate in $rawCandidates) {
            if ((Get-M3UUrlCount -Path $candidate) -eq $records.Count) {
                $outputPath = $candidate
                $targets += [pscustomobject]@{label='Complete original source archive';path=$candidate;expected=$records.Count}
                break
            }
        }
        if ($programmeRecords.Count -gt 0) {
            $programmeCandidates = @(
                (Join-Path $ProgrammeExtractRoot ('Programme_' + $baseName + '.m3u')),
                (Join-Path $ProgrammeSources ('Programme_' + $baseName + '.m3u'))
            )
            foreach ($candidate in $programmeCandidates) {
                if ((Get-M3UUrlCount -Path $candidate) -eq $programmeRecords.Count) { $programmePath=$candidate; break }
            }
            if (-not $programmePath) { return $false }
            $targets += [pscustomobject]@{label='Programme extract';path=$programmePath;expected=$programmeRecords.Count}
        }
        if ($commercialRecords.Count -gt 0) {
            $commercialCandidates = @(
                (Join-Path $CommercialExtractRoot ('Commercial_' + $baseName + '.m3u')),
                (Join-Path $CommercialSources ('Commercial_' + $baseName + '.m3u'))
            )
            foreach ($candidate in $commercialCandidates) {
                if ((Get-M3UUrlCount -Path $candidate) -eq $commercialRecords.Count) { $commercialPath=$candidate; break }
            }
            if (-not $commercialPath) { return $false }
            $targets += [pscustomobject]@{label='Commercial extract';path=$commercialPath;expected=$commercialRecords.Count}
        }
        if ($targets.Count -eq 0) { return $false }
        if (-not $outputPath) { $outputPath = if ($programmePath) {$programmePath} else {$commercialPath} }
    } else {
        $outputPath = Join-Path $outputDirectory ($baseName + '.m3u')
        if ((Get-M3UUrlCount -Path $outputPath) -ne $records.Count) { return $false }
        $targets += [pscustomobject]@{label='Source';path=$outputPath;expected=$records.Count}
    }

    $reviewPath = ''
    if ($reviewRecords.Count -gt 0) {
        $reviewCandidates = @(
            (Join-Path $ReviewRoot ($baseName + '.review.jsonl')),
            (Join-Path $LegacyReviewRoot ($baseName + '.review.jsonl')),
            (Get-CheckpointArtifactPath -BaseName $baseName -Suffix '.review.jsonl')
        )
        foreach ($candidateReview in $reviewCandidates) {
            if (-not (Test-Path -LiteralPath $candidateReview -PathType Leaf)) { continue }
            $reviewLines = @(Get-Content -LiteralPath $candidateReview -Encoding UTF8 | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            if ($reviewLines.Count -eq $reviewRecords.Count) { $reviewPath=$candidateReview; break }
        }
        if (-not $reviewPath) { return $false }
    }

    $reportPath = Write-ImportOutputVerificationReport -Query ([string]$Meta.query) -Checkpoint $CheckpointPath -BaseName $baseName -Targets $targets -IdentifiersExamined $seenCount -PlayableRecords $records.Count
    $fields = [ordered]@{
        status='complete'; outputPath=$outputPath; programmeOutputPath=$programmePath; commercialOutputPath=$commercialPath
        reviewPath=$reviewPath; programmeCount=$programmeRecords.Count; commercialCount=$commercialRecords.Count
        reviewCount=$reviewRecords.Count; examinedCount=$seenCount; playableCount=$records.Count
        verificationReportPath=$reportPath; completed=(Get-Date).ToString('o'); updated=(Get-Date).ToString('o')
    }
    foreach ($field in $fields.Keys) {
        if ($null -eq $Meta.PSObject.Properties[$field]) { $Meta | Add-Member -NotePropertyName $field -NotePropertyValue $fields[$field] }
        else { $Meta.$field = $fields[$field] }
    }
    Write-CheckpointJson -Path $CheckpointPath -Value $Meta
    Write-Log "Recovered terminal checkpoint metadata without scraping or rewriting existing M3Us: $baseName. Verified outputs and records=$($records.Count)." 'INFO'
    return $true
}

function Recover-TerminalImports {
    $checkpoints = @(Get-CheckpointFiles)
    $available = New-Object System.Collections.Generic.List[object]
    foreach ($file in $checkpoints) {
        try {
            $meta = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            if ([string]$meta.status -ne 'terminal') { continue }
            if ([string]::IsNullOrWhiteSpace([string]$meta.query) -or [string]::IsNullOrWhiteSpace([string]$meta.baseName)) { continue }
            if ([string]$meta.outputDirectory -notin @($ProgrammeSources,$CommercialSources)) { continue }
            if (Repair-TerminalCheckpointFinalization -CheckpointPath $file.FullName -Meta $meta) { continue }
            $recordsPath = Get-CheckpointArtifactPath -BaseName ([string]$meta.baseName) -Suffix '.records.jsonl'
            if (-not (Test-Path -LiteralPath $recordsPath -PathType Leaf)) { continue }
            $available.Add([pscustomobject]@{file=$file.FullName;meta=$meta})
        } catch {
            Write-LogFileOnly "Unreadable terminal checkpoint retained for manual inspection: $($file.FullName)" 'WARN'
        }
    }
    if ($available.Count -eq 0) {
        Write-Log 'No terminal checkpoints require record-based recovery. Existing outputs were reconciled where their saved records and M3U counts matched.' 'INFO'
        return
    }
    Write-ArchiveHost ''
    Write-ArchiveHost 'TERMINAL CHECKPOINT RECOVERY - saved records only; no scrape request will be made.' -ForegroundColor Cyan
    for ($i=0; $i -lt $available.Count; $i++) {
        $item = $available[$i].meta
        Write-ArchiveHost ("{0}. {1} | examined={2} | playable={3} | query={4}" -f ($i+1),$item.baseName,$item.examinedCount,$item.playableCount,$item.query)
    }
    $raw = Read-Host 'Select terminal checkpoint to recover (0=Back) [0=Back]'; if ([string]$raw -ceq '0') { return }
    $n = 0
    if (-not [int]::TryParse($raw,[ref]$n) -or $n -lt 1 -or $n -gt $available.Count) { return }
    $selected = $available[$n-1].meta
    $outputDirectory = [string]$selected.outputDirectory
    if (-not (Test-Path -LiteralPath $outputDirectory -PathType Container)) {
        New-Item -ItemType Directory -Path $outputDirectory -Force -ErrorAction Stop | Out-Null
    }
    $expectedCount = [long](Get-OptionalPropertyValue -Object $selected -Name 'expectedCount' -Default 0)
    $splitImport = ($outputDirectory -eq $ProgrammeSources)
    $operationLock = Enter-ManagerOperationLock
    try {
        if ($splitImport) {
            $result = Import-ScrapeApi -Query ([string]$selected.query) -OutputDirectory $outputDirectory -BaseName ([string]$selected.baseName) -ExpectedCount $expectedCount -SplitCommercials -RecoveryOnly
        } else {
            $result = Import-ScrapeApi -Query ([string]$selected.query) -OutputDirectory $outputDirectory -BaseName ([string]$selected.baseName) -ExpectedCount $expectedCount -RecoveryOnly
        }
    } finally {
        Exit-ManagerOperationLock -LockStream $operationLock
    }
    $sourceType = if ($splitImport) {'Programme'} else {'Commercial'}
    if ($result.programmePath) {
        $existing = @($State.sources | Where-Object { [string]$_.path -eq [string]$result.programmePath })
        if ($existing.Count -eq 0) {
            Add-Source -Name ([IO.Path]::GetFileNameWithoutExtension($result.programmePath)) -Type 'Programme' -Path $result.programmePath -Query ([string]$selected.query) -Count ([int]$result.programmeCount) -ExpectedCount $expectedCount -LanguageFilterEnabled $false -EndpointMode 'Scrape' -Refreshable $true
        }
    }
    if ($result.commercialPath) {
        $existing = @($State.sources | Where-Object { [string]$_.path -eq [string]$result.commercialPath })
        if ($existing.Count -eq 0) {
            Add-Source -Name ([IO.Path]::GetFileNameWithoutExtension($result.commercialPath)) -Type 'Commercial' -Path $result.commercialPath -Query ([string]$selected.query) -Count ([int]$result.commercialCount) -ExpectedCount 0 -LanguageFilterEnabled $false -EndpointMode 'Scrape' -Refreshable $true
        }
    }
    if (-not $result.programmePath -and -not $result.commercialPath) {
        $existing = @($State.sources | Where-Object { [string]$_.path -eq [string]$result.path })
        if ($existing.Count -eq 0) {
            Add-Source -Name ([string]$selected.baseName) -Type $sourceType -Path $result.path -Query ([string]$selected.query) -Count ([int]$result.count) -ExpectedCount $expectedCount -LanguageFilterEnabled $false -EndpointMode 'Scrape' -Refreshable $true
        }
    }
    Write-Log "Terminal checkpoint recovery completed without scraping. Programme=$($result.programmePath); Commercial=$($result.commercialPath); Verification=$($result.verificationReportPath)."
}

function Import-ArchiveOrgSource {
    Write-ArchiveHost ''
    Write-ArchiveHost '--- Archive.org Source Import ---'
    Write-ArchiveHost 'Paste an Archive.org search-results URL or enter search terms.'
    Write-ArchiveHost 'The recommended cursor-paginated Scraping API is selected automatically.'
    $queryInput = Read-Host 'Archive.org search URL or query [0=Back]'; if ([string]$queryInput -ceq '0') { return }
    if ([string]::IsNullOrWhiteSpace($queryInput)) { return }
    $script:ArchiveAutoCandidates = @(); $script:ArchiveAutoDiscovery = $false
    if ($queryInput -match '^https://(www\.)?archive\.org/') {
        $query = ConvertFrom-ArchiveSearchUrl -SearchUrl $queryInput
        Write-ArchiveHost "Extracted query: $query"
    } else { $query = $queryInput.Trim() }
    if ($script:ArchiveAutoDiscovery) { $query = Resolve-AutoScrapeQuery -Candidates $script:ArchiveAutoCandidates -ExpectedCount 0; if ([string]::IsNullOrWhiteSpace($query)) { return } }
    $normalizedQuery = Get-NormalizedArchiveQuery -Query $query
    $existing = @($script:State.sources | Where-Object { (Get-NormalizedArchiveQuery -Query ([string]$_.query)) -eq $normalizedQuery })
    $baseName = Get-SafeFileName $query
    if ($existing.Count -gt 0) {
        Write-ArchiveHost ''
        Write-ArchiveHost 'MATCHING SOURCE RECORDS FOUND' -ForegroundColor Yellow
        Write-ArchiveHost ("The normalized query matches {0} existing source record(s). No import has started." -f $existing.Count) -ForegroundColor Yellow
        $archivePrefix = [IO.Path]::GetFullPath($ArchiveRoot).TrimEnd('\') + '\'
        $refreshEligible = New-Object System.Collections.Generic.List[object]
        for ($i = 0; $i -lt $existing.Count; $i++) {
            $match = $existing[$i]
            $matchPath = [string]$match.path
            $fileState = if (Test-Path -LiteralPath $matchPath -PathType Leaf) { 'FILE PRESENT' } else { 'FILE MISSING' }
            $groupIdText = [string](Get-OptionalPropertyValue -Object $match -Name 'refreshGroupId' -Default '')
            $groupText = if ($groupIdText) { $groupIdText } else { 'not paired' }
            $isArchived = $false
            try { $isArchived = [IO.Path]::GetFullPath($matchPath).StartsWith($archivePrefix,[StringComparison]::OrdinalIgnoreCase) } catch { $isArchived = $true }
            $isRefreshable = ([bool](Get-OptionalPropertyValue -Object $match -Name 'refreshable' -Default $false)) -and (-not $isArchived) -and (Test-Path -LiteralPath $matchPath -PathType Leaf)
            Write-ArchiveHost ("{0}. [{1}] {2} | Entries={3} | {4} | Refreshable={5} | Group={6}`n   ID: {7}`n   File: {8}" -f ($i+1),$match.type,$match.name,$match.itemCount,$fileState,$isRefreshable,$groupText,$match.id,$matchPath)
            if ($isRefreshable) { $refreshEligible.Add($match) }
        }
        Write-ArchiveHost ''
        Write-ArchiveHost '0 Cancel and return without changes'
        Write-ArchiveHost '2 Refresh one existing matching source (only eligible derived sources outside archived_large_M3Us)'
        Write-ArchiveHost '3 Import a separate independent copy using a new checkpoint and output name'
        $duplicateAction = Read-Host 'Choose duplicate-query action [0=Back]'; if ([string]$duplicateAction -ceq '0') { return }
        if ($duplicateAction -eq '2') {
            if ($refreshEligible.Count -eq 0) {
                Write-ArchiveHost 'None of these matching records is eligible for in-place refresh. Archived source M3Us are protected; missing files cannot be refreshed.' -ForegroundColor Yellow
                return
            }
            Write-ArchiveHost 'Eligible sources for refresh:'
            for ($i = 0; $i -lt $refreshEligible.Count; $i++) {
                $match = $refreshEligible[$i]
                Write-ArchiveHost ("{0}. [{1}] {2} | {3} entries | {4}" -f ($i+1),$match.type,$match.name,$match.itemCount,$match.path)
            }
            $refreshRaw = Read-Host 'Select one source number to refresh (0=Back) [0=Back]'; if ([string]$refreshRaw -ceq '0') { return }
            $refreshNumber = 0
            if (-not [int]::TryParse($refreshRaw,[ref]$refreshNumber) -or $refreshNumber -lt 1 -or $refreshNumber -gt $refreshEligible.Count) {
                Write-ArchiveHost 'Refresh cancelled; no source was changed.'
                return
            }
            $refreshSource = $refreshEligible[$refreshNumber-1]
            Write-Log ("User selected existing matching source for refresh: {0}; ID={1}." -f $refreshSource.name,$refreshSource.id)
            Invoke-RefreshAllSources -SourceIds @([string]$refreshSource.id)
            return
        }
        elseif ($duplicateAction -eq '3') {
            $copySuffix = '_copy_' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
            $prefixLength = [Math]::Max(1,100-$copySuffix.Length)
            $copyPrefix = $baseName
            if ($copyPrefix.Length -gt $prefixLength) { $copyPrefix = $copyPrefix.Substring(0,$prefixLength) }
            $baseName = $copyPrefix + $copySuffix
            Write-ArchiveHost ("Starting a separate import. New run name: {0}" -f $baseName) -ForegroundColor Cyan
            Write-Log ("User explicitly requested a separate independent copy for existing query '{0}'. New run name: {1}." -f $query,$baseName)
        }
        else {
            Write-ArchiveHost 'Import cancelled; all existing source records and files were left unchanged.'
            Write-Log ("Duplicate query import cancelled by user: '{0}'. No changes made." -f $query) 'WARN'
            return
        }
    }
    $groupId = [guid]::NewGuid().ToString()
    $lock = Enter-ManagerOperationLock
    try { $result = Import-ScrapeApi -Query $query -OutputDirectory $ProgrammeSources -BaseName $baseName -ExpectedCount 0 -SplitCommercials }
    finally { Exit-ManagerOperationLock -LockStream $lock }
    if ($result.programmePath) { Add-Source -Name ([IO.Path]::GetFileNameWithoutExtension($result.programmePath)) -Type 'Programme' -Path $result.programmePath -Query $query -Count $result.programmeCount -EndpointMode 'SearchUrlOrQuery' -RefreshGroupId $groupId }
    if ($result.commercialPath) { Add-Source -Name ([IO.Path]::GetFileNameWithoutExtension($result.commercialPath)) -Type 'Commercial' -Path $result.commercialPath -Query $query -Count $result.commercialCount -EndpointMode 'SearchUrlOrQuery' -RefreshGroupId $groupId }
    Write-Log ("Source import complete. Programme={0}; Commercial={1}; Review={2}; shared refresh group={3}." -f $result.programmeCount,$result.commercialCount,$result.reviewCount,$groupId)
    if ($result.reviewPath) { Write-ArchiveHost "Uncertain classifications saved for review: $($result.reviewPath)" -ForegroundColor Yellow }
}


function Import-ArchiveSource {
    Write-ArchiveHost ''
    Write-ArchiveHost '--- SOURCE PROVIDER ---'
    Write-ArchiveHost '1 Archive.org Cursor-Based Scraping API [DEFAULT]'
    Write-ArchiveHost '2 Custom API Endpoint (configure a provider and search query)'
    Write-ArchiveHost '3 Existing HTTPS M3U Import'
    $choice = Read-Default 'Select provider [0=Back]' '1'; if ([string]$choice -ceq '0') { return }
    switch ($choice) {
        '1' { Import-ArchiveOrgSource }
        '2' { Import-CustomApiSource }
        '3' {
            $endpoint = Read-Host 'HTTPS M3U URL [0=Back]'; if ([string]$endpoint -ceq '0') { return }
            if ([string]::IsNullOrWhiteSpace($endpoint)) { return }
            $name = Read-Default 'Source name [0=Back]' 'HTTPS_M3U_Import'; if ([string]$name -ceq '0') { return }
            Write-ArchiveHost 'Save results as: 1 Programme, 2 Commercial'
            $typeChoice = Read-Default 'Source type [0=Back]' '1'; if ([string]$typeChoice -ceq '0') { return }
            $type = if ($typeChoice -eq '2') {'Commercial'} else {'Programme'}
            $directory = if ($type -eq 'Commercial') {$CommercialSources} else {$ProgrammeSources}
            try {
                $result = Import-CustomM3U -Endpoint $endpoint -OutputDirectory $directory -BaseName (Get-SafeFileName $name)
                Add-Source -Name $name -Type $type -Path $result.path -Query '' -Count $result.count -EndpointMode 'HTTPSM3U' -Refreshable $false
                Write-Log "HTTPS M3U imported and registered: $($result.path)"
            } catch { Write-Log "HTTPS M3U import failed: $($_.Exception.Message)" 'ERROR' }
        }
        default { Write-Log 'Invalid provider selection; no import started.' 'WARN' }
    }
}

function Select-SourceMembership {
    param([string]$Type,[string[]]$CurrentIds=@())
    $sources=@($State.sources | Where-Object { $_.type -eq $Type -and $_.included -ne $false })
    if ($sources.Count -eq 0) { Write-Log "No $Type sources registered." 'WARN'; return @() }
    for ($i=0; $i -lt $sources.Count; $i++) { $mark=if ($sources[$i].id -in $CurrentIds) {'[X]'} else {'[ ]'}; Write-ArchiveHost ("{0}. {1} {2}" -f ($i+1),$mark,$sources[$i].name) }
    Write-ArchiveHost 'Enter source numbers separated by commas; A=all; N=none.'
    $selection = Read-Host 'Source selection [0=Back]'; if ([string]$selection -ceq '0') { return }
    if ([string]::IsNullOrWhiteSpace($selection)) { return @($CurrentIds) }
    if ($selection.Trim() -ieq 'A') { return @($sources | ForEach-Object {$_.id}) }
    if ($selection.Trim() -ieq 'N') { return @() }
    $ids=@(); foreach ($part in ($selection -split ',')) { $n=0; if ([int]::TryParse($part.Trim(),[ref]$n) -and $n -ge 1 -and $n -le $sources.Count) { $ids += $sources[$n-1].id } }
    return @($ids | Select-Object -Unique)
}

function Create-MasterLibrary {
    $name = Read-Host 'Master Library name [0=Back]'; if ([string]$name -ceq '0') { return }
    if ([string]::IsNullOrWhiteSpace($name)) { return }

    $typeChoice=Read-Default '1=Programme, 2=Commercial [0=Back]' '1'; if ([string]$typeChoice -ceq '0') { return }
    $type=if ($typeChoice -eq '2') {'Commercial'} else {'Programme'}

    if ($type -eq 'Programme') {
        Write-ArchiveHost 'Programme category: 1 Movies | 2 TV Shows | 3 Cartoons | 4 Custom'
        $categoryChoice=Read-Default 'Select Programme category [0=Back]' '4'; if ([string]$categoryChoice -ceq '0') { return }
        $category=switch ($categoryChoice) {
            '1' {'Movies'}
            '2' {'TV Shows'}
            '3' {'Cartoons'}
            default {'Custom'}
        }
        $libraryDirectory=Join-Path $ProgrammeMasterRoot $category
    }
    else {
        Write-ArchiveHost 'Commercial category: 1 Advertisements | 2 Trailers | 3 Both (Advertisements + Trailers) | 4 Custom'
        $categoryChoice=Read-Default 'Select Commercial category [0=Back]' '4'; if ([string]$categoryChoice -ceq '0') { return }
        $category=switch ($categoryChoice) {
            '1' {'Advertisements'}
            '2' {'Trailers'}
            '3' {'Both'}
            default {'Custom'}
        }
        $libraryDirectory=Join-Path $CommercialMasterRoot $category
    }

    Write-ArchiveHost ''
    Write-ArchiveHost 'Select multiple source M3Us with comma-separated numbers, A=all, N=none.'
    $ids=@(Select-SourceMembership -Type $type)

    if ($ids.Count -eq 0) {
        Write-Log 'No sources selected; Master Library was not created.' 'WARN'
        return
    }

    $selectedSources=@(
        foreach ($sourceId in $ids) {
            $selected=@($State.sources | Where-Object { $_.id -eq $sourceId }) | Select-Object -First 1
            if ($null -ne $selected) { $selected }
        }
    )

    if ($selectedSources.Count -ne $ids.Count) {
        throw 'One or more selected source IDs could not be resolved. Library was not created.'
    }

    Write-ArchiveHost ''
    Write-ArchiveHost '========== MASTER LIBRARY SOURCE PREVIEW ==========' -ForegroundColor Green
    Write-ArchiveHost ("Library name: {0}" -f $name) -ForegroundColor Green
    Write-ArchiveHost ("Type: {0}" -f $type) -ForegroundColor Green
    Write-ArchiveHost ("Category: {0}" -f $category) -ForegroundColor Green
    Write-ArchiveHost ("Selected source M3Us: {0}" -f $selectedSources.Count) -ForegroundColor Green

    foreach ($selectedSource in $selectedSources) {
        Write-ArchiveHost ("  + {0}" -f $selectedSource.name) -ForegroundColor Green
    }

    Write-ArchiveHost '===================================================' -ForegroundColor Green

    if (-not (Test-Path -LiteralPath $libraryDirectory)) {
        New-Item -ItemType Directory -Path $libraryDirectory -Force | Out-Null
    }

    $outputPath=Join-Path $libraryDirectory ((Get-SafeFileName $name)+'.m3u')
    if (Test-Path -LiteralPath $outputPath) {
        $outputPath=Get-UniqueOutputPath -Directory $libraryDirectory -BaseName (Get-SafeFileName $name) -Extension '.m3u'
    }

    $item=[pscustomobject]@{
        id=[guid]::NewGuid().ToString()
        name=$name.Trim()
        type=$type
        category=$category
        sourceIds=@($ids)
        path=$outputPath
        created=(Get-Date).ToString('o')
        updated=''
        status='stale'
        itemCount=0
        languageSettings=[pscustomobject]@{
            mode='All available languages'
            selected=@()
        }
    }

    $State.masterLibraries=@($State.masterLibraries)+@($item)
    Save-State
    Build-MasterLibrary -Library $item
}

function Create-Profile {
    $name = Read-Host 'Profile name [0=Back]'; if ([string]$name -ceq '0') { return }
    if ([string]::IsNullOrWhiteSpace($name)) { return }
    $typeChoice=Read-Default '1=Programme, 2=Commercial [0=Back]' '1'; if ([string]$typeChoice -ceq '0') { return }
    $type=if ($typeChoice -eq '2') {'Commercial'} else {'Programme'}
    $libraries=@($State.masterLibraries | Where-Object {$_.type -eq $type})
    if ($libraries.Count -eq 0) { Write-Log "No $type Master Libraries available." 'WARN'; return }
    for ($i=0; $i -lt $libraries.Count; $i++) { Write-ArchiveHost ("{0}. {1}" -f ($i+1),$libraries[$i].name) }
    $selection = Read-Host 'Master Library numbers separated by commas (select one or more) [0=Back]'; if ([string]$selection -ceq '0') { return }
    $ids=@(); foreach ($part in ($selection -split ',')) { $n=0; if ([int]::TryParse($part.Trim(),[ref]$n) -and $n -ge 1 -and $n -le $libraries.Count) { $ids += $libraries[$n-1].id } }
    if ($ids.Count -eq 0) { Write-Log 'No Master Libraries selected; profile was not created.' 'WARN'; return }
    $State.profiles=@($State.profiles)+@([pscustomobject]@{id=[guid]::NewGuid().ToString();name=$name.Trim();type=$type;masterLibraryIds=@($ids | Select-Object -Unique);created=(Get-Date).ToString('o');lastBuildStatus='stale';lastBuild='';path=''})
    Save-State; Write-Log "Created $type profile '$name'."; Build-Profile -Profile ($State.profiles[-1])
}

function Define-Channel {
    $name = Read-Host 'Programme channel name [0=Back]'; if ([string]$name -ceq '0') { return }
    if ([string]::IsNullOrWhiteSpace($name)) { return }
    $profiles = @($State.profiles | Where-Object { $_.type -eq 'Programme' })
    if ($profiles.Count -eq 0) { Write-Log 'Create a Programme Profile first.' 'WARN'; return }
    for ($i=0; $i -lt $profiles.Count; $i++) { Write-ArchiveHost ("{0}. {1}" -f ($i+1),$profiles[$i].name) }
    $selection = Read-Default 'Programme profile number [0=Back]' '1'; if ([string]$selection -ceq '0') { return }
    $n=0
    if (-not [int]::TryParse($selection,[ref]$n) -or $n -lt 1 -or $n -gt $profiles.Count) { return }

    Write-ArchiveHost 'Channel content split:'
    Write-ArchiveHost '1. All content from selected Programme profile'
    Write-ArchiveHost '2. Genre/group-title match'
    Write-ArchiveHost '3. Custom label/group-title match'
    Write-ArchiveHost '4. Single decade (e.g. 1980s)'
    Write-ArchiveHost '5. Custom decade group (e.g. 1980s,1990s)'
    $splitChoice = Read-Default 'Select split type [0=Back]' '1'; if ([string]$splitChoice -ceq '0') { return }
    $splitMode = switch ($splitChoice) { '2' {'Genre'} '3' {'Label'} '4' {'Decade'} '5' {'DecadeGroup'} default {'All'} }
    $filterValue = ''
    $decades = @()
    if ($splitMode -in @('Genre','Label')) {
        $filterValue = Read-Host 'Enter the group-title/label text to match [0=Back]'; if ([string]$filterValue -ceq '0') { return }
        if ([string]::IsNullOrWhiteSpace($filterValue)) { Write-Log 'A match value is required for this channel split.' 'WARN'; return }
    } elseif ($splitMode -eq 'Decade') {
        $filterValue = Read-Host 'Enter decade (e.g. 1980s) [0=Back]'; if ([string]$filterValue -ceq '0') { return }
        if ($filterValue -notmatch '^\d{3}0s$') { Write-Log 'Decade must look like 1980s or 2000s.' 'WARN'; return }
        $decades = @($filterValue)
    } elseif ($splitMode -eq 'DecadeGroup') {
        $rawDecades = Read-Host 'Enter decades separated by commas (e.g. 1980s,1990s) [0=Back]'; if ([string]$rawDecades -ceq '0') { return }
        foreach ($part in ($rawDecades -split ',')) { $d=$part.Trim(); if ($d -match '^\d{3}0s$') { $decades += $d } }
        if ($decades.Count -eq 0) { Write-Log 'No valid decades were supplied.' 'WARN'; return }
        $filterValue = $decades -join ','
    }

    $commercialProfiles = @($State.profiles | Where-Object { $_.type -eq 'Commercial' })
    $commercialIds = @()
    if ($commercialProfiles.Count -gt 0) {
        Write-ArchiveHost 'Optional commercial profiles to merge (commercials are not restricted by the Programme channel split):'
        for ($i=0; $i -lt $commercialProfiles.Count; $i++) { Write-ArchiveHost ("{0}. {1}" -f ($i+1),$commercialProfiles[$i].name) }
        $cs = Read-Host 'Commercial profile numbers separated by commas, or blank for none; enter 0 to go back [0=Back]'; if ([string]$cs -ceq '0') { return }
        foreach ($part in ($cs -split ',')) {
            $j=0
            if ([int]::TryParse($part.Trim(),[ref]$j) -and $j -ge 1 -and $j -le $commercialProfiles.Count) { $commercialIds += $commercialProfiles[$j-1].id }
        }
    }
    $State.channels = @($State.channels) + @([pscustomobject]@{
        id=[guid]::NewGuid().ToString();name=$name;programmeProfileId=$profiles[$n-1].id
        commercialProfileIds=@($commercialIds);splitMode=$splitMode;filterValue=$filterValue;decades=@($decades);created=(Get-Date).ToString('o')
    })
    Save-State
    Write-Log "Defined programme channel '$name' with split mode '$splitMode'."
}

function Get-ProfileSourcePaths {
    param([string[]]$MasterLibraryIds)
    $paths=@()
    foreach ($libraryId in $MasterLibraryIds) {
        $library=@($State.masterLibraries | Where-Object {$_.id -eq $libraryId}) | Select-Object -First 1
        if ($null -ne $library -and (Test-Path -LiteralPath ([string]$library.path) -PathType Leaf)) { $paths += [string]$library.path }
    }
    return @($paths | Select-Object -Unique)
}

function Write-AtomicPlaylist {
    param([string]$Path,[object[]]$Records,[string]$Description,[string]$BackupDirectory)
    $directory=Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
    $temp=$Path+'.build.tmp'
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force }
    Write-M3UFile -Path $temp -Records $Records -Description $Description
    $header=Get-Content -LiteralPath $temp -TotalCount 1 -Encoding UTF8
    if ($header -ne '#EXTM3U') { Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue; throw "Temporary playlist validation failed for '$Path'." }
    if (Test-Path -LiteralPath $Path) {
        if (-not (Test-Path -LiteralPath $BackupDirectory)) { New-Item -ItemType Directory -Path $BackupDirectory -Force | Out-Null }
        $backup=Join-Path $BackupDirectory ((Split-Path -Leaf $Path)+'.'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff')+'.bak')
        Copy-Item -LiteralPath $Path -Destination $backup -ErrorAction Stop
        $oldManifest=(Get-M3UManifestExistingPath -M3UPath $Path)
        if (Test-Path -LiteralPath $oldManifest) { Copy-Item -LiteralPath $oldManifest -Destination ($backup+'.manifest.json') -Force }
    }
    Move-Item -LiteralPath $temp -Destination $Path -Force -ErrorAction Stop
    $tempManifest=(Get-M3UManifestPath -M3UPath $temp)
    $finalManifest=(Get-M3UManifestPath -M3UPath $Path)
    if (Test-Path -LiteralPath $tempManifest) { Move-Item -LiteralPath $tempManifest -Destination $finalManifest -Force }
}


function Select-MasterLibrariesForMerge {
    param([ValidateSet('Programme','Commercial')][string]$Type,[string[]]$CurrentIds=@())
    $available=@($State.masterLibraries | Where-Object {$_.type -eq $Type})
    if ($available.Count -eq 0) {
        Write-Log "No $Type Master Libraries are available for merging." 'WARN'
        return @()
    }
    Write-ArchiveHost ""
    Write-ArchiveHost ("Select $Type Master Libraries. Enter comma-separated numbers; A=all; 0=Back.")
    for ($i=0; $i -lt $available.Count; $i++) {
        $mark=if ($available[$i].id -in $CurrentIds) {'[X]'} else {'[ ]'}
        Write-ArchiveHost ("{0}. {1} {2} | {3} entries | {4}" -f ($i+1),$mark,$available[$i].name,$available[$i].itemCount,$available[$i].status)
    }
$raw = Read-Host ("$Type library numbers [0=Back]"); if ([string]$raw -ceq '0') { return }
    if ([string]::IsNullOrWhiteSpace($raw)) { return @() }
    if ($raw.Trim() -ieq 'A') { return @($available | ForEach-Object {[string]$_.id}) }
    $ids=@()
    foreach ($part in ($raw -split ',')) {
        $n=0
        if ([int]::TryParse($part.Trim(),[ref]$n) -and $n -ge 1 -and $n -le $available.Count) {
            $ids += [string]$available[$n-1].id
        }
    }
    return @($ids | Select-Object -Unique)
}

function Build-MergedMasterLibrary {
    param($Library)
    $programmeIds=@($Library.programmeMasterLibraryIds)
    $commercialIds=@($Library.commercialMasterLibraryIds)
    if ($programmeIds.Count -eq 0 -or $commercialIds.Count -eq 0) {
        throw "Merged Master Library '$($Library.name)' must contain at least one Programme and one Commercial Master Library."
    }

    $streams=New-Object System.Collections.Generic.List[object]
    foreach ($id in $programmeIds) {
        $dependency=@($State.masterLibraries | Where-Object {[string]$_.id -eq [string]$id}) | Select-Object -First 1
        if ($null -eq $dependency -or $dependency.type -ne 'Programme' -or $dependency.status -ne 'complete' -or -not (Test-Path -LiteralPath ([string]$dependency.path) -PathType Leaf)) {
            throw "Programme dependency '$id' is missing or not complete; previous merged output retained."
        }
        $records=@(Read-M3UEntries -Paths @([string]$dependency.path))
        $streams.Add([pscustomobject]@{type='Programme';name=[string]$dependency.name;records=$records})
    }
    foreach ($id in $commercialIds) {
        $dependency=@($State.masterLibraries | Where-Object {[string]$_.id -eq [string]$id}) | Select-Object -First 1
        if ($null -eq $dependency -or $dependency.type -ne 'Commercial' -or $dependency.status -ne 'complete' -or -not (Test-Path -LiteralPath ([string]$dependency.path) -PathType Leaf)) {
            throw "Commercial dependency '$id' is missing or not complete; previous merged output retained."
        }
        $records=@(Read-M3UEntries -Paths @([string]$dependency.path))
        $streams.Add([pscustomobject]@{type='Commercial';name=[string]$dependency.name;records=$records})
    }

    $ordered=New-Object System.Collections.Generic.List[object]
    if ([string]$Library.mergeMode -eq 'Interleaved') {
        $positions=New-Object System.Collections.Generic.List[int]
        for ($i=0; $i -lt $streams.Count; $i++) { $positions.Add(0) }
        $remaining=$true
        while ($remaining) {
            $remaining=$false
            for ($streamIndex=0; $streamIndex -lt $streams.Count; $streamIndex++) {
                $records=@($streams[$streamIndex].records)
                if ($positions[$streamIndex] -lt $records.Count) {
                    $ordered.Add($records[$positions[$streamIndex]])
                    $positions[$streamIndex]++
                    $remaining=$true
                }
            }
        }
    }
    else {
        foreach ($stream in $streams) {
            foreach ($record in @($stream.records)) { $ordered.Add($record) }
        }
    }

    $seen=@{}
    $unique=New-Object System.Collections.Generic.List[object]
    foreach ($entry in $ordered) {
        if (-not $seen.ContainsKey([string]$entry.url)) {
            $seen[[string]$entry.url]=$true
            $unique.Add($entry)
        }
    }

    $description="Merged Master Library: $($Library.name); Programme IDs: $($programmeIds -join ','); Commercial IDs: $($commercialIds -join ','); mode: $($Library.mergeMode)"
    Write-AtomicPlaylist -Path ([string]$Library.path) -Records $unique.ToArray() -Description $description -BackupDirectory $MasterBackupRoot
    $Library.itemCount=$unique.Count
    $Library.updated=(Get-Date).ToString('o')
    $Library.status='complete'
    Save-State
    Write-Log "Built merged Master Library '$($Library.name)' from $($programmeIds.Count) Programme and $($commercialIds.Count) Commercial libraries; entries=$($unique.Count)."
}

function Create-MergedMasterLibrary {
    $name = Read-Host 'Merged Master Library name [0=Back]'; if ([string]$name -ceq '0') { return }
    if ([string]::IsNullOrWhiteSpace($name)) { return }
    $programmeIds=@(Select-MasterLibrariesForMerge -Type Programme)
    if ($programmeIds.Count -eq 0) { Write-Log 'No Programme Master Libraries selected; merge cancelled.' 'WARN'; return }
    $commercialIds=@(Select-MasterLibrariesForMerge -Type Commercial)
    if ($commercialIds.Count -eq 0) { Write-Log 'No Commercial Master Libraries selected; merge cancelled.' 'WARN'; return }

    Write-ArchiveHost ''
    Write-ArchiveHost 'Merge order: 1=Programme libraries followed by Commercial libraries; 2=interleave all selected libraries.'
    $modeChoice=Read-Default 'Select merge order [0=Back]' '1'; if ([string]$modeChoice -ceq '0') { return }
    $mode=if ($modeChoice -eq '2') {'Interleaved'} else {'Sequential'}

    $outputDirectory=$MergedMasterRoot
    if (-not (Test-Path -LiteralPath $outputDirectory -PathType Container)) {
        New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null
    }
    $outputPath=Join-Path $outputDirectory ((Get-SafeFileName $name)+'.m3u')
    if (Test-Path -LiteralPath $outputPath) {
        $outputPath=Get-UniqueOutputPath -Directory $outputDirectory -BaseName (Get-SafeFileName $name) -Extension '.m3u'
    }

    $item=[pscustomobject]@{
        id=[guid]::NewGuid().ToString()
        name=$name.Trim()
        type='Merged'
        category='Programme + Commercial'
        programmeMasterLibraryIds=@($programmeIds)
        commercialMasterLibraryIds=@($commercialIds)
        mergeMode=$mode
        path=$outputPath
        created=(Get-Date).ToString('o')
        updated=''
        status='stale'
        itemCount=0
    }
    $State.mergedMasterLibraries=@($State.mergedMasterLibraries)+@($item)
    Save-State
    Build-MergedMasterLibrary -Library $item
}

function Manage-MergedMasterLibraries {
    $items=@($State.mergedMasterLibraries)
    if ($items.Count -eq 0) { Write-Log 'No merged Master Libraries have been created.' 'WARN'; return }
    for ($i=0; $i -lt $items.Count; $i++) {
        $item=$items[$i]
        Write-ArchiveHost ("{0}. {1} | Programme={2} | Commercial={3} | mode={4} | entries={5} | {6}" -f ($i+1),$item.name,@($item.programmeMasterLibraryIds).Count,@($item.commercialMasterLibraryIds).Count,$item.mergeMode,$item.itemCount,$item.status)
    }
    $raw = Read-Host 'Select merged Master Library number (0=Back) [0=Back]'; if ([string]$raw -ceq '0') { return }
    $n=0
    if (-not [int]::TryParse($raw,[ref]$n) -or $n -lt 1 -or $n -gt $items.Count) { return }
    $item=$items[$n-1]
    $action=Read-Default 'E=edit membership, R=rename, B=rebuild, D=delete [0=Back]' 'B'; if ([string]$action -ceq '0') { return }
    switch ($action.ToUpperInvariant()) {
        'E' {
            $programmeIds=@(Select-MasterLibrariesForMerge -Type Programme -CurrentIds @($item.programmeMasterLibraryIds))
            if ($programmeIds.Count -eq 0) { Write-Log 'Merge edit cancelled: at least one Programme library is required.' 'WARN'; return }
            $commercialIds=@(Select-MasterLibrariesForMerge -Type Commercial -CurrentIds @($item.commercialMasterLibraryIds))
            if ($commercialIds.Count -eq 0) { Write-Log 'Merge edit cancelled: at least one Commercial library is required.' 'WARN'; return }
            $item.programmeMasterLibraryIds=$programmeIds
            $item.commercialMasterLibraryIds=$commercialIds
            $modeChoice=Read-Default 'Merge order: 1=Sequential, 2=Interleaved [0=Back]' $(if ($item.mergeMode -eq 'Interleaved') {'2'} else {'1'}); if ([string]$modeChoice -ceq '0') { return }
            $item.mergeMode=if ($modeChoice -eq '2') {'Interleaved'} else {'Sequential'}
            $item.status='stale'
            Save-State
            Build-MergedMasterLibrary -Library $item
        }
        'R' {
            $newName = Read-Host 'New merged Master Library name [0=Back]'; if ([string]$newName -ceq '0') { return }
            if (-not [string]::IsNullOrWhiteSpace($newName)) { $item.name=$newName.Trim(); Save-State; Write-Log 'Merged Master Library renamed; output path remains stable.' }
        }
        'B' { Build-MergedMasterLibrary -Library $item }
        'D' {
            $confirm = Read-Host "Type DELETE to remove merged Master Library '$($item.name)' [0=Back]"; if ([string]$confirm -ceq '0') { return }
            if ($confirm -ceq 'DELETE') {
                if (Test-Path -LiteralPath ([string]$item.path) -PathType Leaf) {
                    $backupName=[IO.Path]::GetFileName([string]$item.path)+'.'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'.delete.bak'
                    Copy-Item -LiteralPath ([string]$item.path) -Destination (Join-Path $MasterBackupRoot $backupName) -ErrorAction Stop
                    Remove-Item -LiteralPath ([string]$item.path) -Force -ErrorAction Stop
                }
                $State.mergedMasterLibraries=@($State.mergedMasterLibraries | Where-Object {$_.id -ne $item.id})
                Save-State
                Write-Log 'Merged Master Library removed; its component Master Libraries remain unchanged.'
            }
        }
        default { Write-Log 'No merged Master Library action selected.' 'WARN' }
    }
}

function Build-MasterLibrary {
    param($Library)
    $sourcePaths=@()
    foreach ($sourceId in @($Library.sourceIds)) {
        $source=@($State.sources | Where-Object {$_.id -eq $sourceId}) | Select-Object -First 1
        if ($null -eq $source -or -not (Test-Path -LiteralPath ([string]$source.path) -PathType Leaf)) { throw "Master Library '$($Library.name)' has a missing selected source ($sourceId); last good output retained." }
        $sourcePaths += [string]$source.path
    }
    if ($sourcePaths.Count -eq 0) { throw "Master Library '$($Library.name)' has no selected source M3Us." }
    $entries=@(Read-M3UEntries -Paths $sourcePaths -LanguageSettings $Library.languageSettings)
    $seen=@{}; $unique=New-Object System.Collections.Generic.List[object]
    foreach ($entry in $entries) { if (-not $seen.ContainsKey($entry.url)) { $seen[$entry.url]=$true; $unique.Add($entry) } }
    Write-AtomicPlaylist -Path ([string]$Library.path) -Records $unique.ToArray() -Description ("{0} Master Library; selected source IDs: {1}" -f $Library.type,(@($Library.sourceIds) -join ',')) -BackupDirectory $MasterBackupRoot
    $Library.itemCount=$unique.Count; $Library.updated=(Get-Date).ToString('o'); $Library.status='complete'; Save-State
    Write-Log "Built Master Library '$($Library.name)' from $(@($Library.sourceIds).Count) selected source M3Us; entries=$($unique.Count)."
}

function Build-Profile {
    param($Profile)
    $paths=@(Get-ProfileSourcePaths -MasterLibraryIds @($Profile.masterLibraryIds))
    if ($paths.Count -eq 0) { throw "Profile '$($Profile.name)' has no accessible selected Master Libraries; previous output retained." }
    $entries=@(Read-M3UEntries -Paths $paths)
    $seen=@{}; $unique=New-Object System.Collections.Generic.List[object]
    foreach ($entry in $entries) { if (-not $seen.ContainsKey($entry.url)) { $seen[$entry.url]=$true; $unique.Add($entry) } }
    $directory=if ($Profile.type -eq 'Commercial') {$CommercialPlaylistRoot} else {$PlaylistRoot}
    $path=[string](Get-OptionalPropertyValue -Object $Profile -Name 'path' -Default '')
    if ([string]::IsNullOrWhiteSpace($path)) { $path=Join-Path $ProfileLibraryRoot ((Get-SafeFileName $Profile.name)+'.m3u'); if (Test-Path -LiteralPath $path) { $path=Get-UniqueOutputPath -Directory $ProfileLibraryRoot -BaseName (Get-SafeFileName $Profile.name) -Extension '.m3u' }; $Profile.path=$path }
    Write-AtomicPlaylist -Path $path -Records $unique.ToArray() -Description ("{0} Profile: {1}; Master Library IDs: {2}" -f $Profile.type,$Profile.name,(@($Profile.masterLibraryIds) -join ',')) -BackupDirectory $MasterBackupRoot
    $Profile.lastBuild=(Get-Date).ToString('o'); $Profile.lastBuildStatus='complete'; Save-State
    Write-Log "Built profile '$($Profile.name)' from $(@($Profile.masterLibraryIds).Count) Master Libraries; entries=$($unique.Count)."
}

function Invoke-UpdateHierarchy {
    param([string[]]$SourceIds=@(),[string[]]$MasterLibraryIds=@(),[switch]$All)
    $failed=@(); $updatedMasters=@(); $updatedMerged=@(); $updatedProfiles=@()
    $targetMasters=@($State.masterLibraries | Where-Object {$All -or ($MasterLibraryIds.Count -gt 0 -and $_.id -in $MasterLibraryIds) -or ($MasterLibraryIds.Count -eq 0 -and (@($_.sourceIds) | Where-Object {$_ -in $SourceIds}).Count -gt 0)})
    foreach ($library in $targetMasters) {
        try { Build-MasterLibrary -Library $library; $updatedMasters += $library.id }
        catch { $library.status='failed: '+$_.Exception.Message; Save-State; $failed += "Master Library '$($library.name)': $($_.Exception.Message)"; Write-Log $failed[-1] 'ERROR' }
    }

    # Merged Master Libraries are rebuilt after their component Programme and
    # Commercial Master Libraries, before any downstream profile/channel work.
    foreach ($merged in @($State.mergedMasterLibraries)) {
        $dependencyIds=@($merged.programmeMasterLibraryIds)+@($merged.commercialMasterLibraryIds)
        $affected=$All -or (@($dependencyIds | Where-Object {$_ -in $updatedMasters}).Count -gt 0)
        if (-not $affected) { continue }
        $dependencies=@($State.masterLibraries | Where-Object {$_.id -in $dependencyIds})
        $allDependenciesReady=($dependencies.Count -eq $dependencyIds.Count -and @($dependencies | Where-Object {$_.status -ne 'complete' -or [string]::IsNullOrWhiteSpace([string]$_.path) -or -not (Test-Path -LiteralPath ([string]$_.path) -PathType Leaf)}).Count -eq 0)
        if (-not $allDependenciesReady) {
            $merged.status='blocked: component Master Library incomplete'
            Save-State
            $failed += "Merged Master Library '$($merged.name)' blocked because one or more component Master Libraries are missing or incomplete."
            Write-Log $failed[-1] 'WARN'
            continue
        }
        try { Build-MergedMasterLibrary -Library $merged; $updatedMerged += [string]$merged.id }
        catch { $merged.status='failed: '+$_.Exception.Message; Save-State; $failed += "Merged Master Library '$($merged.name)': $($_.Exception.Message)"; Write-Log $failed[-1] 'ERROR' }
    }

    foreach ($profile in @($State.profiles)) {
        if (-not $All -and -not (@($profile.masterLibraryIds | Where-Object {$_ -in $updatedMasters}).Count)) { continue }
        $deps=@($State.masterLibraries | Where-Object {$_.id -in @($profile.masterLibraryIds)})
        if ($deps.Count -eq 0 -or @($deps | Where-Object {$_.status -ne 'complete'}).Count -gt 0) { $profile.lastBuildStatus='blocked: dependency failed'; Save-State; $failed += "Profile '$($profile.name)' blocked by an incomplete Master Library."; continue }
        try { Build-Profile -Profile $profile; $updatedProfiles += $profile.id }
        catch { $profile.lastBuildStatus='failed: '+$_.Exception.Message; Save-State; $failed += "Profile '$($profile.name)': $($_.Exception.Message)"; Write-Log $failed[-1] 'ERROR' }
    }
    if ($updatedProfiles.Count -gt 0) {
        $channels=@()
        foreach ($channel in @($State.channels)) {
            $profileIds=@([string]$channel.programmeProfileId)+@($channel.commercialProfileIds)
            $dependencies=@($State.profiles | Where-Object {$_.id -in $profileIds})
            $hasUpdatedDependency=@($profileIds | Where-Object {$_ -in $updatedProfiles}).Count -gt 0
            $allDependenciesReady=($dependencies.Count -eq $profileIds.Count -and @($dependencies | Where-Object {$_.lastBuildStatus -ne 'complete' -or [string]::IsNullOrWhiteSpace([string]$_.path) -or -not (Test-Path -LiteralPath ([string]$_.path) -PathType Leaf)}).Count -eq 0)
            if ($hasUpdatedDependency -and $allDependenciesReady) { $channels += $channel }
            elseif ($hasUpdatedDependency) { Write-Log "Channel '$($channel.name)' was not republished because one or more dependent profiles are not complete." 'WARN' }
        }
        if ($channels.Count -gt 0) { try { Publish-Channels -Quiet -ChannelIds @($channels | ForEach-Object {[string]$_.id}) } catch { $failed += "Channel playlist cascade: $($_.Exception.Message)"; Write-Log $failed[-1] 'ERROR' } }
    }
    $status=[pscustomobject]@{updated=(Get-Date).ToString('o');sourceIds=@($SourceIds);masterLibrariesUpdated=@($updatedMasters);mergedMasterLibrariesUpdated=@($updatedMerged);profilesUpdated=@($updatedProfiles);failures=@($failed);result=if($failed.Count){'partial'}else{'complete'}}
    Write-CheckpointJson -Path $HierarchyStatusPath -Value $status
    Write-Log "Hierarchy update finished: Master Libraries=$($updatedMasters.Count); Merged Master Libraries=$($updatedMerged.Count); Profiles=$($updatedProfiles.Count); failures=$($failed.Count)."
}

function Get-LanguageCategories {
    param([string]$Language)
    if ([string]::IsNullOrWhiteSpace($Language)) { return @('Other/Unknown') }
    $map = @{
        'English'=@('en','eng','english','en-us','en-gb','en-ca','en-au')
        'French'=@('fr','fre','fra','french','franÃ§ais','francais')
        'Spanish'=@('es','spa','spanish','espaÃ±ol','espanol')
        'German'=@('de','ger','deu','german','deutsch')
        'Japanese'=@('ja','jpn','japanese')
        'Korean'=@('ko','kor','korean')
        'Chinese'=@('zh','chi','zho','chinese','ä¸­æ–‡','mandarin','cantonese')
        'Portuguese'=@('pt','por','portuguese','portuguÃªs','portugues','pt-br')
        'Russian'=@('ru','rus','russian','Ñ€ÑƒÑÑÐºÐ¸Ð¹')
        'Dutch'=@('nl','dut','nld','dutch','nederlands')
    }
    $found = New-Object System.Collections.Generic.List[string]
    foreach ($raw in ($Language -split '[,;|/]+' )) {
        $token = (($raw.Trim().ToLowerInvariant() -replace '\s*\([^)]*\)$','').Trim())
        if (-not $token) { continue }
        $matched = $false
        foreach ($category in $map.Keys) {
            if ($token -in $map[$category]) { $found.Add($category); $matched=$true; break }
        }
        if (-not $matched -and $token -notin @('unknown','und','mul','zxx','mis','n/a','na','none','unspecified','not specified','not known','null')) {
            $found.Add('Other/Unknown')
        }
    }
    if ($found.Count -eq 0) { return @('Other/Unknown') }
    return @($found.ToArray() | Select-Object -Unique)
}

function Test-LanguageAllowed {
    param([string]$Language,$Settings)
    $settings = $Settings
    if ($null -eq $settings) { return $true }
    $mode = [string]$settings.mode
    $categories = @(Get-LanguageCategories -Language $Language)
    $selected = @($settings.selected)
    switch ($mode) {
        'English only' { return ($categories -contains 'English') }
        'English plus selected languages' { return (($categories -contains 'English') -or (@($categories | Where-Object { $_ -in $selected }).Count -gt 0)) }
        'Selected languages only' { return (@($categories | Where-Object { $_ -in $selected }).Count -gt 0) }
        'Exclude selected languages' { return (@($categories | Where-Object { $_ -in $selected }).Count -eq 0) }
        default { return $true }
    }
}

function Set-LanguageFiltering {
    $modes = @('English only','English plus selected languages','Selected languages only','All available languages','Exclude selected languages')
    Write-ArchiveHost 'Language filtering modes:'
    for ($i=0; $i -lt $modes.Count; $i++) { Write-ArchiveHost ("{0}. {1}" -f ($i+1),$modes[$i]) }
    $choice = Read-Default 'Select mode [0=Back]' '4'; if ([string]$choice -ceq '0') { return }
    $n=0
    if (-not [int]::TryParse($choice,[ref]$n) -or $n -lt 1 -or $n -gt $modes.Count) { return }
    $selected = @()
    if ($modes[$n-1] -in @('English plus selected languages','Selected languages only','Exclude selected languages')) {
        $categories = @('English','French','Spanish','German','Japanese','Korean','Chinese','Portuguese','Russian','Dutch','Other/Unknown')
        Write-ArchiveHost 'Select language categories (comma-separated numbers):'
        for ($i=0; $i -lt $categories.Count; $i++) { Write-ArchiveHost ("{0}. {1}" -f ($i+1),$categories[$i]) }
        $raw = Read-Host 'Categories (Enter for none) [0=Back]'; if ([string]$raw -ceq '0') { return }
        foreach ($part in ($raw -split ',')) { $x=0; if ([int]::TryParse($part.Trim(),[ref]$x) -and $x -ge 1 -and $x -le $categories.Count) { $selected += $categories[$x-1] } }
    }
    $State.languageSettings = [pscustomobject]@{ mode=$modes[$n-1]; selected=@($selected | Select-Object -Unique) }
    Save-State
    Write-Log ("Language filter saved: {0}; selected: {1}. Source M3Us remain unchanged. Rebuilding downstream Master Libraries, profiles and channels." -f $State.languageSettings.mode,(@($State.languageSettings.selected) -join ', '))
    Invoke-UpdateHierarchy -All
}

function Show-LanguageSettings {
    if (@($State.masterLibraries).Count -eq 0) { Write-ArchiveHost 'No Master Libraries configured.'; return }
    foreach($library in $State.masterLibraries){
        $settings=$library.languageSettings
        if($null -eq $settings){$settings=[pscustomobject]@{mode='All available languages';selected=@()}}
        Write-ArchiveHost ("{0} | mode={1} | selected={2}" -f $library.name,$settings.mode,(@($settings.selected)-join ', '))
    }
    Write-ArchiveHost 'Language filters are applied while building each Master Library. Complete source M3Us are never filtered.'
}

function Read-M3UEntries {
    param([string[]]$Paths,$LanguageSettings)
    $entries = New-Object System.Collections.Generic.List[object]
    foreach ($path in $Paths) {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        $extinf = ''
        foreach ($line in (Get-Content -LiteralPath $path -Encoding UTF8)) {
            if ($line -like '#EXTINF*') { $extinf=$line; continue }
            if ($line -match '^https?://') {
                $title=$line
                if ($extinf -match ',(.*)$') { $title=$Matches[1] }
                $id=$line; $language=''; $group='Archive TV'; $year=''
                if ($extinf -match 'tvg-id="([^"]*)"') { $id=$Matches[1] }
                if ($extinf -match 'tvg-language="([^"]*)"') { $language=$Matches[1] }
                if ($extinf -match 'group-title="([^"]*)"') { $group=$Matches[1] }
                if ($extinf -match 'tvg-year="(\d{4})"') { $year=$Matches[1] }
                if (-not $year -and $title -match '(?<!\d)((?:19|20)\d{2})(?!\d)') { $year=$Matches[1] }
                if (($null -eq $LanguageSettings) -or (Test-LanguageAllowed -Language $language -Settings $LanguageSettings)) {
                    $entries.Add([pscustomobject]@{identifier=$id;title=$title;url=$line;group=$group;language=$language;year=$year})
                }
                $extinf=''
            }
        }
    }
    $seen=@{}; $unique=New-Object System.Collections.Generic.List[object]
    foreach ($entry in $entries) { if (-not $seen.ContainsKey($entry.url)) { $seen[$entry.url]=$true; $unique.Add($entry) } }
    return $unique.ToArray()
}

function Publish-Profile {
    param($Profile,[string]$Directory,[int]$Limit=0)
    Build-Profile -Profile $Profile
}

function Test-ChannelProgrammeEntry {
    param($Entry,$Channel)
    $mode = [string](Get-OptionalPropertyValue -Object $Channel -Name 'splitMode' -Default 'All')
    $value = [string](Get-OptionalPropertyValue -Object $Channel -Name 'filterValue' -Default '')
    if ($mode -eq 'All' -or [string]::IsNullOrWhiteSpace($mode)) { return $true }
    $group = [string](Get-OptionalPropertyValue -Object $Entry -Name 'group' -Default '')
    $title = [string](Get-OptionalPropertyValue -Object $Entry -Name 'title' -Default '')
    if ($mode -eq 'Genre') { return ($group -match [regex]::Escape($value) -or $title -match [regex]::Escape($value)) }
    if ($mode -eq 'Label') { return ($group -ieq $value -or $title -match [regex]::Escape($value)) }
    $year = [string](Get-OptionalPropertyValue -Object $Entry -Name 'year' -Default '')
    if ($year -notmatch '^(19|20)\d{2}$') { return $false }
    $decade = ([int]([math]::Floor(([int]$year)/10)*10)).ToString() + 's'
    if ($mode -eq 'Decade') { return ($decade -eq $value) }
    if ($mode -eq 'DecadeGroup') { $allowedDecades=@(Get-OptionalPropertyValue -Object $Channel -Name 'decades' -Default @()); return ($decade -in $allowedDecades) }
    return $true
}

function Publish-Channels {
    param([switch]$Quiet,[string[]]$ChannelIds=@())
    $limitText=if ($Quiet) { '0' } else { Read-Default 'Maximum entries per operational channel (enter ALL for no sampling)' '500' }; if (-not $Quiet -and [string]$limitText -ceq '0') { return }
    $limit=0
    if ([string]$limitText -match '^(?i:ALL)$') { $limit=0 } elseif (-not [int]::TryParse($limitText,[ref]$limit) -or $limit -lt 0) { $limit=500 }
    foreach ($channel in $State.channels) {
        if ($ChannelIds.Count -gt 0 -and $channel.id -notin $ChannelIds) { continue }
        $programme=@($State.profiles | Where-Object { $_.id -eq $channel.programmeProfileId }) | Select-Object -First 1
        if ($null -eq $programme) { continue }
        $entries=New-Object System.Collections.Generic.List[object]
        $programmePath=[string](Get-OptionalPropertyValue -Object $programme -Name 'path' -Default '')
        if ([string]::IsNullOrWhiteSpace($programmePath) -or -not (Test-Path -LiteralPath $programmePath -PathType Leaf)) { throw "Programme profile '$($programme.name)' has not been built; refusing to publish a stale channel." }
        foreach ($entry in (Read-M3UEntries -Paths @($programmePath))) { if (Test-ChannelProgrammeEntry -Entry $entry -Channel $channel) { $entries.Add($entry) } }
        foreach ($profileId in $channel.commercialProfileIds) {
            $commercial=@($State.profiles | Where-Object { $_.id -eq $profileId }) | Select-Object -First 1
            if ($null -ne $commercial) {
                $commercialPath=[string](Get-OptionalPropertyValue -Object $commercial -Name 'path' -Default '')
                if ([string]::IsNullOrWhiteSpace($commercialPath) -or -not (Test-Path -LiteralPath $commercialPath -PathType Leaf)) { throw "Commercial profile '$($commercial.name)' has not been built; refusing to publish a stale channel." }
                foreach ($entry in (Read-M3UEntries -Paths @($commercialPath))) { $entries.Add($entry) }
            }
        }
        $seen=@{}; $unique=New-Object System.Collections.Generic.List[object]
        foreach ($entry in $entries) { if (-not $seen.ContainsKey($entry.url)) { $seen[$entry.url]=$true; $unique.Add($entry) } }
        $result=$unique.ToArray()
        if ($limit -gt 0 -and $result.Count -gt $limit) { $result=@($result | Get-Random -Count $limit) }
        $output=[string](Get-OptionalPropertyValue -Object $channel -Name 'path' -Default '')
        if ([string]::IsNullOrWhiteSpace($output)) { $output=Get-UniqueOutputPath -Directory $PlaylistRoot -BaseName (Get-SafeFileName $channel.name) -Extension '.m3u'; $channel.path=$output; Save-State }
        $channelMode=[string](Get-OptionalPropertyValue -Object $channel -Name 'splitMode' -Default 'All')
        $channelFilter=[string](Get-OptionalPropertyValue -Object $channel -Name 'filterValue' -Default '')
        Write-AtomicPlaylist -Path $output -Records $result -Description ("Channel: {0}; split={1}; filter={2}" -f $channel.name,$channelMode,$channelFilter) -BackupDirectory $MasterBackupRoot
        Write-Log "Published channel '$($channel.name)' with $($result.Count) entries (split=$channelMode): $output"
    }
}
function Publish-MasterLibraries {
    if (@($State.profiles).Count -eq 0) { Write-Log 'No profiles exist. Create a profile from one or more selected collections first.' 'WARN'; return }
    foreach ($profile in @($State.profiles)) {
        $directory=if ($profile.type -eq 'Commercial') { $CommercialPlaylistRoot } else { $PlaylistRoot }
        Publish-Profile -Profile $profile -Directory $directory
    }
}

function Publish-CombinedMaster {
    $profiles=@($State.profiles)
    if ($profiles.Count -eq 0) { Write-Log 'No profiles exist. Create Programme or Commercial profiles first.' 'WARN'; return }
    Write-ArchiveHost 'Select the profiles to combine into one Master Library.'
    for ($i=0; $i -lt $profiles.Count; $i++) { Write-ArchiveHost ("{0}. [{1}] {2}" -f ($i+1),$profiles[$i].type,$profiles[$i].name) }
    $raw = Read-Host 'Profile numbers separated by commas (A=all, 0=Back) [0=Back]'; if ([string]$raw -ceq '0') { return }
    if ([string]::IsNullOrWhiteSpace($raw)) { return }
    $selected=@()
    if ($raw.Trim() -ieq 'A') { $selected=$profiles }
    else {
        foreach ($part in ($raw -split ',')) {
            $n=0
            if ([int]::TryParse($part.Trim(),[ref]$n) -and $n -ge 1 -and $n -le $profiles.Count) { $selected += $profiles[$n-1] }
        }
    }
    $selected=@($selected | Sort-Object -Property id -Unique)
    if ($selected.Count -eq 0) { Write-Log 'No profiles selected; combined Master Library was not published.' 'WARN'; return }
    $all=New-Object System.Collections.Generic.List[object]
    foreach ($profile in $selected) {
        $paths=Get-ProfileSourcePaths -MasterLibraryIds @($profile.masterLibraryIds)
        foreach ($entry in (Read-M3UEntries -Paths $paths)) { $all.Add($entry) }
    }
    $seen=@{}; $unique=New-Object System.Collections.Generic.List[object]
    foreach ($entry in $all) { if (-not $seen.ContainsKey($entry.url)) { $seen[$entry.url]=$true; $unique.Add($entry) } }
    $entries=$unique.ToArray()
    if ($entries.Count -gt 1) { $entries=@($entries | Get-Random -Count $entries.Count) }
    $names=@($selected | ForEach-Object { '{0}: {1}' -f $_.type,$_.name })
    $output=Get-UniqueOutputPath -Directory $PlaylistRoot -BaseName 'Combined-Master-Library' -Extension '.m3u'
    Write-M3UFile -Path $output -Records $entries -Description ('Combined Master Library from selected profiles: ' + ($names -join '; '))
    Write-Log "Published combined Master Library from $($selected.Count) selected profiles with $($entries.Count) unique entries: $output"
}

function Manage-PublishedMasterLibraries {
    $files=@()
    $files += @(Get-ChildItem -LiteralPath $PlaylistRoot -Filter '*Master-Library*.m3u' -File -ErrorAction SilentlyContinue | ForEach-Object { $_ })
    $files += @(Get-ChildItem -LiteralPath $CommercialPlaylistRoot -Filter '*Master-Library*.m3u' -File -ErrorAction SilentlyContinue | ForEach-Object { $_ })
    if ($files.Count -eq 0) { Write-Log 'No published Master Library playlists were found.' 'WARN'; return }
    for ($i=0; $i -lt $files.Count; $i++) { Write-ArchiveHost ("{0}. {1}" -f ($i+1),$files[$i].FullName) }
    $raw = Read-Host 'Select Master Library number to rename/delete (0=Back) [0=Back]'; if ([string]$raw -ceq '0') { return }
    $n=0; if (-not [int]::TryParse($raw,[ref]$n) -or $n -lt 1 -or $n -gt $files.Count) { return }
    $file=$files[$n-1]; $action=Read-Default 'R=rename, D=delete [0=Back]' 'R'; if ([string]$action -ceq '0') { return }
    if ($action -match '^(?i:r)$') {
        $newName = Read-Host 'New filename without extension [0=Back]'; if ([string]$newName -ceq '0') { return }
        if ([string]::IsNullOrWhiteSpace($newName)) { return }
        $safe=Get-SafeFileName $newName
        $destination=Join-Path $file.DirectoryName ($safe+'.m3u')
        if (Test-Path -LiteralPath $destination) { Write-Log 'That filename already exists; nothing was changed.' 'WARN'; return }
        Move-Item -LiteralPath $file.FullName -Destination $destination -ErrorAction Stop
        $oldManifest=(Get-M3UManifestExistingPath -M3UPath $file.FullName)
        if (Test-Path -LiteralPath $oldManifest) { Copy-Item -LiteralPath $oldManifest -Destination ((Get-M3UManifestPath -M3UPath $destination)) -Force }
        Write-Log "Renamed published Master Library to $destination"
    } elseif ($action -match '^(?i:d)$') {
        $confirm = Read-Host "Type DELETE to remove published playlist '$($file.Name)' (source M3Us and collections are not affected) [0=Back]"; if ([string]$confirm -ceq '0') { return }
        if ($confirm -ceq 'DELETE') {
            Remove-Item -LiteralPath $file.FullName -Force
            $manifest=(Get-M3UManifestPath -M3UPath $file.FullName)
            if (Test-Path -LiteralPath $manifest) { Remove-Item -LiteralPath $manifest -Force }
            Write-Log "Deleted published Master Library output '$($file.FullName)'."
        }
    }
}

function Randomize-MasterLibrariesNow {
    $targets = @()
    $targets += @(Get-ChildItem -LiteralPath $PlaylistRoot -Filter '*Master-Library*.m3u' -File -ErrorAction SilentlyContinue)
    $targets += @(Get-ChildItem -LiteralPath $CommercialPlaylistRoot -Filter '*Master-Library*.m3u' -File -ErrorAction SilentlyContinue)
    if ($targets.Count -eq 0) { Write-Log 'No published Master Library playlists found to randomize.' 'WARN'; return }
    foreach ($file in $targets) {
        $entries = @(Read-M3UEntries -Paths @($file.FullName))
        if ($entries.Count -gt 1) { $entries = @($entries | Get-Random -Count $entries.Count) }
        $backup = Join-Path $MasterBackupRoot ($file.Name+'.'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff')+'.bak')
        Copy-Item -LiteralPath $file.FullName -Destination $backup -ErrorAction Stop
        Write-M3UFile -Path $file.FullName -Records $entries -Description ('Randomized Master Library; backup: '+$backup)
        Write-Log "Randomized published Master Library '$($file.Name)' ($($entries.Count) entries). Backup: $backup"
    }
}

function Resume-InterruptedImports {
    $checkpoints = @(Get-CheckpointFiles)
    $available = New-Object System.Collections.Generic.List[object]
    $terminalCount = 0
    $completeCount = 0
    $incompatibleCount = 0
    $unreadableCount = 0

    foreach ($file in $checkpoints) {
        try {
            $meta = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json

            # LEGACY_HORROR_TRAILERS_RESUME_DISCOVERY_V1
            # This exact legacy checkpoint is validated and adapted in memory only.
            $legacyTarget = $false
            if ($file.Name -ceq 'Commercial__horror_trailers_AND_mediatype_movies.checkpoint.json') {
                if ([string]$meta.query -cne '(horror trailers) AND mediatype:movies') {
                    throw 'Named legacy Horror Trailers checkpoint has an unexpected query.'
                }

                $legacyIds = @($meta.identifiers)
                $legacyRecords = @($meta.records)
                $legacyCursor = [string]$meta.cursor

                if ($legacyIds.Count -ne 12000 -or
                    $legacyRecords.Count -ne 11623 -or
                    [int]$meta.page -ne 12 -or
                    $legacyCursor -cne 'W3siaWRlbnRpZmllclNvcnRlciI6InlvdXR1YmUtekRYNDRVNVJMelEifV0=') {
                    throw 'Legacy Horror Trailers checkpoint failed its expected count, page, or cursor checks.'
                }

                $decodedLegacyCursor = [Text.Encoding]::UTF8.GetString(
                    [Convert]::FromBase64String($legacyCursor)
                )
                $null = $decodedLegacyCursor | ConvertFrom-Json -ErrorAction Stop

                if ([string]$legacyIds[0] -cne 'turner_video_100388' -or
                    [string]$legacyIds[-1] -cne 'turner_video_222' -or
                    [string]$legacyRecords[-1].identifier -cne 'youtube-zDX44U5RLzQ') {
                    throw 'Legacy Horror Trailers checkpoint identifier boundary checks failed.'
                }

                $legacyBaseName = [regex]::Replace(
                    $file.Name, '\.checkpoint\.json$', ''
                )
                $legacySeenPath = Get-CheckpointArtifactPath -BaseName $legacyBaseName -Suffix '.seen.txt'
                $legacyRecordsPath = Get-CheckpointArtifactPath -BaseName $legacyBaseName -Suffix '.records.jsonl'

                if ((Test-Path -LiteralPath $legacySeenPath) -or
                    (Test-Path -LiteralPath $legacyRecordsPath)) {
                    throw 'Target Horror Trailers journals already exist; automatic legacy discovery was stopped to avoid a collision.'
                }

$legacyMeta = $meta
$meta = [pscustomobject]@{
query = [string]$legacyMeta.query
baseName = $legacyBaseName
outputDirectory = $CommercialSources
page = [int]$legacyMeta.page
status = 'running'
examinedCount = $legacyIds.Count
playableCount = $legacyRecords.Count
legacyFormat = $true
}
                $legacyTarget = $true
            }

            if ([string]::IsNullOrWhiteSpace([string]$meta.query) -or
                [string]::IsNullOrWhiteSpace([string]$meta.outputDirectory) -or
                [string]::IsNullOrWhiteSpace([string]$meta.baseName)) {
                $incompatibleCount++
                continue
            }

            if ([string]$meta.outputDirectory -notin @($ProgrammeSources,$CommercialSources)) {
                $incompatibleCount++
                continue
            }

            if ([string]$meta.status -eq 'terminal') {
                $terminalCount++
                continue
            }

            if ([string]$meta.status -eq 'complete') {
                $completeCount++
                continue
            }

            # Only recognized v1 Archive.org scraper checkpoints with the required
            # fields and an existing records journal can be offered for resumption.
            $recordsPath = Get-CheckpointArtifactPath -BaseName ([string]$meta.baseName) -Suffix '.records.jsonl'
            if (-not $legacyTarget -and -not (Test-Path -LiteralPath $recordsPath -PathType Leaf)) {
                $incompatibleCount++
                continue
            }

            $available.Add([pscustomobject]@{
                file = $file.FullName
                meta = $meta
            })
        }
        catch {
            $unreadableCount++
            Write-LogFileOnly "Unreadable checkpoint retained for manual inspection: $($file.FullName)" 'WARN'
        }
    }

    # Count older checkpoint JSON formats and partial manifests separately.
    # These are inventoried only; they are never automatically resumed.
    $legacyArtifactCount = 0
    foreach ($root in @($CheckpointRoot,$LegacyCheckpointRoot)) {
        if (Test-Path -LiteralPath $root -PathType Container) {
            $legacyFiles = @(
                Get-ChildItem -LiteralPath $root -File -Recurse -Force -ErrorAction SilentlyContinue |
                Where-Object {
                    ($_.Name -like '*.partial.manifest.json') -or
                    ($_.Extension -eq '.json' -and
                     $_.Name -notlike '*.checkpoint.json' -and
                     $_.Name -notlike '*.verification.json' -and
                     $_.Name -notlike '*.recovery-journal-verification.json')
                }
            )
            $legacyArtifactCount += $legacyFiles.Count
        }
    }

    Write-ArchiveHost ''
    Write-ArchiveHost 'CHECKPOINT INVENTORY' -ForegroundColor Cyan
    Write-ArchiveHost ("Recognized completed imports: {0}" -f $completeCount) -ForegroundColor Green
    Write-ArchiveHost ("Recognized terminal imports: {0}" -f $terminalCount) -ForegroundColor Yellow
    Write-ArchiveHost ("Compatible interrupted imports: {0}" -f $available.Count) -ForegroundColor Cyan
    Write-ArchiveHost ("Unrecognized/incompatible checkpoint files: {0}" -f $incompatibleCount) -ForegroundColor Yellow
    Write-ArchiveHost ("Legacy checkpoint/partial-manifest artifacts: {0}" -f $legacyArtifactCount) -ForegroundColor Yellow
    Write-ArchiveHost ("Unreadable checkpoint files: {0}" -f $unreadableCount) -ForegroundColor Red
    Write-ArchiveHost 'Legacy and incompatible files are preserved and are not offered for automatic resumption.'

    if ($available.Count -eq 0) {
        Write-ArchiveHost ''
        Write-ArchiveHost 'No compatible interrupted Archive.org imports are available to resume.' -ForegroundColor Yellow
        if ($terminalCount -gt 0) {
            Write-ArchiveHost ("{0} terminal checkpoint(s) can be examined using Recover terminal checkpoint (option 4)." -f $terminalCount) -ForegroundColor Cyan
        }
        if ($completeCount -gt 0) {
            Write-ArchiveHost ("{0} completed checkpoint(s) were skipped." -f $completeCount) -ForegroundColor Green
        }
        Write-Log 'Resume found no compatible interrupted imports; completed, terminal, legacy, and incompatible files were counted separately.' 'INFO'
        return
    }

    Write-ArchiveHost ''
    Write-ArchiveHost 'Saved compatible import checkpoints:'
    for ($i = 0; $i -lt $available.Count; $i++) {
        $m = $available[$i].meta
        Write-ArchiveHost ("{0}. [{1}] {2} | examined={3} playable={4}" -f ($i+1),$m.status,$m.query,$m.examinedCount,$m.playableCount)
    }

    $raw = Read-Host 'Select checkpoint number to resume (0=Back) [0=Back]'; if ([string]$raw -ceq '0') { return }
    $n = 0
    if (-not [int]::TryParse($raw,[ref]$n) -or $n -lt 1 -or $n -gt $available.Count) {
        return
    }

    $selected = $available[$n-1].meta
    $base = [string]$selected.baseName
    $outputDirectory = [string]$selected.outputDirectory

    if (-not (Test-Path -LiteralPath $outputDirectory -PathType Container)) {
        New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null
    }

    $type = if ($outputDirectory -eq $CommercialSources) {'Commercial'} else {'Programme'}
    $expectedCount = [long](Get-OptionalPropertyValue -Object $selected -Name 'expectedCount' -Default 0)
    $splitImport = ($outputDirectory -eq $ProgrammeSources)
    $operationLock = Enter-ManagerOperationLock

    try {
        if ($splitImport) {
            $result = Import-ScrapeApi -Query ([string]$selected.query) -OutputDirectory $outputDirectory -BaseName $base -ExpectedCount $expectedCount -SplitCommercials
        }
        else {
            $result = Import-ScrapeApi -Query ([string]$selected.query) -OutputDirectory $outputDirectory -BaseName $base -ExpectedCount $expectedCount
        }
    }
    finally {
        Exit-ManagerOperationLock -LockStream $operationLock
    }

    if ($result.programmePath) {
        $already = @($State.sources | Where-Object { $_.path -eq $result.programmePath })
        if ($already.Count -eq 0) {
            Add-Source -Name ([IO.Path]::GetFileNameWithoutExtension($result.programmePath)) -Type 'Programme' -Path $result.programmePath -Query ([string]$selected.query) -Count ([int]$result.programmeCount) -ExpectedCount $expectedCount -LanguageFilterEnabled $false -EndpointMode 'Scrape' -Refreshable $true
        }
    }

    if ($result.commercialPath) {
        $already = @($State.sources | Where-Object { $_.path -eq $result.commercialPath })
        if ($already.Count -eq 0) {
            Add-Source -Name ([IO.Path]::GetFileNameWithoutExtension($result.commercialPath)) -Type 'Commercial' -Path $result.commercialPath -Query ([string]$selected.query) -Count ([int]$result.commercialCount) -ExpectedCount 0 -LanguageFilterEnabled $false -EndpointMode 'Scrape' -Refreshable $true
        }
    }

    if (-not $result.programmePath -and -not $result.commercialPath) {
        $already = @($State.sources | Where-Object { $_.path -eq $result.path })
        if ($already.Count -eq 0) {
            Add-Source -Name $base -Type $type -Path $result.path -Query ([string]$selected.query) -Count ([int]$result.count) -ExpectedCount $expectedCount -LanguageFilterEnabled $false -EndpointMode 'Scrape' -Refreshable $true
        }
    }

    Write-Log "Resumed source import finalized. Programme=$($result.programmePath); Commercial=$($result.commercialPath); total playable=$($result.count)."
}

function Set-MasterLibraryLanguageFiltering {
    param($Library)
    if (@($State.masterLibraries).Count -eq 0) { Write-Log 'Create a Master Library before configuring its language filtering.' 'WARN'; return }
    for ($i=0; $i -lt $State.masterLibraries.Count; $i++) {
        $m=$State.masterLibraries[$i]
        $settings=$m.languageSettings
        if ($null -eq $settings) { $settings=[pscustomobject]@{mode='All available languages';selected=@()} }
        Write-ArchiveHost ("{0}. {1} | language mode={2} | selected={3}" -f ($i+1),$m.name,$settings.mode,(@($settings.selected) -join ', '))
    }
    if ($null -eq $Library) {
        $raw = Read-Host 'Select Master Library number to configure languages (0=Back) [0=Back]'; if ([string]$raw -ceq '0') { return }; $n=0
        if (-not [int]::TryParse($raw,[ref]$n) -or $n -lt 1 -or $n -gt $State.masterLibraries.Count) { return }
        $Library=$State.masterLibraries[$n-1]
    }
    $library=$Library
    $modes=@('English only','English plus selected languages','Selected languages only','All available languages','Exclude selected languages')
    Write-ArchiveHost 'Language filtering modes:'
    for($i=0;$i -lt $modes.Count;$i++){Write-ArchiveHost ("{0}. {1}" -f ($i+1),$modes[$i])}
    $currentMode=[string](Get-OptionalPropertyValue -Object $library.languageSettings -Name 'mode' -Default 'All available languages')
    $defaultIndex=[array]::IndexOf($modes,$currentMode)+1
    if($defaultIndex -lt 1){$defaultIndex=4}
    $choice=Read-Default 'Select language mode [0=Back]' ([string]$defaultIndex); if ([string]$choice -ceq '0') { return }; $choiceNumber=0
    if(-not [int]::TryParse($choice,[ref]$choiceNumber) -or $choiceNumber -lt 1 -or $choiceNumber -gt $modes.Count){return}
    $selected=@()
    if($modes[$choiceNumber-1] -in @('English plus selected languages','Selected languages only','Exclude selected languages')){
        $categories=@('English','French','Spanish','German','Japanese','Korean','Chinese','Portuguese','Russian','Dutch','Other/Unknown')
        $currentSelected=@(Get-OptionalPropertyValue -Object $library.languageSettings -Name 'selected' -Default @())
        Write-ArchiveHost 'Language categories:'
        for($i=0;$i -lt $categories.Count;$i++){$mark=if($categories[$i] -in $currentSelected){'[X]'}else{'[ ]'};Write-ArchiveHost ("{0}. {1} {2}" -f ($i+1),$mark,$categories[$i])}
        $rawSelection = Read-Host 'Enter category numbers separated by commas (blank=none; 0=Back) [0=Back]'; if ([string]$rawSelection -ceq '0') { return }
        foreach($part in ($rawSelection -split ',')){$x=0;if([int]::TryParse($part.Trim(),[ref]$x) -and $x -ge 1 -and $x -le $categories.Count){$selected+=$categories[$x-1]}}
    }
    $library.languageSettings=[pscustomobject]@{mode=$modes[$choiceNumber-1];selected=@($selected|Select-Object -Unique)}
    $library.status='stale'; Save-State
    Write-Log ("Saved language filter for Master Library '{0}': {1}; selected={2}. Source M3Us remain complete." -f $library.name,$library.languageSettings.mode,(@($library.languageSettings.selected)-join ', '))
    Invoke-UpdateHierarchy -MasterLibraryIds @($library.id)
}

function Manage-MasterLibraries {
    if (@($State.masterLibraries).Count -eq 0) { Write-Log 'No Master Libraries registered.' 'WARN'; return }
    for ($i=0; $i -lt $State.masterLibraries.Count; $i++) { $m=$State.masterLibraries[$i]; Write-ArchiveHost ("{0}. [{1}] {2} | sources={3} | status={4}" -f ($i+1),$m.type,$m.name,@($m.sourceIds).Count,$m.status) }
    $raw = Read-Host 'Select Master Library number to edit/rename/delete (0=Back) [0=Back]'; if ([string]$raw -ceq '0') { return }; $n=0
    if (-not [int]::TryParse($raw,[ref]$n) -or $n -lt 1 -or $n -gt $State.masterLibraries.Count) { return }
    $item=$State.masterLibraries[$n-1]; $action=Read-Default 'E=edit source membership, L=language filtering, R=rename, D=delete, B=rebuild [0=Back]' 'E'; if ([string]$action -ceq '0') { return }
    if ($action -match '^(?i:[ELRDB])$') { Show-ArchiveHelpDialog -Title ('Master Library Action - ' + $action) -Message (Get-ArchiveMenuHelp -Menu 'MasterManage' -Choice $action.ToUpperInvariant()) }
    if ($action -match '^(?i:r)$') { $new=Read-Host 'New Master Library name [0=Back]'; if ([string]$new -ceq '0') { return }; if (-not [string]::IsNullOrWhiteSpace($new)) { $item.name=$new.Trim(); Save-State; Write-Log 'Master Library renamed; output path remains stable.' } }
    elseif ($action -match '^(?i:e)$') { $ids=@(Select-SourceMembership -Type $item.type -CurrentIds @($item.sourceIds)); if ($ids.Count -eq 0) { Write-Log 'No sources selected; membership was not changed.' 'WARN'; return }; $item.sourceIds=$ids; $item.status='stale'; Save-State; Invoke-UpdateHierarchy -SourceIds @($item.sourceIds) }
    elseif ($action -match '^(?i:l)$') { Set-MasterLibraryLanguageFiltering -Library $item }
    elseif ($action -match '^(?i:b)$') { Invoke-UpdateHierarchy -SourceIds @($item.sourceIds) }
    elseif ($action -match '^(?i:d)$') { $confirm=Read-Host "Type DELETE to remove Master Library '$($item.name)' [0=Back]"; if ([string]$confirm -ceq '0') { return }; if ($confirm -ceq 'DELETE') { $dependent=@($State.profiles | Where-Object {$item.id -in @($_.masterLibraryIds)}); if ($dependent.Count) { Write-Log 'Cannot delete: profiles still depend on this Master Library.' 'WARN'; return }; $mergedDependents=@($State.mergedMasterLibraries | Where-Object {$item.id -in (@($_.programmeMasterLibraryIds)+@($_.commercialMasterLibraryIds))}); if ($mergedDependents.Count) { Write-Log ('Cannot delete: merged Master Libraries depend on this library: ' + (@($mergedDependents | ForEach-Object {$_.name}) -join ', ')) 'WARN'; return }; $State.masterLibraries=@($State.masterLibraries | Where-Object {$_.id -ne $item.id}); Save-State; Write-Log 'Master Library definition deleted; source M3Us were not changed.' } }
}

function Manage-Profiles {
    if (@($State.profiles).Count -eq 0) { Write-Log 'No profiles registered.' 'WARN'; return }
    for ($i=0; $i -lt $State.profiles.Count; $i++) { Write-ArchiveHost ("{0}. [{1}] {2}" -f ($i+1),$State.profiles[$i].type,$State.profiles[$i].name) }
    $raw = Read-Host 'Select profile number to edit/rename/delete (0=Back) [0=Back]'; if ([string]$raw -ceq '0') { return }; $n=0
    if (-not [int]::TryParse($raw,[ref]$n) -or $n -lt 1 -or $n -gt $State.profiles.Count) { return }
    $item=$State.profiles[$n-1]; $action=Read-Default 'E=edit Master Library membership, R=rename, D=delete, B=rebuild [0=Back]' 'E'; if ([string]$action -ceq '0') { return }
    if ($action -match '^(?i:[ERDB])$') { Show-ArchiveHelpDialog -Title ('Profile Action - ' + $action) -Message (Get-ArchiveMenuHelp -Menu 'ProfileManage' -Choice $action.ToUpperInvariant()) }
    if ($action -match '^(?i:r)$') { $new=Read-Host 'New profile name [0=Back]'; if ([string]$new -ceq '0') { return }; if (-not [string]::IsNullOrWhiteSpace($new)) { $item.name=$new.Trim(); Save-State; Write-Log 'Profile renamed.' } }
    elseif ($action -match '^(?i:e)$') { $libs=@($State.masterLibraries | Where-Object {$_.type -eq $item.type}); for($i=0;$i -lt $libs.Count;$i++){ $mark=if($libs[$i].id -in @($item.masterLibraryIds)){'[X]'}else{'[ ]'}; Write-ArchiveHost ("{0}. {1} {2}" -f ($i+1),$mark,$libs[$i].name) }; $rawSelection=Read-Host 'Enter complete Master Library selection (comma-separated; A=all; 0=Back) [0=Back]'; if ([string]$rawSelection -ceq '0') { return }; if([string]::IsNullOrWhiteSpace($rawSelection)){return}; $ids=@(); if($rawSelection.Trim() -ieq 'A'){$ids=@($libs|%{$_.id})}else{foreach($part in ($rawSelection -split ',')){$x=0;if([int]::TryParse($part.Trim(),[ref]$x)-and $x -ge 1 -and $x -le $libs.Count){$ids+=$libs[$x-1].id}}}; if($ids.Count){$item.masterLibraryIds=@($ids|Select-Object -Unique);$item.lastBuildStatus='stale';Save-State;Build-Profile -Profile $item} }
    elseif ($action -match '^(?i:b)$') { Build-Profile -Profile $item }
    elseif ($action -match '^(?i:d)$') { $confirm=Read-Host "Type DELETE to remove profile '$($item.name)' [0=Back]"; if ([string]$confirm -ceq '0') { return }; if($confirm -ceq 'DELETE'){$State.profiles=@($State.profiles|Where-Object{$_.id -ne $item.id});Save-State;Write-Log 'Profile deleted.'} }
}

function Publish-SelectedProfile {
    param([ValidateSet('Any','Programme','Commercial')][string]$Type='Any')
    $profiles=if ($Type -eq 'Any') { @($State.profiles) } else { @($State.profiles | Where-Object { $_.type -eq $Type }) }
    if ($profiles.Count -eq 0) { Write-Log "No $Type profiles are available to publish. Create a profile from one or more collections first." 'WARN'; return }
    for ($i=0; $i -lt $profiles.Count; $i++) { Write-ArchiveHost ("{0}. {1}" -f ($i+1),$profiles[$i].name) }
    $raw = Read-Host "Select $Type profile number to publish as a Master Library (0=Back) [0=Back]"; if ([string]$raw -ceq '0') { return }
    $n=0; if (-not [int]::TryParse($raw,[ref]$n) -or $n -lt 1 -or $n -gt $profiles.Count) { return }
    $profile=$profiles[$n-1]
    $directory=if ($profile.type -eq 'Commercial') {$CommercialPlaylistRoot} else {$PlaylistRoot}
    Publish-Profile -Profile $profile -Directory $directory
}

function Manage-SourceUpdates {
    if (@($State.sources).Count -eq 0) { Write-Log 'No registered sources are available to manage.' 'WARN'; return }
    do {
        Write-ArchiveHost "`n--- Source Update Management ---"
        for ($i=0; $i -lt $State.sources.Count; $i++) {
            $src=$State.sources[$i]
            if ($null -eq $src.PSObject.Properties['updateEnabled']) { $src | Add-Member -NotePropertyName updateEnabled -NotePropertyValue $true }
            $enabled=if ($src.updateEnabled) {'ENABLED'} else {'PAUSED'}
            Write-ArchiveHost ("{0}. [{1}] {2} | {3} | {4}" -f ($i+1),$src.type,$src.name,$enabled,$src.lastRefreshStatus)
        }
        Write-ArchiveHost '1 Enable/disable selected sources for scheduled updates'
        Write-ArchiveHost '2 Refresh selected sources now'
        Write-ArchiveHost '3 Enable all sources for scheduled updates'
        Write-ArchiveHost '4 Pause all sources for scheduled updates'
        Write-ArchiveHost '0 Back'
        $choice = Read-Host 'Select [0=Back]'; if ([string]$choice -ceq '0') { return }
        if ($choice -match '^[1-4]$') { Show-ArchiveHelpDialog -Title ('Source Update Management - Option ' + $choice) -Message (Get-ArchiveMenuHelp -Menu 'SourceUpdate' -Choice $choice) }
        if ($choice -in @('1','2')) {
            $raw = Read-Host 'Enter source numbers separated by commas (example: 1,3,4; 0=Back) [0=Back]'; if ([string]$raw -ceq '0') { return }
            if ([string]::IsNullOrWhiteSpace($raw)) { continue }
            $indexes=@(); $valid=$true
            foreach ($part in ($raw -split ',')) {
                $n=0
                if (-not [int]::TryParse($part.Trim(),[ref]$n) -or $n -lt 1 -or $n -gt $State.sources.Count) { $valid=$false; break }
                $indexes += ($n-1)
            }
            if (-not $valid) { Write-Log 'Invalid source selection; no changes made.' 'WARN'; continue }
            $selected=@($indexes | Select-Object -Unique | ForEach-Object { $State.sources[$_] })
            if ($choice -eq '1') {
                $mode=Read-Default 'E=enable scheduled updates, P=pause scheduled updates [0=Back]' 'E'; if ([string]$mode -ceq '0') { return }
                if ($mode -match '^(?i:e)$') { foreach ($src in $selected) { $src.updateEnabled=$true } }
                elseif ($mode -match '^(?i:p)$') { foreach ($src in $selected) { $src.updateEnabled=$false } }
                else { Write-Log 'Invalid choice; no changes made.' 'WARN'; continue }
                Save-State; Write-Log ("Updated scheduled-refresh selection for {0} source(s)." -f $selected.Count)
            } else {
                $ids=@($selected | ForEach-Object { [string]$_.id })
                Invoke-RefreshAllSources -SourceIds $ids
            }
        } elseif ($choice -eq '3') {
            foreach ($src in $State.sources) { $src.updateEnabled=$true }; Save-State; Write-Log 'All registered refreshable sources enabled for scheduled updates.'
        } elseif ($choice -eq '4') {
            foreach ($src in $State.sources) { $src.updateEnabled=$false }; Save-State; Write-Log 'All registered sources paused for scheduled updates.'
        } elseif ($choice -ne '0') { Write-ArchiveHost 'Invalid selection.' }
    } while ($choice -ne '0')
}

function Get-SourceDependencies {
    param($Source)
    $libraries = @($State.masterLibraries | Where-Object { [string]$Source.id -in @($_.sourceIds | ForEach-Object { [string]$_ }) })
    $libraryIds = @($libraries | ForEach-Object { [string]$_.id })
    $profiles = @($State.profiles | Where-Object { @($_.masterLibraryIds | ForEach-Object { [string]$_ }) | Where-Object { $_ -in $libraryIds } })
    $profileIds = @($profiles | ForEach-Object { [string]$_.id })
    $channels = @($State.channels | Where-Object { ([string]$_.programmeProfileId -in $profileIds) -or (@($_.commercialProfileIds | ForEach-Object { [string]$_ } | Where-Object { $_ -in $profileIds }).Count -gt 0) })
    return [pscustomobject]@{libraries=$libraries;profiles=$profiles;channels=$channels}
}
function Select-SourceNumbers {
    param([string]$Prompt='Enter source numbers separated by commas (0=Back)')
    for ($i=0; $i -lt @($State.sources).Count; $i++) { $src=$State.sources[$i]; $paused=if($src.updateEnabled){'ACTIVE'}else{'PAUSED'}; $included=if($src.included -ne $false){'INCLUDED'}else{'EXCLUDED'}; Write-ArchiveHost ("{0}. [{1}] {2} | {3} entries | {4} | {5}" -f ($i+1),$src.type,$src.name,$src.itemCount,$paused,$included) }
    $raw = Read-Host ($Prompt + ' [0=Back]'); if ([string]$raw -ceq '0') { return }
    if ([string]::IsNullOrWhiteSpace($raw)) { return @() }
    $selected=@(); foreach($part in ($raw -split ',')){ $n=0; if(-not [int]::TryParse($part.Trim(),[ref]$n) -or $n -lt 1 -or $n -gt @($State.sources).Count){Write-Log 'Invalid selection; no changes made.' 'WARN';return @()}; $selected += $State.sources[$n-1] }
    return @($selected | Sort-Object id -Unique)
}
function Set-IndividualSourceSchedules {
    $sel=Select-SourceNumbers -Prompt 'Select sources to configure (comma-separated; 0=Back)'
    foreach($src in $sel){
        $freq=Read-Default "Schedule for $($src.name): D=Daily, W=Weekly, M=Monthly, P=Manual [0=Back]" 'W'; if ([string]$freq -ceq '0') { return }
        switch($freq.ToUpperInvariant()){
            'D' {$src.scheduleFrequency='Daily';$src.scheduleEnabled=$true}
            'W' {$src.scheduleFrequency='Weekly';$src.scheduleEnabled=$true}
            'M' {$src.scheduleFrequency='Monthly';$src.scheduleEnabled=$true}
            'P' {$src.scheduleFrequency='Manual';$src.scheduleEnabled=$false}
            default {Write-Log 'Invalid schedule choice; source left unchanged.' 'WARN'}
        }
    }
    Save-State
    Write-Log 'Individual source schedules saved. The Windows scheduled task dispatches daily and refreshes only sources due under their saved frequency.'
}

function Review-ClassificationFiles {
    $files=@(@(Get-ChildItem -LiteralPath $ReviewRoot -Filter '*.review.jsonl' -File -ErrorAction SilentlyContinue) + @(Get-ChildItem -LiteralPath $LegacyReviewRoot -Filter '*.review.jsonl' -File -ErrorAction SilentlyContinue) + @(Get-ChildItem -LiteralPath $CheckpointRoot -Filter '*.review.jsonl' -File -ErrorAction SilentlyContinue) + @(Get-ChildItem -LiteralPath $LegacyCheckpointRoot -Filter '*.review.jsonl' -File -ErrorAction SilentlyContinue) | Sort-Object LastWriteTime -Descending | Select-Object -Unique)
    if(-not $files.Count){Write-ArchiveHost 'No uncertain classification records are waiting for review.';return}
    for($i=0;$i -lt $files.Count;$i++){Write-ArchiveHost ("{0}. {1} | {2} bytes | {3}" -f ($i+1),$files[$i].Name,$files[$i].Length,$files[$i].LastWriteTime)}
    $raw = Read-Host 'Select review file number (0=Back) [0=Back]'; if ([string]$raw -ceq '0') { return };$n=0
    if(-not [int]::TryParse($raw,[ref]$n) -or $n -lt 1 -or $n -gt $files.Count){return}
    $file=$files[$n-1];if(-not $file.FullName.StartsWith(($ReviewRoot.TrimEnd('\')+'\'),[StringComparison]::OrdinalIgnoreCase)){$legacyCopy=Join-Path $ReviewRoot $file.Name;if(Test-Path -LiteralPath $legacyCopy){$legacyCopy=Join-Path $ReviewRoot (([IO.Path]::GetFileNameWithoutExtension($file.Name))+'_'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'.review.jsonl')};Copy-Item -LiteralPath $file.FullName -Destination $legacyCopy -ErrorAction Stop;$file=Get-Item -LiteralPath $legacyCopy};$reviewBackup=Join-Path $MasterBackupRoot ('review\'+$file.Name+'.'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'.bak');$reviewBackupDir=Split-Path -Parent $reviewBackup;if(-not(Test-Path -LiteralPath $reviewBackupDir)){New-Item -ItemType Directory -Path $reviewBackupDir -Force|Out-Null};Copy-Item -LiteralPath $file.FullName -Destination $reviewBackup -ErrorAction Stop;$programme=New-Object System.Collections.Generic.List[object];$commercial=New-Object System.Collections.Generic.List[object];$remaining=New-Object System.Collections.Generic.List[string]
    foreach($line in (Get-Content -LiteralPath $file.FullName -Encoding UTF8)){
        if([string]::IsNullOrWhiteSpace($line)){continue}
        try{$record=$line|ConvertFrom-Json}catch{$remaining.Add($line);continue}
        Write-ArchiveHost "`nTitle: $($record.title)`nIdentifier: $($record.identifier)`nReason: $($record.classificationReason)`nDescription: $($record.description)"
        $decision=Read-Default 'P=Programme, C=Commercial, S=leave for later, Q=finish review [0=Back]' 'S'; if ([string]$decision -ceq '0') { return }
        if($decision -match '^(?i:P)$'){$record.classification='Programme';$programme.Add($record)}
        elseif($decision -match '^(?i:C)$'){$record.classification='Commercial';$commercial.Add($record)}
        elseif($decision -match '^(?i:Q)$'){$remaining.Add($line);break}
        else{$remaining.Add($line)}
    }
    $queryBase=[IO.Path]::GetFileNameWithoutExtension($file.Name)
    if($programme.Count){$out=Get-UniqueOutputPath -Directory $ProgrammeExtractRoot -BaseName ('Reviewed_Programme_'+$queryBase) -Extension '.m3u';Write-M3UFile -Path $out -Records $programme.ToArray() -Description 'Manually reviewed Archive.org programme records';Add-Source -Name ([IO.Path]::GetFileNameWithoutExtension($out)) -Type Programme -Path $out -Query ('Manual review: '+$queryBase) -Count $programme.Count -EndpointMode 'ManualReview' -Refreshable $false;Write-Log "Saved $($programme.Count) manually reviewed Programme records: $out"}
    if($commercial.Count){$out=Get-UniqueOutputPath -Directory $CommercialExtractRoot -BaseName ('Reviewed_Commercial_'+$queryBase) -Extension '.m3u';Write-M3UFile -Path $out -Records $commercial.ToArray() -Description 'Manually reviewed Archive.org commercial records';Add-Source -Name ([IO.Path]::GetFileNameWithoutExtension($out)) -Type Commercial -Path $out -Query ('Manual review: '+$queryBase) -Count $commercial.Count -EndpointMode 'ManualReview' -Refreshable $false;Write-Log "Saved $($commercial.Count) manually reviewed Commercial records: $out"}
    if($remaining.Count){Set-Content -LiteralPath $file.FullName -Value $remaining.ToArray() -Encoding UTF8}else{Remove-Item -LiteralPath $file.FullName -Force}
    Write-Log ("Classification review complete. Programme={0}; Commercial={1}; still pending={2}." -f $programme.Count,$commercial.Count,$remaining.Count)
}

function Manage-Sources {
    do {
        Write-ArchiveHost "`n--- Source Management ---`n1 View all registered sources`n2 Pause / resume scheduled updates`n3 Include / exclude sources from future Master Libraries`n4 Refresh selected sources now`n5 Permanently remove / unregister sources`n6 Review uncertain classifications`n7 Configure individual source schedules`n0 Back"
        $choice = Read-Host 'Select [0=Back]'; if ([string]$choice -ceq '0') { return }
        if ($choice -match '^[1-7]$') { Show-ArchiveHelpDialog -Title ('Source Management - Option ' + $choice) -Message (Get-ArchiveMenuHelp -Menu 'SourceManage' -Choice $choice) }
        switch($choice){
            '1' { if(@($State.sources).Count -eq 0){Write-ArchiveHost 'No sources registered.'} else { for($i=0;$i -lt $State.sources.Count;$i++){ $x=$State.sources[$i]; Write-ArchiveHost ("{0}. [{1}] {2} | Query={3} | Items={4} | Scheduled={5} | Included={6}`n   {7}" -f ($i+1),$x.type,$x.name,$x.query,$x.itemCount,$x.updateEnabled,$x.included,$x.path) } } }
            '2' { $sel=Select-SourceNumbers; if($sel.Count){$mode=Read-Default 'E=enable scheduled updates, P=pause scheduled updates [0=Back]' 'P'; if ([string]$mode -ceq '0') { return }; if($mode -match '^(?i:E)$'){foreach($x in $sel){$x.updateEnabled=$true}} elseif($mode -match '^(?i:P)$'){foreach($x in $sel){$x.updateEnabled=$false}} else {Write-Log 'Invalid choice; no changes made.' 'WARN';continue};Save-State;Write-Log ("Updated pause state for {0} source(s)." -f $sel.Count)} }
            '3' { $sel=Select-SourceNumbers; if($sel.Count){$mode=Read-Default 'I=include for future Master Libraries, X=exclude from future Master Libraries [0=Back]' 'X'; if ([string]$mode -ceq '0') { return }; if($mode -match '^(?i:I)$'){foreach($x in $sel){$x.included=$true}} elseif($mode -match '^(?i:X)$'){foreach($x in $sel){$x.included=$false}} else {Write-Log 'Invalid choice; no changes made.' 'WARN';continue};Save-State;Write-Log ("Updated future library inclusion for {0} source(s). Existing Master Libraries are not changed." -f $sel.Count)} }
            '4' { $sel=Select-SourceNumbers; if($sel.Count){Invoke-RefreshAllSources -SourceIds @($sel|ForEach-Object{[string]$_.id})} }
            '5' {
                $sel=Select-SourceNumbers; foreach($x in $sel){
                    $deps=Get-SourceDependencies -Source $x
                    Write-ArchiveHost "`nSOURCE: $($x.name)`nType: $($x.type)`nQuery: $($x.query)`nItems: $($x.itemCount)`nFile: $($x.path)"
                    Write-ArchiveHost ("Dependencies: {0} Master Libraries, {1} Profiles, {2} Channels" -f $deps.libraries.Count,$deps.profiles.Count,$deps.channels.Count) -ForegroundColor Yellow
                    foreach($d in $deps.libraries){Write-ArchiveHost "  Master Library: $($d.name)"}; foreach($d in $deps.profiles){Write-ArchiveHost "  Profile: $($d.name)"}; foreach($d in $deps.channels){Write-ArchiveHost "  Channel: $($d.name)"}
                    Write-ArchiveHost 'P=permanently unregister only; D=unregister and delete source M3U/checkpoint after backup; anything else cancels.'
                    $action = Read-Host 'Removal action [0=Back]'; if ([string]$action -ceq '0') { return }
                    if($action -notin @('P','D')){Write-ArchiveHost 'Cancelled; source unchanged.';continue}
                    $confirm = Read-Host "Type REMOVE $($x.id) to confirm this exact source [0=Back]"; if ([string]$confirm -ceq '0') { return }
                    if($confirm -cne ('REMOVE '+[string]$x.id)){Write-ArchiveHost 'Confirmation did not match; no changes made.';continue}
                    $stamp=Get-Date -Format 'yyyyMMdd-HHmmss'; $backupDir=Join-Path $ProjectRoot ('backups\source-removal\'+$stamp); New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
                    Copy-Item -LiteralPath $StateFile -Destination (Join-Path $backupDir 'manager-state.json') -ErrorAction Stop
                    if(Test-Path -LiteralPath $x.path){Copy-Item -LiteralPath $x.path -Destination (Join-Path $backupDir ([IO.Path]::GetFileName($x.path))) -ErrorAction Stop}
                    $checkpointBase=Get-SafeFileName ([string]$x.query); $checkpointFiles=@((Get-ChildItem -LiteralPath $CheckpointRoot -File -ErrorAction SilentlyContinue) + (Get-ChildItem -LiteralPath $LegacyCheckpointRoot -File -ErrorAction SilentlyContinue) | Where-Object { $_.Name -like ($checkpointBase+'.*') } | Sort-Object FullName -Unique); foreach($cf in $checkpointFiles){Copy-Item -LiteralPath $cf.FullName -Destination $backupDir -ErrorAction Stop}
                    $sourceId = [string]$x.id
                    $sourcePathFull = [IO.Path]::GetFullPath([string]$x.path)
                    $sharedPath = @($script:State.sources | Where-Object {
                        [string]$_.id -ne $sourceId -and
                        [IO.Path]::GetFullPath([string]$_.path) -eq $sourcePathFull
                    })
                    if($action -eq 'D' -and $sharedPath.Count -gt 0){
                        Write-Log 'The source M3U is also registered by another source record. File deletion and unregistration were refused; choose unregister-only if that is intended.' 'WARN'
                        continue
                    }
                    $sameQueryRemaining = @($script:State.sources | Where-Object {
                        [string]$_.id -ne $sourceId -and
                        (Get-NormalizedArchiveQuery -Query ([string]$_.query)) -eq (Get-NormalizedArchiveQuery -Query ([string]$x.query))
                    })

                    # Persist the unregister first, then verify the exact ID is absent
                    # from the on-disk state before performing optional file cleanup.
                    $script:State.sources = @($script:State.sources | Where-Object { [string]$_.id -ne $sourceId })
                    Save-State
                    $persistedState = Get-Content -LiteralPath $StateFile -Raw -Encoding UTF8 | ConvertFrom-Json
                    $stillRegistered = @($persistedState.sources | Where-Object { [string]$_.id -eq $sourceId })
                    if ($stillRegistered.Count -gt 0) {
                        throw "Source '$sourceId' still appears in the saved manager state after unregister. Backup retained at '$backupDir'; no source files were deleted."
                    }

                    if($action -eq 'D') {
                        if(Test-Path -LiteralPath $x.path -PathType Leaf){Remove-Item -LiteralPath $x.path -Force -ErrorAction Stop}
                        $manifest=(Get-M3UManifestPath -M3UPath ([string]$x.path))
                        if(Test-Path -LiteralPath $manifest -PathType Leaf){Remove-Item -LiteralPath $manifest -Force -ErrorAction Stop}
                        if($sameQueryRemaining.Count -eq 0) {
                            foreach($cf in $checkpointFiles){if(Test-Path -LiteralPath $cf.FullName -PathType Leaf){Remove-Item -LiteralPath $cf.FullName -Force -ErrorAction Stop}}
                        } else {
                            Write-Log ("Shared query checkpoints were preserved because {0} other source record(s) still use query '{1}'." -f $sameQueryRemaining.Count,$x.query) 'WARN'
                        }
                    }
                    Write-Log ("Source {0} (ID {1}) successfully removed from saved manager state. Backup: {2}. Dependent libraries were retained and may now require rebuilding." -f $x.name,$sourceId,$backupDir)
                }
            }
            '6' { Review-ClassificationFiles }
            '7' { Set-IndividualSourceSchedules }
            '0' {}
            default {Write-ArchiveHost 'Invalid selection.'}
        }
    } while($choice -ne '0')
}

function Manage-Channels {
    if (@($State.channels).Count -eq 0) {
        Write-Log 'No channels defined.' 'WARN'
        Write-ArchiveHost 'No channels have been created yet.' -ForegroundColor Yellow
        [void](Read-Host 'Press Enter to return to Channel Management')
        return
    }
    for ($i=0; $i -lt $State.channels.Count; $i++) { Write-ArchiveHost ("{0}. {1}" -f ($i+1),$State.channels[$i].name) }
    $raw = Read-Host 'Select channel number to rename/delete (0=Back) [0=Back]'; if ([string]$raw -ceq '0') { return }
    $n=0; if (-not [int]::TryParse($raw,[ref]$n) -or $n -lt 1 -or $n -gt $State.channels.Count) { return }
    $item=$State.channels[$n-1]; $action=Read-Default 'R=rename, D=delete [0=Back]' 'R'; if ([string]$action -ceq '0') { return }
    if ($action -match '^(?i:[RD])$') { Show-ArchiveHelpDialog -Title ('Channel Action - ' + $action) -Message (Get-ArchiveMenuHelp -Menu 'ChannelManage' -Choice $action.ToUpperInvariant()) }
    if ($action -match '^(?i:r)$') { $new=Read-Host 'New channel name [0=Back]'; if ([string]$new -ceq '0') { return }; if (-not [string]::IsNullOrWhiteSpace($new)) { $item.name=$new.Trim(); Save-State; Write-Log 'Channel renamed.' } }
    elseif ($action -match '^(?i:d)$') { $confirm=Read-Host "Type DELETE to remove channel '$($item.name)' [0=Back]"; if ([string]$confirm -ceq '0') { return }; if ($confirm -ceq 'DELETE') { $State.channels=@($State.channels | Where-Object {$_.id -ne $item.id}); Save-State; Write-Log 'Channel definition deleted; existing playlist files were not changed.' } }
}

function Restore-SourceBackup {
    if (@($State.sources).Count -eq 0) { Write-Log 'No registered sources are available for backup restoration.' 'WARN'; return }
    for ($i=0; $i -lt $State.sources.Count; $i++) { Write-ArchiveHost ("{0}. [{1}] {2}" -f ($i+1),$State.sources[$i].type,$State.sources[$i].name) }
    $raw = Read-Host 'Select source to restore (0=Back) [0=Back]'; if ([string]$raw -ceq '0') { return }
    $n=0; if (-not [int]::TryParse($raw,[ref]$n) -or $n -lt 1 -or $n -gt $State.sources.Count) { return }
    $source=$State.sources[$n-1]
    $base=[IO.Path]::GetFileName([string]$source.path)
    $backups=@(Get-ChildItem -LiteralPath $BackupRoot -Filter ($base+'.*.bak') -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)
    if ($backups.Count -eq 0) { Write-Log "No source-refresh backups found for '$base'." 'WARN'; return }
    for ($i=0; $i -lt $backups.Count; $i++) { Write-ArchiveHost ("{0}. {1} | {2}" -f ($i+1),$backups[$i].Name,$backups[$i].LastWriteTime) }
    $backupRaw = Read-Host 'Select backup number (0=Back) [0=Back]'; if ([string]$backupRaw -ceq '0') { return }
    $b=0; if (-not [int]::TryParse($backupRaw,[ref]$b) -or $b -lt 1 -or $b -gt $backups.Count) { return }
    $selected=$backups[$b-1]
    $header=Get-Content -LiteralPath $selected.FullName -TotalCount 1 -Encoding UTF8
    if ($header -ne '#EXTM3U') { throw 'Selected backup failed M3U header validation; current source was not changed.' }
    $confirm = Read-Host "Type RESTORE to replace '$($source.path)' with '$($selected.Name)' [0=Back]"; if ([string]$confirm -ceq '0') { return }
    if ($confirm -cne 'RESTORE') { Write-Log 'Source backup restore cancelled.' 'WARN'; return }
    $safety=Join-Path $BackupRoot ($base+'.pre-restore.'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff')+'.bak')
    Copy-Item -LiteralPath ([string]$source.path) -Destination $safety -ErrorAction Stop
    Copy-Item -LiteralPath $selected.FullName -Destination ([string]$source.path) -Force -ErrorAction Stop
    $backupManifest=$selected.FullName+'.manifest.json'
    $sourceManifest=(Get-M3UManifestExistingPath -M3UPath ([string]$source.path))
    if (Test-Path -LiteralPath $backupManifest) { Copy-Item -LiteralPath $backupManifest -Destination $sourceManifest -Force }
    Write-Log "Restored source '$($source.name)' from '$($selected.Name)'. Pre-restore safety copy: $safety"
}

function Show-CheckpointStatus {
    $files=@(Get-CheckpointFiles)
    if ($files.Count -eq 0) { Write-ArchiveHost 'No import checkpoints found.'; return }
    foreach ($file in $files) {
        try { $m=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json; Write-ArchiveHost ("[{0}] {1} | examined={2} playable={3} | {4}" -f $m.status,$m.query,$m.examinedCount,$m.playableCount,$file.Name) }
        catch { Write-ArchiveHost ("[UNREADABLE] {0}" -f $file.Name) }
    }
}

function Show-RecentLogs {
    $latest=Get-ChildItem -LiteralPath $LogRoot -Filter '*.log' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($null -eq $latest) { Write-ArchiveHost 'No manager logs found.'; return }
    Write-ArchiveHost "Latest log: $($latest.FullName)"
    Get-Content -LiteralPath $latest.FullName -Tail 30 -Encoding UTF8
}

function Show-SystemDiagnostics {
    # Keep each diagnostic independent so one unavailable path/property cannot
    # abort the view and send the user back to the menu without an explanation.
    Write-ArchiveHost ''
    Write-ArchiveHost '========== SYSTEM DIAGNOSTICS ==========' -ForegroundColor Cyan

    try {
        Write-ArchiveHost ("PowerShell: {0}" -f $PSVersionTable.PSVersion)
    } catch {
        Write-ArchiveHost ("PowerShell version check failed: {0}" -f $_.Exception.Message) -ForegroundColor Yellow
    }

    try {
        Write-ArchiveHost ("Project root: {0}" -f $ProjectRoot)
        Write-ArchiveHost ("Project root exists: {0}" -f (Test-Path -LiteralPath $ProjectRoot -ErrorAction Stop))
    } catch {
        Write-ArchiveHost ("Project root check failed: {0}" -f $_.Exception.Message) -ForegroundColor Yellow
    }

    try {
        $drive = Get-PSDrive -Name D -ErrorAction Stop
        if ($null -ne $drive -and $null -ne $drive.PSObject.Properties['Free'] -and $null -ne $drive.Free) {
            Write-ArchiveHost ("D: free space (GB): {0:N1}" -f ($drive.Free / 1GB))
        } else {
            Write-ArchiveHost 'D: drive exists, but free-space information is unavailable.'
        }
    } catch {
        Write-ArchiveHost ("D: drive check failed: {0}" -f $_.Exception.Message) -ForegroundColor Yellow
    }

    try {
        Write-ArchiveHost ("Runtime source exists: {0}" -f (Test-Path -LiteralPath $RuntimePath -ErrorAction Stop))
    } catch {
        Write-ArchiveHost ("Runtime source check failed: {0}" -f $_.Exception.Message) -ForegroundColor Yellow
    }

    try {
        Write-ArchiveHost ("Manager state exists: {0}" -f (Test-Path -LiteralPath $StateFile -ErrorAction Stop))
    } catch {
        Write-ArchiveHost ("Manager state check failed: {0}" -f $_.Exception.Message) -ForegroundColor Yellow
    }

    try {
        $checkpointCount = @(Get-CheckpointFiles).Count
        Write-ArchiveHost ("Checkpoint files: {0}" -f $checkpointCount)
    } catch {
        Write-ArchiveHost ("Checkpoint scan failed: {0}" -f $_.Exception.Message) -ForegroundColor Yellow
    }

    try {
        $backupCount = @(Get-ChildItem -LiteralPath $BackupRoot -Filter '*.bak' -File -ErrorAction SilentlyContinue).Count
        Write-ArchiveHost ("Source refresh backups: {0}" -f $backupCount)
    } catch {
        Write-ArchiveHost ("Source refresh backup scan failed: {0}" -f $_.Exception.Message) -ForegroundColor Yellow
    }

    Write-ArchiveHost ''
    [void](Read-Host 'Press Enter to return to System menu')
}

function Refresh-MasterLibrarySources {
    $libraries=@($State.masterLibraries)
    if ($libraries.Count -eq 0) { Write-Log 'No Master Libraries exist yet. Create a Master Library first.' 'WARN'; return }
    for ($i=0; $i -lt $libraries.Count; $i++) {
        Write-ArchiveHost ("{0}. [{1}] {2} | selected sources: {3}" -f ($i+1),$libraries[$i].type,$libraries[$i].name,@($libraries[$i].sourceIds).Count)
    }
    $raw = Read-Host 'Select Master Library number (0=Back) [0=Back]'; if ([string]$raw -ceq '0') { return }
    $n=0
    if (-not [int]::TryParse($raw,[ref]$n) -or $n -lt 1 -or $n -gt $libraries.Count) { return }
    $library=$libraries[$n-1]
    $sources=@($State.sources | Where-Object { $_.id -in @($library.sourceIds) })
    if ($sources.Count -eq 0) { Write-Log "Master Library '$($library.name)' has no registered source members." 'WARN'; return }
    Write-ArchiveHost "Sources belonging to '$($library.name)':"
    for ($i=0; $i -lt $sources.Count; $i++) {
        $enabled=if ($sources[$i].updateEnabled) {'scheduled'} else {'paused'}
        Write-ArchiveHost ("{0}. [{1}] {2} | {3}" -f ($i+1),$sources[$i].type,$sources[$i].name,$enabled)
    }
    Write-ArchiveHost 'Enter source numbers separated by commas, A=all sources in this Master Library, 0=Back.'
    $selection = Read-Host 'Sources to refresh now [0=Back]'; if ([string]$selection -ceq '0') { return }
    if ([string]::IsNullOrWhiteSpace($selection)) { return }
    if ($selection.Trim() -ieq 'A') { $selected=$sources }
    else {
        $indexes=@(); $valid=$true
        foreach ($part in ($selection -split ',')) {
            $index=0
            if (-not [int]::TryParse($part.Trim(),[ref]$index) -or $index -lt 1 -or $index -gt $sources.Count) { $valid=$false; break }
            $indexes += ($index-1)
        }
        if (-not $valid) { Write-Log 'Invalid source selection; no sources were refreshed.' 'WARN'; return }
        $selected=@($indexes | Select-Object -Unique | ForEach-Object { $sources[$_] })
    }
    $ids=@($selected | ForEach-Object { [string]$_.id })
    Write-Log ("Refreshing {0} selected source(s) from Master Library '{1}'. Any other Master Libraries using those sources will also be rebuilt." -f $ids.Count,$library.name)
    Invoke-RefreshAllSources -SourceIds $ids
}


# Windows dialog help. These dialogs are used only by the interactive menus;
# scheduled and command-line runs never call them.
function Show-ArchiveHelpDialog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$Title,
        [Parameter(Mandatory=$true)][string]$Message
    )

    $displayMessage = $Message.Replace('`r`n', [Environment]::NewLine)

    Write-ArchiveHost ""
    Write-ArchiveHost ("========== {0} ==========" -f $Title) -ForegroundColor Cyan
    Write-ArchiveHost $displayMessage -ForegroundColor Gray
    Write-ArchiveHost ""
}

function Get-ArchiveMenuHelp {
    param([string]$Menu,[string]$Choice)
    $key = "$Menu|$Choice"
    $help = @{
        'Main|1' = 'LARGE M3U SOURCE MANAGEMENT`r`nImport a complete Archive.org search into source M3Us, register an existing M3U, resume or recover an import, and manage registered sources. Original source M3Us are preserved in the archive. Network activity occurs only when an import or refresh option is selected.'
        'Main|2' = 'PROGRAMME AND COMMERCIAL MASTER LIBRARIES`r`nCreate, manage, rebuild and refresh individual Programme and Commercial Master Libraries, and create multiple merged Programme + Commercial Master Libraries from selected component libraries. This does not issue a new Archive.org search.'
        'Main|3' = 'PROFILE MANAGEMENT`r`nCreate filtered sets from one or more Master Libraries. Profiles apply downstream genre, decade and custom-label rules; they do not modify the source M3Us or Master Libraries.'
        'Main|4' = 'CHANNEL MANAGEMENT`r`nDefine and maintain channels based on your available programme content, then publish channel playlists. Channel definitions are manager state; publishing writes playlist output.'
        'Main|5' = 'PUBLISH CHANNEL PLAYLISTS`r`nWrite or update operational channel M3U playlists from the current channel definitions. This is a publishing operation, not a source import or Master Library rebuild.'
        'Main|6' = 'RANDOMIZATION`r`nCreate randomized playback selections for Programme, Commercial, both, or published Master Libraries. This affects randomized output, not the original source M3Us.'
        'Main|7' = 'SCHEDULING AND AUTOMATION`r`nConfigure automatic source refresh and hierarchy updates, run updates manually, or inspect dependency and scheduler status. Scheduled tasks require Windows and the computer to be available at run time.'
        'Main|8' = 'LIVE PLAYBACK`r`nManage the local playback runtime integration and generate randomized playback selections. Runtime installation backs up the existing Python runtime and checks syntax; it does not restart or rebuild Docker.'
        'Main|9' = 'SYSTEM AND MAINTENANCE`r`nReview manager inventory, restore a source backup, inspect checkpoint recovery, view logs, run diagnostics, and check refresh and language settings. Read-only checks do not change library content.'
        'Source|1' = 'IMPORT ARCHIVE.ORG SEARCH`r`nEnter an Archive.org search URL or query. The manager discovers the search interpretation, imports the complete result set, and writes the full source M3U plus resumable support data. This uses the network and can take time. Existing M3Us are not overwritten.'
        'Source|2' = 'REGISTER EXISTING SOURCE M3U`r`nAdd an M3U already on disk to manager state so it can be selected when creating Master Libraries. Registration reads the file and records its path; it does not copy, move, or rewrite that M3U.'
        'Source|3' = 'RESUME INTERRUPTED IMPORT`r`nContinue an import from its saved checkpoint and journal. Network requests may be made for records not yet retrieved. Existing completed source outputs are preserved.'
        'Source|4' = 'RECOVER TERMINAL CHECKPOINT`r`nReconcile saved records and output counts from a completed or terminal checkpoint without starting a new scrape. This is intended for recovery after an interrupted finalization; it reads checkpoint data and may finalize missing output/metadata.'
        'Source|5' = 'SOURCE MANAGEMENT`r`nView registered sources, pause or resume updates, include or exclude sources from future Master Libraries, refresh eligible derived sources, inspect dependencies, and remove a source with confirmation and backup.'
        'Source|6' = 'SOURCE / UPDATER STATUS`r`nDisplay registered sources, counts, paths, refresh settings and hierarchy status. This is a read-only status view.'
        'Source|7' = 'AUTOMATIC PROXY LIBRARY`r`nDiscover public HTTP proxy candidates automatically, verify them against Archive.org, maintain a fastest-first queue and switch between working endpoints on connection failures. Direct connection remains available when no proxy passes testing.'
        'Master|1' = 'CREATE MASTER LIBRARY`r`nChoose Programme or Commercial, name the library, select registered source M3Us, and configure downstream language filtering. The new curated M3U is built under master_libraries; source M3Us remain unchanged.'
        'Master|2' = 'MANAGE MASTER LIBRARIES`r`nInspect and edit source membership, rename, delete, or rebuild an individual Master Library. Deleting a library affects that library and its manager record; review prompts carefully before confirming.'
        'Master|3' = 'REBUILD ALL MASTER LIBRARIES`r`nRecreate all Master Library outputs from their currently saved source membership and filters. This does not scrape Archive.org. Existing output protection and backup rules apply.'
        'Master|4' = 'REFRESH ALL REFRESHABLE SOURCES`r`nFetch updated records for eligible registered derived sources, validate their replacements, then cascade successful changes to dependent Master Libraries, profiles and channels. Original M3Us inside archived_large_M3Us are read-only and excluded.'
        'Master|5' = 'SELECT SOURCES FOR ONE MASTER LIBRARY`r`nChoose a Master Library and refresh one or more of its registered source members. Other dependent libraries and downstream profiles/channels using successfully refreshed sources may also be updated.'
        'Master|6' = 'SCHEDULED SOURCE ENABLE / PAUSE`r`nChoose which registered sources are eligible for scheduled refreshes. Pausing a source affects automatic refresh eligibility; it does not delete its M3U or remove it from existing libraries.'
        'Master|7' = 'MASTER LIBRARY LANGUAGE FILTER`r`nConfigure language filtering for an individual Master Library. Filtering is downstream: complete source M3Us remain intact and profiles inherit the filtered library content.'
        'Master|8' = 'MERGED PROGRAMME + COMMERCIAL MASTER LIBRARIES`r`nOpen the merged Master Library manager. Create multiple independent merged collections by selecting multiple Programme Master Libraries and multiple Commercial Master Libraries. Choose sequential or interleaved merge order; original component libraries are preserved.'
        'MergedMaster|1' = 'CREATE MERGED MASTER LIBRARY`r`nSelect one or more existing Programme Master Libraries and one or more existing Commercial Master Libraries. The manager creates a separate merged M3U under master_libraries and records component IDs so later hierarchy updates can rebuild it.'
        'MergedMaster|2' = 'MANAGE MERGED MASTER LIBRARIES`r`nEdit component membership, rename, rebuild or delete a merged collection. Deletion backs up the generated merged M3U first. Component Programme and Commercial Master Libraries are never deleted by this operation.'
        'MergedMaster|3' = 'REBUILD ALL MERGED MASTER LIBRARIES`r`nRebuild every merged collection from its currently selected Programme and Commercial Master Libraries. Missing or incomplete dependencies block that collection and preserve its last good output.'
        'Profile|1' = 'CREATE PROFILE`r`nCreate a Programme or Commercial profile by selecting one or more Master Libraries, then applying profile filters such as genre, decade or custom labels. The profile is a derived output; source and Master Library M3Us are not changed.'
        'Profile|2' = 'MANAGE PROFILES`r`nReview, edit, rename, delete or rebuild existing profiles. Rebuilding uses the currently selected Master Libraries and saved filters.'
        'Channel|1' = 'DEFINE PROGRAMME CHANNEL`r`nCreate a channel definition using available programme libraries/profiles and channel split rules such as genre, custom label, decade or decade groups. Defining a channel records its configuration; publish separately to write its playlist.'
        'Channel|2' = 'MANAGE CHANNELS`r`nReview, rename, edit or delete saved channel definitions. Changes to a definition do not publish a new operational playlist until you choose a publish action.'
        'Channel|3' = 'PUBLISH CHANNEL PLAYLISTS`r`nGenerate or update operational channel M3U files from saved channel definitions. This writes under channel-playlists; it does not alter the archived source M3Us.'
        'Publish|1' = 'PUBLISH / UPDATE OPERATIONAL CHANNEL PLAYLISTS`r`nGenerate the current channel playlist outputs from saved channel definitions. This writes operational M3Us under channel-playlists and does not modify source inventories.'
        'Random|1' = 'RANDOMIZE PROGRAMME NOW`r`nGenerate a randomized Programme playback selection using the available Programme output. Only randomized playback output is affected; source inventories remain unchanged.'
        'Random|2' = 'RANDOMIZE COMMERCIALS NOW`r`nGenerate a randomized Commercial playback selection. This does not change the original commercial source M3Us.'
        'Random|3' = 'RANDOMIZE BOTH NOW`r`nGenerate randomized Programme and Commercial playback selections in one operation. Original source and Master Library inventories are not rewritten.'
        'Random|4' = 'RANDOMIZE PUBLISHED MASTER LIBRARIES`r`nCreate randomized playback outputs for the published Master Libraries. This affects the randomized outputs, not the curated Master Library source files.'
        'Schedule|1' = 'SCHEDULE AUTOMATIC UPDATES`r`nRegister or update the Windows daily dispatcher. Each source has its own Daily, Weekly, Monthly or Manual setting; the dispatcher checks which sources are due and cascades successful updates to dependent libraries, profiles and channels.'
        'Schedule|2' = 'REFRESH SOURCES AND DEPENDENCIES NOW`r`nManually refresh all eligible registered sources, then rebuild dependent Master Libraries, profiles and channels for successful refreshes. Network activity occurs. Archived original source M3Us are excluded.'
        'Schedule|3' = 'UPDATE ENTIRE HIERARCHY WITHOUT SOURCE REFRESH`r`nRebuild Master Libraries, profiles and channels using existing local source M3Us. This does not contact Archive.org.'
        'Schedule|4' = 'UPDATER / DEPENDENCY STATUS`r`nShow scheduled task state, source schedules, last refresh results, and downstream dependency status. This is read-only.'
        'Live|1' = 'INSTALL / UPDATE RUNTIME CONTROLS`r`nBack up the existing Python runtime on D:, install the manager integration, and run a Python syntax check. It does not restart, rebuild or remount Docker. A separate explicit YES confirmation is required.'
        'Live|2' = 'RANDOMIZE PROGRAMME NOW`r`nGenerate a randomized Programme playback selection for the live playback workflow. Original source M3Us are not changed.'
        'Live|3' = 'RANDOMIZE COMMERCIALS NOW`r`nGenerate a randomized Commercial playback selection for the live playback workflow. Original source M3Us are not changed.'
        'Live|4' = 'RANDOMIZE BOTH NOW`r`nGenerate both Programme and Commercial randomized playback selections. This does not restart Docker.'
        'System|1' = 'MANAGER OVERVIEW`r`nShow counts, registered paths and current inventory for sources, Master Libraries, profiles and channels. Read-only.'
        'System|2' = 'RESTORE SOURCE FROM BACKUP`r`nSelect a backed-up source file and restore it through the manager''s confirmation flow. This writes a source M3U; verify the selected backup and destination before confirming.'
        'System|3' = 'CHECKPOINT / RECOVERY STATUS`r`nInspect saved import checkpoints and recovery information, including legacy checkpoint locations. Read-only.'
        'System|4' = 'RECENT LOG ENTRIES`r`nDisplay recent manager log messages to help diagnose imports, refreshes, rebuilds and errors. Read-only.'
        'System|5' = 'SYSTEM DIAGNOSTICS`r`nCheck expected project paths, manager files and runtime-related conditions. Diagnostics report status and do not intentionally modify operational playlists or Docker.'
        'System|6' = 'REFRESH STATUS`r`nDisplay source refresh eligibility, schedule state and last results, plus Master Library/profile hierarchy status. Read-only.'
        'System|7' = 'LANGUAGE SETTINGS`r`nDisplay the saved language-filter configuration for Master Libraries. Read-only.'
        'SourceManage|1' = 'VIEW REGISTERED SOURCES`r`nList source type, name, query, item count, update status, inclusion status and file path. Read-only.'
        'SourceManage|2' = 'PAUSE / RESUME SCHEDULED UPDATES`r`nSelect sources and enable or pause their automatic refresh eligibility. Their M3U files and existing Master Library membership are not deleted.'
        'SourceManage|3' = 'INCLUDE / EXCLUDE FROM FUTURE MASTER LIBRARIES`r`nControl whether selected sources are offered for future Master Library creation. This does not remove a source from a Master Library that already uses it.'
        'SourceManage|4' = 'REFRESH SELECTED SOURCES NOW`r`nFetch updates for selected eligible derived sources and update dependent hierarchy after successful validation. Network requests may occur; archived original M3Us remain excluded.'
        'SourceManage|5' = 'REMOVE / UNREGISTER SOURCES`r`nInspect dependencies and choose unregister-only or deletion after backup. Deletion requires typing the exact confirmation phrase. Review the dependency list carefully.'
        'SourceManage|6' = 'REVIEW UNCERTAIN CLASSIFICATIONS`r`nManually classify pending records as Programme or Commercial, or leave them pending. Confirmed decisions create reviewed outputs; unresolved records remain in the review queue.'
        'SourceManage|7' = 'CONFIGURE INDIVIDUAL SOURCE SCHEDULES`r`nSet Daily, Weekly, Monthly or Manual refresh behavior for selected sources. Manual disables automatic refresh for those sources.'
        'SourceUpdate|1' = 'ENABLE / DISABLE SELECTED SOURCES`r`nChoose sources and set their scheduled-update eligibility. This changes schedule state only, not their content.'
        'SourceUpdate|2' = 'REFRESH SELECTED SOURCES NOW`r`nFetch and validate updates for the selected source records. Successful refreshes cascade to dependent Master Libraries, profiles and channels.'
        'SourceUpdate|3' = 'ENABLE ALL SOURCES`r`nMark all registered sources as eligible for scheduled refresh. Their individual frequency and refreshability rules still apply.'
        'SourceUpdate|4' = 'PAUSE ALL SOURCES`r`nDisable scheduled refresh for every registered source. Existing source files and library outputs remain in place.'
        'Proxy|1' = 'ENABLE / DISABLE PROXY`r`nToggle use of the configured proxy for future Archive.org requests. Direct connection is the default when disabled.'
        'Proxy|2' = 'SET PROXY PROTOCOL`r`nChoose HTTP or HTTPS for the configured proxy endpoint. This does not test or enable the proxy by itself.'
        'Proxy|3' = 'ENTER PROXY ADDRESS AND PORT`r`nSave one proxy host and port. Saving new connection details disables the proxy until separately enabled and tested.'
        'Proxy|4' = 'DISCOVER AND TEST PROXIES NOW`r`nFetch fresh HTTP proxy candidates from ProxyScrape and GeoNode, test them against Archive.org, and save passing endpoints into the fastest-first working library. No manual proxy address is required.'
        'Proxy|5' = 'TEST CONFIGURED PROXY`r`nSend a test request through the currently configured proxy and save the test result. A failed test does not make the proxy safe or reliable.'
        'Proxy|8' = 'AUTOMATIC PROXY DISCOVERY`r`nToggle automatic discovery. When enabled, the manager fetches candidates at startup and refreshes the proxy library periodically during long imports. Only candidates that pass Archive.org Advanced Search and metadata tests enter the active queue.'
        'Proxy|9' = 'DETAILED PROXY DIAGNOSTICS`r`nReview provider counts, duplicate removal, verification pass/failure totals by stage, individual proxy failure messages, source metadata, active connection details and the persistent latest-run diagnostics report. This is a read-only view.'
        'MasterManage|E' = 'EDIT SOURCE MEMBERSHIP`r`nChange which registered source M3Us belong to this Master Library, then rebuild dependent outputs. Source M3Us themselves are not edited.'
        'MasterManage|L' = 'LANGUAGE FILTERING`r`nConfigure this Master Library downstream language filter. The complete source M3Us remain unchanged.'
        'MasterManage|R' = 'RENAME MASTER LIBRARY`r`nChange the library display name while retaining its existing output path and source membership.'
        'MasterManage|D' = 'DELETE MASTER LIBRARY DEFINITION`r`nRemove this Master Library record only after dependency checks and explicit confirmation. Source M3Us are not deleted; dependent profiles prevent deletion.'
        'MasterManage|B' = 'REBUILD MASTER LIBRARY`r`nRebuild this library from its current source membership and saved filters without a new Archive.org scrape.'
        'ProfileManage|E' = 'EDIT PROFILE MEMBERSHIP`r`nChoose which same-type Master Libraries feed this profile, then rebuild it. The Master Libraries themselves are not modified.'
        'ProfileManage|R' = 'RENAME PROFILE`r`nChange the profile name while retaining its existing profile definition.'
        'ProfileManage|D' = 'DELETE PROFILE`r`nRemove the profile definition after explicit confirmation. This does not delete its source M3Us or Master Libraries.'
        'ProfileManage|B' = 'REBUILD PROFILE`r`nRecreate this profile from its current Master Library membership and saved filters.'
        'ChannelManage|R' = 'RENAME CHANNEL`r`nChange the saved channel name. Existing published playlist files are not renamed automatically.'
        'ChannelManage|D' = 'DELETE CHANNEL DEFINITION`r`nRemove the saved channel definition after explicit confirmation. Existing published playlist files are left untouched.'
    }
    if ($help.ContainsKey($key)) { return $help[$key] }
    return 'This option opens the selected management function. Read its on-screen prompts carefully. Any operation that writes, refreshes, deletes or restores data should be reviewed before confirming; original archived source M3Us are intended to remain protected.'
}

function Show-SourceMenu {
        do {
        Clear-Host
        Write-ArchiveHost (@(
            '--- STEP 1: LARGE M3U SOURCE MANAGEMENT ---'
            'Import from Archive.org by default, configure custom HTTPS API providers, import HTTPS M3Us, register files, resume and manage source inventories.'
            ''
            '  Select Archive.org (default), configure a Custom API search provider, or import an HTTPS M3U.'

            '1 Import from Archive.org / Custom API / HTTPS M3U'
            ''
            '  Choose an existing M3U using the file picker; the original file is preserved.'

            '2 Register existing source M3U'
            ''
            '  Continue an import from its saved checkpoint.'

            '3 Resume interrupted import'
            ''
            '  Recover saved records without starting another scrape.'

            '4 Recover terminal checkpoint'
            ''
            '  View, pause, include, exclude, remove, refresh or review registered sources.'

            '5 Source Management'
            ''
            '  Review registered sources and updater status.'

            '6 Show source/updater status'
            ''
            '  Automatically discover, verify, rank and refresh working proxies for Archive.org requests.'

            '7 AUTOMATIC PROXY LIBRARY'
            ''
            '0 Back'
            ''
        ) -join "`n") -MenuSectionColor Cyan
        $c = Read-Host 'Select [0=Back]'; if ([string]$c -ceq '0') { return }
        if ($c -match '^[1-7]$') {
            Show-ArchiveHelpDialog -Title ('Source Menu - Option ' + $c) -Message (Get-ArchiveMenuHelp -Menu 'Source' -Choice $c)
        }
        switch ($c) {
            '1' {Import-ArchiveSource}
            '2' {Register-ExistingSource}
            '3' {Resume-InterruptedImports}
            '4' {Recover-TerminalImports}
            '5' {Manage-Sources}
            '6' {Show-Overview;Show-RefreshStatus}
            '7' {Set-ArchiveProxySettings}
            '0' {}
            default {Write-ArchiveHost 'Invalid selection.'}
        }
    } while ($c -ne '0')
}
function Show-MergedMasterMenu {
    do {
        Clear-Host
        Write-ArchiveHost (@(
            '--- MERGED PROGRAMME + COMMERCIAL MASTER LIBRARIES ---'
            'Create multiple independent merged Master Libraries from selected Programme and Commercial Master Libraries.'
            ''
            '  Combine multiple Programme Master Libraries with multiple Commercial Master Libraries.'
            '1 Create merged Master Library'
            ''
            '  Edit membership, rename, rebuild or safely delete a merged collection.'
            '2 Manage merged Master Libraries'
            ''
            '  Rebuild all merged collections from their current component libraries.'
            '3 Rebuild all merged Master Libraries'
            ''
            '0 Back'
            ''
        ) -join "`n") -MenuSectionColor Magenta
        $choice = Read-Host 'Select [0=Back]'; if ([string]$choice -ceq '0') { return }
        if ($choice -match '^[1-3]$') {
            Show-ArchiveHelpDialog -Title ('Merged Master Library Menu - Option ' + $choice) -Message (Get-ArchiveMenuHelp -Menu 'MergedMaster' -Choice $choice)
        }
        switch ($choice) {
            '1' { Create-MergedMasterLibrary }
            '2' { Manage-MergedMasterLibraries }
            '3' {
                foreach ($merged in @($State.mergedMasterLibraries)) {
                    try { Build-MergedMasterLibrary -Library $merged }
                    catch { $merged.status='failed: '+$_.Exception.Message; Save-State; Write-Log "Merged Master Library '$($merged.name)' rebuild failed: $($_.Exception.Message)" 'ERROR' }
                }
            }
            '0' {}
            default { Write-ArchiveHost 'Invalid selection.' }
        }
    } while ($choice -ne '0')
}

function Show-MasterMenu {
    do {
        Clear-Host
        Write-ArchiveHost (@(
            '--- STEP 2: PROGRAMME AND COMMERCIAL MASTER LIBRARIES ---'
            'Create, select, edit, rebuild and refresh curated Programme and Commercial Master Libraries. Merged Programme + Commercial collections are managed here too.'
            ''
            '  Select source M3Us and create an individual Programme or Commercial Master Library.'
            '1 Create Programme or Commercial Master Library'
            ''
            '  Edit source membership, rename, delete or rebuild an individual Master Library.'
            '2 Manage Programme and Commercial Master Libraries'
            ''
            '  Rebuild all individual Programme and Commercial Master Libraries.'
            '3 Rebuild all individual Master Libraries'
            ''
            '  Refresh eligible registered sources and update the dependent hierarchy.'
            '4 Refresh all refreshable sources'
            ''
            '  Choose a Master Library and select which of its sources to refresh.'
            '5 Refresh sources for one Master Library'
            ''
            '  Enable or pause sources for automatic updates.'
            '6 Manage scheduled source updates'
            ''
            '  Set language filtering separately for an individual Master Library.'
            '7 Configure Master Library language filtering'
            ''
            '  Create and manage multiple merged collections from multiple Programme and Commercial Master Libraries.'
            '8 Merged Programme + Commercial Master Libraries'
            ''
            '0 Back'
            ''
        ) -join "`n") -MenuSectionColor Magenta
        $c = Read-Host 'Select [0=Back]'; if ([string]$c -ceq '0') { return }
        if ($c -match '^[1-8]$') {
            Show-ArchiveHelpDialog -Title ('Master Menu - Option ' + $c) -Message (Get-ArchiveMenuHelp -Menu 'Master' -Choice $c)
        }
        switch ($c) {
            '1' {Create-MasterLibrary}
            '2' {Manage-MasterLibraries}
            '3' {Invoke-UpdateHierarchy -All}
            '4' {Invoke-RefreshAllSources}
            '5' {Refresh-MasterLibrarySources}
            '6' {Manage-SourceUpdates}
            '7' {Set-MasterLibraryLanguageFiltering}
            '8' {Show-MergedMasterMenu}
            '0' {}
            default {Write-ArchiveHost 'Invalid selection.'}
        }
    } while ($c -ne '0')
}

function Show-ProfileMenu {
        do {
        Clear-Host
        Write-ArchiveHost (@(
            '--- STEP 3: PROFILE MANAGEMENT ---'
            'Profiles combine one or more language-filtered Master Libraries and apply downstream genre, decade and custom-label filters.'
            ''
            '  Select one or more Master Libraries and configure Profile filters.'

            '1 Create Programme or Commercial Profile'
            ''
            '  Edit, rename, delete or rebuild existing Profiles.'

            '2 Manage Profiles'
            ''
            '0 Back'
            ''
        ) -join "`n") -MenuSectionColor Cyan
        $c = Read-Host 'Select [0=Back]'; if ([string]$c -ceq '0') { return }
        if ($c -match '^[1-2]$') {
            Show-ArchiveHelpDialog -Title ('Profile Menu - Option ' + $c) -Message (Get-ArchiveMenuHelp -Menu 'Profile' -Choice $c)
        }
        switch ($c) {
            '1' {Create-Profile}
            '2' {Manage-Profiles}
            '0' {}
            default {Write-ArchiveHost 'Invalid selection.'}
        }
    } while ($c -ne '0')
}

function Show-ChannelMenu {
        do {
        Clear-Host
        Write-ArchiveHost (@(
            '--- STEP 4: CHANNEL MANAGEMENT ---'
            'Define programme channels from your content and configure genre, decade, decade-group and custom-label splits.'
            ''
            '  Create a channel definition and select its content and split rules.'

            '1 Define Programme Channel'
            ''
            '  Review, rename or delete saved channel definitions.'

            '2 Manage Channels'
            ''
            '  Generate operational channel M3U playlists from saved definitions.'

            '3 Publish Channel Playlists'
            ''
            '0 Back'
            ''
        ) -join "`n") -MenuSectionColor Yellow
        $c = Read-Host 'Select [0=Back]'; if ([string]$c -ceq '0') { return }
        if ($c -match '^[1-3]$') {
            Show-ArchiveHelpDialog -Title ('Channel Menu - Option ' + $c) -Message (Get-ArchiveMenuHelp -Menu 'Channel' -Choice $c)
        }
        switch ($c) {
            '1' {Define-Channel}
            '2' {Manage-Channels}
            '3' {Publish-Channels}
            '0' {}
            default {Write-ArchiveHost 'Invalid selection.'}
        }
    } while ($c -ne '0')
}
function Show-PublishMenu {
        do {
        Clear-Host
        Write-ArchiveHost (@(
            '--- STEP 5: PUBLISH CHANNEL PLAYLISTS ---'
            'Publish operational channel playlists from saved channel definitions. Master Libraries are managed separately in Step 2.'
            ''
            '  Generate or update the channel M3U playlist files.'

            '1 Publish/update operational channel playlists'
            ''
            '0 Back'
            ''
        ) -join "`n") -MenuSectionColor DarkCyan
        $c = Read-Host 'Select [0=Back]'; if ([string]$c -ceq '0') { return }
        if ($c -match '^[1]$') {
            Show-ArchiveHelpDialog -Title ('Publish Menu - Option ' + $c) -Message (Get-ArchiveMenuHelp -Menu 'Publish' -Choice $c)
        }
        switch ($c) {
            '1' {Publish-Channels}
            '0' {}
            default {Write-ArchiveHost 'Invalid selection.'}
        }
    } while ($c -ne '0')
}

function Show-RandomizationMenu {
        do {
        Clear-Host
        Write-ArchiveHost (@(
            '--- RANDOMIZATION ---'
            'Generate randomized playback selections from your existing Programme, Commercial or published Master Library content.'
            ''
            '  Generate a randomized Programme playback selection.'

            '1 Randomize Programme Now'
            ''
            '  Generate a randomized Commercial playback selection.'

            '2 Randomize Commercials Now'
            ''
            '  Generate randomized Programme and Commercial selections.'

            '3 Randomize Both Now'
            ''
            '  Generate randomized outputs from published Master Libraries.'

            '4 Randomize published Master Libraries'
            ''
            '0 Back'
            ''
        ) -join "`n") -MenuSectionColor DarkYellow
        $c = Read-Host 'Select [0=Back]'; if ([string]$c -ceq '0') { return }
        if ($c -match '^[1-4]$') {
            Show-ArchiveHelpDialog -Title ('Random Menu - Option ' + $c) -Message (Get-ArchiveMenuHelp -Menu 'Random' -Choice $c)
        }
        switch ($c) {
            '1' {Randomize-PlaybackNow -Group Programme}
            '2' {Randomize-PlaybackNow -Group Commercial}
            '3' {Randomize-PlaybackNow -Group Both}
            '4' {Randomize-MasterLibrariesNow}
            '0' {}
            default {Write-ArchiveHost 'Invalid selection.'}
        }
    } while ($c -ne '0')
}
function Show-SchedulingMenu {
        do {
        Clear-Host
        Write-ArchiveHost (@(
            '--- SCHEDULING AND AUTOMATION ---'
            'Configure automatic source refreshes and dependent hierarchy updates, or run updates manually.'
            ''
            '  Configure the scheduled source refresh and update process.'

            '1 Schedule automatic source and hierarchy updates'
            ''
            '  Refresh eligible sources and update dependent outputs.'

            '2 Refresh sources and update dependent hierarchy now'
            ''
            '  Rebuild from local source M3Us without contacting Archive.org.'

            '3 Update entire hierarchy without source refresh'
            ''
            '  Review scheduled updates and dependency status.'

            '4 Show updater/dependency status'
            ''
            '0 Back'
            ''
        ) -join "`n") -MenuSectionColor White
        $c = Read-Host 'Select [0=Back]'; if ([string]$c -ceq '0') { return }
        if ($c -match '^[1-4]$') {
            Show-ArchiveHelpDialog -Title ('Schedule Menu - Option ' + $c) -Message (Get-ArchiveMenuHelp -Menu 'Schedule' -Choice $c)
        }
        switch ($c) {
            '1' {Register-SourceRefreshSchedule}
            '2' {Invoke-RefreshAllSources}
            '3' {Invoke-UpdateHierarchy -All}
            '4' {Show-RefreshStatus}
            '0' {}
            default {Write-ArchiveHost 'Invalid selection.'}
        }
    } while ($c -ne '0')
}
function Show-LiveMenu {
        do {
        Clear-Host
        Write-ArchiveHost (@(
            '--- LIVE PLAYBACK ---'
            'Manage runtime playback controls and create randomized playback selections. These options do not automatically restart or rebuild Docker.'
            ''
            '  Back up the runtime file and run its Python syntax check before updating.'

            '1 Install/update runtime playback controls'
            ''
            '  Generate a randomized Programme playback selection.'

            '2 Randomize Programme Now'
            ''
            '  Generate a randomized Commercial playback selection.'

            '3 Randomize Commercials Now'
            ''
            '  Generate randomized Programme and Commercial selections.'

            '4 Randomize Both Now'
            ''
            '0 Back'
            ''
        ) -join "`n") -MenuSectionColor DarkMagenta
        $c = Read-Host 'Select [0=Back]'; if ([string]$c -ceq '0') { return }
        if ($c -match '^[1-4]$') {
            Show-ArchiveHelpDialog -Title ('Live Menu - Option ' + $c) -Message (Get-ArchiveMenuHelp -Menu 'Live' -Choice $c)
        }
        switch ($c) {
            '1' {
                $confirm = Read-Host 'This backs up and updates the Python runtime on D: only. No Docker restart/rebuild. Type YES to continue [0=Back]'; if ([string]$confirm -ceq '0') { return }
                if ($confirm -ceq 'YES') {Install-LiveRuntimeIntegration}
            }
            '2' {Randomize-PlaybackNow -Group Programme}
            '3' {Randomize-PlaybackNow -Group Commercial}
            '4' {Randomize-PlaybackNow -Group Both}
            '0' {}
            default {Write-ArchiveHost 'Invalid selection.'}
        }
    } while ($c -ne '0')
}
function Show-LanguageMenu {
        do {
        Clear-Host
        Write-ArchiveHost (@(
            '--- LANGUAGE AND FILTERING SETTINGS ---'
            'Language filtering is configured separately for each Master Library.'
            ''
            '  Select a Master Library and configure its language rules.'

            '1 Configure a Master Library language filter'
            ''
            '  Review saved language-filter settings.'

            '2 Show Master Library language settings'
            ''
            '0 Back'
            ''
        ) -join "`n") -MenuSectionColor Magenta
        $c = Read-Host 'Select [0=Back]'; if ([string]$c -ceq '0') { return }
        switch ($c) {
            '1' {Set-MasterLibraryLanguageFiltering}
            '2' {Show-LanguageSettings}
            '0' {}
            default {Write-ArchiveHost 'Invalid selection.'}
        }
    } while ($c -ne '0')
}
function Show-SystemMenu {
        do {
        Clear-Host
        Write-ArchiveHost (@(
            '--- SYSTEM AND MAINTENANCE ---'
            'Inspect manager inventory, source backups, checkpoints, logs, diagnostics, refresh status and language settings.'
            ''
            '  Review registered sources, Master Libraries, Profiles and Channels.'

            '1 Manager overview'
            ''
            '  Select a source backup and follow the restore confirmation prompts.'

            '2 Restore source from backup'
            ''
            '  Inspect saved import checkpoints and recovery information.'

            '3 Checkpoint and recovery status'
            ''
            '  Review recent manager activity and errors.'

            '4 Recent log entries'
            ''
            '  Check project paths and manager/runtime-related conditions.'

            '5 System diagnostics'
            ''
            '  Review source refresh eligibility and hierarchy status.'

            '6 Show refresh status'
            ''
            '  Review saved Master Library language-filter settings.'

            '7 Show language settings'
            ''
            '0 Back'
            ''
        ) -join "`n") -MenuSectionColor Gray
        $c = Read-Host 'Select [0=Back]'; if ([string]$c -ceq '0') { return }
        if ($c -match '^[1-7]$') {
            Show-ArchiveHelpDialog -Title ('System Menu - Option ' + $c) -Message (Get-ArchiveMenuHelp -Menu 'System' -Choice $c)
        }
        switch ($c) {
            '1' {Show-Overview}
            '2' {Restore-SourceBackup}
            '3' {Show-CheckpointStatus}
            '4' {Show-RecentLogs}
            '5' {Show-SystemDiagnostics}
            '6' {Show-RefreshStatus}
            '7' {Show-LanguageSettings}
            '0' {}
            default {Write-ArchiveHost 'Invalid selection.'}
        }
        # Keep read-only System menu views visible until the user is ready to return.
        if ($c -in @('1','3','4','6','7')) {
            [void](Read-Host 'Press Enter to return to System menu')
        }
    } while ($c -ne '0')
}

function Show-Overview {
    Write-ArchiveHost ''
    Write-ArchiveHost "Sources: $(@($State.sources).Count)"
    foreach ($s in $State.sources) { Write-ArchiveHost "  [$($s.type)] $($s.name) | $($s.itemCount) entries | $($s.path)" }
    Write-ArchiveHost "Master Libraries: $(@($State.masterLibraries).Count)"
    Write-ArchiveHost "Merged Master Libraries: $(@($State.mergedMasterLibraries).Count)"
    foreach ($merged in @($State.mergedMasterLibraries)) { Write-ArchiveHost "  [Merged] $($merged.name) | Programme=$(@($merged.programmeMasterLibraryIds).Count) | Commercial=$(@($merged.commercialMasterLibraryIds).Count) | mode=$($merged.mergeMode) | entries=$($merged.itemCount) | status=$($merged.status)" }
    foreach ($m in $State.masterLibraries) { Write-ArchiveHost "  [$($m.type)] $($m.name) | sources=$(@($m.sourceIds).Count) | language=$($m.languageSettings.mode) | status=$($m.status)" }
    Write-ArchiveHost "Profiles: $(@($State.profiles).Count)"
    foreach ($p in $State.profiles) { Write-ArchiveHost "  [$($p.type)] $($p.name)" }
    Write-ArchiveHost "Channels: $(@($State.channels).Count)"
    foreach ($c in $State.channels) { Write-ArchiveHost "  $($c.name)" }
    Write-ArchiveHost ''
    Write-ArchiveHost "Programme source M3Us: $ProgrammeSources"
    Write-ArchiveHost "Commercial source M3Us: $CommercialSources"
    Write-ArchiveHost "Programme operational playlists: $PlaylistRoot"
    Write-ArchiveHost "Commercial operational playlists: $CommercialPlaylistRoot"
    Write-ArchiveHost "Programme Master Libraries: $ProgrammeMasterRoot"
    Write-ArchiveHost "Commercial Master Libraries: $CommercialMasterRoot"
    Write-ArchiveHost "Merged Master Libraries: $MergedMasterRoot"
    Write-ArchiveHost "Manager state: $StateFile"
}

function Enter-ManagerInstanceLock {
    $process = Get-Process -Id $PID -ErrorAction Stop
    $lockText = "PID={0}; ProcessStartUtc={1}; Started={2}" -f $PID,$process.StartTime.ToUniversalTime().ToString('o'),(Get-Date).ToString('o')
    for ($attempt=1; $attempt -le 2; $attempt++) {
        try {
            $stream = [System.IO.File]::Open($ManagerInstanceLockPath,[System.IO.FileMode]::CreateNew,[System.IO.FileAccess]::Write,[System.IO.FileShare]::Read)
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($lockText)
            $stream.Write($bytes,0,$bytes.Length)
            $stream.Flush()
            return $stream
        } catch {
            if (-not (Test-Path -LiteralPath $ManagerInstanceLockPath)) { throw }
            $existing = Get-Content -LiteralPath $ManagerInstanceLockPath -Raw -ErrorAction SilentlyContinue
            $pidMatch = [regex]::Match([string]$existing,'PID=(\d+)')
            $startMatch = [regex]::Match([string]$existing,'ProcessStartUtc=([^;]+)')
            $ownerPid = 0
            if ($pidMatch.Success) { [void][int]::TryParse($pidMatch.Groups[1].Value,[ref]$ownerPid) }
            $owner = if ($ownerPid -gt 0) { Get-Process -Id $ownerPid -ErrorAction SilentlyContinue } else { $null }
            $sameProcess = $false
            if ($null -ne $owner -and $startMatch.Success) {
                try {
                    $savedStart = [datetime]::Parse($startMatch.Groups[1].Value).ToUniversalTime()
                    $actualStart = $owner.StartTime.ToUniversalTime()
                    $sameProcess = ([Math]::Abs(($actualStart-$savedStart).TotalSeconds) -lt 2)
                } catch { $sameProcess = $false }
            }
            if ($sameProcess) {
                throw "Another Archive TV Source Library Manager window is already open (PID $ownerPid). Close that window before starting another. If it is unresponsive, close its PowerShell window; the stale lock will be recovered automatically after the process exits."
            }
            Remove-Item -LiteralPath $ManagerInstanceLockPath -Force -ErrorAction SilentlyContinue
        }
    }
    throw "Could not acquire the manager instance lock: $ManagerInstanceLockPath"
}

function Exit-ManagerInstanceLock {
    param($LockStream)
    if ($null -ne $LockStream) { try { $LockStream.Dispose() } catch { } }
    if (Test-Path -LiteralPath $ManagerInstanceLockPath) {
        $current = Get-Content -LiteralPath $ManagerInstanceLockPath -Raw -ErrorAction SilentlyContinue
        if ([string]$current -match ("PID={0}(?:;|$)" -f $PID)) {
            Remove-Item -LiteralPath $ManagerInstanceLockPath -Force -ErrorAction SilentlyContinue
        }
    }
}

function Enter-ManagerOperationLock {
    try {
        $stream = [System.IO.File]::Open($ManagerLockPath,[System.IO.FileMode]::CreateNew,[System.IO.FileAccess]::Write,[System.IO.FileShare]::Read)
        $bytes = [System.Text.Encoding]::UTF8.GetBytes(("PID={0}; Started={1}" -f $PID,(Get-Date).ToString('o')))
        $stream.Write($bytes,0,$bytes.Length); $stream.Flush()
        return $stream
    } catch {
        if (Test-Path -LiteralPath $ManagerLockPath) {
            $lockText = Get-Content -LiteralPath $ManagerLockPath -Raw -ErrorAction SilentlyContinue
            $pidMatch = [regex]::Match([string]$lockText,'PID=(\d+)')
            $ownerPid = 0
            if ($pidMatch.Success) { [void][int]::TryParse($pidMatch.Groups[1].Value,[ref]$ownerPid) }
            $owner = if ($ownerPid -gt 0) { Get-Process -Id $ownerPid -ErrorAction SilentlyContinue } else { $null }
            if ($ownerPid -gt 0 -and $null -eq $owner) {
                Remove-Item -LiteralPath $ManagerLockPath -Force -ErrorAction SilentlyContinue
                try {
                    $stream = [System.IO.File]::Open($ManagerLockPath,[System.IO.FileMode]::CreateNew,[System.IO.FileAccess]::Write,[System.IO.FileShare]::Read)
                    $bytes = [System.Text.Encoding]::UTF8.GetBytes(("PID={0}; Started={1}" -f $PID,(Get-Date).ToString('o')))
                    $stream.Write($bytes,0,$bytes.Length); $stream.Flush()
                    return $stream
                } catch { }
            }
        }
        throw "Another Archive TV import, refresh, or randomization operation appears to be running (lock: $ManagerLockPath). Wait for it to finish; do not start a second import window."
    }
}

function Exit-ManagerOperationLock {
    param($LockStream)
    if ($null -ne $LockStream) { try { $LockStream.Dispose() } catch {} }
    if (Test-Path -LiteralPath $ManagerLockPath) { Remove-Item -LiteralPath $ManagerLockPath -Force -ErrorAction SilentlyContinue }
}

function Get-EntriesForProfile {
    param($Profile)
    $all = New-Object System.Collections.Generic.List[object]
    $profilePath=[string](Get-OptionalPropertyValue -Object $Profile -Name 'path' -Default '')
    if (-not [string]::IsNullOrWhiteSpace($profilePath) -and (Test-Path -LiteralPath $profilePath -PathType Leaf)) {
        foreach ($entry in (Read-M3UEntries -Paths @($profilePath))) { $all.Add($entry) }
    }
    $seen=@{}; $unique=New-Object System.Collections.Generic.List[object]
    foreach ($entry in $all) { if (-not $seen.ContainsKey($entry.url)) { $seen[$entry.url]=$true; $unique.Add($entry) } }
    return $unique.ToArray()
}

function Get-ChannelSlug {
    param([string]$Name)
    $slug = [regex]::Replace(([string]$Name).ToLowerInvariant(),'[^a-z0-9]+','-').Trim('-')
    if ([string]::IsNullOrWhiteSpace($slug)) { $slug = 'channel' }
    return $slug
}

function Write-PlaybackControl {
    param([string]$ChannelSlug,[string]$Action,[string]$ProgrammePlaylist='',[string]$CommercialPlaylist='')
    $channelSystem = Join-Path (Join-Path $ProjectRoot 'system\channels') $ChannelSlug
    if (-not (Test-Path -LiteralPath $channelSystem)) { New-Item -ItemType Directory -Path $channelSystem -Force | Out-Null }
    $path = Join-Path $channelSystem 'playout_control.json'
    $temp = $path + '.tmp'
    $control = [pscustomobject]@{action=$Action;nonce=[guid]::NewGuid().ToString();requested=(Get-Date).ToString('o');programme_playlist=$ProgrammePlaylist;commercial_playlist=$CommercialPlaylist}
    $control | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $temp -Encoding UTF8
    Move-Item -LiteralPath $temp -Destination $path -Force
}

function Randomize-PlaybackNow {
    param([ValidateSet('Programme','Commercial','Both')][string]$Group='Both')
    $lock = Enter-ManagerOperationLock
    try {
        $programmeTotal=0; $commercialTotal=0; $channelCount=0
        $globalProgramme = New-Object System.Collections.Generic.List[object]
        $globalCommercial = New-Object System.Collections.Generic.List[object]
        foreach ($source in @($State.sources)) {
            if (-not (Test-Path -LiteralPath ([string]$source.path))) { continue }
            $entries = Read-M3UEntries -Paths @([string]$source.path)
            if ($source.type -eq 'Commercial') { foreach ($e in $entries) { $globalCommercial.Add($e) } }
            else { foreach ($e in $entries) { $globalProgramme.Add($e) } }
        }
        $buckets = @()
        if ($Group -in @('Programme','Both')) { $buckets += @{type='Programme';list=$globalProgramme} }
        if ($Group -in @('Commercial','Both')) { $buckets += @{type='Commercial';list=$globalCommercial} }
        foreach ($bucket in $buckets) {
            $seen=@{}; $unique=New-Object System.Collections.Generic.List[object]
            foreach ($entry in $bucket.list) { if (-not $seen.ContainsKey($entry.url)) { $seen[$entry.url]=$true; $unique.Add($entry) } }
            $arr=$unique.ToArray()
            if ($arr.Count -gt 1) { $arr=@($arr | Get-Random -Count $arr.Count) }
            $target=Join-Path $RandomizedRoot ([string]$bucket.type)
            if (-not (Test-Path -LiteralPath $target)) { New-Item -ItemType Directory -Path $target -Force | Out-Null }
            $out=Join-Path $target (([string]$bucket.type)+'-Randomized-Now.m3u')
            Write-M3UFile -Path $out -Records $arr -Description (([string]$bucket.type)+' randomized playback snapshot; source libraries unchanged')
            if ($bucket.type -eq 'Programme') { $programmeTotal=$arr.Count } else { $commercialTotal=$arr.Count }
        }
        foreach ($channel in @($State.channels)) {
            $programme=@($State.profiles | Where-Object { $_.id -eq $channel.programmeProfileId }) | Select-Object -First 1
            if ($null -eq $programme) { continue }
            $pEntries=@(Get-EntriesForProfile -Profile $programme)
            $cEntries=New-Object System.Collections.Generic.List[object]
            foreach ($profileId in @($channel.commercialProfileIds)) {
                $profile=@($State.profiles | Where-Object { $_.id -eq $profileId }) | Select-Object -First 1
                if ($null -ne $profile) { foreach ($e in (Get-EntriesForProfile -Profile $profile)) { $cEntries.Add($e) } }
            }
            if ($Group -in @('Programme','Both') -and $pEntries.Count -gt 1) { $pEntries=@($pEntries | Get-Random -Count $pEntries.Count) }
            $cArr=$cEntries.ToArray(); if ($Group -in @('Commercial','Both') -and $cArr.Count -gt 1) { $cArr=@($cArr | Get-Random -Count $cArr.Count) }
            $slug=Get-ChannelSlug -Name ([string]$channel.name)
            $channelOut=Join-Path $RandomizedRoot $slug
            if (-not (Test-Path -LiteralPath $channelOut)) { New-Item -ItemType Directory -Path $channelOut -Force | Out-Null }
            $programmeHostPath = ''
            $commercialHostPath = ''
            if ($Group -in @('Programme','Both')) {
                $programmeHostPath = Join-Path $channelOut 'programmes-randomized.m3u'
                Write-M3UFile -Path $programmeHostPath -Records $pEntries -Description ('Programme playback order for '+$channel.name)
            }
            if ($Group -in @('Commercial','Both')) {
                $commercialHostPath = Join-Path $channelOut 'commercials-randomized.m3u'
                Write-M3UFile -Path $commercialHostPath -Records $cArr -Description ('Commercial playback order for '+$channel.name)
            }
            $action = if ($Group -eq 'Programme') { 'shuffle_programmes' } elseif ($Group -eq 'Commercial') { 'shuffle_commercials' } else { 'shuffle_both' }
            $programmeContainerPath = if ($programmeHostPath) { '/data/m3u/Archive_TV_System/live/randomized/'+$slug+'/programmes-randomized.m3u' } else { '' }
            $commercialContainerPath = if ($commercialHostPath) { '/data/m3u/Archive_TV_System/live/randomized/'+$slug+'/commercials-randomized.m3u' } else { '' }
            Write-PlaybackControl -ChannelSlug $slug -Action $action -ProgrammePlaylist $programmeContainerPath -CommercialPlaylist $commercialContainerPath
            $channelCount++
        }
        Write-Log "Randomize $Group Now complete. Programme entries=$programmeTotal; commercial entries=$commercialTotal; channel control requests=$channelCount. Source and master libraries were not changed."
        if (-not (Test-Path -LiteralPath $RuntimePath)) { Write-Log "Live runtime source not found at $RuntimePath. Randomized M3U snapshots were created; live control requests require the runtime integration to be installed." 'WARN' }
        elseif (-not (Select-String -LiteralPath $RuntimePath -Pattern 'ARCHIVE_TV_PLAYOUT_CONTROL_V5' -Quiet)) { Write-Log 'Live runtime integration is not installed yet. Snapshots and control requests were written, but live playback will not react until option 13 is applied.' 'WARN' }
    } finally { Exit-ManagerOperationLock -LockStream $lock }
}

function Test-SourceScheduleDue {
    param($Source)
    if (-not $Source.updateEnabled -or $Source.scheduleEnabled -eq $false) { return $false }
    $frequency=[string](Get-OptionalPropertyValue -Object $Source -Name 'scheduleFrequency' -Default 'Weekly')
    if($frequency -eq 'Manual'){return $false}
    $last=[datetime]::MinValue
    $lastText=[string](Get-OptionalPropertyValue -Object $Source -Name 'lastScheduledRefresh' -Default '')
    if(-not $lastText){$lastText=[string](Get-OptionalPropertyValue -Object $Source -Name 'lastRefresh' -Default '')}
    if($lastText -and [datetime]::TryParse($lastText,[ref]$last)){
        $next=switch($frequency){'Daily'{$last.AddDays(1)} 'Monthly'{$last.AddMonths(1)} default{$last.AddDays(7)}}
        return ((Get-Date) -ge $next)
    }
    return $true
}
function Invoke-RefreshAllSources {
    param([switch]$Scheduled,[string[]]$SourceIds)
    $lock=Enter-ManagerOperationLock
    try {
        $successfulSourceIds=@();$processed=@{}
        $refreshable=@($State.sources|Where-Object{
            $sourcePath=[string]$_.path
            $archivePathPrefix=[IO.Path]::GetFullPath($ArchiveRoot).TrimEnd('\')+'\'
            $isArchivedSource=$false
            try { $isArchivedSource=[IO.Path]::GetFullPath($sourcePath).StartsWith($archivePathPrefix,[StringComparison]::OrdinalIgnoreCase) } catch { $isArchivedSource=$true }
            $ok=$_.refreshable -and -not $isArchivedSource -and -not [string]::IsNullOrWhiteSpace([string]$_.query) -and (Test-Path -LiteralPath $sourcePath)
            if($Scheduled -and -not (Test-SourceScheduleDue -Source $_)){$ok=$false}
            if($SourceIds -and ([string]$_.id -notin $SourceIds)){$ok=$false}
            $ok
        })
        if(-not $refreshable.Count){Write-Log 'No sources are due or eligible for the selected refresh. Original M3Us under archived_large_M3Us are read-only; only derived sources outside that archive can be refreshed.' 'WARN';return}
        foreach($source in $refreshable){
            $groupId=[string](Get-OptionalPropertyValue -Object $source -Name 'refreshGroupId' -Default '')
            $key=if($groupId){$groupId}else{[string]$source.id}
            if($processed.ContainsKey($key)){continue};$processed[$key]=$true
            $members=if($groupId){@($State.sources|Where-Object{[string]$_.refreshGroupId -eq $groupId})}else{@($source)}
            if($Scheduled){$members=@($members|Where-Object{Test-SourceScheduleDue -Source $_})}
            if(-not $members.Count){continue}
            $script:ExcludeNonEnglish=$false
            $base=Get-SafeFileName ('Refresh_'+$key+'_'+(Get-Date -Format 'yyyyMMddHHmmss'))
            try{
                if($groupId){
                    Write-Log "Refreshing paired Programme and Commercial outputs from one saved query: '$($source.query)'."
                    $result=Import-ScrapeApi -Query ([string]$source.query) -OutputDirectory $RefreshStaging -BaseName $base -ExpectedCount 0 -SplitCommercials
                    foreach($member in $members){
                        $newPath=if($member.type -eq 'Programme'){$result.programmePath}else{$result.commercialPath}
                        $newCount=if($member.type -eq 'Programme'){$result.programmeCount}else{$result.commercialCount}
                        if(-not $newPath -or -not(Test-Path -LiteralPath $newPath)){Write-Log "No new $($member.type) entries were classified for '$($member.name)'; previous complete file retained." 'WARN';continue}
                        $backupName=[IO.Path]::GetFileName([string]$member.path)+'.'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'.bak'
                        $backupPath=Join-Path $BackupRoot $backupName
                        Copy-Item -LiteralPath $member.path -Destination $backupPath -ErrorAction Stop
                        $temp=[string]$member.path+'.refresh.tmp'
                        Copy-Item -LiteralPath $newPath -Destination $temp -Force -ErrorAction Stop
                        Move-Item -LiteralPath $temp -Destination ([string]$member.path) -Force -ErrorAction Stop
                        $newManifest=(Get-M3UManifestPath -M3UPath $newPath)
                        $oldManifest=(Get-M3UManifestPath -M3UPath ([string]$member.path))
                        if(Test-Path -LiteralPath $newManifest){Copy-Item -LiteralPath $newManifest -Destination $oldManifest -Force}
                        $member.itemCount=[int]$newCount;$member.lastRefresh=(Get-Date).ToString('o');$member.lastScheduledRefresh=(Get-Date).ToString('o');$member.lastRefreshStatus='complete';$member.pendingRefreshBase=''
                        $member.nextScheduledRefresh=if($member.scheduleFrequency -eq 'Daily'){(Get-Date).AddDays(1).ToString('o')}elseif($member.scheduleFrequency -eq 'Monthly'){(Get-Date).AddMonths(1).ToString('o')}else{(Get-Date).AddDays(7).ToString('o')}
                        $successfulSourceIds += [string]$member.id
                        Write-Log "Updated $($member.type) source '$($member.name)' ($newCount entries). Backup: $backupPath"
                        Remove-Item -LiteralPath $newPath -Force -ErrorAction SilentlyContinue
                        if(Test-Path -LiteralPath $newManifest){Remove-Item -LiteralPath $newManifest -Force -ErrorAction SilentlyContinue}
                    }
                    foreach($candidate in @($result.programmePath,$result.commercialPath)){if($candidate -and (Test-Path -LiteralPath $candidate)){Remove-Item -LiteralPath $candidate -Force -ErrorAction SilentlyContinue;$mf=(Get-M3UManifestPath -M3UPath $candidate);if(Test-Path -LiteralPath $mf){Remove-Item -LiteralPath $mf -Force -ErrorAction SilentlyContinue}}}
                }else{
                    if ([string]$source.endpointMode -eq 'CustomApi') {
                        $cfg = Get-OptionalPropertyValue -Object $source -Name 'customApi' -Default $null
                        if ($null -eq $cfg) { throw 'Custom API source has no saved provider configuration; refresh stopped without replacing the previous source.' }
                        $result = Import-CustomSearchApi -ProviderName ([string]$cfg.providerName) -EndpointTemplate ([string]$cfg.endpointTemplate) -Query ([string]$source.query) -QueryParameter ([string]$cfg.queryParameter) -PaginationMode ([string]$cfg.paginationMode) -ItemsPath ([string]$cfg.itemsPath) -TitlePath ([string]$cfg.titlePath) -UrlPath ([string]$cfg.urlPath) -IdPath ([string]$cfg.idPath) -NextCursorPath ([string]$cfg.nextCursorPath) -PageParameter ([string]$cfg.pageParameter) -CursorParameter ([string]$cfg.cursorParameter) -GroupPath ([string]$cfg.groupPath) -YearPath ([string]$cfg.yearPath) -LanguagePath ([string]$cfg.languagePath) -PageSize ([int]$cfg.pageSize) -OutputDirectory $RefreshStaging -BaseName $base -SourceType ([string]$source.type)
                    } else {
                        $result=Import-ScrapeApi -Query ([string]$source.query) -OutputDirectory $RefreshStaging -BaseName $base -ExpectedCount ([long]$source.expectedCount)
                    }
                    if(-not(Test-Path -LiteralPath $result.path -PathType Leaf)){throw 'Refresh import did not produce a complete M3U file.'}
                    if((Get-Content -LiteralPath $result.path -TotalCount 1 -Encoding UTF8) -ne '#EXTM3U'){throw 'Refresh output failed M3U validation.'}
                    $backupName=[IO.Path]::GetFileName([string]$source.path)+'.'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'.bak';$backupPath=Join-Path $BackupRoot $backupName
                    Copy-Item -LiteralPath $source.path -Destination $backupPath -ErrorAction Stop
                    $temp=[string]$source.path+'.refresh.tmp';Copy-Item -LiteralPath $result.path -Destination $temp -Force;Move-Item -LiteralPath $temp -Destination ([string]$source.path) -Force
                    $source.itemCount=[int]$result.count;$source.lastRefresh=(Get-Date).ToString('o');$source.lastScheduledRefresh=(Get-Date).ToString('o');$source.lastRefreshStatus='complete';$successfulSourceIds += [string]$source.id
                    Write-Log "Updated source '$($source.name)' with $($result.count) entries. Backup: $backupPath"
                }
                Save-State
            }catch{
                foreach($member in $members){$member.lastRefresh=(Get-Date).ToString('o');$member.lastRefreshStatus='failed: '+$_.Exception.Message};Save-State
                Write-Log "Refresh failed for source group '$key'; previous completed files were retained wherever replacement had not occurred. $($_.Exception.Message)" 'ERROR'
            }
        }
        if($successfulSourceIds.Count){Invoke-UpdateHierarchy -SourceIds $successfulSourceIds}
    }finally{Exit-ManagerOperationLock -LockStream $lock}
}

function Register-SourceRefreshSchedule {
    $frequency = 'DailyDispatcher'
    Write-ArchiveHost 'The Windows task runs a daily dispatcher. Each source controls its own Daily, Weekly, Monthly or Manual schedule in Source Management.'
    $timeText = Read-Default 'Local run time (HH:mm) [0=Back]' '03:00'; if ([string]$timeText -ceq '0') { return }
    $runTime = [datetime]::MinValue
    if (-not [datetime]::TryParseExact($timeText,'HH:mm',[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::None,[ref]$runTime)) { throw 'Enter schedule time as HH:mm, for example 03:00.' }
    Import-Module ScheduledTasks -ErrorAction Stop
    $at = Get-Date -Hour $runTime.Hour -Minute $runTime.Minute -Second 0
    # Daily dispatcher checks each source's own saved schedule and due date.
    $trigger = New-ScheduledTaskTrigger -Daily -At $at
    $arguments = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -ScheduledRefresh' -f $PSCommandPath
    $action = New-ScheduledTaskAction -Execute (Join-Path $PSHOME 'powershell.exe') -Argument $arguments
    $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 12)
    Register-ScheduledTask -TaskName 'ArchiveTV-Source-Hierarchy-Refresh' -Action $action -Trigger $trigger -Settings $settings -Description 'Refresh Archive TV source M3Us and cascade updates to dependent Master Libraries, profiles and channels; backups remain on D:.' -Force | Out-Null
    [pscustomobject]@{frequency='DailyDispatcher';time=$timeText;taskName='ArchiveTV-Source-Hierarchy-Refresh';updated=(Get-Date).ToString('o')} | ConvertTo-Json | Set-Content -LiteralPath $ScheduleConfigPath -Encoding UTF8
    Write-Log "Scheduled source + hierarchy refresh registered: $frequency at $timeText (local time). Computer must be on and able to run the task. The task is a daily dispatcher; source-level schedule settings control eligibility."
}

function Show-RefreshStatus {
    $task = Get-ScheduledTask -TaskName 'ArchiveTV-Source-Hierarchy-Refresh' -ErrorAction SilentlyContinue
    if ($null -eq $task) { Write-ArchiveHost 'Scheduled updater: not registered.' } else { Write-ArchiveHost ("Scheduled updater: {0} ({1})" -f $task.State,$task.TaskName) }
    foreach ($source in @($State.sources)) {
        Write-ArchiveHost ("SOURCE [{0}] {1} | Refreshable={2} | Enabled={3} | Schedule={4} | Next={5} | Last={6} | Status={7}" -f $source.type,$source.name,$source.refreshable,$source.updateEnabled,$source.scheduleFrequency,$source.nextScheduledRefresh,$source.lastRefresh,$source.lastRefreshStatus)
    }
    foreach ($library in @($State.masterLibraries)) { Write-ArchiveHost ("MASTER [{0}] {1} | sources={2} | entries={3} | Updated={4} | Status={5}" -f $library.type,$library.name,@($library.sourceIds).Count,$library.itemCount,$library.updated,$library.status) }
    foreach ($merged in @($State.mergedMasterLibraries)) { Write-ArchiveHost ("MERGED MASTER [{0}] | Programme={1} | Commercial={2} | mode={3} | entries={4} | Updated={5} | Status={6}" -f $merged.name,@($merged.programmeMasterLibraryIds).Count,@($merged.commercialMasterLibraryIds).Count,$merged.mergeMode,$merged.itemCount,$merged.updated,$merged.status) }
    foreach ($profile in @($State.profiles)) { Write-ArchiveHost ("PROFILE [{0}] {1} | MasterLibraries={2} | Updated={3} | Status={4}" -f $profile.type,$profile.name,@($profile.masterLibraryIds).Count,$profile.lastBuild,$profile.lastBuildStatus) }
    if (Test-Path -LiteralPath $HierarchyStatusPath) { try { $h=Get-Content -LiteralPath $HierarchyStatusPath -Raw -Encoding UTF8 | ConvertFrom-Json; Write-ArchiveHost ("LAST HIERARCHY RUN: {0} | Result={1} | MasterLibraries={2} | MergedMasterLibraries={3} | Profiles={4} | Failures={5}" -f $h.updated,$h.result,@($h.masterLibrariesUpdated).Count,@($h.mergedMasterLibrariesUpdated).Count,@($h.profilesUpdated).Count,@($h.failures).Count) } catch {} }
}

function Invoke-ArchiveSchedulerCommand {
    param(
        [string]$Action,
        [string]$TimeText,
        [string[]]$SelectedSourceIds,
        [string]$SelectedFrequency
    )

    $taskName = 'ArchiveTV-Source-Hierarchy-Refresh'

    switch ($Action) {
        'Register' {
            $runTime = [datetime]::MinValue
            if (-not [datetime]::TryParseExact(
                $TimeText,
                'HH:mm',
                [Globalization.CultureInfo]::InvariantCulture,
                [Globalization.DateTimeStyles]::None,
                [ref]$runTime
            )) {
                throw 'Use a 24-hour time such as 03:00.'
            }

            Import-Module ScheduledTasks -ErrorAction Stop

            if (Test-Path -LiteralPath $ScheduleConfigPath) {
                $backup = Join-Path $BackupRoot (
                    'refresh-schedule.' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.bak'
                )
                Copy-Item -LiteralPath $ScheduleConfigPath -Destination $backup -ErrorAction Stop
                Write-Log "Previous scheduler configuration backed up: $backup"
            }

            $at = Get-Date -Hour $runTime.Hour -Minute $runTime.Minute -Second 0
            $trigger = New-ScheduledTaskTrigger -Daily -At $at

            $arguments = '-NoProfile -ExecutionPolicy Bypass -File "{0}" -ScheduledRefresh' -f $PSCommandPath
            $actionObject = New-ScheduledTaskAction `
                -Execute (Join-Path $PSHOME 'powershell.exe') `
                -Argument $arguments

            $settings = New-ScheduledTaskSettingsSet `
                -StartWhenAvailable `
                -AllowStartIfOnBatteries `
                -DontStopIfGoingOnBatteries `
                -ExecutionTimeLimit (New-TimeSpan -Hours 12)

            Register-ScheduledTask `
                -TaskName $taskName `
                -Action $actionObject `
                -Trigger $trigger `
                -Settings $settings `
                -Description 'Archive TV daily source dispatcher with dependent hierarchy updates. Project data and backups remain on D:.' `
                -Force -ErrorAction Stop | Out-Null

            $config = [pscustomobject]@{
                frequency = 'DailyDispatcher'
                time = $TimeText
                taskName = $taskName
                scriptPath = $PSCommandPath
                updated = (Get-Date).ToString('o')
            }

            $configTemp = $ScheduleConfigPath + '.tmp'
            $config | ConvertTo-Json -Depth 5 |
                Set-Content -LiteralPath $configTemp -Encoding UTF8
            Move-Item -LiteralPath $configTemp -Destination $ScheduleConfigPath -Force

            Write-Log "Daily dispatcher registered for $TimeText local time."
            Write-ArchiveHost "Registered daily dispatcher: $TimeText" -ForegroundColor Yellow
        }

        'Status' {
            $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue

            if ($null -eq $task) {
                Write-ArchiveHost 'Scheduled task: NOT REGISTERED' -ForegroundColor Yellow
            }
            else {
                $info = Get-ScheduledTaskInfo -TaskName $taskName -ErrorAction SilentlyContinue
                Write-ArchiveHost "Task: $($task.TaskName)"
                Write-ArchiveHost "State: $($task.State)"
                if ($info) {
                    Write-ArchiveHost "Last run: $($info.LastRunTime)"
                    Write-ArchiveHost "Next run: $($info.NextRunTime)"
                    Write-ArchiveHost "Last result: $($info.LastTaskResult)"
                }
                foreach ($taskAction in @($task.Actions)) {
                    Write-ArchiveHost "Action: $($taskAction.Execute) $($taskAction.Arguments)"
                }
            }

            if (Test-Path -LiteralPath $ScheduleConfigPath) {
                Write-ArchiveHost 'Saved scheduler configuration:'
                Get-Content -LiteralPath $ScheduleConfigPath -Raw -Encoding UTF8 |
                    Write-Output
            }
            else {
                Write-ArchiveHost 'No saved scheduler configuration file exists.'
            }

            Write-ArchiveHost 'SOURCE SCHEDULES'
            foreach ($src in @($State.sources)) {
                Write-ArchiveHost (
                    '{0} | {1} | Enabled={2} | Schedule={3} | Last={4} | Status={5}' -f
                    $src.id,$src.name,$src.updateEnabled,$src.scheduleFrequency,
                    $src.lastScheduledRefresh,$src.lastRefreshStatus
                )
            }
        }

        'Pause' {
            if (-not (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue)) {
                throw 'The Archive TV scheduled task is not registered.'
            }
            Disable-ScheduledTask -TaskName $taskName -ErrorAction Stop | Out-Null
            Write-Log 'Archive TV scheduled dispatcher paused.'
        }

        'Resume' {
            if (-not (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue)) {
                throw 'The Archive TV scheduled task is not registered.'
            }
            Enable-ScheduledTask -TaskName $taskName -ErrorAction Stop | Out-Null
            Write-Log 'Archive TV scheduled dispatcher resumed.'
        }

        'Remove' {
            if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
                Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction Stop
            }

            if (Test-Path -LiteralPath $ScheduleConfigPath) {
                $backup = Join-Path $BackupRoot (
                    'refresh-schedule.removed.' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.bak'
                )
                Move-Item -LiteralPath $ScheduleConfigPath -Destination $backup -ErrorAction Stop
                Write-Log "Removed scheduler configuration was preserved at: $backup"
            }
            Write-Log 'Archive TV scheduled dispatcher removed. Source schedule settings were preserved.'
        }

        'EnableAll' {
            foreach ($src in @($State.sources)) {
                $src.updateEnabled = $true
            }
            Save-State
            Write-Log 'All registered sources enabled for scheduled updates.'
        }

        'PauseAll' {
            foreach ($src in @($State.sources)) {
                $src.updateEnabled = $false
            }
            Save-State
            Write-Log 'All registered sources paused for scheduled updates.'
        }

        'SetSourceSchedule' {
            if (-not $SelectedSourceIds -or $SelectedSourceIds.Count -eq 0) {
                throw 'Supply one or more source IDs with -SourceId.'
            }
            if (-not $SelectedFrequency) {
                throw 'Supply -Frequency Daily, Weekly, Monthly, or Manual.'
            }

            $matched = @($State.sources | Where-Object {
                [string]$_.id -in $SelectedSourceIds
            })

            if ($matched.Count -ne @($SelectedSourceIds | Select-Object -Unique).Count) {
                throw 'At least one supplied source ID was not found. No source schedules were changed.'
            }

            foreach ($src in $matched) {
                $src.scheduleFrequency = $SelectedFrequency
                $src.scheduleEnabled = ($SelectedFrequency -ne 'Manual')
            }

            Save-State
            Write-Log "Saved $SelectedFrequency schedule for $($matched.Count) source(s)."
        }

        'RefreshDue' {
            Invoke-RefreshAllSources -Scheduled
        }

        'RefreshAll' {
            Invoke-RefreshAllSources
        }

        'RefreshSelected' {
            if (-not $SelectedSourceIds -or $SelectedSourceIds.Count -eq 0) {
                throw 'Supply one or more source IDs with -SourceId.'
            }
            Invoke-RefreshAllSources -SourceIds $SelectedSourceIds
        }

        'UpdateHierarchy' {
            Invoke-UpdateHierarchy -All
        }
    }
}

function Install-LiveRuntimeIntegration {
    if (-not (Test-Path -LiteralPath $RuntimePath -PathType Leaf)) { throw "Runtime source not found: $RuntimePath" }
    $original = (Get-Content -LiteralPath $RuntimePath -Raw -Encoding UTF8).Replace("`r`n","`n")
    if ($original -match 'ARCHIVE_TV_PLAYOUT_CONTROL_V5') { Write-Log 'Live runtime integration is already installed.'; return }
    $oldLoop = "    last_ad=None`n`n    while True:`n        if pi>=len(programs):"
    $newLoop = @'
    last_ad=None
    ad_index=0
    manager_ads_override=False
    # ARCHIVE_TV_PLAYOUT_CONTROL_V5: manager-issued shuffle requests are read between items.
    control_file=SYSTEM/"playout_control.json"
    last_control_nonce=""

    while True:
        try:
            if control_file.is_file():
                control=json.loads(control_file.read_text(encoding="utf-8"))
                nonce=str(control.get("nonce", ""))
                if nonce and nonce != last_control_nonce:
                    action=str(control.get("action", ""))
                    if action in ("shuffle_programmes", "shuffle_both"):
                        programme_path=str(control.get("programme_playlist", ""))
                        loaded_programmes=[]
                        if programme_path and Path(programme_path).is_file():
                            loaded_programmes=[line.strip() for line in Path(programme_path).read_text(encoding="utf-8-sig",errors="ignore").splitlines() if line.strip().startswith(("http://","https://"))]
                        if loaded_programmes:
                            programs=list(dict.fromkeys(loaded_programmes))
                            total=len(programs)
                        else:
                            random.shuffle(programs)
                        pi=0
                        log("Manager command: programme playback order randomized; %d URLs loaded."%len(programs))
                    if action in ("shuffle_commercials", "shuffle_both"):
                        commercial_path=str(control.get("commercial_playlist", ""))
                        loaded_commercials=[]
                        if commercial_path and Path(commercial_path).is_file():
                            loaded_commercials=[line.strip() for line in Path(commercial_path).read_text(encoding="utf-8-sig",errors="ignore").splitlines() if line.strip().startswith(("http://","https://"))]
                        if loaded_commercials:
                            ad_pool=list(dict.fromkeys(loaded_commercials))
                            manager_ads_override=True
                        else:
                            manager_ads_override=False
                            with ad_lock:
                                ad_pool=list(ad_state["urls"])
                                generation=ad_state["generation"]
                        random.shuffle(ad_pool)
                        ad_index=0
                        last_ad=None
                        log("Manager command: commercial playback order randomized; %d URLs loaded."%len(ad_pool))
                    last_control_nonce=nonce
        except Exception as e:
            log("Playback control read failed: "+str(e)[:160])

        if pi>=len(programs):
'@
    if (-not $original.Contains($oldLoop)) { throw 'Runtime loop signature did not match the inspected source. No runtime file was changed.' }
    $patched = $original.Replace($oldLoop,$newLoop)
    $oldAdPool = @'
            ad_pool=current
            random.shuffle(ad_pool)
            generation=current_generation
            last_ad=None
'@
    $newAdPool = @'
            if not manager_ads_override:
                ad_pool=current
                random.shuffle(ad_pool)
                ad_index=0
                last_ad=None
            generation=current_generation
'@
    if (-not $patched.Contains($oldAdPool)) { throw 'Commercial pool generation signature did not match. No runtime file was changed.' }
    $patched = $patched.Replace($oldAdPool,$newAdPool)
    $oldAd = @'
            choices=[item for item in ad_pool if item!=last_ad]
            if not choices:
                choices=list(ad_pool)
            if not choices:
                break
            chosen=random.choice(choices)
            if play_one(chosen,True):
                last_ad=chosen
'@
    $newAd = @'
            if not ad_pool:
                break
            if ad_index>=len(ad_pool):
                random.shuffle(ad_pool)
                ad_index=0
                log("Commercial list reshuffled at end of its independent playback cycle.")
            if len(ad_pool)>1 and ad_pool[ad_index]==last_ad:
                swap=(ad_index+1)%len(ad_pool)
                ad_pool[ad_index],ad_pool[swap]=ad_pool[swap],ad_pool[ad_index]
            chosen=ad_pool[ad_index]
            ad_index+=1
            if play_one(chosen,True):
                last_ad=chosen
'@
    if (-not $patched.Contains($oldAd)) { throw 'Commercial selection signature did not match the inspected source. No runtime file was changed.' }
    $patched = $patched.Replace($oldAd,$newAd)
    $temp = $RuntimePath + '.v5.tmp'
    Set-Content -LiteralPath $temp -Value $patched -Encoding UTF8
    $python = Get-Command py -ErrorAction SilentlyContinue
    $pythonArgs = @('-3','-m','py_compile',$temp)
    if ($null -eq $python) { $python = Get-Command python -ErrorAction SilentlyContinue; $pythonArgs = @('-m','py_compile',$temp) }
    if ($null -eq $python) { Remove-Item -LiteralPath $temp -Force; throw 'Python was not found; runtime patch was not applied. Install/locate Python, then retry.' }
    & $python.Source @pythonArgs
    if ($LASTEXITCODE -ne 0) { Remove-Item -LiteralPath $temp -Force; throw 'Python syntax validation failed; runtime source was not changed.' }
    $backup = Join-Path $BackupRoot ('playout_D_runtime_V4_20261117.py.'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'.bak')
    Copy-Item -LiteralPath $RuntimePath -Destination $backup -ErrorAction Stop
    Move-Item -LiteralPath $temp -Destination $RuntimePath -Force -ErrorAction Stop
    Write-Log "Live runtime integration installed with backup: $backup. Docker was not restarted or modified."
}

$script:IsProxyWorker = [bool]$ProxyWorker
if ($script:IsProxyWorker) {
    $workerMutex = $null
    $workerOwnsMutex = $false
    try {
        $workerMutex = New-Object System.Threading.Mutex($false, 'Local\ArchiveTV_ProxyDiscovery_Worker')
        try { $workerOwnsMutex = $workerMutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $workerOwnsMutex = $true }
        if (-not $workerOwnsMutex) {
            Write-Host 'A proxy discovery worker is already active. This worker will exit.' -ForegroundColor Yellow
            exit 0
        }
        Initialize-ManagerFolders
        Initialize-ImportSettings
        # V6.9.23: preserve saved proxies as fallbacks; begin progressive discovery immediately.
        if ([bool]$script:ImportSettings.ProxyAutoEnabled) {
            Write-LogFileOnly 'Skipping full saved-proxy benchmark at worker startup; progressive discovery will verify new candidates immediately.' 'INFO'
        }
        Write-Host ''
        Write-Host 'ARCHIVE TV - BACKGROUND PROXY DISCOVERY WORKER' -ForegroundColor Cyan
        Write-Host ('Started: ' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')) -ForegroundColor DarkGray
        Write-Host 'The main manager remains available in its own window.' -ForegroundColor Green
        if ($ProxyParentProcessId -lt 1) { throw 'Background worker did not receive its manager process ID.' }
        while ($true) {
            if (Test-Path -LiteralPath $script:ProxyDiscoveryPausePath) {
                $pauseMarkerText = Get-Content -LiteralPath $script:ProxyDiscoveryPausePath -Raw -ErrorAction SilentlyContinue
                if ([string]$pauseMarkerText -notmatch ("PID={0}(?:;|$)" -f $ProxyParentProcessId)) {
                    # A marker left by a previous, terminated manager must not pause a new session.
                    Remove-Item -LiteralPath $script:ProxyDiscoveryPausePath -Force -ErrorAction SilentlyContinue
                }
            }
            if (Test-Path -LiteralPath $script:ProxyDiscoveryPausePath) {
                Write-LogFileOnly 'Proxy discovery is paused while an Archive.org import is active; waiting for the import to finish.' 'INFO'
                $pauseManagerLockActive = $true
                while (Test-Path -LiteralPath $script:ProxyDiscoveryPausePath) {
                    Start-Sleep -Seconds 5
                    $pauseManagerLockActive = $false
                    if (Test-Path -LiteralPath $ManagerInstanceLockPath) {
                        $pauseManagerLockText = Get-Content -LiteralPath $ManagerInstanceLockPath -Raw -ErrorAction SilentlyContinue
                        $pauseManagerLockActive = ([string]$pauseManagerLockText -match ("PID={0}(?:;|$)" -f $ProxyParentProcessId))
                    }
                    if (-not $pauseManagerLockActive) {
                        $stalePauseText = Get-Content -LiteralPath $script:ProxyDiscoveryPausePath -Raw -ErrorAction SilentlyContinue
                        if ([string]$stalePauseText -match ("PID={0}(?:;|$)" -f $ProxyParentProcessId)) {
                            Remove-Item -LiteralPath $script:ProxyDiscoveryPausePath -Force -ErrorAction SilentlyContinue
                        }
                        break
                    }
                }
                if (-not $pauseManagerLockActive) { break }
                Initialize-ImportSettings
                continue
            }
            $managerLockActive = $false
            if (Test-Path -LiteralPath $ManagerInstanceLockPath) {
                $managerLockText = Get-Content -LiteralPath $ManagerInstanceLockPath -Raw -ErrorAction SilentlyContinue
                $managerLockActive = ([string]$managerLockText -match ("PID={0}(?:;|$)" -f $ProxyParentProcessId))
            }
            if (-not $managerLockActive) { Write-LogFileOnly 'Owning Archive-TV manager has exited or released its instance lock; background proxy worker is stopping.' 'INFO'; break }
            if ([bool]$script:ImportSettings.ProxyAutoDiscoverEnabled) {
                try { Refresh-AutomaticProxyLibrary -Force }
                catch { Write-LogFileOnly ("Background discovery cycle failed: " + $_.Exception.Message) 'WARN' }
            } else {
                Write-LogFileOnly 'Automatic proxy discovery is disabled; worker is idle until the next interval or manager restart.' 'INFO'
            }
            $interval = [Math]::Max(1,[int]$script:ImportSettings.ProxyRefreshMinutes)
            if($script:LastProxyDiscoveryState -eq 'Discovery error'){
                $interval = 1
                Write-LogFileOnly 'A discovery error was recorded; the next discovery cycle is scheduled in 1 minute. Previously verified proxies remain available.' 'WARN'
            }
            $waitUntil = (Get-Date).AddMinutes($interval)
            while ((Get-Date) -lt $waitUntil) {
                Start-Sleep -Seconds 5
                if (Test-Path -LiteralPath $script:ProxyDiscoveryPausePath) { break }
                $managerLockActive = $false
                if (Test-Path -LiteralPath $ManagerInstanceLockPath) {
                    $managerLockText = Get-Content -LiteralPath $ManagerInstanceLockPath -Raw -ErrorAction SilentlyContinue
                    $managerLockActive = ([string]$managerLockText -match ("PID={0}(?:;|$)" -f $ProxyParentProcessId))
                }
                if (-not $managerLockActive) { break }
            }
            if (-not $managerLockActive) { Write-LogFileOnly 'Owning Archive-TV manager has exited or released its instance lock; background proxy worker is stopping.' 'INFO'; break }
            if (Test-Path -LiteralPath $script:ProxyDiscoveryPausePath) {
                Initialize-ImportSettings
                continue
            }
            # Reload settings so interval and ON/OFF changes take effect without restarting the worker.
            Initialize-ImportSettings
        }
        Write-Host 'Background proxy discovery worker stopped.' -ForegroundColor Green
    } catch {
        try {
            Write-LogFileOnly ("BACKGROUND PROXY WORKER ERROR: " + $_.Exception.Message) 'ERROR'
            if ($_.ScriptStackTrace) {
                Write-LogFileOnly ([string]$_.ScriptStackTrace) 'ERROR'
            }
        } catch {}


        exit 1
    } finally {
        if ($workerOwnsMutex -and $null -ne $workerMutex) { try { $workerMutex.ReleaseMutex() } catch {} }
        if ($null -ne $workerMutex) { $workerMutex.Dispose() }
    }
    exit 0
}
$script:IsProxyWorker = $false
Initialize-ManagerFolders
Initialize-ImportSettings
if ([bool]$script:ImportSettings.ProxyAutoDiscoverEnabled) {
    Write-Log 'V6.9.55: Request timeout polling is isolated from dashboard rendering; timed-out request-job cleanup is asynchronous. Automatic proxy discovery remains enabled.' 'INFO'
}
if ([bool]$script:ImportSettings.ProxyAutoEnabled) {
    $autoProxy=@(Get-VerifiedProxyUris)
    if($autoProxy.Count -gt 0){$script:ActiveProxy=$autoProxy[0];Write-Log ("Automatic proxy selection enabled; fastest currently verified proxy selected: $script:ActiveProxy")}
    else{Write-Log 'Automatic proxy selection enabled; no saved proxy passed verification or discovery. Direct connection will be used until a proxy is verified.' 'INFO'}
}
$script:State = Load-State
$script:ManagerInstanceLock = Enter-ManagerInstanceLock
Write-Host 'ARCHIVE TV SOURCE LIBRARY MANAGER - FRESH V6.9.65' -ForegroundColor Cyan
Write-Log 'Fresh v6.9.64 started. Original source M3Us are preserved. Archive and Master Library supporting data use their respective _data folders; existing files are not automatically migrated.'
if ($SchedulerAction) {
    $schedulerExitCode = 0
    try {
        Invoke-ArchiveSchedulerCommand `
            -Action $SchedulerAction `
            -TimeText $RunTime `
            -SelectedSourceIds $SourceId `
            -SelectedFrequency $Frequency
    }
    catch {
        Write-Log $_.Exception.Message 'ERROR'
        $schedulerExitCode = 2
    }
    finally {
        Exit-ManagerInstanceLock -LockStream $script:ManagerInstanceLock
    }
    exit $schedulerExitCode
}

if ($ScheduledRefresh) {
    $refreshExitCode = 0
    try {
        Invoke-RefreshAllSources -Scheduled
        Write-Log 'Scheduled source refresh run finished.'
    }
    catch {
        Write-Log $_.Exception.Message 'ERROR'
        $refreshExitCode = 2
    }
    finally {
        Exit-ManagerInstanceLock -LockStream $script:ManagerInstanceLock
    }
    exit $refreshExitCode
}

if ([bool]$script:ImportSettings.ProxyAutoDiscoverEnabled) { Start-ProxyBackgroundWorker }

try {
do {
    Write-ArchiveHost ''
    Clear-Host
    Write-ArchiveHost '===== Archive TV Source Library Manager - Fresh v6.9.65 =====' -ForegroundColor Cyan
    Write-ArchiveHost ''
    Write-ArchiveHost 'INITIAL CONTENT WORKFLOW' -MenuSectionColor White
    Write-ArchiveHost 'Build your source inventories, curated Master Libraries, Profiles and Channels in sequence.' -MenuSectionColor White
    Write-ArchiveHost ''
    Write-ArchiveHost '  Import, register, resume, recover and manage complete Large M3U source inventories.' -MenuSectionColor Cyan
    Write-ArchiveHost '1 LARGE M3U SOURCE MANAGEMENT' -MenuSectionColor Cyan
    Write-ArchiveHost ''
    Write-ArchiveHost '  Create and manage Programme, Commercial and merged Programme + Commercial Master Libraries.' -MenuSectionColor Magenta
    Write-ArchiveHost '2 PROGRAMME AND COMMERCIAL MASTER LIBRARIES' -MenuSectionColor Magenta
    Write-ArchiveHost ''
    Write-ArchiveHost '  Combine Master Libraries and apply genre, decade and custom-label filters.' -MenuSectionColor Cyan
    Write-ArchiveHost '3 PROFILE MANAGEMENT' -MenuSectionColor Cyan
    Write-ArchiveHost ''
    Write-ArchiveHost '  Define programme channels and configure their content-splitting rules.' -MenuSectionColor Yellow
    Write-ArchiveHost '4 CHANNEL MANAGEMENT' -MenuSectionColor Yellow
    Write-ArchiveHost ''
    Write-ArchiveHost '  Write operational channel playlists from saved channel definitions.' -MenuSectionColor DarkCyan
    Write-ArchiveHost '5 PUBLISH CHANNEL PLAYLISTS' -MenuSectionColor DarkCyan
    Write-ArchiveHost ''
    Write-ArchiveHost ''
    Write-ArchiveHost ''
    Write-ArchiveHost ''
    Write-ArchiveHost ''
    Write-ArchiveHost 'ONGOING MANAGEMENT' -MenuSectionColor Gray
    Write-ArchiveHost 'Maintain, update and inspect your existing Archive TV setup.' -MenuSectionColor Gray
    Write-ArchiveHost ''
    Write-ArchiveHost '  Generate randomized playback selections.' -MenuSectionColor DarkYellow
    Write-ArchiveHost '6 RANDOMIZATION' -MenuSectionColor DarkYellow
    Write-ArchiveHost ''
    Write-ArchiveHost '  Configure scheduled source refreshes and hierarchy updates.' -MenuSectionColor White
    Write-ArchiveHost '7 SCHEDULING AND AUTOMATION' -MenuSectionColor White
    Write-ArchiveHost ''
    Write-ArchiveHost '  Manage playback runtime controls and randomized selections.' -MenuSectionColor DarkMagenta
    Write-ArchiveHost '8 LIVE PLAYBACK' -MenuSectionColor DarkMagenta
    Write-ArchiveHost ''
    Write-ArchiveHost '  Review inventory, checkpoints, logs, backups and diagnostics.' -MenuSectionColor Gray
    Write-ArchiveHost '9 SYSTEM AND MAINTENANCE' -MenuSectionColor Gray
    Write-ArchiveHost ''
    Write-ArchiveHost '0 EXIT' -MenuSectionColor DarkGray
    $choice = Read-Host 'Select section (0=Exit)'

    if ([string]::IsNullOrWhiteSpace([string]$choice)) { break }
    if ($choice -match '^[1-9]$') {
        Show-ArchiveHelpDialog -Title ('Archive TV Main Menu - Section ' + $choice) -Message (Get-ArchiveMenuHelp -Menu 'Main' -Choice $choice)
    }

    try {
        switch ($choice) {
            '1' { Show-SourceMenu }
            '2' { Show-MasterMenu }
            '3' { Show-ProfileMenu }
            '4' { Show-ChannelMenu }
            '5' { Show-PublishMenu }
            '6' { Show-RandomizationMenu }
            '7' { Show-SchedulingMenu }
            '8' { Show-LiveMenu }
            '9' { Show-SystemMenu }
            '0' { break }
            default { Write-ArchiveHost 'Invalid selection.' }
        }
    }
    catch {
        Write-Log $_.Exception.Message 'ERROR'
        if ($_.ScriptStackTrace) {
            Write-Log ($_.ScriptStackTrace -replace '[\r\n]+',' | ') 'ERROR'
        }
    }
} while ($choice -ne '0')
}
finally {
    Exit-ManagerInstanceLock -LockStream $script:ManagerInstanceLock
}

Write-Log 'Fresh v6.9.51 exited.'





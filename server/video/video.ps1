# Haalt van een video op social media de tekst op: titel, bijschrift en thumbnail,
# en wat er in de video gezegd wordt. Eerst via de ondertitels van het platform
# (snel); zijn die er niet en staat het recept ook niet in de beschrijving, dan
# schrijft whisper.cpp de spraak zelf uit.
#
# Wordt aangeroepen door de Recepten-server (pb_hooks\importeren.pb.js) en schrijft
# het resultaat als JSON naar <Map>\resultaat.json. Stopt altijd met code 0; een
# probleem staat in het veld "fout".
param(
    [Parameter(Mandatory = $true)][string]$Url,
    [Parameter(Mandatory = $true)][string]$Map
)

$ErrorActionPreference = 'Continue'
$env:PYTHONUTF8 = '1'
$basis = $PSScriptRoot
$ytdlp = Join-Path $basis 'yt-dlp.exe'
$ffmpeg = Join-Path $basis 'ffmpeg.exe'
$whisper = Join-Path $basis 'whisper\whisper-cli.exe'
$model = Join-Path $basis 'ggml-small-q5_1.bin'
$vad = Join-Path $basis 'ggml-silero-v6.2.0.bin'
$maxMinuten = 15

$res = [ordered]@{ titel = ''; beschrijving = ''; thumbnail = ''; maker = ''; duur = 0; tekstBron = ''; spraak = ''; fout = '' }
$utf8 = New-Object System.Text.UTF8Encoding $false

function Klaar {
    [IO.File]::WriteAllText((Join-Path $Map 'resultaat.json'), ($res | ConvertTo-Json -Compress), $utf8)
    exit 0
}

function Melding([string]$tekst) {
    if ($tekst -match 'login|log in|cookies|rate.limit|private|not available|Requested content') {
        return 'Deze video is niet openbaar te bekijken: het platform vraagt om in te loggen.'
    }
    if ($tekst -match 'Unsupported URL') { return 'Deze link wordt niet herkend als video.' }
    if ($tekst -match '404|does not exist|removed|deleted') { return 'Deze video bestaat niet (meer).' }
    if ($tekst -match 'timed out|getaddrinfo|Unable to download') { return 'De video kon niet worden opgehaald. Probeer het later nog eens.' }
    return 'De video kon niet worden opgehaald.'
}

# yt-dlp, ffmpeg of whisper starten; geeft de uitvoer terug als tekst.
function Start-Hulpmiddel([string]$programma, [string[]]$argumenten) {
    $uit = & $programma @argumenten 2>&1 | ForEach-Object { "$_" }
    return ($uit -join "`n")
}

foreach ($nodig in $ytdlp, $ffmpeg, $whisper, $model, $vad) {
    if (-not (Test-Path $nodig)) { $res.fout = 'Video''s uitschrijven is op de server niet (volledig) geïnstalleerd.'; Klaar }
}

# 1. Gegevens van de video en de ondertitels van het platform.
$metaBestand = Join-Path $Map 'meta.json'
$uit = Start-Hulpmiddel $ytdlp @(
    '--skip-download', '--no-playlist', '--no-warnings', '--socket-timeout', '20',
    '--print-to-file', '%(.{title,description,thumbnail,uploader,duration})j', $metaBestand,
    '--write-subs', '--write-auto-subs', '--sub-langs', 'nl.*,en.*', '--sub-format', 'vtt/srt/best',
    '--convert-subs', 'vtt', '--ffmpeg-location', $ffmpeg,
    '-o', (Join-Path $Map 'video.%(ext)s'), '--', $Url)
if (-not (Test-Path $metaBestand)) { $res.fout = Melding $uit; Klaar }

$meta = [IO.File]::ReadAllText($metaBestand, $utf8) | ConvertFrom-Json
$res.titel = [string]$meta.title
$res.beschrijving = [string]$meta.description
$res.thumbnail = [string]$meta.thumbnail
$res.maker = [string]$meta.uploader
if ($meta.duration) { $res.duur = [int][double]$meta.duration }

# Ondertitels: Nederlands heeft voorrang, dan Engels.
$ondertitels = Get-ChildItem -Path $Map -Filter 'video.*.vtt' -ErrorAction SilentlyContinue |
    Sort-Object @{ Expression = { if ($_.Name -match '\.nl') { 0 } elseif ($_.Name -match '\.en') { 1 } else { 2 } } }, Name
if ($ondertitels) {
    $vorige = @()
    $zinnen = New-Object System.Collections.Generic.List[string]
    foreach ($regel in [IO.File]::ReadAllLines($ondertitels[0].FullName, $utf8)) {
        if (-not $regel.Trim() -or $regel -match '^(WEBVTT|Kind:|Language:|NOTE|STYLE)' -or $regel -match '-->' -or $regel -match '^\d+$') { continue }
        $t = ($regel -replace '<[^>]+>', '' -replace '&amp;', '&' -replace '&nbsp;', ' ').Trim()
        # Automatische ondertitels herhalen regels; die maar één keer meenemen.
        if ($t -and $vorige -notcontains $t) { $zinnen.Add($t); $vorige = @($vorige + $t | Select-Object -Last 3) }
    }
    if ($zinnen.Count -gt 0) {
        $res.spraak = ($zinnen -join ' ')
        $res.tekstBron = 'ondertitels'
        Klaar
    }
}

# Staat het recept al in de beschrijving (minstens 3 hoeveelheden zoals "250 g" of
# "2 el")? Dan is uitschrijven niet nodig; dat scheelt minuten wachten.
$eenheden = 'g|gr|gram|kg|kilo|mg|ml|cl|dl|l|liter|el|tl|eetlepels?|theelepels?|stuks?|tenen|teen|teentjes?|blikjes?|blik|snufje|scheutje|zakjes?|pak|bos|bosje|plakjes?|cups?|tbsp|tsp|oz'
$hoeveelheden = [regex]::Matches($res.beschrijving, "(?<![\w.,])\d+(?:[.,/]\d+)?\s*(?:$eenheden)(?![\w])", 'IgnoreCase').Count
if ($hoeveelheden -ge 3) {
    $res.tekstBron = 'beschrijving'
    Klaar
}

# 2. Geen ondertitels: zelf de spraak uitschrijven.
if ($res.duur -gt $maxMinuten * 60) { $res.fout = "Deze video is langer dan $maxMinuten minuten; die schrijf ik niet uit."; Klaar }

$uit = Start-Hulpmiddel $ytdlp @('-f', 'ba/w/b', '--no-playlist', '--no-warnings', '--max-filesize', '300M',
    '--socket-timeout', '20', '-o', (Join-Path $Map 'media.%(ext)s'), '--', $Url)
$media = Get-ChildItem -Path $Map -Filter 'media.*' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $media) { $res.fout = Melding $uit; Klaar }

$wav = Join-Path $Map 'audio.wav'
$null = Start-Hulpmiddel $ffmpeg @('-nostdin', '-loglevel', 'error', '-y', '-i', $media.FullName, '-vn', '-ar', '16000', '-ac', '1', '-c:a', 'pcm_s16le', $wav)
if (-not (Test-Path $wav)) { $res.fout = 'Het geluid van de video kon niet worden gelezen.'; Klaar }

# Alleen stukken waarin gesproken wordt (--vad), in het Nederlands.
# De helft van de processorkernen, zodat Plex en de rest blijven draaien.
$kernen = [Math]::Max(2, [Math]::Min(8, [int]([Environment]::ProcessorCount / 2)))
$null = Start-Hulpmiddel $whisper @('-m', $model, '--vad', '-vm', $vad, '-f', $wav, '-l', 'nl', '-otxt', '-of', (Join-Path $Map 'spraak'), '-np', '-t', "$kernen")
$tekstBestand = Join-Path $Map 'spraak.txt'
if (Test-Path $tekstBestand) {
    # Bij alleen muziek "hoort" whisper soms vaste zinnen; die weglaten.
    $regels = [IO.File]::ReadAllLines($tekstBestand, $utf8) | ForEach-Object { $_.Trim() } | Where-Object {
        $_ -and $_ -notmatch 'ondertitel|amara\.org|bedankt voor het kijken|thanks for watching|^\[.*\]$|^\(.*\)$|^\*.*\*$'
    }
    $res.spraak = ($regels -join ' ')
    $res.tekstBron = 'spraak'
}
Klaar

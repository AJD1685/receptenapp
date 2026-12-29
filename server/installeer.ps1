<#
  Recepten-server installeren of bijwerken op een Windows-pc.

  Gebruik (in PowerShell, "Als administrator uitvoeren"), vanuit deze map:
      powershell -ExecutionPolicy Bypass -File .\installeer.ps1
  Verhuizen naar een nieuwe server: zie LEESMIJ.md (met -Herstel <back-upbestand.zip>).

  Wat het doet:
  - zet PocketBase (de database) en Caddy (https) in C:\ReceptenServer
  - controleert de downloads met de officiële controlegetallen
  - start alles automatisch bij het opstarten van de pc (ook zonder inloggen)
  - houdt het DuckDNS-adres bij en opent poort 80 en 443 in de Windows-firewall
  - controleert de tekstherkenning van Windows (foto's en PDF's lezen in de webapp)
  - vraagt (eenmalig) een Gmail-adres om herstelmails te sturen bij een vergeten wachtwoord
  - vraagt (eenmalig) een DeepL-sleutel om Engelse recepten te vertalen in de webapp
  Opnieuw uitvoeren = bijwerken; je recepten en instellingen blijven bewaard.
  Andere DeepL-sleutel invullen: installeer.ps1 -NieuweDeepLSleutel
  Ander mailadres voor "wachtwoord vergeten": installeer.ps1 -NieuweMail
#>
param(
  [string]$Map = 'C:\ReceptenServer',
  [string]$Herstel = '',
  # Zonder het uitschrijven van video's (scheelt ongeveer 320 MB).
  [switch]$ZonderVideo,
  # Opnieuw om de DeepL-sleutel vragen (bijv. een nieuwe, of om vertalen uit te zetten).
  [switch]$NieuweDeepLSleutel,
  # Opnieuw om het mailadres voor herstelmails vragen (of om mailen uit te zetten).
  [switch]$NieuweMail
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# Vaste versies met de controlegetallen zoals de makers ze publiceren.
$PocketBase = @{
  Versie = '0.40.6'
  Url    = 'https://github.com/pocketbase/pocketbase/releases/download/v0.40.6/pocketbase_0.40.6_windows_amd64.zip'
  Sha256 = '33a2a1d255cadded77346fc7f5de37dca21ba4bad0d9cae0235a50b3b703d6d9'
}
$Caddy = @{
  Versie = '2.11.9'
  Url    = 'https://github.com/caddyserver/caddy/releases/download/v2.11.9/caddy_2.11.9_windows_amd64.zip'
  Sha512 = '98753d5d42650383d00619ac70917a217141f9e92314185bf6c1b8b439cfcfdf8393da0ebb4675c8cb3b23d29a19aabe99dc5aca64fa1bfc3a1ba22509b06871'
}
$Video = @{
  YtDlp         = 'https://github.com/yt-dlp/yt-dlp/releases/download/2026.12.12/yt-dlp.exe'
  YtDlpSha256   = '4ecf269cf8d492df9a1e5c8b52658a2b531bb18cb7739045229707fa3d8c76b6'
  Whisper       = 'https://github.com/ggml-org/whisper.cpp/releases/download/b5907/whisper-bin-x64.zip'
  WhisperSha256 = 'ecca07b277d943e9b9f4712856a144b857271a6b333104e511e1988e80db582b'
  Ffmpeg        = 'https://github.com/GyanD/codexffmpeg/releases/download/9.1/ffmpeg-9.1-essentials_build.zip'
  FfmpegSha256  = 'b9bbbb3acece000cbeec994f856649354e52c773807841e78908374b24d658fd'
  Model         = 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small-q5_1.bin'
  ModelSha256   = 'ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb'
  Vad           = 'https://huggingface.co/ggml-org/whisper-vad/resolve/main/ggml-silero-v6.2.0.bin'
  VadSha256     = '2aa269b785eeb53a82983a20501ddf7c1d9c48e33ab63a41391ac6c9f7fb6987'
}
$WebApp = 'https://ajd1685.github.io/receptenapp/'
$Taken = 'Recepten PocketBase', 'Recepten Caddy', 'Recepten DuckDNS'

function Stap($tekst) { Write-Host ''; Write-Host "== $tekst" -ForegroundColor Cyan }
function Goed($tekst) { Write-Host "   $tekst" -ForegroundColor Green }
function Let-Op($tekst) { Write-Host "   $tekst" -ForegroundColor Yellow }

# --- Controles vooraf -------------------------------------------------------
$beheerder = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
  [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $beheerder) { throw 'Start PowerShell met "Als administrator uitvoeren" en probeer opnieuw.' }
$bron = $PSScriptRoot
foreach ($nodig in 'pb_hooks', 'pb_migrations') {
  if (-not (Test-Path (Join-Path $bron $nodig))) { throw "De map '$nodig' ontbreekt naast dit script." }
}

New-Item -ItemType Directory -Force $Map | Out-Null
$instellingenBestand = Join-Path $Map 'instellingen.json'

# --- Verhuizen: back-up van de oude server terugzetten ----------------------
if ($Herstel) {
  Stap 'Back-up van de oude server terugzetten'
  if (-not (Test-Path $Herstel)) { throw "Back-upbestand niet gevonden: $Herstel" }
  foreach ($t in $Taken) { Stop-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue }
  Get-Process pocketbase, caddy -ErrorAction SilentlyContinue | Stop-Process -Force
  Expand-Archive -Force $Herstel $Map
  Goed 'Recepten, accounts, certificaat en instellingen teruggezet.'
}

# --- Instellingen (alleen de eerste keer vragen) ----------------------------
$eersteKeer = -not (Test-Path $instellingenBestand)
if ($eersteKeer) {
  Stap 'Gegevens voor DuckDNS'
  Write-Host '   Maak op https://www.duckdns.org een (gratis) adres aan, bijvoorbeeld "arjan-recepten".'
  $sub = (Read-Host '   Naam van je DuckDNS-adres (zonder .duckdns.org)').Trim().ToLower() -replace '\.duckdns\.org$', ''
  if ($sub -notmatch '^[a-z0-9-]+$') { throw 'Die naam klopt niet; gebruik alleen letters, cijfers en streepjes.' }
  $token = (Read-Host '   Je DuckDNS-token (staat bovenaan op duckdns.org)').Trim()
  if ($token -notmatch '^[0-9a-f-]{36}$') { throw 'Dat lijkt geen DuckDNS-token te zijn.' }
  @{ domein = "$sub.duckdns.org"; duckdnsNaam = $sub; duckdnsToken = $token } |
    ConvertTo-Json | Set-Content -Encoding UTF8 $instellingenBestand
}
# Alleen administrators en het systeem mogen dit bestand lezen (er staat het token in).
icacls $instellingenBestand /inheritance:r /grant:r 'SYSTEM:F' '*S-1-5-32-544:F' | Out-Null
$inst = Get-Content -Raw $instellingenBestand | ConvertFrom-Json
$domein = $inst.domein
Goed "Adres: https://$domein"

# --- Vertalen met DeepL (Engelse recepten in de webapp) ----------------------
# De sleutel staat alleen in instellingen.json op deze pc, nooit in de app.
if (-not ($inst.PSObject.Properties.Name -contains 'deeplSleutel') -or $NieuweDeepLSleutel) {
  Stap 'Engelse recepten vertalen met DeepL (mag je overslaan)'
  Write-Host '   Maak een gratis account "DeepL API Free" op https://www.deepl.com/pro-api'
  Write-Host '   en kopieer daar onder Account de sleutel (eindigt op :fx).'
  Write-Host '   Plak hem hieronder (je ziet niets verschijnen) of druk op Enter om over te slaan.'
  $veilig = Read-Host '   DeepL-sleutel' -AsSecureString
  $deepl = ([Runtime.InteropServices.Marshal]::PtrToStringBSTR(
      [Runtime.InteropServices.Marshal]::SecureStringToBSTR($veilig))).Trim()
  if ($deepl -and $deepl -notmatch '^[0-9A-Za-z-]{20,}(:fx)?$') { throw 'Dat lijkt geen DeepL-sleutel te zijn.' }
  $inst | Add-Member -Force -NotePropertyName deeplSleutel -NotePropertyValue $deepl
  $inst | ConvertTo-Json | Set-Content -Encoding UTF8 $instellingenBestand
  $deepl = $null
}
if ($inst.deeplSleutel) {
  $deeplAdres = if ($inst.deeplSleutel.EndsWith(':fx')) { 'https://api-free.deepl.com' } else { 'https://api.deepl.com' }
  try {
    $gebruik = Invoke-RestMethod -UseBasicParsing "$deeplAdres/v2/usage" -Headers @{ Authorization = "DeepL-Auth-Key $($inst.deeplSleutel)" }
    Goed ("Vertalen met DeepL staat aan ({0:N0} van {1:N0} tekens gebruikt deze maand)." -f
      $gebruik.character_count, $gebruik.character_limit)
  } catch {
    Let-Op 'De DeepL-sleutel werkt niet. Vul hem opnieuw in met: installeer.ps1 -NieuweDeepLSleutel'
  }
} else {
  Let-Op 'Vertalen in de webapp staat uit. Aanzetten kan later met: installeer.ps1 -NieuweDeepLSleutel'
}

# --- Herstelmails (wachtwoord vergeten) ---------------------------------------
# Het app-wachtwoord staat alleen op deze pc, nooit in de app of op GitHub.
if (-not ($inst.PSObject.Properties.Name -contains 'mailAdres') -or $NieuweMail) {
  Stap 'Mail sturen bij een vergeten wachtwoord (mag je overslaan)'
  Write-Host '   Gebruik een apart Gmail-adres, alleen voor Recepten:'
  Write-Host '   1. Zet tweestapsverificatie aan: https://myaccount.google.com/security'
  Write-Host '   2. Maak een app-wachtwoord: https://myaccount.google.com/apppasswords'
  $mailAdres = (Read-Host '   Gmail-adres (Enter = overslaan)').Trim()
  $mailWachtwoord = ''
  if ($mailAdres) {
    if ($mailAdres -notmatch '^[^@\s]+@[^@\s]+\.[^@\s]+$') { throw 'Dat lijkt geen e-mailadres te zijn.' }
    Write-Host '   Plak het app-wachtwoord van 16 letters (je ziet niets verschijnen).'
    $veilig = Read-Host '   App-wachtwoord' -AsSecureString
    $mailWachtwoord = [Runtime.InteropServices.Marshal]::PtrToStringBSTR(
      [Runtime.InteropServices.Marshal]::SecureStringToBSTR($veilig)) -replace '\s', ''
    Write-Host "   Proefmail sturen naar $mailAdres..."
    $smtp = New-Object Net.Mail.SmtpClient 'smtp.gmail.com', 587
    try {
      $smtp.EnableSsl = $true
      $smtp.Credentials = New-Object Net.NetworkCredential $mailAdres, $mailWachtwoord
      $smtp.Send($mailAdres, $mailAdres, 'Recepten kan mail sturen', 'Dit is een proefmail van je Recepten-server. Het werkt!')
      Goed 'De proefmail is verstuurd.'
    } catch {
      Let-Op "Mailen lukt niet: $($_.Exception.Message)"
      Let-Op 'Controleer het adres en het app-wachtwoord en probeer opnieuw met: installeer.ps1 -NieuweMail'
      $mailAdres = $null # niet opslaan; wat er stond blijft staan
    } finally { $smtp.Dispose() }
  }
  if ($null -ne $mailAdres) {
    $inst | Add-Member -Force -NotePropertyName mailAdres -NotePropertyValue $mailAdres
    $inst | Add-Member -Force -NotePropertyName mailWachtwoord -NotePropertyValue $mailWachtwoord
    $inst | ConvertTo-Json | Set-Content -Encoding UTF8 $instellingenBestand
  }
  $mailWachtwoord = $null
}
if ($inst.mailAdres) {
  Goed "Herstelmails worden verstuurd vanaf $($inst.mailAdres)."
} else {
  Let-Op 'Herstelmails staan uit. Aanzetten kan later met: installeer.ps1 -NieuweMail'
}

# --- Downloaden en controleren ----------------------------------------------
function Haal-Op($naam, $info, $algoritme, $verwacht) {
  $zip = Join-Path $env:TEMP "$naam-$($info.Versie).zip"
  Write-Host "   $naam $($info.Versie) downloaden..."
  Invoke-WebRequest -UseBasicParsing $info.Url -OutFile $zip
  $hash = (Get-FileHash -Algorithm $algoritme $zip).Hash.ToLower()
  if ($hash -ne $verwacht) {
    Remove-Item $zip -Force
    throw "Het controlegetal van $naam klopt niet. De download is niet vertrouwd en is weggegooid."
  }
  Goed "$naam is echt (controlegetal klopt)."
  return $zip
}
Stap 'Programma''s ophalen'
$pbZip = Haal-Op 'PocketBase' $PocketBase 'SHA256' $PocketBase.Sha256
$caddyZip = Haal-Op 'Caddy' $Caddy 'SHA512' $Caddy.Sha512

Stap 'Installeren'
foreach ($t in $Taken) { Stop-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue }
Get-Process pocketbase, caddy -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 1
$tijdelijk = Join-Path $env:TEMP 'recepten-uitpakken'
Remove-Item -Recurse -Force $tijdelijk -ErrorAction SilentlyContinue
Expand-Archive -Force $pbZip (Join-Path $tijdelijk 'pb')
Expand-Archive -Force $caddyZip (Join-Path $tijdelijk 'caddy')
Copy-Item -Force (Join-Path $tijdelijk 'pb\pocketbase.exe') $Map
Copy-Item -Force (Join-Path $tijdelijk 'caddy\caddy.exe') $Map
Remove-Item -Recurse -Force $tijdelijk, $pbZip, $caddyZip
foreach ($m in 'pb_hooks', 'pb_migrations') {
  $doel = Join-Path $Map $m
  Remove-Item -Recurse -Force $doel -ErrorAction SilentlyContinue
  Copy-Item -Recurse (Join-Path $bron $m) $doel
}
$pb = Join-Path $Map 'pocketbase.exe'
$pbArgs = @('--dir', (Join-Path $Map 'pb_data'), '--hooksDir', (Join-Path $Map 'pb_hooks'),
  '--migrationsDir', (Join-Path $Map 'pb_migrations'))
& $pb migrate up @pbArgs | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'De database kon niet worden bijgewerkt.' }
Goed "PocketBase en Caddy staan in $Map"

# --- Foto's en PDF's lezen (webapp) -----------------------------------------
# pb_hooks\foto.ps1 gebruikt de tekstherkenning die in Windows zit. Die heeft een
# Nederlandse of Engelse taal nodig.
Stap 'Tekstherkenning van Windows (foto''s en PDF''s lezen in de webapp)'
function Ocr-Talen {
  try {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
    return @([Windows.Media.Ocr.OcrEngine]::AvailableRecognizerLanguages | ForEach-Object { $_.LanguageTag })
  } catch { return @() }
}
$ocrTalen = Ocr-Talen
if (-not ($ocrTalen | Where-Object { $_ -match '^(nl|en)' })) {
  Let-Op 'De Nederlandse tekstherkenning van Windows ontbreekt (een paar MB via Windows Update).'
  if ((Read-Host '   Nu installeren? (j/n)') -match '^j') {
    Get-WindowsCapability -Online -Name 'Language.OCR~~~nl-NL*' | Add-WindowsCapability -Online | Out-Null
    $ocrTalen = Ocr-Talen
  }
}
if ($ocrTalen | Where-Object { $_ -match '^(nl|en)' }) {
  Goed ("Foto's en PDF's lezen werkt (talen: " + ($ocrTalen -join ', ') + ').')
} else {
  Let-Op 'Foto''s lezen in de webapp werkt nog niet: installeer in Windows-instellingen de taal Nederlands.'
}

# --- Video's uitschrijven (recepten uit TikTok, Instagram, YouTube) ----------
# yt-dlp haalt de video op, ffmpeg haalt het geluid eruit, whisper.cpp schrijft
# de spraak uit. Bestanden die er al (goed) staan, worden niet opnieuw gedownload.
function Haal-Bestand($naam, $url, $sha256, $doel) {
  if ((Test-Path $doel) -and (Get-FileHash -Algorithm SHA256 $doel).Hash.ToLower() -eq $sha256) {
    Goed "$naam staat er al."
    return $false
  }
  Write-Host "   $naam downloaden..."
  $tmp = "$doel.download"
  Invoke-WebRequest -UseBasicParsing $url -OutFile $tmp
  if ((Get-FileHash -Algorithm SHA256 $tmp).Hash.ToLower() -ne $sha256) {
    Remove-Item $tmp -Force
    throw "Het controlegetal van $naam klopt niet. De download is niet vertrouwd en is weggegooid."
  }
  Move-Item -Force $tmp $doel
  Goed "$naam is echt (controlegetal klopt)."
  return $true
}
if (-not $ZonderVideo) {
  Stap 'Video''s uitschrijven installeren (ongeveer 320 MB)'
  $videoMap = Join-Path $Map 'video'
  New-Item -ItemType Directory -Force (Join-Path $videoMap 'whisper') | Out-Null
  Copy-Item -Force (Join-Path $bron 'video\video.ps1') $videoMap
  # yt-dlp werkt zichzelf elke week bij (zie hieronder); alleen downloaden als hij ontbreekt.
  $ytdlp = Join-Path $videoMap 'yt-dlp.exe'
  if (-not (Test-Path $ytdlp)) { $null = Haal-Bestand 'yt-dlp' $Video.YtDlp $Video.YtDlpSha256 $ytdlp } else { Goed 'yt-dlp staat er al.' }
  $null = Haal-Bestand 'Spraakmodel' $Video.Model $Video.ModelSha256 (Join-Path $videoMap 'ggml-small-q5_1.bin')
  $null = Haal-Bestand 'Spraakdetectie' $Video.Vad $Video.VadSha256 (Join-Path $videoMap 'ggml-silero-v6.2.0.bin')
  $wZip = Join-Path $env:TEMP 'whisper-bin-x64.zip'
  if (Haal-Bestand 'whisper.cpp' $Video.Whisper $Video.WhisperSha256 $wZip) {
    $uit = Join-Path $env:TEMP 'recepten-whisper'
    Remove-Item -Recurse -Force $uit -ErrorAction SilentlyContinue
    Expand-Archive -Force $wZip $uit
    Get-ChildItem -Recurse $uit -Include 'whisper-cli.exe', 'whisper.dll', 'ggml*.dll' |
      Copy-Item -Force -Destination (Join-Path $videoMap 'whisper')
    Remove-Item -Recurse -Force $uit
  }
  $fZip = Join-Path $env:TEMP 'ffmpeg-essentials.zip'
  if (Haal-Bestand 'ffmpeg' $Video.Ffmpeg $Video.FfmpegSha256 $fZip) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $z = [IO.Compression.ZipFile]::OpenRead($fZip)
    try {
      $exe = $z.Entries | Where-Object { $_.Name -eq 'ffmpeg.exe' } | Select-Object -First 1
      [IO.Compression.ZipFileExtensions]::ExtractToFile($exe, (Join-Path $videoMap 'ffmpeg.exe'), $true)
    } finally { $z.Dispose() }
  }
  Goed "Video-onderdelen staan in $videoMap"
}

# --- Beheerder van de server (eerste keer) ----------------------------------
$beheerMail = $null
$beheerWachtwoord = $null
if ($eersteKeer -and -not $Herstel) {
  Stap 'Beheerder van de server'
  Write-Host '   Hiermee log je in op het beheerscherm (alleen bereikbaar vanuit je eigen netwerk).'
  $beheerMail = (Read-Host '   Je e-mailadres').Trim()
  $veilig = Read-Host '   Kies een sterk wachtwoord (minstens 12 tekens)' -AsSecureString
  $beheerWachtwoord = [Runtime.InteropServices.Marshal]::PtrToStringBSTR(
    [Runtime.InteropServices.Marshal]::SecureStringToBSTR($veilig))
  if ($beheerWachtwoord.Length -lt 12) { throw 'Het wachtwoord moet minstens 12 tekens hebben.' }
  & $pb superuser upsert $beheerMail $beheerWachtwoord @pbArgs | Out-Null
  if ($LASTEXITCODE -ne 0) { throw 'De beheerder kon niet worden aangemaakt.' }
  Goed 'Beheerder aangemaakt.'
}

# --- Caddy: https en afscherming van het beheerscherm -----------------------
$caddyData = (Join-Path $Map 'caddy-data') -replace '\\', '/'
@"
{
	storage file_system {
		root $caddyData
	}
}

$domein {
	encode gzip

	# Beheerscherm en beheerders-login: alleen vanuit het eigen netwerk.
	@beheer path /_ /_/* /api/collections/_superusers/*
	handle @beheer {
		@thuis remote_ip private_ranges
		handle @thuis {
			reverse_proxy 127.0.0.1:8090
		}
		respond "Niet beschikbaar" 403
	}

	handle {
		reverse_proxy 127.0.0.1:8090
	}
}
"@ | Set-Content -Encoding ASCII (Join-Path $Map 'Caddyfile')

# --- DuckDNS bijhouden ------------------------------------------------------
@'
# Geeft DuckDNS het huidige internetadres van dit huis door.
$inst = Get-Content -Raw (Join-Path $PSScriptRoot 'instellingen.json') | ConvertFrom-Json
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$url = "https://www.duckdns.org/update?domains=$($inst.duckdnsNaam)&token=$($inst.duckdnsToken)&ip="
$antwoord = Invoke-RestMethod -UseBasicParsing $url
Set-Content -Encoding UTF8 (Join-Path $PSScriptRoot 'duckdns-laatste.txt') "$(Get-Date -Format s) $antwoord"
'@ | Set-Content -Encoding UTF8 (Join-Path $Map 'duckdns.ps1')

# --- Automatisch starten ----------------------------------------------------
Stap 'Automatisch starten bij het opstarten van de pc'
$systeem = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$opnieuw = New-ScheduledTaskSettingsSet -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) `
  -ExecutionTimeLimit ([TimeSpan]::Zero) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
$bijStart = New-ScheduledTaskTrigger -AtStartup

$pbActie = New-ScheduledTaskAction -Execute $pb -WorkingDirectory $Map `
  -Argument ("serve --http 127.0.0.1:8090 --dev=false " + (($pbArgs | ForEach-Object { '"' + $_ + '"' }) -join ' '))
Register-ScheduledTask -Force -TaskName $Taken[0] -Action $pbActie -Trigger $bijStart -Principal $systeem `
  -Settings $opnieuw -Description 'Database van de Recepten-app' | Out-Null

$caddyActie = New-ScheduledTaskAction -Execute (Join-Path $Map 'caddy.exe') -WorkingDirectory $Map `
  -Argument ('run --config "' + (Join-Path $Map 'Caddyfile') + '" --adapter caddyfile')
Register-ScheduledTask -Force -TaskName $Taken[1] -Action $caddyActie -Trigger $bijStart -Principal $systeem `
  -Settings $opnieuw -Description 'Beveiligde verbinding (https) voor de Recepten-app' | Out-Null

$elkeVijf = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5)
$duckActie = New-ScheduledTaskAction -Execute 'powershell.exe' -WorkingDirectory $Map `
  -Argument ('-NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $Map 'duckdns.ps1') + '"')
Register-ScheduledTask -Force -TaskName $Taken[2] -Action $duckActie -Trigger @($bijStart, $elkeVijf) `
  -Principal $systeem -Settings $opnieuw -Description 'Houdt het DuckDNS-adres van de Recepten-server bij' | Out-Null
if (-not $ZonderVideo) {
  # Elke maandagnacht yt-dlp bijwerken: TikTok en Instagram veranderen vaak iets.
  # yt-dlp controleert zelf de handtekening van de nieuwe versie.
  $wekelijks = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday -At 3am
  $ytActie = New-ScheduledTaskAction -Execute (Join-Path $Map 'video\yt-dlp.exe') -Argument '-U' `
    -WorkingDirectory (Join-Path $Map 'video')
  Register-ScheduledTask -Force -TaskName 'Recepten yt-dlp bijwerken' -Action $ytActie -Trigger $wekelijks `
    -Principal $systeem -Settings (New-ScheduledTaskSettingsSet -StartWhenAvailable) `
    -Description 'Houdt yt-dlp (video''s ophalen voor de Recepten-app) up-to-date' | Out-Null
}
Goed 'Taken aangemaakt.'

# --- Firewall ---------------------------------------------------------------
Get-NetFirewallRule -DisplayName 'Recepten (https)' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName 'Recepten (https)' -Direction Inbound -Action Allow -Protocol TCP `
  -LocalPort 80, 443 -Program (Join-Path $Map 'caddy.exe') | Out-Null
Goed 'Poort 80 en 443 open in de Windows-firewall (alleen voor Caddy).'

# --- Starten en controleren -------------------------------------------------
Stap 'Starten'
foreach ($t in $Taken) { Start-ScheduledTask -TaskName $t }
$werkt = $false
for ($i = 0; $i -lt 20 -and -not $werkt; $i++) {
  Start-Sleep -Seconds 1
  try { $werkt = (Invoke-RestMethod -UseBasicParsing 'http://127.0.0.1:8090/api/health').code -eq 200 } catch {}
}
if ($werkt) { Goed 'PocketBase draait.' } else { Let-Op 'PocketBase reageert nog niet; kijk in Taakplanner bij "Recepten PocketBase".' }
Start-Sleep -Seconds 3
Get-Content (Join-Path $Map 'duckdns-laatste.txt') -ErrorAction SilentlyContinue | ForEach-Object { Goed "DuckDNS: $_" }

# --- Eerste uitnodiging (voor jezelf, als beheerder) -------------------------
if ($beheerWachtwoord -and $werkt) {
  $login = Invoke-RestMethod -UseBasicParsing -Method Post -ContentType 'application/json' `
    'http://127.0.0.1:8090/api/collections/_superusers/auth-with-password' `
    -Body (@{ identity = $beheerMail; password = $beheerWachtwoord } | ConvertTo-Json)
  $uit = Invoke-RestMethod -UseBasicParsing -Method Post -ContentType 'application/json' `
    'http://127.0.0.1:8090/api/collections/uitnodigingen/records' -Headers @{ Authorization = $login.token } `
    -Body (@{ beheerder = $true; verloopt = [DateTimeOffset]::UtcNow.AddDays(30).ToUnixTimeMilliseconds() } | ConvertTo-Json)
  $link = $WebApp + '?server=' + [Uri]::EscapeDataString("https://$domein") + '&uitnodiging=' + $uit.code
  Set-Content -Encoding UTF8 (Join-Path $Map 'eerste-uitnodiging.txt') $link
  Stap 'Klaar! Jouw uitnodiging (je wordt hiermee beheerder)'
  Write-Host "   $link" -ForegroundColor White
  Write-Host '   (ook opgeslagen in eerste-uitnodiging.txt; 30 dagen geldig, één keer te gebruiken)'
  try { Set-Clipboard $link; Goed 'De link staat ook op het klembord.' } catch {}
}
$beheerWachtwoord = $null

Stap 'Nog te doen in je router (eenmalig)'
$ip = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.PrefixOrigin -in 'Dhcp', 'Manual' -and $_.IPAddress -notlike '169.*' } |
  Select-Object -First 1).IPAddress
Write-Host "   - Stuur poort 80 en 443 (TCP) door naar deze pc: $ip"
Write-Host '   - Geef deze pc een vast IP-adres in de router (DHCP-reservering).'
Write-Host "   - Test daarna vanaf je telefoon (wifi uit): https://$domein/api/health"
Write-Host ''
Write-Host "Beheerscherm (op deze pc): http://127.0.0.1:8090/_/" -ForegroundColor Cyan

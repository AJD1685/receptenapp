# Leest de tekst van een foto of PDF met de tekstherkenning die in Windows zit.
# Geen extra programma's nodig; wel de Nederlandse (of Engelse) tekstherkenning van Windows.
#
# Wordt aangeroepen door de Recepten-server (importeren.pb.js) en schrijft het resultaat als
# JSON naar <Map>\resultaat.json:
#   { "paginas": [ [ { "t": "regel", "h": [x1,y1,..,x4,y4], "w": [ ["woord", x, y, b, h], ... ] } ] ],
#     "fout": "" }
# "h" zijn de vier hoekpunten van de regel, met de klok mee vanaf linksboven.
# Stopt altijd met code 0; een probleem staat in het veld "fout".
param(
    [Parameter(Mandatory = $true)][string]$Bestand,
    [Parameter(Mandatory = $true)][string]$Map,
    [int]$MaxPaginas = 4
)

$ErrorActionPreference = 'Stop'
$res = [ordered]@{ paginas = @(); fout = '' }
$utf8 = New-Object System.Text.UTF8Encoding $false

function Klaar {
    [IO.File]::WriteAllText((Join-Path $Map 'resultaat.json'), (ConvertTo-Json $res -Compress -Depth 8), $utf8)
    exit 0
}

try {
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
    $null = [Windows.Storage.Streams.InMemoryRandomAccessStream, Windows.Storage.Streams, ContentType = WindowsRuntime]
    $null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
    $null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics, ContentType = WindowsRuntime]
    $null = [Windows.Data.Pdf.PdfDocument, Windows.Data.Pdf, ContentType = WindowsRuntime]
    $null = [Windows.Globalization.Language, Windows.Globalization, ContentType = WindowsRuntime]
} catch {
    $res.fout = 'De tekstherkenning van Windows is op de server niet beschikbaar.'; Klaar
}

# WinRT-taken afwachten vanuit PowerShell.
$alsTaak = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
    $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
} | Select-Object -First 1
$alsActie = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
    $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction'
} | Select-Object -First 1
function Wacht($bewerking, [Type]$soort) {
    $taak = $alsTaak.MakeGenericMethod($soort).Invoke($null, @($bewerking))
    $null = $taak.Wait(60000)
    return $taak.Result
}
function WachtOpActie($bewerking) {
    $taak = $alsActie.Invoke($null, @($bewerking))
    $null = $taak.Wait(60000)
}

# Nederlands eerst; die leest Engelse tekst ook goed (zelfde letters).
$motor = $null
foreach ($taal in 'nl-NL', 'nl', 'en-US', 'en-GB') {
    $t = [Windows.Globalization.Language]::new($taal)
    if ([Windows.Media.Ocr.OcrEngine]::IsLanguageSupported($t)) {
        $motor = [Windows.Media.Ocr.OcrEngine]::TryCreateFromLanguage($t)
        if ($motor) { break }
    }
}
if (-not $motor) { $motor = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages() }
if (-not $motor) { $res.fout = 'Op de server staat geen Nederlandse of Engelse tekstherkenning van Windows.'; Klaar }
$maxMaat = [Windows.Media.Ocr.OcrEngine]::MaxImageDimension

function Rond([double]$getal) { [Math]::Round($getal, 1) }

# Leest een plaatje (stroom) en geeft de regels terug.
function Lees-Plaatje($stroom) {
    $decoder = Wacht ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stroom)) ([Windows.Graphics.Imaging.BitmapDecoder])
    $b = [double]$decoder.OrientedPixelWidth
    $h = [double]$decoder.OrientedPixelHeight
    $schaal = [Math]::Min(1.0, $maxMaat / [Math]::Max($b, $h))
    $vorm = New-Object Windows.Graphics.Imaging.BitmapTransform
    if ($schaal -lt 1.0) {
        $vorm.ScaledWidth = [uint32][Math]::Floor($decoder.PixelWidth * $schaal)
        $vorm.ScaledHeight = [uint32][Math]::Floor($decoder.PixelHeight * $schaal)
        $vorm.InterpolationMode = [Windows.Graphics.Imaging.BitmapInterpolationMode]::Fant
    }
    $plaatje = Wacht ($decoder.GetSoftwareBitmapAsync(
            [Windows.Graphics.Imaging.BitmapPixelFormat]::Bgra8,
            [Windows.Graphics.Imaging.BitmapAlphaMode]::Premultiplied,
            $vorm,
            [Windows.Graphics.Imaging.ExifOrientationMode]::RespectExifOrientation,
            [Windows.Graphics.Imaging.ColorManagementMode]::DoNotColorManage)) ([Windows.Graphics.Imaging.SoftwareBitmap])
    $uitslag = Wacht ($motor.RecognizeAsync($plaatje)) ([Windows.Media.Ocr.OcrResult])
    $plaatje.Dispose()
    $regels = New-Object System.Collections.ArrayList
    foreach ($regel in $uitslag.Lines) {
        $woorden = @($regel.Words)
        if ($woorden.Count -eq 0) { continue }
        $w = New-Object System.Collections.ArrayList
        foreach ($woord in $woorden) {
            $r = $woord.BoundingRect
            $null = $w.Add(@($woord.Text, (Rond $r.X), (Rond $r.Y), (Rond $r.Width), (Rond $r.Height)))
        }
        # De regel loopt van het eerste tot het laatste woord (zo blijft een scheve regel scheef).
        $a = $woorden[0].BoundingRect
        $z = $woorden[-1].BoundingRect
        $hoeken = @((Rond $a.X), (Rond $a.Y), (Rond ($z.X + $z.Width)), (Rond $z.Y),
            (Rond ($z.X + $z.Width)), (Rond ($z.Y + $z.Height)), (Rond $a.X), (Rond ($a.Y + $a.Height)))
        $null = $regels.Add([ordered]@{ t = $regel.Text; h = $hoeken; w = $w.ToArray() })
    }
    return , $regels.ToArray()
}

try {
    $Bestand = [IO.Path]::GetFullPath($Bestand)
    $bestandObj = Wacht ([Windows.Storage.StorageFile]::GetFileFromPathAsync($Bestand)) ([Windows.Storage.StorageFile])
    $kop = [IO.File]::ReadAllBytes($Bestand)[0..4]
    $isPdf = ([Text.Encoding]::ASCII.GetString([byte[]]$kop)) -eq '%PDF-'
    $paginas = New-Object System.Collections.ArrayList
    if ($isPdf) {
        $pdf = Wacht ([Windows.Data.Pdf.PdfDocument]::LoadFromFileAsync($bestandObj)) ([Windows.Data.Pdf.PdfDocument])
        $aantal = [Math]::Min([int]$pdf.PageCount, $MaxPaginas)
        for ($i = 0; $i -lt $aantal; $i++) {
            $pagina = $pdf.GetPage([uint32]$i)
            $opties = New-Object Windows.Data.Pdf.PdfPageRenderOptions
            # Zo'n 2000 pixels breed: scherp genoeg voor kleine letters.
            $opties.DestinationWidth = [uint32][Math]::Min(2400, [Math]::Max(1600, $pagina.Size.Width * 2.5))
            $stroom = New-Object Windows.Storage.Streams.InMemoryRandomAccessStream
            WachtOpActie ($pagina.RenderToStreamAsync($stroom, $opties))
            $null = $paginas.Add((Lees-Plaatje $stroom))
            $stroom.Dispose()
            $pagina.Dispose()
        }
    } else {
        $stroom = Wacht ($bestandObj.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
        $null = $paginas.Add((Lees-Plaatje $stroom))
        $stroom.Dispose()
    }
    $res.paginas = $paginas.ToArray()
} catch {
    $melding = "$_"
    if ($env:RECEPTEN_FOTO_DEBUG) { $res.debug = $melding }
    if ($melding -match '0x88982F50|0x88982F07|component|codec') {
        $res.fout = 'Dit soort afbeelding kan de server niet openen. Probeer een JPEG of PNG.'
    } elseif ($isPdf) {
        $res.fout = 'Deze PDF kon de server niet openen. Is hij beveiligd met een wachtwoord?'
    } else {
        $res.fout = 'Deze afbeelding kon de server niet lezen.'
    }
}
Klaar

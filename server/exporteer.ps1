<#
  Recepten-server inpakken om te verhuizen naar een nieuwe pc.
  Gebruik (PowerShell als administrator):  powershell -ExecutionPolicy Bypass -File .\exporteer.ps1
  Maakt op het bureaublad: recepten-server-<datum>.zip
  Daarna op de nieuwe pc:  .\installeer.ps1 -Herstel <pad naar dat zip-bestand>
#>
param([string]$Map = 'C:\ReceptenServer')
$ErrorActionPreference = 'Stop'
$Taken = 'Recepten PocketBase', 'Recepten Caddy', 'Recepten DuckDNS'

foreach ($t in $Taken) { Stop-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue }
Get-Process pocketbase, caddy -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 2

$doel = Join-Path ([Environment]::GetFolderPath('Desktop')) ("recepten-server-" + (Get-Date -Format 'yyyy-MM-dd') + '.zip')
$delen = 'pb_data', 'caddy-data', 'instellingen.json' | ForEach-Object { Join-Path $Map $_ } | Where-Object { Test-Path $_ }
Compress-Archive -Force -Path $delen -DestinationPath $doel
Write-Host "Ingepakt: $doel" -ForegroundColor Green
Write-Host 'Let op: hierin staan alle recepten, accounts en je DuckDNS-token. Bewaar het veilig.'

$verder = Read-Host 'Moet de server op deze pc weer starten? (j/n)'
if ($verder -eq 'j') {
  foreach ($t in $Taken) { Start-ScheduledTask -TaskName $t }
  Write-Host 'Gestart.'
} else {
  foreach ($t in $Taken) { Disable-ScheduledTask -TaskName $t | Out-Null }
  Write-Host 'Uitgeschakeld. Zet nu in je router poort 80 en 443 door naar de nieuwe pc.'
}

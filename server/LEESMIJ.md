# Recepten-server

Hiermee synchroniseert de Recepten-app (Android en webapp) tussen al je apparaten.
De server draait op een eigen Windows-pc en bestaat uit:

- **PocketBase**: de database met accounts, recepten en foto's. Alleen bereikbaar via Caddy.
- **Caddy**: neemt poort 80 en 443 aan en regelt het https-certificaat. Het beheerscherm
  en de beheerderslogin blokkeert Caddy voor iedereen buiten je eigen netwerk.
- **DuckDNS-bijwerker**: houdt je adres (`naam.duckdns.org`) goed als je thuis-IP verandert.
- **Recepten importeren** (map `video`, ongeveer 320 MB): haalt voor ingelogde gebruikers
  receptpagina's op (voor de webapp) en leest video's van TikTok, Instagram, YouTube enz.:
  eerst het bijschrift en de ondertitels, en als die er niet zijn schrijft hij uit wat er
  gezegd wordt. Daarvoor gebruikt hij [yt-dlp](https://github.com/yt-dlp/yt-dlp),
  [ffmpeg](https://ffmpeg.org) en [whisper.cpp](https://github.com/ggml-org/whisper.cpp).
  Alles draait op de server zelf; er gaat niets naar andere diensten.

Alles start automatisch als de pc opstart, ook als er niemand is ingelogd.

## Installeren

1. Maak op <https://www.duckdns.org> een gratis account en een adres aan, bijvoorbeeld
   `arjan-recepten`. Noteer het **token** dat bovenaan de pagina staat.
2. Kopieer deze map `server` naar de server-pc, bijvoorbeeld naar het bureaublad.
3. Open PowerShell **als administrator** (rechtsklik op Start → Terminal (Administrator)).
4. Ga naar de map en start het script:

   ```powershell
   cd "$env:USERPROFILE\Desktop\server"
   powershell -ExecutionPolicy Bypass -File .\installeer.ps1
   ```

5. Het script vraagt om je DuckDNS-naam, het token, en een e-mailadres en wachtwoord voor
   het beheerscherm. Aan het eind krijg je **je eigen uitnodigingslink**. Daarmee maak je in de
   app je account, en dat account wordt beheerder.
6. In je router:
   - stuur poort **80** en **443** (TCP) door naar de server-pc;
   - geef de server-pc een vast IP-adres (DHCP-reservering).
7. Test vanaf je telefoon met wifi uit: `https://naam.duckdns.org/api/health` moet
   `"API is healthy"` tonen.

## Beheren

- **Beheerscherm**: op de server-pc via <http://127.0.0.1:8090/_/>. Daar zie je gebruikers en
  back-ups, en kun je een wachtwoord herstellen of iemand beheerder maken (vinkje `beheerder`).
- **Iemand uitnodigen**: in de app, Instellingen → Synchroniseren → *Iemand uitnodigen*.
  Een link werkt één keer en is 7 dagen geldig.
- **Back-ups**: PocketBase maakt elke nacht om 4 uur een back-up en bewaart er 14
  (in `C:\ReceptenServer\pb_data\backups`).
- **Bijwerken**: start `installeer.ps1` opnieuw met een nieuwere versie van deze map.
  Recepten, accounts en instellingen blijven bewaard.
- **Video's lezen**: yt-dlp werkt zichzelf elke maandag om 3 uur bij (taak
  *Recepten yt-dlp bijwerken*), omdat sites als TikTok regelmatig veranderen. Uitschrijven
  van gesproken tekst kan bij een video van 5 minuten zo'n 2 à 3 minuten duren; video's
  langer dan 15 minuten worden alleen via bijschrift en ondertitels gelezen.
- **Foto's en PDF's lezen** (webapp, bijv. op een iPhone): de server leest de tekst met de
  tekstherkenning die in Windows zit. Daar is niets extra's voor nodig, behalve de taal
  Nederlands in Windows; `installeer.ps1` controleert dat. De foto wordt na het lezen meteen
  weggegooid.
- **Engelse recepten vertalen** (webapp): met DeepL. Maak een gratis account
  *DeepL API Free* op <https://www.deepl.com/pro-api> en vul de sleutel in als
  `installeer.ps1` erom vraagt (of later: `installeer.ps1 -NieuweDeepLSleutel`). De
  sleutel staat alleen in `instellingen.json` op de server. Gratis is 500.000 tekens per
  maand; `installeer.ps1` laat zien hoeveel je al gebruikt hebt. De Android-app vertaalt op
  de telefoon zelf en gebruikt DeepL niet.
- **Wachtwoord vergeten**: gebruikers vragen in de app zelf een herstelmail aan. De server
  stuurt die via een (apart) Gmail-adres. Zet daar tweestapsverificatie aan, maak een
  [app-wachtwoord](https://myaccount.google.com/apppasswords) en vul beide in als
  `installeer.ps1` erom vraagt (of later: `installeer.ps1 -NieuweMail`). Ze staan alleen op de
  server. Zonder mailadres herstel je een wachtwoord zelf in het beheerscherm.
- **Zonder video's**: wil je de 320 MB niet, start dan
  `installeer.ps1 -ZonderVideo`. Websites importeren in de webapp werkt dan nog wel.

## Verhuizen naar een nieuwe server

1. Op de **oude** pc (PowerShell als administrator): `.\exporteer.ps1`.
   Dat maakt `recepten-server-<datum>.zip` op het bureaublad en vraagt of de oude server
   uit moet. Kies `n` (uit).
2. Zet die zip en deze map `server` op de **nieuwe** pc en start daar:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\installeer.ps1 -Herstel "$env:USERPROFILE\Desktop\recepten-server-2027-01-15.zip"
   ```

3. Zet in de router poort 80 en 443 door naar de nieuwe pc.

Het DuckDNS-adres blijft hetzelfde, dus de apps merken niets van de verhuizing.

> De zip bevat alle recepten, accounts en je DuckDNS-token. Bewaar hem veilig en gooi hem
> weg na de verhuizing.

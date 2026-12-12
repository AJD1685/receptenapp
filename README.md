# Mijn recepten

Recepten verzamelen, plannen en koken. Een Flutter-app voor Android, met een webversie
die iPhone- en iPad-gebruikers op hun beginscherm kunnen zetten.

- **Website / webapp:** https://ajd1685.github.io/receptenapp/
- **Android-app downloaden:** https://ajd1685.github.io/receptenapp/android/

## Bouwfasen

| Fase | Inhoud | Status |
|---|---|---|
| 1 | Basis: database, categorieën (incl. Slowcooker), 8 accentkleuren, navigatie | ✅ |
| 2 | Gerechtscherm, recept toevoegen/bewerken, zoeken | |
| 3 | Instellingen: categorieën beheren, back-up | |
| 4 | Importeren: website, social media, foto, pdf, tekst | |
| 5 | Weekplanner en boodschappenlijst | |
| 6 | Voedingswaarde, foto's zoeken | |

## Ontwikkelen

```powershell
flutter test               # automatische tests
flutter run                # op de gekoppelde telefoon
flutter build apk          # Android-app
flutter build web          # website
```

Bij elke push naar `main` test en bouwt GitHub Actions de app en zet de nieuwe versie
op GitHub Pages (`.github/workflows/bouwen.yml`).

De ondertekensleutel staat niet in deze repository. Lokaal staat het pad en wachtwoord in
`android/key.properties`; op GitHub in de secrets `SLEUTEL_BESTAND` en `SLEUTEL_WACHTWOORD`.

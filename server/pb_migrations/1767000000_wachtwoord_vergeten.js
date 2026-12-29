/// <reference path="../pb_data/types.d.ts" />
// Wachtwoord vergeten: Nederlandse mails, met een link naar de webapp, 30 minuten geldig,
// en hoogstens 5 aanvragen per minuut (per internetadres).
migrate(
  (app) => {
    const users = app.findCollectionByNameOrId("users");
    users.passwordResetToken.duration = 30 * 60;
    users.resetPasswordTemplate.subject = "Nieuw wachtwoord voor Recepten";
    users.resetPasswordTemplate.body = `<p>Hallo,</p>
<p>Je hebt gevraagd om een nieuw wachtwoord voor Recepten. Klik op de knop om er een te kiezen:</p>
<p><a href="https://ajd1685.github.io/receptenapp/?server={APP_URL}&herstel={TOKEN}" target="_blank" rel="noopener" style="display:inline-block;background:#0E7C7B;color:#ffffff;padding:12px 20px;border-radius:10px;text-decoration:none;font-weight:bold">Nieuw wachtwoord kiezen</a></p>
<p>De link werkt één keer en is 30 minuten geldig.</p>
<p>Heb je dit niet zelf gevraagd? Dan hoef je niets te doen; je wachtwoord blijft hetzelfde.</p>
<p>Groeten,<br>Recepten</p>`;
    // Nu de server kan mailen, stuurt PocketBase ook een melding bij inloggen vanaf een nieuwe plek.
    users.authAlert.emailTemplate.subject = "Nieuwe inlog bij Recepten";
    users.authAlert.emailTemplate.body = `<p>Hallo,</p>
<p>Er is ingelogd op je Recepten-account vanaf een nieuw apparaat of een nieuwe plek:</p>
<p><em>{ALERT_INFO}</em></p>
<p>Was jij dit? Dan hoef je niets te doen.</p>
<p><strong>Was jij dit niet?</strong> Wijzig dan meteen je wachtwoord in de app, bij Instellingen → Synchroniseren. Alle andere apparaten worden dan uitgelogd.</p>
<p>Groeten,<br>Recepten</p>`;
    app.save(users);

    const s = app.settings();
    const eigen = ["users:requestPasswordReset", "users:confirmPasswordReset"];
    s.rateLimits.rules = [
      ...eigen.map((label) => ({ label, audience: "", duration: 60, maxRequests: 5 })),
      ...s.rateLimits.rules.filter((r) => !eigen.includes(r.label)),
    ];
    app.save(s);
  },
  (app) => {
    const s = app.settings();
    s.rateLimits.rules = s.rateLimits.rules.filter((r) => !r.label.endsWith("PasswordReset"));
    app.save(s);
  },
);

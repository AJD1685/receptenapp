/// <reference path="../pb_data/types.d.ts" />
// Wachtwoord vergeten: PocketBase stuurt een mail met een link naar de webapp.
// Het mailadres en app-wachtwoord staan in instellingen.json (zie installeer.ps1 -NieuweMail).

// Bij het starten: de mailinstellingen uit instellingen.json overnemen.
onBootstrap((e) => {
  e.next();
  const { mailInstellingen } = require(`${__hooks}/importeren_hulp.js`);
  const mail = mailInstellingen();
  if (!mail) return; // instellingen.json niet te lezen: laten zoals het is
  try {
    const s = e.app.settings();
    s.smtp.enabled = !!mail.adres;
    if (mail.adres) {
      s.smtp.host = mail.host;
      s.smtp.port = mail.poort;
      s.smtp.username = mail.adres;
      s.smtp.password = mail.wachtwoord;
      s.smtp.authMethod = "PLAIN";
      s.smtp.tls = mail.poort === 465; // 587 schakelt zelf over op een beveiligde verbinding
      s.meta.senderName = "Recepten";
      s.meta.senderAddress = mail.adres;
    }
    if (mail.domein) s.meta.appURL = "https://" + mail.domein;
    e.app.save(s);
  } catch (err) {
    console.log("Mailinstellingen overnemen lukte niet: " + err);
  }
});

// Staat mail uit, dan dat eerlijk zeggen in plaats van iemand op een mail te laten wachten.
onRecordRequestPasswordResetRequest((e) => {
  if (!e.app.settings().smtp.enabled) {
    throw new BadRequestError("De server kan nog geen mail sturen. Vraag de beheerder om een nieuw wachtwoord.");
  }
  e.next();
}, "users");

/// <reference path="../pb_data/types.d.ts" />
// Een account maken kan alleen met een geldige uitnodiging.

// Codes zijn kort (8 tekens) en zonder tekens die op elkaar lijken (geen 0/O, 1/I/L).

onRecordCreateRequest((e) => {
  if (e.hasSuperuserAuth()) return e.next(); // de eigenaar van de server mag alles

  const code = String(e.requestInfo().body["uitnodiging"] || "").trim();
  if (!code) throw new BadRequestError("Je hebt een uitnodiging nodig om een account te maken.");

  // Hoofdletters, spaties en streepjes maken niet uit ("k7p4 q9xm" = "K7P4-Q9XM").
  const kort = code.toUpperCase().replace(/[^A-Z0-9]/g, "");
  let uitnodiging;
  for (const poging of [code, kort]) {
    try {
      uitnodiging = e.app.findFirstRecordByData("uitnodigingen", "code", poging);
      break;
    } catch (_) {}
  }
  if (!uitnodiging) throw new BadRequestError("Deze uitnodiging bestaat niet.");
  if (uitnodiging.getBool("gebruikt")) throw new BadRequestError("Deze uitnodiging is al gebruikt.");
  if (uitnodiging.getInt("verloopt") < Date.now()) throw new BadRequestError("Deze uitnodiging is verlopen.");

  e.record.set("beheerder", uitnodiging.getBool("beheerder"));
  e.next();

  uitnodiging.set("gebruikt", true);
  uitnodiging.set("gebruiktDoor", e.record.id);
  e.app.save(uitnodiging);
}, "users");

// Nieuwe uitnodiging: de server bedenkt de code en de geldigheid zelf.
onRecordCreateRequest((e) => {
  e.record.set("code", $security.randomStringWithAlphabet(8, "23456789ABCDEFGHJKMNPQRSTUVWXYZ"));
  e.record.set("gebruikt", false);
  if (!e.hasSuperuserAuth()) {
    e.record.set("aangemaaktDoor", e.auth.id);
    e.record.set("beheerder", false);
    e.record.set("verloopt", Date.now() + 7 * 24 * 60 * 60 * 1000);
  } else if (!e.record.getInt("verloopt")) {
    e.record.set("verloopt", Date.now() + 7 * 24 * 60 * 60 * 1000);
  }
  e.next();
}, "uitnodigingen");

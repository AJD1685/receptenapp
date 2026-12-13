/// <reference path="../pb_data/types.d.ts" />
// Een account maken kan alleen met een geldige uitnodiging.

onRecordCreateRequest((e) => {
  if (e.hasSuperuserAuth()) return e.next(); // de eigenaar van de server mag alles

  const code = String(e.requestInfo().body["uitnodiging"] || "").trim();
  if (!code) throw new BadRequestError("Je hebt een uitnodiging nodig om een account te maken.");

  let uitnodiging;
  try {
    uitnodiging = e.app.findFirstRecordByData("uitnodigingen", "code", code);
  } catch (_) {
    throw new BadRequestError("Deze uitnodiging bestaat niet.");
  }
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
  e.record.set("code", $security.randomString(24));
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

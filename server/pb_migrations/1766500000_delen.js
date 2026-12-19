/// <reference path="../pb_data/types.d.ts" />
// Gedeelde recepten: een ingelogde gebruiker zet een kopie van een recept klaar,
// en iedereen met de link (die de willekeurige id bevat) kan dat ene recept bekijken.
// Een lijst opvragen kan alleen de eigenaar, dus raden of bladeren gaat niet.
migrate(
  (app) => {
    const users = app.findCollectionByNameOrId("users");
    const eigen = "eigenaar = @request.auth.id";
    const gedeeld = new Collection({
      type: "base",
      name: "gedeelde_recepten",
      listRule: eigen,
      viewRule: "",
      createRule: "@request.auth.id != '' && @request.body.eigenaar = @request.auth.id",
      updateRule: eigen + " && (@request.body.eigenaar:isset = false || @request.body.eigenaar = @request.auth.id)",
      deleteRule: eigen,
      fields: [
        { name: "eigenaar", type: "relation", collectionId: users.id, maxSelect: 1, required: true, cascadeDelete: true },
        { name: "receptId", type: "text", required: true, max: 100 },
        { name: "data", type: "json", maxSize: 200000 },
        {
          name: "foto",
          type: "file",
          maxSelect: 1,
          maxSize: 10485760,
          mimeTypes: ["image/jpeg", "image/png", "image/webp", "image/gif", "image/heic"],
        },
        { name: "created", type: "autodate", onCreate: true },
        { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
      ],
      indexes: ["CREATE UNIQUE INDEX idx_gedeeld_recept ON gedeelde_recepten (eigenaar, receptId)"],
    });
    app.save(gedeeld);

    // Hoogstens 20 keer per minuut delen, en 60 keer per minuut een gedeeld recept bekijken.
    const s = app.settings();
    const labels = ["gedeelde_recepten:create", "gedeelde_recepten:update", "gedeelde_recepten:view"];
    s.rateLimits.rules = [
      { label: "gedeelde_recepten:create", audience: "@auth", duration: 60, maxRequests: 20 },
      { label: "gedeelde_recepten:update", audience: "@auth", duration: 60, maxRequests: 20 },
      { label: "gedeelde_recepten:view", audience: "", duration: 60, maxRequests: 60 },
      ...s.rateLimits.rules.filter((r) => !labels.includes(r.label)),
    ];
    app.save(s);
  },
  (app) => {
    app.delete(app.findCollectionByNameOrId("gedeelde_recepten"));
    const s = app.settings();
    s.rateLimits.rules = s.rateLimits.rules.filter((r) => !r.label.startsWith("gedeelde_recepten:"));
    app.save(s);
  },
);

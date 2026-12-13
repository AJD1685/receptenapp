/// <reference path="../pb_data/types.d.ts" />
// Opzet van de Recepten-server: accounts, uitnodigingen en de gesynchroniseerde gegevens.
migrate(
  (app) => {
    // --- Accounts: een veld 'beheerder'; dat mag een gebruiker niet zelf aanzetten.
    const users = app.findCollectionByNameOrId("users");
    users.fields.add(new BoolField({ name: "beheerder" }));
    users.createRule = "@request.body.beheerder:isset = false";
    users.updateRule = "id = @request.auth.id && @request.body.beheerder:isset = false";
    users.listRule = "id = @request.auth.id";
    users.viewRule = "id = @request.auth.id";
    users.deleteRule = "id = @request.auth.id";
    app.save(users);

    // --- Uitnodigingen: één keer te gebruiken, 7 dagen geldig. Alleen beheerders maken ze.
    const uitnodigingen = new Collection({
      type: "base",
      name: "uitnodigingen",
      listRule: "@request.auth.beheerder = true && aangemaaktDoor = @request.auth.id",
      viewRule: "@request.auth.beheerder = true && aangemaaktDoor = @request.auth.id",
      createRule: "@request.auth.beheerder = true",
      updateRule: null,
      deleteRule: "@request.auth.beheerder = true && aangemaaktDoor = @request.auth.id",
      fields: [
        { name: "code", type: "text", max: 64 },
        { name: "verloopt", type: "number", onlyInt: true },
        { name: "gebruikt", type: "bool" },
        { name: "beheerder", type: "bool" },
        { name: "aangemaaktDoor", type: "relation", collectionId: users.id, maxSelect: 1, cascadeDelete: true },
        { name: "gebruiktDoor", type: "relation", collectionId: users.id, maxSelect: 1 },
        { name: "created", type: "autodate", onCreate: true },
      ],
      indexes: ["CREATE UNIQUE INDEX idx_uitnodigingen_code ON uitnodigingen (code)"],
    });
    app.save(uitnodigingen);

    // --- Gegevens: per gebruiker alle recepten, categorieën, planner en foto's.
    // Eén regel per (soort, sleutel), bijvoorbeeld ("recepten", "<id van het recept>").
    const eigen = "eigenaar = @request.auth.id";
    const gegevens = new Collection({
      type: "base",
      name: "gegevens",
      listRule: eigen,
      viewRule: eigen,
      createRule: "@request.auth.id != '' && " + eigen.replace("eigenaar", "@request.body.eigenaar"),
      updateRule: eigen + " && (@request.body.eigenaar:isset = false || @request.body.eigenaar = @request.auth.id)",
      deleteRule: eigen,
      fields: [
        { name: "eigenaar", type: "relation", collectionId: users.id, maxSelect: 1, required: true, cascadeDelete: true },
        { name: "soort", type: "text", required: true, max: 40 },
        { name: "sleutel", type: "text", required: true, max: 100 },
        { name: "data", type: "json", maxSize: 2000000 },
        {
          name: "foto",
          type: "file",
          maxSelect: 1,
          maxSize: 10485760,
          protected: true,
          mimeTypes: ["image/jpeg", "image/png", "image/webp", "image/gif", "image/heic"],
        },
        { name: "gewijzigd", type: "number", onlyInt: true },
        { name: "verwijderd", type: "bool" },
        { name: "created", type: "autodate", onCreate: true },
        { name: "updated", type: "autodate", onCreate: true, onUpdate: true },
      ],
      indexes: [
        "CREATE UNIQUE INDEX idx_gegevens_sleutel ON gegevens (eigenaar, soort, sleutel)",
        "CREATE INDEX idx_gegevens_updated ON gegevens (eigenaar, updated)",
      ],
    });
    app.save(gegevens);

    // --- Instellingen van de server.
    const s = app.settings();
    s.meta.appName = "Recepten";
    s.rateLimits.enabled = true; // beschermt tegen wachtwoord raden
    // Ingelogde gebruikers mogen bij de eerste synchronisatie veel recepten tegelijk versturen.
    s.rateLimits.rules = [
      { label: 'gegevens:create', audience: '@auth', duration: 5, maxRequests: 150 },
      { label: 'gegevens:update', audience: '@auth', duration: 5, maxRequests: 150 },
      ...s.rateLimits.rules,
    ];
    s.trustedProxy.headers = ["X-Forwarded-For"]; // Caddy staat ervoor; zo ziet de server het echte IP-adres
    s.batch.enabled = true; // veel wijzigingen in één keer versturen
    s.batch.maxRequests = 50;
    s.backups.cron = "0 4 * * *"; // elke nacht om 4 uur een back-up
    s.backups.cronMaxKeep = 14;
    app.save(s);
  },
  (app) => {
    for (const naam of ["gegevens", "uitnodigingen"]) {
      try {
        app.delete(app.findCollectionByNameOrId(naam));
      } catch (_) {}
    }
    const users = app.findCollectionByNameOrId("users");
    users.fields.removeByName("beheerder");
    app.save(users);
  },
);

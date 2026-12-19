/// <reference path="../pb_data/types.d.ts" />
// Grenzen voor importeren: hoogstens 30 pagina's of afbeeldingen per minuut, en
// 6 video's per 10 minuten (uitschrijven kost de server veel rekenwerk).
migrate(
  (app) => {
    const s = app.settings();
    const eigen = ["/api/recepten/ophalen", "/api/recepten/video"];
    s.rateLimits.rules = [
      { label: "/api/recepten/ophalen", audience: "@auth", duration: 60, maxRequests: 30 },
      { label: "/api/recepten/video", audience: "@auth", duration: 600, maxRequests: 6 },
      ...s.rateLimits.rules.filter((r) => !eigen.includes(r.label)),
    ];
    app.save(s);
  },
  (app) => {
    const s = app.settings();
    s.rateLimits.rules = s.rateLimits.rules.filter(
      (r) => r.label !== "/api/recepten/ophalen" && r.label !== "/api/recepten/video",
    );
    app.save(s);
  },
);

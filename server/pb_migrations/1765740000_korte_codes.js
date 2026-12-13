/// <reference path="../pb_data/types.d.ts" />
// Uitnodigingen hebben nu korte codes. Om raden te voorkomen: hoogstens
// 10 pogingen per minuut om een account te maken (per internetadres).
migrate(
  (app) => {
    const s = app.settings();
    s.rateLimits.rules = [
      { label: "users:create", audience: "@guest", duration: 60, maxRequests: 10 },
      ...s.rateLimits.rules.filter((r) => r.label !== "users:create"),
    ];
    app.save(s);
  },
  (app) => {
    const s = app.settings();
    s.rateLimits.rules = s.rateLimits.rules.filter((r) => r.label !== "users:create");
    app.save(s);
  },
);

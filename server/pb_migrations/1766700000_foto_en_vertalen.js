/// <reference path="../pb_data/types.d.ts" />
// Grenzen voor foto's lezen en vertalen: elk hoogstens 20 keer per minuut per gebruiker.
migrate(
  (app) => {
    const s = app.settings();
    const eigen = ["/api/recepten/foto", "/api/recepten/vertalen"];
    s.rateLimits.rules = [
      { label: "/api/recepten/foto", audience: "@auth", duration: 60, maxRequests: 20 },
      { label: "/api/recepten/vertalen", audience: "@auth", duration: 60, maxRequests: 20 },
      ...s.rateLimits.rules.filter((r) => !eigen.includes(r.label)),
    ];
    app.save(s);
  },
  (app) => {
    const s = app.settings();
    s.rateLimits.rules = s.rateLimits.rules.filter(
      (r) => r.label !== "/api/recepten/foto" && r.label !== "/api/recepten/vertalen",
    );
    app.save(s);
  },
);

/// <reference path="../pb_data/types.d.ts" />
// Een inlog blijft 90 dagen geldig (standaard 5). De app vernieuwt hem elke dag dat je
// haar gebruikt, dus je hoeft pas opnieuw in te loggen na drie maanden niet openen.
migrate(
  (app) => {
    const users = app.findCollectionByNameOrId("users");
    users.authToken.duration = 90 * 24 * 60 * 60;
    app.save(users);
  },
  (app) => {
    const users = app.findCollectionByNameOrId("users");
    users.authToken.duration = 5 * 24 * 60 * 60;
    app.save(users);
  },
);

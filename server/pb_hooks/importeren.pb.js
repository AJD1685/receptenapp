/// <reference path="../pb_data/types.d.ts" />
// Hulp bij recepten importeren, alleen voor ingelogde gebruikers:
//
//  GET  /api/recepten/ophalen?url=...  haalt een webpagina of afbeelding op. De webapp
//       kan dat niet zelf, omdat browsers pagina's van andere sites afschermen.
//  POST /api/recepten/video {url}      haalt van een video op social media de titel,
//       het bijschrift, de thumbnail en de gesproken tekst op (video\video.ps1).

routerAdd("GET", "/api/recepten/ophalen", (e) => {
  const { veiligAdres } = require(__hooks + "/importeren_hulp.js");
  const url = veiligAdres(e.request.url.query().get("url"));
  if (!url) throw new BadRequestError("Dit adres kan ik niet ophalen.");

  let res;
  try {
    res = $http.send({
      url: url,
      method: "GET",
      headers: {
        "User-Agent":
          "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/146.0 Safari/537.36",
        "Accept": "text/html,application/xhtml+xml,image/avif,image/webp,image/*,*/*;q=0.8",
        "Accept-Language": "nl-NL,nl;q=0.9,en;q=0.7",
      },
      timeout: 20,
    });
  } catch (err) {
    return e.json(502, { message: "De website reageert niet." });
  }
  if (res.statusCode >= 400) {
    return e.json(502, { message: "De website gaf foutcode " + res.statusCode + "." });
  }
  if (res.body.length > 15 * 1024 * 1024) {
    return e.json(502, { message: "Deze pagina is te groot." });
  }
  const type = (res.headers["Content-Type"] || res.headers["content-type"] || ["application/octet-stream"])[0];
  return e.blob(200, type, res.body);
}, $apis.requireAuth());

routerAdd("POST", "/api/recepten/video", (e) => {
  const { veiligAdres } = require(__hooks + "/importeren_hulp.js");
  const url = veiligAdres(e.requestInfo().body["url"]);
  if (!url) throw new BadRequestError("Dit adres kan ik niet ophalen.");

  const script = __hooks + "/../video/video.ps1";
  try {
    $os.stat(script);
  } catch (_) {
    return e.json(501, { message: "Video's uitschrijven is op de server niet geïnstalleerd." });
  }

  const map = $os.tempDir() + "/recepten-video-" + $security.randomString(12);
  $os.mkdirAll(map, 0o700);
  try {
    const cmd = $os.cmd(
      "powershell.exe", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass",
      "-File", script, "-Url", url, "-Map", map,
    );
    try {
      cmd.run();
    } catch (_) {
      // Het script meldt zelf wat er mis is in resultaat.json.
    }
    let res;
    try {
      res = JSON.parse(toString($os.readFile(map + "/resultaat.json")));
    } catch (_) {
      return e.json(500, { message: "Het uitschrijven van de video is mislukt." });
    }
    if (res.fout) return e.json(422, { message: res.fout });
    return e.json(200, res);
  } finally {
    try {
      $os.removeAll(map);
    } catch (_) {}
  }
}, $apis.requireAuth());

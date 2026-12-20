/// <reference path="../pb_data/types.d.ts" />
// Hulp bij recepten importeren, alleen voor ingelogde gebruikers:
//
//  GET  /api/recepten/ophalen?url=...  haalt een webpagina of afbeelding op. De webapp
//       kan dat niet zelf, omdat browsers pagina's van andere sites afschermen.
//  POST /api/recepten/video {url}      haalt van een video op social media de titel,
//       het bijschrift, de thumbnail en de gesproken tekst op (video\video.ps1).
//  POST /api/recepten/foto (bestand)   leest de tekst van een foto of PDF met de
//       tekstherkenning van Windows (foto.ps1), voor de webapp, bijv. op een iPhone.
//  POST /api/recepten/vertalen {zinnen} vertaalt Engelse zinnen naar het Nederlands met
//       DeepL, als er een DeepL-sleutel op de server staat.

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

routerAdd("POST", "/api/recepten/foto", (e) => {
  let bestanden = [];
  try {
    bestanden = e.findUploadedFiles("bestand") || [];
  } catch (_) {}
  if (bestanden.length !== 1) throw new BadRequestError("Stuur één foto of PDF mee.");
  const bestand = bestanden[0];
  if (bestand.size > 25 * 1024 * 1024) return e.json(413, { message: "Dit bestand is te groot (hoogstens 25 MB)." });

  const map = $os.tempDir() + "/recepten-foto-" + $security.randomString(12);
  $os.mkdirAll(map, 0o700);
  try {
    const lezer = bestand.reader.open();
    try {
      $os.writeFile(map + "/invoer", toBytes(lezer, 26 * 1024 * 1024), 0o600);
    } finally {
      lezer.close();
    }
    const cmd = $os.cmd(
      "powershell.exe", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass",
      "-File", __hooks + "/foto.ps1", "-Bestand", map + "/invoer", "-Map", map,
    );
    try {
      cmd.run();
    } catch (_) {
      // Het script meldt zelf wat er mis is in resultaat.json.
    }
    let res;
    try {
      res = JSON.parse(toString($os.readFile(map + "/resultaat.json")).replace(/^\uFEFF/, ""));
    } catch (_) {
      return e.json(500, { message: "Het lezen van de foto is mislukt." });
    }
    if (res.fout) return e.json(422, { message: res.fout });
    return e.json(200, { paginas: res.paginas || [] });
  } finally {
    try {
      $os.removeAll(map);
    } catch (_) {}
  }
}, $apis.requireAuth());

routerAdd("POST", "/api/recepten/vertalen", (e) => {
  const zinnen = e.requestInfo().body["zinnen"];
  if (!Array.isArray(zinnen) || zinnen.length > 400 || zinnen.some((z) => typeof z !== "string")) {
    throw new BadRequestError("Stuur een lijst met zinnen.");
  }
  if (zinnen.reduce((n, z) => n + z.length, 0) > 60000) {
    return e.json(413, { message: "Dit recept is te lang om te vertalen." });
  }
  const { deeplSleutel } = require(__hooks + "/importeren_hulp.js");
  const sleutel = deeplSleutel();
  if (!sleutel) return e.json(501, { message: "Vertalen staat op de server niet aan." });

  // Lege regels hoeven niet naar DeepL.
  const plekken = [];
  const tekst = [];
  zinnen.forEach((z, i) => {
    if (z.trim()) {
      plekken.push(i);
      tekst.push(z);
    }
  });
  const uit = zinnen.slice();
  if (tekst.length === 0) return e.json(200, { zinnen: uit });

  // Gratis sleutels eindigen op ":fx" en horen bij een ander adres.
  const adres = $os.getenv("RECEPTEN_DEEPL_ADRES") ||
    (sleutel.endsWith(":fx") ? "https://api-free.deepl.com" : "https://api.deepl.com");
  let res;
  try {
    res = $http.send({
      url: adres + "/v2/translate",
      method: "POST",
      headers: { "Authorization": "DeepL-Auth-Key " + sleutel, "Content-Type": "application/json" },
      // "prefer_less": je en jij in plaats van u, zoals in recepten.
      body: JSON.stringify({ text: tekst, source_lang: "EN", target_lang: "NL", formality: "prefer_less" }),
      timeout: 30,
    });
  } catch (_) {
    return e.json(502, { message: "DeepL reageert niet. Probeer het later nog eens." });
  }
  if (res.statusCode === 456) return e.json(503, { message: "Het gratis vertaaltegoed van DeepL is deze maand op." });
  if (res.statusCode === 401 || res.statusCode === 403) {
    return e.json(503, { message: "De DeepL-sleutel op de server klopt niet." });
  }
  if (res.statusCode === 429) return e.json(429, { message: "DeepL heeft het druk. Probeer het zo nog eens." });
  if (res.statusCode !== 200) return e.json(502, { message: "DeepL gaf foutcode " + res.statusCode + "." });
  const vertaald = ((res.json && res.json.translations) || []).map((t) => String(t.text || ""));
  if (vertaald.length !== tekst.length) return e.json(502, { message: "De vertaling kwam niet goed terug." });
  plekken.forEach((p, i) => (uit[p] = vertaald[i]));
  return e.json(200, { zinnen: uit });
}, $apis.requireAuth());

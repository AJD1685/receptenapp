// Hulpfuncties voor importeren.pb.js (PocketBase laadt dit bestand niet zelf;
// de routes halen het op met require, omdat elke route los draait).

// Alleen gewone websites: niet de computers in het thuisnetwerk zelf.
function veiligAdres(url) {
  const m = /^(https?):\/\/([^\/?#@\s"'<>\\]+)([\/?#][^\s"'<>\\]*)?$/i.exec(String(url || "").trim());
  if (!m) return null;
  let host = m[2].toLowerCase();
  const poort = /:(\d+)$/.exec(host);
  if (poort) {
    if (poort[1] !== "80" && poort[1] !== "443") return null;
    host = host.slice(0, -poort[0].length);
  }
  if (host.startsWith("[")) return null; // IPv6-adressen
  if (!host.includes(".")) return null; // localhost, plexserver, ...
  if (/\.(local|lan|home|internal|localhost|arpa|intranet|corp|test)$/.test(host)) return null;
  const ip = /^(\d+)\.(\d+)\.(\d+)\.(\d+)$/.exec(host);
  if (ip) {
    const a = +ip[1], b = +ip[2];
    if (a === 10 || a === 127 || a === 0 || a >= 224) return null;
    if (a === 169 && b === 254) return null;
    if (a === 172 && b >= 16 && b <= 31) return null;
    if (a === 192 && b === 168) return null;
    if (a === 100 && b >= 64 && b <= 127) return null;
  }
  return m[0].trim();
}

// De DeepL-sleutel staat in instellingen.json naast pocketbase.exe (alleen leesbaar voor
// administrators en het systeem); installeer.ps1 zet hem daar. Leeg = vertalen staat uit.
function deeplSleutel() {
  const inst = instellingen();
  return inst ? String(inst.deeplSleutel || "").trim() : "";
}

function instellingen() {
  const pad = $os.getenv("RECEPTEN_INSTELLINGEN") || __hooks + "/../instellingen.json";
  try {
    return JSON.parse(toString($os.readFile(pad)).replace(/^\uFEFF/, ""));
  } catch (_) {
    return null;
  }
}

// Het mailadres voor "wachtwoord vergeten"; adres is leeg als mailen uit staat.
function mailInstellingen() {
  const inst = instellingen();
  if (!inst) return null;
  return {
    adres: String(inst.mailAdres || "").trim(),
    wachtwoord: String(inst.mailWachtwoord || ""),
    host: String(inst.mailServer || "smtp.gmail.com"),
    poort: Number(inst.mailPoort || 587),
    domein: String(inst.domein || ""),
  };
}

module.exports = { veiligAdres, deeplSleutel, mailInstellingen };

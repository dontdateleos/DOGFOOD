// Puts the App Store screenshots (docs/appstore/shots/*-6.9.png, in name order) on the version
// that is being prepared in App Store Connect, in the 6.9-inch iPhone set, replacing whatever is
// in that set. Touches nothing else and does not submit anything for review.
//   node tools/asc-shots.mjs          upload
//   node tools/asc-shots.mjs status   only say what is there
// Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8.
import { createPrivateKey, sign, createHash } from "node:crypto";
import { readFileSync, readdirSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const DIR = join(ROOT, "docs/appstore/shots");
const { ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID = "com.touringgroup.dogfood" } = process.env;
const MODE = process.argv[2] || "upload";
const b64u = b => Buffer.from(b).toString("base64url");
function token() { const now = Math.floor(Date.now() / 1000);
  const head = b64u(JSON.stringify({ alg: "ES256", kid: ASC_KEY_ID.trim(), typ: "JWT" }));
  const body = b64u(JSON.stringify({ iss: ASC_ISSUER_ID.trim(), iat: now, exp: now + 1100, aud: "appstoreconnect-v1" }));
  return `${head}.${body}.${b64u(sign("sha256", Buffer.from(`${head}.${body}`), { key: createPrivateKey(ASC_KEY_P8.trim()), dsaEncoding: "ieee-p1363" }))}`; }
async function api(method, path, body) {
  const r = await fetch(`https://api.appstoreconnect.apple.com${path}`, { method,
    headers: { Authorization: `Bearer ${token()}`, "Content-Type": "application/json" }, body: body ? JSON.stringify(body) : undefined });
  const text = await r.text(); let j = {}; try { j = text ? JSON.parse(text) : {}; } catch {}
  if (!r.ok) throw new Error(`${method} ${path.split("?")[0]} → ${r.status}: ${(j.errors || []).map(e => e.detail || e.title).join("; ")}`);
  return j; }
const sleep = ms => new Promise(r => setTimeout(r, ms));

const files = readdirSync(DIR).filter(f => /-6\.9\.png$/.test(f)).sort();
const app = (await api("GET", `/v1/apps?filter[bundleId]=${BUNDLE_ID}`)).data?.[0];
if (!app) throw new Error(`No app with bundle id ${BUNDLE_ID}`);
const versions = (await api("GET", `/v1/apps/${app.id}/appStoreVersions?filter[platform]=IOS&limit=10`)).data || [];
const EDITABLE = ["PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"];
const v = versions.find(x => EDITABLE.includes(x.attributes.appStoreState));
console.log(`${app.attributes.name}: versions ${versions.map(x => `${x.attributes.versionString} ${x.attributes.appStoreState}`).join(", ")}`);
if (!v) throw new Error("No version that can be edited");
const locs = (await api("GET", `/v1/appStoreVersions/${v.id}/appStoreVersionLocalizations`)).data || [];
for (const loc of locs) {
  const sets = (await api("GET", `/v1/appStoreVersionLocalizations/${loc.id}/appScreenshotSets`)).data || [];
  for (const s of sets) { const n = ((await api("GET", `/v1/appScreenshotSets/${s.id}/appScreenshots`)).data || []).length;
    console.log(`  ${loc.attributes.locale}: set ${s.attributes.screenshotDisplayType} has ${n}`); }
  if (!sets.length) console.log(`  ${loc.attributes.locale}: no screenshot sets yet`);
  if (MODE === "status") continue;
  let set = sets.find(s => s.attributes.screenshotDisplayType === "APP_IPHONE_67");
  if (!set) set = (await api("POST", "/v1/appScreenshotSets", { data: { type: "appScreenshotSets", attributes: { screenshotDisplayType: "APP_IPHONE_67" },
    relationships: { appStoreVersionLocalization: { data: { type: "appStoreVersionLocalizations", id: loc.id } } } } })).data;
  for (const old of (await api("GET", `/v1/appScreenshotSets/${set.id}/appScreenshots`)).data || []) await api("DELETE", `/v1/appScreenshots/${old.id}`);
  const ids = [];
  for (const f of files) { const buf = readFileSync(join(DIR, f));
    const res = (await api("POST", "/v1/appScreenshots", { data: { type: "appScreenshots", attributes: { fileName: f, fileSize: buf.length },
      relationships: { appScreenshotSet: { data: { type: "appScreenshotSets", id: set.id } } } } })).data;
    for (const op of res.attributes.uploadOperations) {
      const headers = Object.fromEntries(op.requestHeaders.map(h => [h.name, h.value]));
      const r = await fetch(op.url, { method: op.method, headers, body: buf.subarray(op.offset, op.offset + op.length) });
      if (!r.ok) throw new Error(`upload of ${f} → ${r.status}`); }
    await api("PATCH", `/v1/appScreenshots/${res.id}`, { data: { type: "appScreenshots", id: res.id, attributes: { uploaded: true, sourceFileChecksum: createHash("md5").update(buf).digest("hex") } } });
    ids.push(res.id); console.log(`  sent ${f}`); }
  await api("PATCH", `/v1/appScreenshotSets/${set.id}/relationships/appScreenshots`, { data: ids.map(id => ({ type: "appScreenshots", id })) });
  for (let i = 0; i < 30; i++) { await sleep(5000);
    const now = (await api("GET", `/v1/appScreenshotSets/${set.id}/appScreenshots`)).data || [];
    const states = now.map(s => s.attributes.assetDeliveryState?.state);
    if (states.every(s => s === "COMPLETE" || s === "FAILED")) {
      now.forEach(s => console.log(`  ${s.attributes.fileName}: ${s.attributes.assetDeliveryState?.state}${(s.attributes.assetDeliveryState?.errors || []).map(e => " " + e.description).join("")}`));
      if (states.some(s => s === "FAILED")) process.exitCode = 1; break; }
    if (i === 29) { console.log(`  still processing: ${states.join(", ")}`); process.exitCode = 1; } } }

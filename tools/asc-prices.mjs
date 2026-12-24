// Swaps the old subscription prices for the current ones in the text of the version being prepared
// in App Store Connect: the description (each language) and the notes for the reviewer. Only the
// price figures change; every other word is left as it is. Submits nothing for review.
//   node tools/asc-prices.mjs          change them
//   node tools/asc-prices.mjs status   only show the lines that mention a price
// Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8.
import { createPrivateKey, sign } from "node:crypto";
const { ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID = "com.touringgroup.dogfood" } = process.env;
const MODE = process.argv[2] || "apply";
const SWAPS = [["A$14.99", "A$10.00"], ["A$119.99", "A$80.00"], ["A$100.00", "A$80.00"]];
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
const swap = s => SWAPS.reduce((t, [a, b]) => t.split(a).join(b), s || "");
const priced = s => (s || "").split(/(?<=[.!?])\s+|\n/).filter(l => /A\$\d/.test(l)).map(l => `      ${l.trim()}`).join("\n") || "      (no price mentioned)";

const app = (await api("GET", `/v1/apps?filter[bundleId]=${BUNDLE_ID}`)).data?.[0];
if (!app) throw new Error(`No app with bundle id ${BUNDLE_ID}`);
const versions = (await api("GET", `/v1/apps/${app.id}/appStoreVersions?filter[platform]=IOS&limit=10`)).data || [];
const EDITABLE = ["PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"];
const v = versions.find(x => EDITABLE.includes(x.attributes.appStoreState));
console.log(`${app.attributes.name}: versions ${versions.map(x => `${x.attributes.versionString} ${x.attributes.appStoreState}`).join(", ")}`);
if (!v) throw new Error("No version that can be edited");
let changed = 0;
async function field(label, type, id, name, value) {
  const next = swap(value);
  console.log(`  ${label}\n    now:\n${priced(value)}`);
  if (next === (value || "")) return console.log("    nothing to change");
  console.log(`    ${MODE === "status" ? "would become" : "becomes"}:\n${priced(next)}`);
  if (MODE === "status") return;
  await api("PATCH", `/v1/${type}/${id}`, { data: { type, id, attributes: { [name]: next } } }); changed++; }
for (const loc of (await api("GET", `/v1/appStoreVersions/${v.id}/appStoreVersionLocalizations`)).data || []) {
  await field(`${loc.attributes.locale} description`, "appStoreVersionLocalizations", loc.id, "description", loc.attributes.description);
  await field(`${loc.attributes.locale} promotional text`, "appStoreVersionLocalizations", loc.id, "promotionalText", loc.attributes.promotionalText); }
let rd = null; try { rd = (await api("GET", `/v1/appStoreVersions/${v.id}/appStoreReviewDetail`)).data; } catch (e) { console.log(`  reviewer notes: ${e.message}`); }
if (rd) await field("reviewer notes", "appStoreReviewDetails", rd.id, "notes", rd.attributes.notes);
console.log(MODE === "status" ? "Status only; nothing changed." : `Changed ${changed} field(s). Nothing was submitted for review.`);

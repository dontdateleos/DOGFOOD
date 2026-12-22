// Points the web addresses in App Store Connect at the studio's own domain: the old
// dontdateleos.github.io/DOTA/ address becomes thinkswim.com.au/ in the support, marketing and
// privacy policy addresses, the description and the reviewer notes of the version being prepared.
// Only that address prefix changes; every other word is left as it is. Submits nothing for review. (Applied 2026-12-23.)
//   node tools/asc-urls.mjs          change them
//   node tools/asc-urls.mjs status   only show what would change (and any other old name left)
// Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8.
import { createPrivateKey, sign } from "node:crypto";
const { ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID = "com.touringgroup.dogfood" } = process.env;
const MODE = process.argv[2] || "apply";
const FROM = /https?:\/\/dontdateleos\.github\.io\/DOTA\//gi, TO = "https://thinkswim.com.au/";
const OLD = /pacemade|dogfood|touring ?group|comsim|github\.io|dontdateleos/i;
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
const swap = s => (s || "").replace(FROM, TO);
const app = (await api("GET", `/v1/apps?filter[bundleId]=${BUNDLE_ID}`)).data?.[0];
if (!app) throw new Error(`No app with bundle id ${BUNDLE_ID}`);
const EDITABLE = ["PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"];
const v = ((await api("GET", `/v1/apps/${app.id}/appStoreVersions?filter[platform]=IOS&limit=10`)).data || []).find(x => EDITABLE.includes(x.attributes.appStoreState));
if (!v) throw new Error("No version that can be edited");
console.log(`${app.attributes.name} ${v.attributes.versionString} (${v.attributes.appStoreState})`);
let changed = 0;
async function field(label, type, id, name, value, long) {
  const next = swap(value);
  const left = (next || "").split(/\n/).filter(l => OLD.test(l));
  if (next === (value || "")) console.log(`  ${label}: nothing to change`);
  else { console.log(`  ${label}: ${long ? (value.match(FROM) || []).length + " address(es)" : value + "  ->  " + next}${MODE === "status" ? " (would change)" : ""}`);
    if (MODE !== "status") { await api("PATCH", `/v1/${type}/${id}`, { data: { type, id, attributes: { [name]: next } } }); changed++; } }
  for (const l of left) console.log(`    still an old name in: ${long === "private" ? "(a line of the notes)" : l.trim().slice(0, 160)}`); }
for (const loc of (await api("GET", `/v1/appStoreVersions/${v.id}/appStoreVersionLocalizations`)).data || []) {
  const L = loc.attributes.locale, T = "appStoreVersionLocalizations";
  await field(`${L} support address`, T, loc.id, "supportUrl", loc.attributes.supportUrl);
  await field(`${L} marketing address`, T, loc.id, "marketingUrl", loc.attributes.marketingUrl);
  await field(`${L} description`, T, loc.id, "description", loc.attributes.description, "text");
  await field(`${L} promotional text`, T, loc.id, "promotionalText", loc.attributes.promotionalText, "text"); }
for (const info of (await api("GET", `/v1/apps/${app.id}/appInfos`)).data || []) {
  if (!EDITABLE.includes(info.attributes.appStoreState || info.attributes.state)) { console.log("  app info: not editable now, left alone"); continue; }
  for (const l of (await api("GET", `/v1/appInfos/${info.id}/appInfoLocalizations`)).data || [])
    await field(`${l.attributes.locale} privacy policy address`, "appInfoLocalizations", l.id, "privacyPolicyUrl", l.attributes.privacyPolicyUrl); }
let rd = null; try { rd = (await api("GET", `/v1/appStoreVersions/${v.id}/appStoreReviewDetail`)).data; } catch (e) { console.log(`  reviewer notes: ${e.message}`); }
if (rd) await field("reviewer notes", "appStoreReviewDetails", rd.id, "notes", rd.attributes.notes, "private");
console.log(MODE === "status" ? "Status only; nothing changed." : `Changed ${changed} field(s). Nothing was submitted for review.`);

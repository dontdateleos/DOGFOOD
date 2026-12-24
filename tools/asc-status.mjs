// Read-only: where the app stands in App Store Connect. Prints names, states and web addresses only
// (the run's log is public, so no contact details, notes or account names), and flags any field
// that still carries an old name or the old web address. Changes nothing; every call is a GET.
//   node tools/asc-status.mjs
// Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8.
import { createPrivateKey, sign } from "node:crypto";
const { ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID = "com.touringgroup.dogfood" } = process.env;
const OLD = /pacemade|dogfood|touring ?group|comsim|pi[nñ]ata|yard ?duck|github\.io|dontdateleos|joinroomsapp/i;
const b64u = b => Buffer.from(b).toString("base64url");
function token() { const now = Math.floor(Date.now() / 1000);
  const head = b64u(JSON.stringify({ alg: "ES256", kid: ASC_KEY_ID.trim(), typ: "JWT" }));
  const body = b64u(JSON.stringify({ iss: ASC_ISSUER_ID.trim(), iat: now, exp: now + 1100, aud: "appstoreconnect-v1" }));
  return `${head}.${body}.${b64u(sign("sha256", Buffer.from(`${head}.${body}`), { key: createPrivateKey(ASC_KEY_P8.trim()), dsaEncoding: "ieee-p1363" }))}`; }
async function get(path) {
  const r = await fetch(`https://api.appstoreconnect.apple.com${path}`, { headers: { Authorization: `Bearer ${token()}` } });
  const text = await r.text(); let j = {}; try { j = text ? JSON.parse(text) : {}; } catch {}
  if (!r.ok) throw new Error(`${path.split("?")[0]} → ${r.status}: ${(j.errors || []).map(e => e.detail || e.title).join("; ")}`);
  return j; }
const tryGet = async (label, path) => { try { return (await get(path)).data; } catch (e) { console.log(`  (${label}: ${e.message})`); return null; } };
const flags = [];
const show = (where, name, value) => { const v = value == null || value === "" ? "(empty)" : String(value);
  const old = OLD.test(v); if (old) flags.push(`${where}: ${name}`);
  console.log(`    ${name}: ${v.length > 110 ? v.slice(0, 110) + "…" : v}${old ? "   <-- OLD NAME OR ADDRESS" : ""}`); };
const firstLines = s => (s || "").split("\n").filter(Boolean).slice(0, 2).join(" / ");

const app = (await get(`/v1/apps?filter[bundleId]=${BUNDLE_ID}`)).data?.[0];
if (!app) throw new Error(`No app with bundle id ${BUNDLE_ID}`);
console.log(`APP ${app.attributes.name} (${app.attributes.bundleId}), id ${app.id}, sku ${app.attributes.sku}, primary language ${app.attributes.primaryLocale}`);
if (OLD.test(app.attributes.name)) flags.push("app record: name");

for (const info of (await tryGet("app info", `/v1/apps/${app.id}/appInfos`)) || []) {
  console.log(`  APP INFO state ${info.attributes.appStoreState || info.attributes.state}, age rating ${info.attributes.appStoreAgeRating || "-"}`);
  for (const l of (await tryGet("app info text", `/v1/appInfos/${info.id}/appInfoLocalizations`)) || []) {
    console.log(`   ${l.attributes.locale}`);
    show(`app info ${l.attributes.locale}`, "name", l.attributes.name); show(`app info ${l.attributes.locale}`, "subtitle", l.attributes.subtitle);
    show(`app info ${l.attributes.locale}`, "privacy policy address", l.attributes.privacyPolicyUrl); show(`app info ${l.attributes.locale}`, "privacy choices address", l.attributes.privacyChoicesUrl); } }

const versions = (await get(`/v1/apps/${app.id}/appStoreVersions?filter[platform]=IOS&limit=6`)).data || [];
for (const v of versions) {
  console.log(`  VERSION ${v.attributes.versionString}: ${v.attributes.appStoreState}, release ${v.attributes.releaseType || "-"}, created ${String(v.attributes.createdDate).slice(0, 10)}`);
  show(`version ${v.attributes.versionString}`, "copyright", v.attributes.copyright);
  for (const l of (await tryGet("version text", `/v1/appStoreVersions/${v.id}/appStoreVersionLocalizations`)) || []) {
    const w = `version ${v.attributes.versionString} ${l.attributes.locale}`; console.log(`   ${l.attributes.locale}`);
    show(w, "support address", l.attributes.supportUrl); show(w, "marketing address", l.attributes.marketingUrl);
    show(w, "keywords", l.attributes.keywords); show(w, "promotional text", l.attributes.promotionalText);
    show(w, "description starts", firstLines(l.attributes.description)); show(w, "what's new starts", firstLines(l.attributes.whatsNew));
    if (OLD.test(l.attributes.description || "")) flags.push(`${w}: description (somewhere in the text)`);
    const shots = await tryGet("screenshots", `/v1/appStoreVersionLocalizations/${l.id}/appScreenshotSets?include=appScreenshots&limit=20`);
    if (shots) console.log(`    screenshot sets: ${shots.map(s => `${s.attributes.screenshotDisplayType} (${s.relationships?.appScreenshots?.data?.length ?? "?"})`).join(", ") || "(none)"}`); }
  const b = await tryGet("build", `/v1/appStoreVersions/${v.id}/build`);
  console.log(`    build attached: ${b ? `${b.attributes.version} (${b.attributes.processingState}${b.attributes.expired ? ", expired" : ""})` : "(none)"}`);
  const rd = await tryGet("review detail", `/v1/appStoreVersions/${v.id}/appStoreReviewDetail`);
  if (rd) { console.log(`    reviewer: demo account ${rd.attributes.demoAccountRequired ? "required" : "not required"}, notes ${rd.attributes.notes ? rd.attributes.notes.length + " characters" : "(empty)"}`);
    if (OLD.test(rd.attributes.notes || "")) flags.push(`version ${v.attributes.versionString}: reviewer notes (somewhere in the text)`); } }

const builds = (await tryGet("builds", `/v1/builds?filter[app]=${app.id}&sort=-uploadedDate&limit=5`)) || [];
console.log(`  NEWEST BUILDS ${builds.map(b => `${b.attributes.version} ${String(b.attributes.uploadedDate).slice(0, 10)} ${b.attributes.processingState}${b.attributes.expired ? " expired" : ""}`).join(" | ") || "(none)"}`);
for (const g of (await tryGet("subscription groups", `/v1/apps/${app.id}/subscriptionGroups?limit=10`)) || []) {
  console.log(`  SUBSCRIPTION GROUP ${g.attributes.referenceName}`);
  for (const s of (await tryGet("subscriptions", `/v1/subscriptionGroups/${g.id}/subscriptions?limit=20`)) || [])
    console.log(`    ${s.attributes.productId}: "${s.attributes.name}", ${s.attributes.subscriptionPeriod}, ${s.attributes.state}`); }
for (const g of (await tryGet("tester groups", `/v1/apps/${app.id}/betaGroups?limit=20`)) || [])
  console.log(`  TESTER GROUP ${g.attributes.name}: ${g.attributes.isInternalGroup ? "internal" : "external"}, public link ${g.attributes.publicLinkEnabled ? "on" : "off"}`);
console.log(flags.length ? `\nOLD NAMES OR ADDRESSES FOUND IN:\n${flags.map(f => "  - " + f).join("\n")}` : "\nNo old names or addresses found in the fields read.");
console.log("Read only; nothing changed.");

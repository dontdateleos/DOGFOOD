// Gives a build to the outside testers: waits until Apple has processed it, adds it to the
// TestFlight group "Public" and, where Apple asks for one, sends it to beta review. Never touches
// the App Store version. Prints build numbers and states only (the run's log is public).
//   BUILD=1316 node tools/asc-public.mjs      (no BUILD: the newest build that is ready)
// Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8.
import { createPrivateKey, sign } from "node:crypto";
const { ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUILD = "", BUNDLE_ID = "com.touringgroup.dogfood", GROUP = "Public" } = process.env;
const b64u = b => Buffer.from(b).toString("base64url");
function token() { const now = Math.floor(Date.now() / 1000);
  const head = b64u(JSON.stringify({ alg: "ES256", kid: ASC_KEY_ID.trim(), typ: "JWT" }));
  const body = b64u(JSON.stringify({ iss: ASC_ISSUER_ID.trim(), iat: now, exp: now + 1100, aud: "appstoreconnect-v1" }));
  return `${head}.${body}.${b64u(sign("sha256", Buffer.from(`${head}.${body}`), { key: createPrivateKey(ASC_KEY_P8.trim()), dsaEncoding: "ieee-p1363" }))}`; }
async function api(method, path, data) {
  const r = await fetch(`https://api.appstoreconnect.apple.com${path}`, { method, headers: { Authorization: `Bearer ${token()}`, "Content-Type": "application/json" }, body: data ? JSON.stringify({ data }) : undefined });
  const text = await r.text(); let j = {}; try { j = text ? JSON.parse(text) : {}; } catch {}
  if (!r.ok) { const e = new Error(`${method} ${path.split("?")[0]}: ${r.status} ${(j.errors || []).map(x => x.detail || x.title).join("; ")}`); e.status = r.status; throw e; }
  return j; }
const wait = s => new Promise(r => setTimeout(r, s * 1000));

const app = (await api("GET", `/v1/apps?filter[bundleId]=${BUNDLE_ID}`)).data?.[0];
if (!app) throw new Error(`No app with bundle id ${BUNDLE_ID}`);
const group = (await api("GET", `/v1/apps/${app.id}/betaGroups?limit=50`)).data.find(g => g.attributes.name === GROUP && !g.attributes.isInternalGroup);
if (!group) throw new Error(`No outside group called ${GROUP}`);

let build;
for (let i = 0; i < 80; i++) {
  const q = BUILD ? `&filter[version]=${encodeURIComponent(BUILD)}` : "&filter[processingState]=VALID";
  build = (await api("GET", `/v1/builds?filter[app]=${app.id}${q}&sort=-uploadedDate&limit=1`)).data[0];
  const s = build?.attributes.processingState;
  if (s === "VALID") break;
  if (s === "FAILED" || s === "INVALID") throw new Error(`Apple could not process build ${BUILD}: ${s}`);
  if (!BUILD) throw new Error("No build is ready");
  if (i % 4 === 0) console.log(`Build ${BUILD}: ${s || "not there yet"}`);
  await wait(30);
}
if (build?.attributes.processingState !== "VALID") throw new Error(`Build ${BUILD} was still processing after 40 minutes`);
const n = build.attributes.version;
if (build.attributes.expired) throw new Error(`Build ${n} has expired`);

// Left on by purpose: with it off, an approved build is held back until someone presses Notify Testers.
const detail = async () => (await api("GET", `/v1/builds/${build.id}/buildBetaDetail`)).data;
let d = await detail();
if (!d.attributes.autoNotifyEnabled) await api("PATCH", `/v1/buildBetaDetails/${d.id}`, { type: "buildBetaDetails", id: d.id, attributes: { autoNotifyEnabled: true } });

const words = "The newest version. Tell us what works and what doesn't.";
const locs = (await api("GET", `/v1/builds/${build.id}/betaBuildLocalizations`)).data;
if (!locs.length) await api("POST", "/v1/betaBuildLocalizations", { type: "betaBuildLocalizations", attributes: { locale: app.attributes.primaryLocale, whatsNew: words }, relationships: { build: { data: { type: "builds", id: build.id } } } });
for (const l of locs) if (!l.attributes.whatsNew) await api("PATCH", `/v1/betaBuildLocalizations/${l.id}`, { type: "betaBuildLocalizations", id: l.id, attributes: { whatsNew: words } });

await api("POST", `/v1/betaGroups/${group.id}/relationships/builds`, [{ type: "builds", id: build.id }]);
console.log(`Build ${n} is in ${GROUP}`);
d = await detail();
if (d.attributes.externalBuildState === "READY_FOR_BETA_SUBMISSION") {
  try { const r = await api("POST", "/v1/betaAppReviewSubmissions", { type: "betaAppReviewSubmissions", relationships: { build: { data: { type: "builds", id: build.id } } } });
    console.log(`Sent to beta review: ${r.data.attributes.betaReviewState}`); }
  catch (e) { console.log(`::warning::Build ${n} is in ${GROUP} but was not sent to beta review: ${e.message}`); process.exitCode = 1; }
}
await wait(20); d = await detail();
console.log(`Build ${n} for outside testers: ${d.attributes.externalBuildState}; tells testers by itself: ${d.attributes.autoNotifyEnabled}`);

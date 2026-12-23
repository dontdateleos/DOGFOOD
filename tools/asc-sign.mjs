// Signing for the TestFlight upload, made fresh on each run through the App Store Connect API,
// so there are no certificates to export or keep in step and no Mac is needed. Adapted from the
// same tool in Rooms (dontdateleos/Rooms tools/asc-sign.mjs), which shares this Apple team.
//   node tools/asc-sign.mjs make     registers the app id (with HealthKit) if it is missing,
//                                    makes a distribution certificate (into a temporary keychain)
//                                    and an App Store profile, both named for this run
//   node tools/asc-sign.mjs cleanup  removes the temporary keychain
// Needs ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (and optionally BUNDLE_ID); writes what it made to
// GITHUB_ENV.
//
// TWO DIFFERENCES FROM ROOMS, both because this team has more than one app:
//  - Certificates are shared by every app on the team, and Apple allows only two distribution
//    certificates. A build waiting for App Review is checked against the certificate that signed
//    it, and fails (ITMS-90035) if that certificate has been revoked. So a certificate that signed
//    a build in review FOR ANY APP ON THE TEAM is never revoked here, nothing is revoked at all
//    while there is still room for this run's, and only certificates this app made are ever
//    revoked: another app's are left alone.
//  - The app id is registered here if it is missing, with the HealthKit capability the app's
//    entitlements need; a profile made without it would fail to sign the app.
import { createPrivateKey, sign } from "node:crypto";
import { execFileSync } from "node:child_process";
import { writeFileSync, appendFileSync, mkdirSync, readFileSync, rmSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join } from "node:path";

const { ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID = "com.touringgroup.dogfood", GITHUB_ENV, GITHUB_RUN_NUMBER = "local" } = process.env;
const APP_NAME = process.env.APP_NAME || "Dogfood";
// NO_WIDGET=1: an app with no widget; no widget id, profile or App Group.
const NO_WIDGET = process.env.NO_WIDGET === "1";
// PROFILE_TAG: a word in this run's profile names ("Dogfood TestFlight Swift 12"), so two
// workflows that sign the same id (testflight.yml and testflight.yml (app = swift)) never make two
// profiles with one name. Unset, the names are exactly as they always were.
const TAG = (process.env.PROFILE_TAG || "").trim();
const runName = what => `${what} TestFlight ${TAG ? TAG + " " : ""}${GITHUB_RUN_NUMBER}`;
/* THE WIDGET. A second bundle inside the app (ios/App/DogfoodWidget), signed with its own
   profile, sharing data with the app through an App Group. Apple's API can switch the App Groups
   capability on for an id but cannot create a group or attach one to an id, so that is done once
   by hand (the message below says how). Until both ids carry the group, the run builds without
   the widget, exactly as before, and says so. */
const WIDGET_ID = `${BUNDLE_ID}.widget`, APP_GROUP = `group.${BUNDLE_ID}`;
const CERT_LIMIT = 2;
const b64u = b => Buffer.from(b).toString("base64url");
function token() {
  const now = Math.floor(Date.now() / 1000);
  const head = b64u(JSON.stringify({ alg:"ES256", kid:ASC_KEY_ID.trim(), typ:"JWT" }));
  const body = b64u(JSON.stringify({ iss:ASC_ISSUER_ID.trim(), iat:now, exp:now + 1100, aud:"appstoreconnect-v1" }));
  const sig = sign("sha256", Buffer.from(`${head}.${body}`), { key:createPrivateKey(ASC_KEY_P8.trim()), dsaEncoding:"ieee-p1363" });
  return `${head}.${body}.${b64u(sig)}`; }
// Apple's API now and then answers 500 or 429 for a request that is fine; those are retried.
async function api(method, path, body, tries = 4) {
  for (let i = 1; ; i++) {
    try { return await apiOnce(method, path, body); }
    catch (e) { if (i >= tries || !/→ (5\d\d|429):/.test(e.message)) throw e;
      console.log(`${e.message.slice(0, 120)} — trying again (${i} of ${tries - 1})`);
      await new Promise(r => setTimeout(r, 5000 * i * i)); } } }
async function apiOnce(method, path, body) {
  const r = await fetch(`https://api.appstoreconnect.apple.com${path}`, { method,
    headers:{ Authorization:`Bearer ${token()}`, "Content-Type":"application/json" }, body:body ? JSON.stringify(body) : undefined });
  const text = await r.text(); const j = text ? JSON.parse(text) : {};
  if (!r.ok) throw new Error(`${method} ${path} → ${r.status}: ${(j.errors || []).map(e => e.detail || e.title).join("; ") || text.slice(0, 300)}`);
  return j; }
const env = (k, v) => { if (GITHUB_ENV) appendFileSync(GITHUB_ENV, `${k}=${v}\n`); console.log(`${k}=${v}`); };
const sh = (cmd, args, opts = {}) => execFileSync(cmd, args, { stdio:["ignore", "pipe", "inherit"], ...opts }).toString();

/* An id, registered if missing, with the capabilities it needs switched on. */
async function ensureBundleId(identifier = BUNDLE_ID, name = APP_NAME, wanted = ["HEALTHKIT", "APP_GROUPS"]) {
  const ids = await api("GET", `/v1/bundleIds?filter[identifier]=${encodeURIComponent(identifier)}&limit=5`);
  let bundle = (ids.data || []).find(b => b.attributes.identifier === identifier);
  if (!bundle) {
    bundle = (await api("POST", "/v1/bundleIds", { data:{ type:"bundleIds", attributes:{ identifier, name, platform:"IOS" } } })).data;
    console.log(`registered the id ${identifier}`); }
  const caps = await api("GET", `/v1/bundleIds/${bundle.id}/bundleIdCapabilities`);
  for (const cap of wanted) {
    if ((caps.data || []).some(c => c.attributes.capabilityType === cap)) continue;
    try {
      await api("POST", "/v1/bundleIdCapabilities", { data:{ type:"bundleIdCapabilities", attributes:{ capabilityType:cap },
        relationships:{ bundleId:{ data:{ type:"bundleIds", id:bundle.id } } } } });
      console.log(`switched on ${cap} for ${identifier}`);
    } catch (e) { if (cap === "HEALTHKIT") throw e; console.log(`::warning::couldn't switch on ${cap} for ${identifier} (${e.message.slice(0, 120)})`); } }
  return bundle; }
/* A profile for one id, signed by this run's certificate, installed where Xcode looks. */
async function makeProfile(bundle, name, certId) {
  const prof = await api("POST", "/v1/profiles", { data:{ type:"profiles", attributes:{ name, profileType:"IOS_APP_STORE" },
    relationships:{ bundleId:{ data:{ type:"bundleIds", id:bundle.id } }, certificates:{ data:[{ type:"certificates", id:certId }] } } } });
  const uuid = prof.data.attributes.uuid, content = Buffer.from(prof.data.attributes.profileContent, "base64");
  for (const d of [join(homedir(), "Library/MobileDevice/Provisioning Profiles"), join(homedir(), "Library/Developer/Xcode/UserData/Provisioning Profiles")]) {
    mkdirSync(d, { recursive:true }); writeFileSync(join(d, `${uuid}.mobileprovision`), content); }
  // The entitlements are plain text inside the signed profile.
  const text = content.toString("latin1");
  return { id: prof.data.id, uuid, hasGroup: text.includes(APP_GROUP), hasHealthBg: text.includes("com.apple.developer.healthkit.background-delivery") }; }

async function make() {
  const bundle = await ensureBundleId();
  const widget = NO_WIDGET ? null : await ensureBundleId(WIDGET_ID, `${APP_NAME} Widget`, ["APP_GROUPS"]);
  /* The upload needs the app to exist in App Store Connect, and that one step can't be done
     through the API. The id is registered above, so it is there to pick when you make it. */
  const app = (await api("GET", `/v1/apps?filter[bundleId]=${encodeURIComponent(BUNDLE_ID)}`)).data?.[0];
  if (!app) throw new Error(`There's no app for ${BUNDLE_ID} in App Store Connect yet. Make it once: App Store Connect → Apps → + → New App, platform iOS, name ${APP_NAME}, bundle ID ${BUNDLE_ID} (registered for you on this run), SKU dogfood. Then run this workflow again.`);
  const dir = join(tmpdir(), "dogfood-sign"); mkdirSync(dir, { recursive:true });
  await makeRoom();
  /* a distribution certificate from a key made here; LibreSSL (/usr/bin/openssl) writes a .p12
     the macOS keychain can read */
  sh("/usr/bin/openssl", ["req", "-new", "-newkey", "rsa:2048", "-nodes", "-keyout", join(dir, "dist.key"), "-out", join(dir, "dist.csr"), "-subj", `/CN=${APP_NAME} TestFlight ${GITHUB_RUN_NUMBER}`]);
  const cert = await api("POST", "/v1/certificates", { data:{ type:"certificates", attributes:{ certificateType:"DISTRIBUTION", csrContent:readFileSync(join(dir, "dist.csr"), "utf8") } } });
  env("ASC_CERT_ID", cert.data.id);
  writeFileSync(join(dir, "dist.cer"), Buffer.from(cert.data.attributes.certificateContent, "base64"));
  sh("/usr/bin/openssl", ["x509", "-inform", "DER", "-in", join(dir, "dist.cer"), "-out", join(dir, "dist.pem")]);
  sh("/usr/bin/openssl", ["pkcs12", "-export", "-inkey", join(dir, "dist.key"), "-in", join(dir, "dist.pem"), "-out", join(dir, "dist.p12"), "-passout", "pass:dogfood"]);
  const kc = join(dir, "dogfood.keychain-db"), pw = "dogfood-ci";
  sh("security", ["create-keychain", "-p", pw, kc]);
  sh("security", ["set-keychain-settings", "-lut", "3600", kc]);
  sh("security", ["unlock-keychain", "-p", pw, kc]);
  sh("security", ["import", join(dir, "dist.p12"), "-k", kc, "-P", "dogfood", "-T", "/usr/bin/codesign", "-T", "/usr/bin/security"]);
  sh("security", ["set-key-partition-list", "-S", "apple-tool:,apple:,codesign:", "-s", "-k", pw, kc]);
  const list = sh("security", ["list-keychains", "-d", "user"]).split("\n").map(s => s.trim().replace(/^"|"$/g, "")).filter(Boolean);
  sh("security", ["list-keychains", "-d", "user", "-s", kc, ...list]);
  env("DOGFOOD_KEYCHAIN", kc);
  /* an App Store profile for the app, signed by that certificate; made after the capability,
     so it carries the HealthKit entitlement */
  const name = runName(APP_NAME);
  const appProf = await makeProfile(bundle, name, cert.data.id);
  env("ASC_PROFILE_ID", appProf.id); env("ASC_PROFILE_NAME", name); env("ASC_PROFILE_UUID", appProf.uuid);
  /* HealthKit background delivery (Health wakes the app for new sleep): the build keeps the
     entitlement only when the profile carries it, so a profile without it can't stop the signing */
  env("DOGFOOD_HEALTH_BG", appProf.hasHealthBg ? "1" : "0");
  if (!appProf.hasHealthBg) console.log("::warning::The profile has no HealthKit background delivery entitlement: building without it, so Health can't wake the app while it is closed. developer.apple.com → Identifiers → the app id → HealthKit should show Background Delivery; then run this workflow again.");
  if (NO_WIDGET) { env("DOGFOOD_WIDGET", "0"); return; }
  const wname = runName(`${APP_NAME} Widget`);
  const wid = await makeProfile(widget, wname, cert.data.id);
  env("ASC_WIDGET_PROFILE_NAME", wname);
  const on = appProf.hasGroup && wid.hasGroup;
  env("DOGFOOD_WIDGET", on ? "1" : "0");
  if (!on) console.log(`::warning::Building without the lock-screen widget: the App Group isn't set up yet. Once, at developer.apple.com → Certificates, IDs & Profiles: (1) Identifiers → + → App Groups → description "Dogfood", identifier ${APP_GROUP}. (2) Identifiers → ${BUNDLE_ID} → App Groups → Configure → tick ${APP_GROUP} → Save. (3) The same for ${WIDGET_ID}. Then run this workflow again and the widget is included.`);
  else console.log("App Group found on both ids: the widget is included"); }

/* Room for this run's certificate, without touching any certificate a build in review needs.
   A build's signer is the newest certificate made before it was uploaded (certificates last a
   year, so one was made a year before it expires).
   Only this app's own certificates may go: the ones its "Dogfood ... TestFlight" profiles were
   signed with, and that no other app's profile uses. The team's other apps (Print Run) make and
   revoke their own, so a certificate of theirs is never touched here, even one that looks spare:
   revoking Print Run's certificate on 21 Dec 2026 broke a build it had in App Review.
   The upload time alone would also pin this app's certificate to another app's build sent after it.
   That can't be its signer: the key is made in this workflow's run and deleted with it. So for
   another app's build only certificates that aren't solely this app's are looked at; for this
   app's own builds in review, all of them. */
const madeAt = c => new Date(c.attributes.expirationDate).getTime() - 365 * 864e5;
// The app was Dogfood before it was Uptempo: profiles under either name are this app's.
const OWN_PROFILE = /^(Dogfood|Uptempo) (Widget )?TestFlight /;
async function makeRoom() {
  const certs = ((await api("GET", "/v1/certificates?filter[certificateType]=DISTRIBUTION&limit=50")).data || []).sort((a, b) => madeAt(b) - madeAt(a));
  if (certs.length < CERT_LIMIT) { console.log(`${certs.length} distribution certificate(s) on the team; room for one more, nothing revoked`); }
  else {
    const all = (await api("GET", "/v1/profiles?include=certificates&limit=200")).data || [];
    const uses = p => (p.relationships?.certificates?.data || []).map(c => c.id);
    const ours = new Set(all.filter(p => OWN_PROFILE.test(p.attributes.name)).flatMap(uses));
    const theirs = new Set(all.filter(p => !OWN_PROFILE.test(p.attributes.name)).flatMap(uses));
    const onlyOurs = c => ours.has(c.id) && !theirs.has(c.id);
    const keep = new Set();
    try {
      const apps = (await api("GET", "/v1/apps?limit=200")).data || [];
      for (const app of apps) {
        const versions = (await api("GET", `/v1/apps/${app.id}/appStoreVersions?filter[platform]=IOS&limit=10`)).data || [];
        for (const v of versions) {
          if (!/WAITING_FOR_REVIEW|IN_REVIEW|PENDING_DEVELOPER_RELEASE|PENDING_APPLE_RELEASE|PROCESSING_FOR_APP_STORE|PREPARE_FOR_SUBMISSION|READY_FOR_REVIEW|DEVELOPER_REJECTED|REJECTED/.test(v.attributes.appStoreState || "")) continue;
          const b = (await api("GET", `/v1/appStoreVersions/${v.id}/build`).catch(() => ({}))).data;
          if (!b) continue;
          const up = new Date(b.attributes.uploadedDate).getTime(), mine = app.attributes.bundleId === BUNDLE_ID;
          const signer = certs.find(c => madeAt(c) <= up + 60e3 && (mine || !onlyOurs(c)));
          if (signer && !keep.has(signer.id)) { keep.add(signer.id);
            console.log(`keeping a certificate that signed a build still in review (${v.attributes.appStoreState}, ${mine ? "this app" : "another app"})`); } } }
    } catch (e) {
      throw new Error(`Couldn't check which certificates builds in review need (${e.message.slice(0, 160)}), so none were revoked. Run it again in a minute.`); }
    const spare = certs.filter(c => onlyOurs(c) && !keep.has(c.id)).reverse();   // oldest first
    console.log(`${certs.length} distribution certificates on the team, ${certs.filter(c => ours.has(c.id)).length} of them this app's; the others are left alone`);
    let over = certs.length - (CERT_LIMIT - 1);
    for (const c of spare) {
      if (over <= 0) break;
      await api("DELETE", `/v1/certificates/${c.id}`);
      console.log(`revoked an old certificate of this app's that no build in review needs (${c.attributes.displayName || c.id}, expiring ${c.attributes.expirationDate.slice(0, 10)})`);
      over--; }
    if (over > 0) throw new Error("There's no room for this run's certificate: the team's other apps hold the rest, and they're never revoked from here. Wait for their reviews to finish, or ask in the Print Run chat to free one."); }
  /* this app's profiles from earlier runs whose certificate has gone are no use to anyone */
  const profs = (await api("GET", "/v1/profiles?filter[profileType]=IOS_APP_STORE&limit=100")).data || [];
  for (const p of profs.filter(p => OWN_PROFILE.test(p.attributes.name) && p.attributes.profileState !== "ACTIVE"))
    await api("DELETE", `/v1/profiles/${p.id}`).then(() => console.log(`deleted the old profile "${p.attributes.name}"`), () => {}); }

async function cleanup() {
  /* the certificate and profile stay: App Review checks a build's signature again on submission */
  const { DOGFOOD_KEYCHAIN } = process.env;
  if (DOGFOOD_KEYCHAIN) try { sh("security", ["delete-keychain", DOGFOOD_KEYCHAIN]); } catch {}
  /* the run's key, .p12 and profiles go with it */
  rmSync(join(tmpdir(), "dogfood-sign"), { recursive:true, force:true }); }

const what = process.argv[2];
(what === "make" ? make() : what === "cleanup" ? cleanup() : Promise.reject(new Error("make or cleanup")))
  .catch(e => { console.log(`::error::${e.message}`); process.exit(1); });

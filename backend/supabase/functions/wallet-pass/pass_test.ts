// node --test backend/supabase/functions/wallet-pass/pass_test.ts   (or: deno test -A …)
// Makes a throwaway "Apple" and a card's certificate from it with openssl, and lets openssl and unzip judge the card. No
// real key is needed, and none belongs here.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, test } from "node:test";
import { card, link, pkpass, read, wrong, zip } from "./pass.ts";

const box = mkdtempSync(join(tmpdir(), "wallet-pass-")), at = (name: string) => join(box, name), run = (tool: string, ...args: string[]) => execFileSync(tool, args, { cwd: box, stdio: ["ignore", "pipe", "pipe"] });
after(() => rmSync(box, { recursive: true, force: true }));

function certificate(name: string, subject: string, days: string, by?: string) {
  run("openssl", "req", "-new", "-newkey", "rsa:2048", "-nodes", "-keyout", `${name}.key`, "-out", `${name}.csr`, "-subj", subject);
  writeFileSync(at(`${name}.ext`), by ? "keyUsage=digitalSignature\nextendedKeyUsage=codeSigning\n" : "basicConstraints=critical,CA:TRUE\nkeyUsage=keyCertSign\n");
  run("openssl", "x509", "-req", "-in", `${name}.csr`, "-out", `${name}.pem`, "-days", days, "-sha256", "-extfile", `${name}.ext`, ...(by ? ["-CA", `${by}.pem`, "-CAkey", `${by}.key`, "-CAcreateserial"] : ["-signkey", `${name}.key`]));
  return readFileSync(at(`${name}.pem`), "utf8");
}
const apple = read(certificate("apple", "/CN=Throwaway Relations/OU=G4/O=Nobody/C=US", "30")), other = read(certificate("other", "/CN=Someone else/C=US", "30"));
const pem = certificate("mine", "/UID=pass.app.cursive.test/CN=Pass Type ID: pass.app.cursive.test/OU=ABCDE12345/O=Nobody/C=US", "30", "apple"), mine = read(pem), key = readFileSync(at("mine.key"), "utf8");
const sam = { id: "0b54b1c5-70c6-4d3a-8d63-0f6c5a1f2e11", name: "Sam Ortiz", handle: "sam" };

test("the link is the one in the app's own code", () => {
  assert.equal(link("mayalin"), "https://gocursive.vercel.app/add/mayalin");
  assert.equal(link("end."), "https://gocursive.vercel.app/add/end./");
});

test("the certificate says whose card it is, and what is wrong with it", () => {
  assert.equal(mine.type, "pass.app.cursive.test"); assert.equal(mine.team, "ABCDE12345");
  assert.ok(Math.abs(mine.until.getTime() - Date.now() - 30 * 86_400_000) < 120_000, String(mine.until));
  assert.equal(wrong(mine, apple, new Date()), undefined);
  assert.match(wrong(mine, other, new Date()) ?? "", /PASS_WWDR/); assert.match(wrong(apple, apple, new Date()) ?? "", /not a Pass Type ID/); assert.match(wrong(mine, apple, new Date(Date.now() + 31 * 86_400_000)) ?? "", /run out/);
  // Pasted into one line with the breaks written out, as a dashboard may keep it.
  assert.equal(read(pem.trim().replaceAll("\n", "\\n")).type, mine.type);
  assert.throws(() => read(pem.slice(0, 600)));
});

test("a whole card, whose signature openssl takes", async () => {
  writeFileSync(at("card.pkpass"), await pkpass(sam, mine, key, apple)); run("unzip", "-t", "card.pkpass"); run("unzip", "-o", "card.pkpass", "-d", "card");
  const list = JSON.parse(readFileSync(at("card/manifest.json"), "utf8"));
  assert.deepEqual(Object.keys(list).sort(), ["icon.png", "icon@2x.png", "icon@3x.png", "logo.png", "logo@2x.png", "logo@3x.png", "pass.json"]);
  for (const [name, sum] of Object.entries(list)) assert.equal(createHash("sha1").update(readFileSync(at("card/" + name))).digest("hex"), sum, name);
  run("openssl", "cms", "-verify", "-binary", "-inform", "DER", "-in", "card/signature", "-content", "card/manifest.json", "-CAfile", "apple.pem", "-purpose", "any");
  const shown = run("openssl", "cms", "-cmsout", "-print", "-inform", "DER", "-in", "card/signature").toString();
  assert.match(shown, /signingTime/); assert.match(shown, /messageDigest/);
  // Another list under the same signature is refused.
  writeFileSync(at("card/manifest.json"), JSON.stringify({ ...list, "pass.json": "0".repeat(40) }));
  assert.throws(() => run("openssl", "cms", "-verify", "-binary", "-inform", "DER", "-in", "card/signature", "-content", "card/manifest.json", "-CAfile", "apple.pem", "-purpose", "any"));
});

test("both ways openssl writes a key", async () => {
  run("openssl", "pkcs8", "-topk8", "-nocrypt", "-in", "mine.key", "-out", "new.key"); assert.match(readFileSync(at("new.key"), "utf8"), /BEGIN PRIVATE KEY/);
  try { run("openssl", "rsa", "-in", "mine.key", "-traditional", "-out", "old.key"); } catch { run("openssl", "rsa", "-in", "mine.key", "-out", "old.key"); }
  assert.match(readFileSync(at("old.key"), "utf8"), /BEGIN RSA PRIVATE KEY/);
  const now = new Date(), cards = await Promise.all(["new.key", "old.key"].map((k) => pkpass(sam, mine, readFileSync(at(k), "utf8"), apple, now)));
  assert.deepEqual(cards[0], cards[1]);
});

test("what stands on it", () => {
  const c = card({ ...sam, name: 'Zoë "Z" 陳' }, { type: "pass.a", team: "T" });
  assert.equal(JSON.parse(JSON.stringify(c)).generic.primaryFields[0].value, 'Zoë "Z" 陳');
  assert.equal(c.barcodes[0].message, "https://gocursive.vercel.app/add/sam"); assert.equal(c.barcodes[0].altText, "@sam"); assert.equal(c.serialNumber, sam.id);
});

test("an empty file in a zip", () => { writeFileSync(at("empty.zip"), zip([["a", new Uint8Array()], ["b", new Uint8Array([1])]])); run("unzip", "-t", "empty.zip"); });

test("who gets one", async () => {
  // Deno's own parts and our server, played here: the key "good" is Sam's.
  const secrets: Record<string, string> = { SUPABASE_URL: "https://example.test" }, asked: string[] = [];
  let answer!: (r: Request) => Promise<Response>, profile = Response.json([{ name: sam.name, handle: sam.handle }]);
  Object.assign(globalThis, {
    Deno: { env: { get: (k: string) => secrets[k] }, serve: (f: typeof answer) => { answer = f; } },
    fetch: (url: string, how: { headers: Record<string, string> }) => {
      asked.push(url); const good = how.headers.Authorization === "Bearer good";
      return Promise.resolve(!good ? Response.json({}, { status: 401 }) : url.endsWith("/auth/v1/user") ? Response.json({ id: sam.id }) : profile.clone());
    },
  });
  await import("./index.ts");
  const ask = async (token: string, method = "POST") => { const r = await answer(new Request("https://example.test/functions/v1/wallet-pass", { method, headers: { Authorization: "Bearer " + token } })); return [r.status, r] as const; };
  assert.equal((await ask("good", "GET"))[0], 405); assert.equal((await ask("bad"))[0], 401);
  assert.equal((await ask("good"))[0], 503, "no secrets yet"); assert.ok(!asked.some((u) => u.includes("/rest/")), "nothing is read before it is set up");
  Object.assign(secrets, { PASS_CERT: pem, PASS_KEY: key, PASS_WWDR: readFileSync(at("apple.pem"), "utf8") });
  const [status, r] = await ask("good"); assert.equal(status, 200); assert.equal(r.headers.get("Content-Type"), "application/vnd.apple.pkpass"); assert.equal(r.headers.get("Cache-Control"), "no-store");
  writeFileSync(at("sams.pkpass"), new Uint8Array(await r.arrayBuffer())); assert.match(run("unzip", "-p", "sams.pkpass", "pass.json").toString(), /add\/sam"/);
  assert.equal(asked.at(-1), `https://example.test/rest/v1/profiles?id=eq.${sam.id}&select=name,handle`);
  profile = Response.json({ message: "second step needed" }, { status: 403 }); const [half, why] = await ask("good"); assert.equal(half, 403); assert.match(await why.text(), /second step needed/);
  profile = Response.json([]); assert.equal((await ask("good"))[0], 404);
  profile = Response.json([{ name: "Sam", handle: "../x" }]); assert.equal((await ask("good"))[0], 404);
  profile = Response.json([{ name: sam.name, handle: sam.handle }]);
  const loud = console.error; console.error = () => {};
  secrets.PASS_WWDR = readFileSync(at("other.pem"), "utf8"); assert.equal((await ask("good"))[0], 503); secrets.PASS_WWDR = "nonsense"; assert.equal((await ask("good"))[0], 503);
  console.error = loud;
});

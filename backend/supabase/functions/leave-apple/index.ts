// Someone who signed in with Apple deletes their account: Apple is told to forget Cursive (guideline 5.1.1(v)). The app
// sends a fresh code from Apple; it is traded for a key and that key is ended. Nothing is kept or logged.
// Secrets, set in the Supabase dashboard: APPLE_TEAM_ID, APPLE_KEY_ID, APPLE_KEY (the whole .p8 file).
const APP = "app.cursive";
const b64 = (x: Uint8Array | string) => btoa(typeof x === "string" ? x : String.fromCharCode(...x)).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");

async function pass(team: string, id: string, pem: string): Promise<string> {
  const der = Uint8Array.from(atob(pem.replace(/-----[A-Z ]+-----|\\n|\s/g, "")), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const now = Math.floor(Date.now() / 1000);
  const text = b64(JSON.stringify({ alg: "ES256", kid: id })) + "." + b64(JSON.stringify({ iss: team, iat: now, exp: now + 300, aud: "https://appleid.apple.com", sub: APP }));
  const signed = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(text));
  return text + "." + b64(new Uint8Array(signed));
}
const ask = (path: string, form: Record<string, string>) =>
  fetch("https://appleid.apple.com/auth/" + path, { method: "POST", body: new URLSearchParams(form), signal: AbortSignal.timeout(8000) });
const say = (status: number, words: string) => Response.json({ message: words }, { status });

Deno.serve(async (req) => {
  if (req.method !== "POST") return say(405, "post only");
  // Only a signed-in person: our own server says whether the caller's key is good.
  const who = await fetch(Deno.env.get("SUPABASE_URL") + "/auth/v1/user", {
    headers: { Authorization: req.headers.get("Authorization") ?? "", apikey: req.headers.get("apikey") ?? "" }, signal: AbortSignal.timeout(5000),
  }).catch(() => null);
  if (!who?.ok) return say(401, "sign in first");
  const { code } = await req.json().catch(() => ({}));
  if (typeof code !== "string" || !code || code.length > 2000) return say(400, "no code");
  const team = Deno.env.get("APPLE_TEAM_ID"), id = Deno.env.get("APPLE_KEY_ID"), pem = Deno.env.get("APPLE_KEY");
  if (!team || !id || !pem) return say(503, "not set up");
  try {
    const client_secret = await pass(team, id, pem);
    const got = await ask("token", { client_id: APP, client_secret, code, grant_type: "authorization_code" });
    if (!got.ok) return say(502, "Apple did not take the code");
    const { refresh_token } = await got.json();
    const end = await ask("revoke", { client_id: APP, client_secret, token: refresh_token, token_type_hint: "refresh_token" });
    return end.ok ? Response.json({ left: true }) : say(502, "Apple did not end it");
  } catch { return say(502, "Apple could not be reached"); }
});

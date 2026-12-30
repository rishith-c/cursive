// Somebody's Cursive QR code as a card in Apple Wallet. Such a card has to be signed with a key that must never be in an app,
// so it is made here. Only for the caller, out of their own name and username; nothing is kept or logged.
// Secrets, set in the Supabase dashboard (README.md beside this file says where each comes from): PASS_CERT, PASS_KEY,
// PASS_WWDR. Until all three are there the answer is 503, and the app shows no button.
import { pkpass, read, wrong } from "./pass.ts";

const say = (status: number, words: string) => Response.json({ message: words }, { status });

Deno.serve(async (req) => {
  if (req.method !== "POST") return say(405, "post only");
  const base = Deno.env.get("SUPABASE_URL"), as = { Authorization: req.headers.get("Authorization") ?? "", apikey: req.headers.get("apikey") ?? "" };
  // Only a signed-in person: our own server says whether the caller's key is good, and whose it is.
  const who = await fetch(base + "/auth/v1/user", { headers: as, signal: AbortSignal.timeout(5000) }).catch(() => null);
  if (!who?.ok) return say(401, "sign in first");
  const { id } = await who.json().catch(() => ({}));
  if (typeof id !== "string" || !/^[0-9a-f-]{36}$/.test(id)) return say(401, "sign in first");
  const cert = Deno.env.get("PASS_CERT"), key = Deno.env.get("PASS_KEY"), wwdr = Deno.env.get("PASS_WWDR");
  if (!cert || !key || !wwdr) return say(503, "not set up");
  // Read with the caller's own key, so the database's rules hold here as in the app.
  const own = await fetch(`${base}/rest/v1/profiles?id=eq.${id}&select=name,handle`, { headers: as, signal: AbortSignal.timeout(5000) }).catch(() => null);
  // "second step needed" is the app's to answer: it takes a new key and asks again.
  if (own?.status === 403) return new Response(await own.text(), { status: 403, headers: { "Content-Type": "application/json" } });
  if (!own?.ok) return say(502, "the profile could not be read");
  const [me] = await own.json().catch(() => []);
  if (typeof me?.name !== "string" || !/^[a-z0-9_.]{3,20}$/.test(me?.handle ?? "")) return say(404, "no profile yet");
  try {
    const mine = read(cert), apple = read(wwdr), why = wrong(mine, apple, new Date());
    if (why) { console.error(why); return say(503, "not set up"); }
    const card = await pkpass({ id, name: me.name, handle: me.handle }, mine, key, apple);
    return new Response(card, { headers: { "Content-Type": "application/vnd.apple.pkpass", "Cache-Control": "no-store" } });
  } catch { console.error("PASS_CERT, PASS_KEY or PASS_WWDR cannot be read"); return say(503, "not set up"); }
});

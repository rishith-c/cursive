// A card for Apple Wallet (.pkpass): what stands on it, the list of its files' fingerprints, Apple's kind of signature over
// that list, and all of it in one zip. Written out here, so that nothing is fetched from anybody when the function starts.
import { pictures } from "./pictures.ts";

type Bytes = Uint8Array<ArrayBuffer>;
const text = new TextEncoder();
const join = (...parts: Uint8Array[]): Bytes => {
  const all = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
  let at = 0;
  for (const p of parts) { all.set(p, at); at += p.length; }
  return all;
};
const hex = (s: string): Bytes => Uint8Array.from(s.match(/../g) ?? [], (b) => parseInt(b, 16));
const written = (d: Uint8Array) => Array.from(d, (b) => b.toString(16).padStart(2, "0")).join("");
const plain = (base64: string): Bytes => Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));

// MARK: What stands on it

/** The link in the app's own QR code (ios/Cursive/Engine/FriendLink.swift): a full stop at the end is not the sentence's. */
export const link = (handle: string) => "https://gocursive.vercel.app/add/" + handle + (handle.endsWith(".") ? "/" : "");

/** Names only, so that the card reads the same in every language. Its number is the account's: a new username takes the
 *  place of the card that is there. */
export const card = (who: { id: string; name: string; handle: string }, of: { type: string; team: string }) => ({
  formatVersion: 1,
  passTypeIdentifier: of.type,
  teamIdentifier: of.team,
  serialNumber: who.id,
  organizationName: "Cursive",
  description: `Cursive, ${who.name}, @${who.handle}`,
  logoText: "Cursive",
  foregroundColor: "rgb(255, 255, 255)",
  labelColor: "rgb(255, 255, 255)",
  backgroundColor: "rgb(0, 99, 217)",
  generic: { primaryFields: [{ key: "name", value: who.name }], secondaryFields: [{ key: "handle", value: "@" + who.handle }] },
  barcodes: [{ format: "PKBarcodeFormatQR", message: link(who.handle), messageEncoding: "iso-8859-1", altText: "@" + who.handle }],
});

// MARK: The keys

/** The parts of a certificate or a key, as DER writes them down: a tag, how long it is, and what is in it. */
type Piece = { tag: number; at: number; from: number; end: number };
const piece = (d: Uint8Array, at: number): Piece => {
  let from = at + 2, n = d[at + 1];
  if (n > 127) { let more = n - 128; n = 0; while (more--) n = n * 256 + d[from++]; }
  if (!(from + n <= d.length)) throw new Error("cut short");
  return { tag: d[at], at, from, end: from + n };
};
const inside = (d: Uint8Array, p: Piece): Piece[] => {
  const all: Piece[] = [];
  for (let at = p.from; at < p.end;) { const next = piece(d, at); all.push(next); at = next.end; }
  return all;
};
const put = (tag: number, ...parts: Uint8Array[]): Bytes => {
  const body = join(...parts), n = body.length;
  return join(Uint8Array.of(tag, ...(n < 128 ? [n] : n < 256 ? [0x81, n] : [0x82, n >> 8, n & 255])), body);
};
const DATA = hex("06092a864886f70d010701"), SIGNED = hex("06092a864886f70d010702"), RSA = hex("300d06092a864886f70d0101010500"), SHA256 = hex("300d06096086480165030402010500");
const TYPE = hex("06092a864886f70d010903"), DIGEST = hex("06092a864886f70d010904"), TIME = hex("06092a864886f70d010905"), ONE = hex("020101");

/** The middle of a PEM file, however it was pasted. */
const pem = (s: string): Bytes => plain(s.replace(/-----[A-Z ]+-----|\\n|\s/g, ""));

/** Who a certificate is for. Apple writes the card's type and the team into it, so neither can be set wrong. */
export function read(certificate: string) {
  const d = pem(certificate), all = inside(d, inside(d, piece(d, 0))[0]);
  if (all[0].tag === 0xa0) all.shift();
  const [serial, , issuer, valid, subject] = all, cut = (p: Piece) => d.slice(p.at, p.end), words = (p: Piece) => new TextDecoder().decode(d.subarray(p.from, p.end));
  const names = new Map(inside(d, subject).flatMap((set) => inside(d, set)).map((pair) => { const [kind, value] = inside(d, pair); return [written(d.subarray(kind.from, kind.end)), words(value)]; }));
  const end = inside(d, valid)[1], day = (end.tag === 0x17 ? "20" : "") + words(end);
  return {
    der: d, serial: cut(serial), issuer: cut(issuer), subject: cut(subject), type: names.get("0992268993f22c640101") ?? "", team: names.get("55040b") ?? "",
    until: new Date(day.replace(/^(\d{4})(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)Z$/, "$1-$2-$3T$4:$5:$6Z")),
  };
}

/** The certificate's own key. `openssl` writes it in one of two ways; WebCrypto takes only the newer, round the older. */
const key = (s: string) => {
  const d = pem(s);
  return crypto.subtle.importKey("pkcs8", s.includes("RSA PRIVATE KEY") ? put(0x30, hex("020100"), RSA, put(4, d)) : d, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
};

// MARK: The signature

/** In DER the members of a set stand in the order of their bytes. */
const set = (tag: number, parts: Uint8Array[]) => put(tag, ...parts.toSorted((a, b) => { const i = a.findIndex((x, n) => x !== b[n]); return i < 0 ? 0 : a[i] - (b[i] ?? -1); }));

/** A signature that stands beside what it signs (PKCS #7), with the time, which Apple asks for, and the certificate between
 *  ours and Apple's own. */
export async function sign(what: Uint8Array<ArrayBuffer>, mine: ReturnType<typeof read>, secret: string, apple: ReturnType<typeof read>, now: Date): Promise<Bytes> {
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", what)), time = now.toISOString().replace(/[-:T]|\.\d+/g, "").slice(2);
  const said = [put(0x30, TYPE, put(0x31, DATA)), put(0x30, TIME, put(0x31, put(0x17, text.encode(time)))), put(0x30, DIGEST, put(0x31, put(4, digest)))];
  const signed = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", await key(secret), set(0x31, said)));
  const signer = put(0x30, ONE, put(0x30, mine.issuer, mine.serial), SHA256, set(0xa0, said), RSA, put(4, signed));
  return put(0x30, SIGNED, put(0xa0, put(0x30, ONE, put(0x31, SHA256), put(0x30, DATA), set(0xa0, [mine.der, apple.der]), put(0x31, signer))));
}

// MARK: The zip

const sums = Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n >>> 0; });
const crc = (d: Uint8Array) => { let c = ~0; for (const b of d) c = sums[(c ^ b) & 255] ^ (c >>> 8); return ~c >>> 0; };
const le = (n: number, size: number) => Uint8Array.from({ length: size }, (_, i) => n >>> (8 * i));

/** Files in one zip, as they are: they are small, and the pictures are packed already. */
export function zip(files: [string, Uint8Array][]): Bytes {
  const body: Uint8Array[] = [], list: Uint8Array[] = [];
  let at = 0;
  for (const [name, d] of files) {
    // Every file is from the first day a zip knows.
    const n = text.encode(name), head = join(le(20, 2), le(0, 6), le(33, 2), le(crc(d), 4), le(d.length, 4), le(d.length, 4), le(n.length, 2), le(0, 2));
    body.push(le(0x04034b50, 4), head, n, d);
    list.push(le(0x02014b50, 4), le(20, 2), head, le(0, 10), le(at, 4), n);
    at += 30 + n.length + d.length;
  }
  const end = join(...list);
  return join(...body, end, le(0x06054b50, 4), le(0, 4), le(files.length, 2), le(files.length, 2), le(end.length, 4), le(at, 4), le(0, 2));
}

// MARK: All of it

/** Why there can be no card yet, for whoever sets it up; nothing where all is well. */
export function wrong(mine: ReturnType<typeof read>, apple: ReturnType<typeof read>, now: Date): string | undefined {
  if (!mine.type.startsWith("pass.") || !mine.team) return "PASS_CERT is not a Pass Type ID certificate";
  if (mine.until < now) return "PASS_CERT has run out";
  if (written(mine.issuer) !== written(apple.subject)) return "PASS_WWDR is not the certificate that signed PASS_CERT";
}

export async function pkpass(who: { id: string; name: string; handle: string }, mine: ReturnType<typeof read>, secret: string, apple: ReturnType<typeof read>, now = new Date()): Promise<Bytes> {
  const files: [string, Bytes][] = [["pass.json", text.encode(JSON.stringify(card(who, mine)))], ...Object.entries(pictures).map(([name, d]): [string, Bytes] => [name, plain(d)])];
  const list: Record<string, string> = {};
  for (const [name, d] of files) list[name] = written(new Uint8Array(await crypto.subtle.digest("SHA-1", d)));
  const manifest = text.encode(JSON.stringify(list));
  return zip([...files, ["manifest.json", manifest], ["signature", await sign(manifest, mine, secret, apple, now)]]);
}

// The invitation link in a message: a web address, since Messages makes only those tappable. It opens the app with the
// code and does nothing else: it reads no data and keeps nothing. Public on purpose (the browser has no account).
Deno.serve((req) => {
  const code = new URL(req.url).searchParams.get("code") ?? "";
  if (!/^[A-Za-z0-9_-]{12}$/.test(code)) return new Response("This invitation link is not complete.", { status: 400 });
  return new Response(null, { status: 302, headers: { Location: `cursive://join/${code}`, "Cache-Control": "no-store" } });
});

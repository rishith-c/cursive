#!/usr/bin/env python3
"""Makes docs/web/privacy.html and terms.html from the texts the app shows (Cursive/Resources/Words). Run from ios/."""
import html, pathlib, re
CSS = """@font-face{font-family:M;src:url(Manrope.ttf);font-weight:200 800}@font-face{font-family:I;src:url(Inter.ttf);font-weight:100 900}
body{margin:0;background:#fffffb;color:#0c0d0e;font:18px/1.6 I,-apple-system,system-ui,sans-serif;letter-spacing:-.015em}
main{max-width:660px;margin:0 auto;padding:40px 24px 120px}nav{display:flex;justify-content:space-between;align-items:center;margin-bottom:88px}
nav a{text-decoration:none}.w{font:750 21px M,sans-serif;letter-spacing:-.045em}nav div a{margin-left:24px;font-size:16px}
h1{font:650 clamp(44px,8vw,64px)/1.02 M,sans-serif;letter-spacing:-.05em;margin:0 0 32px;text-wrap:balance}h2{font:650 26px/1.2 M,sans-serif;letter-spacing:-.04em;margin:56px 0 12px}
p,ul{margin:0 0 16px}ul{padding-left:20px}li{margin-bottom:8px}a{color:inherit;text-underline-offset:3px}a:focus-visible{outline:2px solid #0c0d0e;outline-offset:4px;border-radius:4px}"""
NAV = '<nav><a class="w" href="index.html">Cursive</a><div><a href="support.html">Help</a><a href="privacy.html">Privacy</a><a href="terms.html">Terms</a></div></nav>'
def page(title, body):
    return f'<!doctype html>\n<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>{title} · Cursive</title><link rel="stylesheet" href="style.css"></head>\n<body><main>\n{NAV}\n<h1>{title}</h1>\n{body}\n</main></body></html>\n'
def line(s): return re.sub(r"([\w.-]+@[\w.-]+\.\w+)", r'<a href="mailto:\1">\1</a>', html.escape(s, quote=False))
out, points = pathlib.Path("../docs/web"), []
for name, title in (("privacy", "Privacy"), ("terms", "Terms")):
    body, points = [], []
    def flush():
        if points: body.append("<ul>\n" + "\n".join(f"<li>{p}</li>" for p in points) + "\n</ul>"); points.clear()
    for s in pathlib.Path(f"Cursive/Resources/Words/{name}.txt").read_text().splitlines():
        if s.startswith("- "): points.append(line(s[2:])); continue
        flush()
        if s.startswith("# "): body.append(f"<h2>{line(s[2:])}</h2>")
        elif s: body.append(f"<p>{line(s)}</p>")
    flush(); (out / f"{name}.html").write_text(page(title, "\n".join(body)))
(out / "style.css").write_text(CSS)
help_ = (out / "support.html").read_text()
inner = re.search(r"</h1>\n(.*)\n</main>", help_, re.S).group(1).replace("SUPPORT_EMAIL", "cursive-support@googlegroups.com").replace('<p><a href="privacy.html">Privacy</a></p>', "").strip()
inner = inner.replace("<p>You, Settings, Delete your account.</p>", "<p>In Cursive, open You, tap your name, then Account and security, then Delete your account. It is gone from our server at once.</p>")
(out / "support.html").write_text(page("Help with Cursive", inner))

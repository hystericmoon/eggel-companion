"""Draws the app icon (white "e" on dark grey) at every size each platform needs.

Run from the repo root: python docs/design/icon/make_icons.py
Uses headless Edge to draw, so no Python packages are needed.
"""
import base64, json, pathlib, re, struct, subprocess, tempfile

ROOT = pathlib.Path(__file__).resolve().parents[3]
APP = ROOT / "app"
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
RES = APP / "android/app/src/main/res"
MAC = APP / "macos/Runner/Assets.xcassets/AppIcon.appiconset"
GREY = "#2A2A2D"

# name: (size, tile inset, corner radius, letter height), all but size are
# fractions of the size. Inset None draws the letter alone.
jobs = {}
for d, k in {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}.items():
    jobs[RES / f"mipmap-{d}/ic_launcher.png"] = (round(48 * k), 0.04, 0.22, 0.48)
    jobs[RES / f"mipmap-{d}/ic_launcher_foreground.png"] = (round(108 * k), None, 0, 0.33)
for s in (16, 32, 64, 128, 256, 512, 1024):
    jobs[MAC / f"app_icon_{s}.png"] = (s, 0.098 if s > 32 else 0.03, 0.18 if s > 32 else 0.2, 0.42 if s > 32 else 0.56)
ICO = [16, 20, 24, 32, 40, 48, 64, 128, 256]
for s in ICO:
    jobs[f"ico{s}"] = (s, 0, 0.2, 0.62 if s <= 32 else 0.52)
jobs[ROOT / "docs/design/icon/eggel-icon.png"] = (512, 0, 0.22, 0.5)

html = """<meta charset=utf-8><pre id=o></pre><script>
(async()=>{const f=new FontFace('I','url(data:font/ttf;base64,%s)',{weight:'100 900'});
document.fonts.add(await f.load());const out=[];
for(const [s,inset,r,h] of %s){const c=document.createElement('canvas');c.width=c.height=s;
const g=c.getContext('2d');
if(inset!==null){g.fillStyle='%s';g.beginPath();g.roundRect(s*inset,s*inset,s*(1-2*inset),s*(1-2*inset),s*r);g.fill()}
g.font='600 1000px I';let m=g.measureText('e');
const z=1000*s*h/(m.actualBoundingBoxAscent+m.actualBoundingBoxDescent);
g.font='600 '+z+'px I';m=g.measureText('e');g.fillStyle='#fff';
g.fillText('e',s/2-(m.actualBoundingBoxRight-m.actualBoundingBoxLeft)/2,s/2+(m.actualBoundingBoxAscent-m.actualBoundingBoxDescent)/2);
out.push(c.toDataURL().split(',')[1])}
document.getElementById('o').textContent='['+out.join('|')+']'})()</script>""" % (
    base64.b64encode((APP / "assets/fonts/Inter.ttf").read_bytes()).decode(),
    json.dumps(list(jobs.values())), GREY)

with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as t:
    page = pathlib.Path(t, "icon.html"); page.write_text(html, encoding="utf-8")
    dom = subprocess.run([EDGE, "--headless", "--disable-gpu", f"--user-data-dir={t}\\p",
                          "--virtual-time-budget=10000", "--dump-dom", page.as_uri()],
                         capture_output=True, timeout=90).stdout.decode()
pngs = [base64.b64decode(x) for x in re.search(r'id="o">\[([^\]]+)\]', dom)[1].split("|")]
assert len(pngs) == len(jobs)
ico = []
for name, png in zip(jobs, pngs):
    if isinstance(name, str):
        ico.append(png)
    else:
        name.write_bytes(png)
head, off = struct.pack("<HHH", 0, 1, len(ico)), 6 + 16 * len(ico)
for s, png in zip(ICO, ico):
    head += struct.pack("<BBBBHHII", s % 256, s % 256, 0, 0, 1, 32, len(png), off); off += len(png)
(APP / "windows/runner/resources/app_icon.ico").write_bytes(head + b"".join(ico))
print("wrote", len(jobs), "images")

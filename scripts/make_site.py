#!/usr/bin/env python3
"""Build the over-the-air install page for a signed .ipa.

Usage: make_site.py APP_DIR IPA_PATH ICON_PNG BASE_URL METHOD OUT_DIR

APP_DIR is the built App.app (its Info.plist supplies name, id and version).
BASE_URL is where OUT_DIR will be served, over HTTPS (GitHub Pages).
"""
import datetime
import html
import json
import os
import plistlib
import shutil
import sys
import urllib.parse

NOTES = {
    "development": "This is a Development build. On iOS 16 or later, turn on Developer Mode first: "
                   "Settings → Privacy &amp; Security → Developer Mode, then restart the phone.",
    "ad-hoc": "Ad Hoc build: it installs on the iPhones listed in your provisioning profile.",
    "enterprise": "After installing, trust the developer once: Settings → General → "
                  "VPN &amp; Device Management.",
}


def main():
    if len(sys.argv) != 7:
        sys.exit(__doc__)
    app_dir, ipa, icon, base_url, method, out = sys.argv[1:]
    if not base_url.startswith("https://"):
        sys.exit("BASE_URL must be https:// — iOS only installs over HTTPS.")
    base_url = base_url.rstrip("/") + "/"

    with open(os.path.join(app_dir, "Info.plist"), "rb") as f:
        info = plistlib.load(f)
    bundle_id = info["CFBundleIdentifier"]
    version = info.get("CFBundleShortVersionString", "1.0")
    build = info.get("CFBundleVersion", "1")
    title = info.get("CFBundleDisplayName") or info.get("CFBundleName") or "App"

    os.makedirs(out, exist_ok=True)
    ipa_name = f"app-{build}.ipa"
    shutil.copyfile(ipa, os.path.join(out, ipa_name))
    shutil.copyfile(icon, os.path.join(out, "icon.png"))
    size_mb = os.path.getsize(ipa) / 1_000_000

    manifest = {"items": [{
        "assets": [
            {"kind": "software-package", "url": base_url + ipa_name},
            {"kind": "display-image", "url": base_url + "icon.png"},
            {"kind": "full-size-image", "url": base_url + "icon.png"},
        ],
        "metadata": {
            "bundle-identifier": bundle_id,
            "bundle-version": version,
            "kind": "software",
            "title": title,
        },
    }]}
    with open(os.path.join(out, "manifest.plist"), "wb") as f:
        plistlib.dump(manifest, f)

    install = "itms-services://?action=download-manifest&url=" + urllib.parse.quote(
        base_url + "manifest.plist", safe="")
    built = datetime.datetime.now(datetime.timezone.utc).strftime("%d %b %Y, %H:%M UTC")
    commit = os.environ.get("GITHUB_SHA", "")[:7]
    e = html.escape
    page = TEMPLATE.format(
        title=e(title), version=e(version), build=e(build), bundle=e(bundle_id),
        built=e(built), commit=e(commit or "local"), size=f"{size_mb:.1f} MB",
        install=e(install), note=NOTES.get(method, ""), method=e(method),
        page_url=json.dumps(base_url), ipa=e(ipa_name))
    with open(os.path.join(out, "index.html"), "w", encoding="utf-8") as f:
        f.write(page)
    print(f"Install page for {title} {version} ({build}) written to {out}")


TEMPLATE = """<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Install {title}</title>
<link rel="apple-touch-icon" href="icon.png">
<style>
:root{{color-scheme:light dark;--bg:light-dark(#eef2ff,#0a0d18);--card:light-dark(#fff,#141a2e);
--ink:light-dark(#0b1020,#e8ecff);--mute:light-dark(#4a5578,#9aa6cc);--blue:#1240e0}}
*{{box-sizing:border-box}}
body{{margin:0;min-height:100vh;background:var(--bg);color:var(--ink);
font:16px/1.5 -apple-system,BlinkMacSystemFont,"SF Pro Text",system-ui,sans-serif;
display:grid;place-items:center;padding:24px 16px}}
.card{{width:100%;max-width:420px;background:var(--card);border-radius:28px;padding:32px 24px;
box-shadow:0 20px 60px rgb(18 64 224 / .18);text-align:center}}
.icon{{width:112px;height:112px;border-radius:25px;box-shadow:0 8px 24px rgb(0 0 0 / .2)}}
h1{{font-size:30px;line-height:1.1;margin:18px 0 4px}}
.sub{{color:var(--mute);margin:0 0 24px}}
.btn{{display:block;background:var(--blue);color:#fff;text-decoration:none;font-weight:600;
font-size:18px;padding:16px;border-radius:16px}}
.btn:active{{transform:scale(.98)}}
dl{{display:grid;grid-template-columns:auto 1fr;gap:6px 16px;text-align:left;margin:24px 0 0;font-size:14px}}
dt{{color:var(--mute)}}dd{{margin:0;text-align:right;overflow-wrap:anywhere}}
.note{{font-size:14px;color:var(--mute);margin:20px 0 0;text-align:left}}
#desk{{display:none}}#qr{{display:inline-block;background:#fff;padding:12px;border-radius:12px;margin-top:12px}}
</style></head><body>
<main class="card">
  <img class="icon" src="icon.png" alt="">
  <h1>{title}</h1>
  <p class="sub">Version {version} · build {build}</p>
  <div id="ios"><a class="btn" href="{install}">Install on this iPhone</a>
  <p class="note">Open this page in Safari, tap Install, then press Home to watch the app download. {note}</p></div>
  <div id="desk"><p class="sub">Open this page in Safari on your iPhone to install.</p><div id="qr"></div></div>
  <dl><dt>Bundle ID</dt><dd>{bundle}</dd><dt>Signing</dt><dd>{method}</dd><dt>Size</dt><dd>{size}</dd>
  <dt>Built</dt><dd>{built}</dd><dt>Commit</dt><dd>{commit}</dd>
  <dt>File</dt><dd><a href="{ipa}">{ipa}</a></dd></dl>
</main>
<script src="https://cdnjs.cloudflare.com/ajax/libs/qrcodejs/1.0.0/qrcode.min.js"></script>
<script>{{
  const ios=/iPhone|iPad|iPod/.test(navigator.userAgent)||(navigator.platform==="MacIntel"&&navigator.maxTouchPoints>1);
  if(!ios){{document.getElementById("desk").style.display="block";
    try{{new QRCode(document.getElementById("qr"),{{text:{page_url},width:180,height:180}})}}catch(e){{}}}}
}}</script>
</body></html>
"""

if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Read a decoded provisioning profile (plist) and work out how to sign with it.

Usage: profile_info.py PROFILE.plist DEFAULT_BUNDLE_ID ENTITLEMENTS_OUT.plist

Prints KEY=VALUE lines (for $GITHUB_ENV): TEAM_ID, BUNDLE_ID, EXPORT_METHOD,
PROFILE_NAME, PROFILE_EXPIRES. Writes the entitlements to sign the app with.
Exits non-zero with a readable message when the profile can't be used for
direct install (e.g. an App Store profile).
"""
import fnmatch
import plistlib
import re
import sys


def fail(msg):
    print(f"::error::{msg}", file=sys.stderr)
    sys.exit(1)


def resolve_bundle_id(pattern, default):
    """pattern is the part after 'TEAMID.', e.g. 'com.me.app', 'com.me.*' or '*'."""
    if "*" not in pattern:
        return pattern
    if fnmatch.fnmatchcase(default, pattern):
        return default
    last = re.sub(r"[^A-Za-z0-9-]", "", default.split(".")[-1]) or "app"
    return pattern.replace("*", last)


def main():
    if len(sys.argv) != 4:
        fail(__doc__.strip().splitlines()[2])
    path, default_bundle, ent_out = sys.argv[1:]
    with open(path, "rb") as f:
        p = plistlib.load(f)

    ents = p.get("Entitlements", {})
    teams = p.get("TeamIdentifier") or []
    team = teams[0] if teams else ents.get("com.apple.developer.team-identifier")
    app_id = ents.get("application-identifier", "")
    if not team or not app_id.startswith(team + "."):
        fail("Provisioning profile has no usable team / application identifier.")

    bundle_id = resolve_bundle_id(app_id[len(team) + 1:], default_bundle)
    get_task_allow = bool(ents.get("get-task-allow", False))

    if p.get("ProvisionsAllDevices"):
        method = "enterprise"
    elif p.get("ProvisionedDevices"):
        method = "development" if get_task_allow else "ad-hoc"
    else:
        fail("This is an App Store profile. It can't install directly on a phone. "
             "Make an Ad Hoc (or Development) profile that includes your iPhone's UDID.")

    full_id = f"{team}.{bundle_id}"
    out = {
        "application-identifier": full_id,
        "com.apple.developer.team-identifier": team,
        "get-task-allow": get_task_allow,
        "keychain-access-groups": [full_id],
    }
    with open(ent_out, "wb") as f:
        plistlib.dump(out, f)

    expires = p.get("ExpirationDate")
    print(f"TEAM_ID={team}")
    print(f"BUNDLE_ID={bundle_id}")
    print(f"EXPORT_METHOD={method}")
    print(f"PROFILE_NAME={str(p.get('Name', '')).replace(chr(10), ' ')}")
    print(f"PROFILE_EXPIRES={expires.date().isoformat() if expires else 'unknown'}")
    print(f"DEVICE_COUNT={len(p.get('ProvisionedDevices') or [])}")


if __name__ == "__main__":
    main()

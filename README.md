# Cloud Xcode

Write SwiftUI in the browser, push, and install the signed app on your iPhone. No Mac needed.

Every push to `main` builds the app on a Codemagic Mac, signs it with your certificate and provisioning profile, and publishes an install page on Cloudflare Pages. Open that page in Safari on your iPhone and tap **Install**.

## Edit

- **In a browser:** press `.` on the repo page (or swap `github.com` for `github.dev`) for a VS Code editor. Commit, and the build starts.
- **On iPhone:** open a file on github.com, tap the pencil, edit, commit.
- Code lives in `App/`. Any new `.swift` file there is included automatically. Name, version and settings are in `project.yml`.

## One-time setup

### 1. Apple signing files
- Paid Apple Developer account. Register your iPhone's UDID, then create an **Ad Hoc** (or Development) provisioning profile that includes it. A wildcard App ID (`*`) is easiest.
- Export your Apple Distribution (Ad Hoc) or Apple Development certificate **with its private key** as a `.p12` with a password.

### 2. Cloudflare (hosts the install page, free)
- Sign up at dash.cloudflare.com.
- **Account ID:** shown on the Workers & Pages overview page.
- **API token:** My Profile → API Tokens → Create Token → Custom token, permission **Account · Cloudflare Pages · Edit**.

### 3. Codemagic (the Mac that builds, 500 free minutes a month)
- Sign up at codemagic.io with GitHub, **Add application**, pick this repo, and choose **codemagic.yaml**.
- App settings → **Environment variables**. Add each one as **Secure**, in these groups:

  | Group | Variable | Value |
  |---|---|---|
  | `signing` | `CERTIFICATE_P12_BASE64` | your .p12, base64-encoded |
  | `signing` | `P12_PASSWORD` | the .p12 password |
  | `signing` | `PROVISIONING_PROFILE_BASE64` | your .mobileprovision, base64-encoded |
  | `cloudflare` | `CLOUDFLARE_API_TOKEN` | the token from step 2 |
  | `cloudflare` | `CLOUDFLARE_ACCOUNT_ID` | the account ID from step 2 |

  For base64 text, use the Cloud Xcode kit page, which encodes a file on your phone without uploading it. On a Mac, run `base64 -i file.p12 | pbcopy`.
- Tap **Start new build**, or push a change.

The build log ends with your install link, usually `https://cloud-xcode.pages.dev/`.

## Notes

- Without the signing variables, builds still run and tell you whether the code compiles.
- **Development** profiles: on iOS 16+, turn on Settings → Privacy & Security → Developer Mode.
- The app installs only on devices in the profile. To add a phone, register its UDID, regenerate the profile, and update the variable.
- If the .p12 won't import, re-export it with `openssl pkcs12 -export -legacy ...`.
- Each build's `App.ipa` is also downloadable from the Codemagic build page.
- `.github/workflows/build.yml` does the same job on GitHub Actions, for accounts where Actions is available.

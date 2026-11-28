# Cloud Xcode

Write SwiftUI in the browser, push, and install the signed app on your iPhone. No Mac needed.

Every push to `main` builds the app on a GitHub-hosted Mac, signs it with your certificate and provisioning profile, and publishes an install page on GitHub Pages. Open that page in Safari on your iPhone and tap **Install**.

## Edit

- **In a browser:** open the repo and press `.` (or change `github.com` to `github.dev` in the URL) for a VS Code editor. Commit, and the build starts.
- **On iPhone:** open a file on github.com, tap the pencil, edit, commit.
- Code lives in `App/`. Any new `.swift` file there is included automatically. Name, version and settings are in `project.yml`.

## One-time setup

1. **Apple Developer account (paid).** In the developer portal, register your iPhone's UDID. Then create an **Ad Hoc** (or Development) provisioning profile that includes that device. A wildcard App ID (`*`) is the easiest choice.
2. **Certificate as .p12.** Export your Apple Distribution certificate (for Ad Hoc) or Apple Development certificate, *with its private key*, as a `.p12` with a password.
3. **Repo secrets** (Settings → Secrets and variables → Actions → New repository secret):

   | Secret | Value |
   |---|---|
   | `CERTIFICATE_P12_BASE64` | your .p12, base64-encoded |
   | `P12_PASSWORD` | the .p12 password |
   | `PROVISIONING_PROFILE_BASE64` | your .mobileprovision, base64-encoded |

   To get base64 text: on a Mac, run `base64 -i file.p12 | pbcopy`. On any device, use the signing-kit page, which encodes the file without uploading it.
4. **Pages:** Settings → Pages → Source: **GitHub Actions**. (Pages on a private repo needs a paid GitHub plan.)
5. Optional: add a repository **variable** `BUNDLE_ID` (e.g. `com.yourname.myapp`) if your profile is a wildcard.

Then push any change, or run the workflow from the Actions tab. The run summary shows your install link: `https://<you>.github.io/<repo>/`.

## Notes

- Without the secrets, builds still run and tell you whether the code compiles.
- **Development** profiles: on iOS 16+, turn on Settings → Privacy & Security → Developer Mode.
- The app only installs on devices listed in the profile. To add a phone, add its UDID, regenerate the profile and update the secret.
- If the .p12 won't import, re-export it with `openssl pkcs12 -export -legacy ...`.
- Capabilities such as push notifications or App Groups need extra entitlements; see `scripts/profile_info.py`.
- Each build's `.ipa` is also kept for 14 days as a downloadable artifact on its Actions run.

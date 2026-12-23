# Making a release

A release is a tag. Pushing `v1.2.3` starts a GitHub workflow that tests, builds and packs that version and puts it into a **draft** release. Nobody sees the draft until you publish it.

## Every time

1. Write the new version into `app/Resources/VERSION`, for example `1.2.3`.
2. Add a section `## 1.2.3` to `CHANGELOG.md`. It becomes the release notes.
3. Commit, merge to `main` and wait for CI.
4. Tag that commit and push the tag:

   ```bash
   git tag v1.2.3
   git push origin v1.2.3
   ```

5. Wait for the Release workflow. With signing, most of the time goes into waiting for Apple.
6. Open the draft on the Releases page, download the DMG, install it and try it with the mic.
7. Press Publish release.

If the draft is no good, delete the draft and the tag first. Then fix, commit and tag again. The workflow never replaces a release that exists.

The draft holds three files:

| File | For whom |
| --- | --- |
| `QuadCast-Light-1.2.3.dmg` | Everybody |
| `QuadCast-Light-1.2.3.zip` | The same app without the disk image |
| `QuadCast-Light-1.2.3-sha256.txt` | Checksums |

If a name ends in `-unsigned`, the signing secrets were missing or incomplete. The app inside works, but macOS warns about it and people have to allow it in System Settings. The release notes then explain how. After each update of an unsigned build macOS also asks for the microphone again.

## Once: let GitHub sign the app

This needs a paid Apple Developer account. Without it, skip this part and releases stay unsigned.

You will make a certificate and a key, and save them as five secrets.

### 1. The certificate

1. Open Xcode, Settings, Accounts. Choose your team and click Manage Certificates.
2. Click the plus and choose Developer ID Application. Only the account holder can do this.
3. Open Keychain Access and find "Developer ID Application: your name" under My Certificates.
4. Right-click it, choose Export, format .p12, and set a strong password.

### 2. The notarisation key

1. Open [App Store Connect](https://appstoreconnect.apple.com/access/integrations/api), Users and Access, Integrations, App Store Connect API, Team Keys.
2. Create a key with the Developer role.
3. Download the `.p8` file. Apple lets you do this once.
4. Note the Key ID next to the key and the Issuer ID above the list.

### 3. The secrets

In the repository on GitHub open Settings, Environments and create an environment called `release`. Under Deployment branches and tags choose Selected branches and tags and add the tag rule `v*`. Now only the release workflow of a version tag can read the secrets. You can also add yourself as a required reviewer, then every release waits for your click.

Add these environment secrets:

| Secret | What to put in |
| --- | --- |
| `DEVELOPER_ID_P12_BASE64` | Output of `base64 -i certificate.p12` |
| `DEVELOPER_ID_P12_PASSWORD` | The password from the export |
| `NOTARY_KEY_P8_BASE64` | Output of `base64 -i AuthKey_XXXXXXXXXX.p8` |
| `NOTARY_KEY_ID` | The Key ID |
| `NOTARY_ISSUER_ID` | The Issuer ID |

`base64 -i certificate.p12 | pbcopy` puts the text straight into the clipboard. Delete the `.p12` and `.p8` files afterwards or move them to a password manager. Never commit them.

All five have to be there. The workflow keeps them in a temporary keychain and deletes it when the build ends, also when it fails.

## Releasing from your own Mac

Useful when GitHub is down or you do not want to store the certificate there.

Save the notarisation key in your login keychain, once:

```bash
xcrun notarytool store-credentials quadcastlight \
  --key AuthKey_XXXXXXXXXX.p8 --key-id XXXXXXXXXX --issuer xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
```

Then tag the commit, do not push the tag yet, and run:

```bash
cd app
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=quadcastlight scripts/release.sh
```

`security find-identity -v -p codesigning` lists the exact name of the certificate.

The script refuses to start with uncommitted changes or without the tag. It runs the tests, builds, signs, notarises and checks the result the way Gatekeeper does. It publishes nothing. At the end it prints the two commands that push the tag and make the draft. Run them right after each other: the pushed tag also starts the workflow, which leaves an existing release alone. Its last job turns red then, that is expected.

## The scripts

| Script in `app/scripts` | What it does |
| --- | --- |
| `build-app.sh` | Builds and signs `QuadCast Light.app` for Apple silicon and Intel |
| `check-app.sh` | Starts a copy in demo mode from another folder and checks that it stays up |
| `make-dmg.sh` | Packs the DMG, the ZIP and the checksums |
| `notarise.sh` | Sends an app or a DMG to Apple and attaches the answer |
| `package.sh` | All of the above in the right order. The workflows call this one |
| `release-notes.sh` | Prints one version from the changelog |
| `release.sh` | The release from your own Mac |
| `make-icon.swift` | Draws the app icon. Run it only when the icon changes |

Without any settings they make an unsigned build, for example to try the disk image:

```bash
cd app
scripts/package.sh
open dist/QuadCast-Light-*.dmg
```

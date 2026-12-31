# Building Murmur

```bash
./build.sh            # builds build/Murmur.app
./build.sh --install  # also copies it to /Applications, quitting a running copy first
swift test            # speech tests use the `say` command and need the voices Samantha, Anna and Thomas
```

Needs Xcode 27 and an Apple Development certificate in the keychain. The certificate keeps macOS permissions valid across rebuilds. If you have several, set `MURMUR_SIGN_IDENTITY` to the one to use.

Two tests send made-up keys to api.anthropic.com and api.openai.com to check that a rejected key falls back.

After changing the cleanup prompt, check with the real model that misheard words are repaired. This needs an Anthropic API key in `MURMUR_TEST_KEY` for Haiku, an OpenAI key in `MURMUR_TEST_OPENAI_KEY` for GPT Luna, or both. Models without a key are skipped:

```bash
swift test --filter MishearingTests
```

## Release

```bash
./release.sh          # builds, notarizes and staples build/Murmur.zip
```

Raise `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist` first.

It needs this setup once per Mac:

1. Join the [Apple Developer Program](https://developer.apple.com/programs/).
2. In Xcode > Settings > Accounts, select your team, click **Manage Certificates…**, then **+** and **Developer ID Application**. Only the account holder can do this. Back up the certificate with its private key.
3. Create an app-specific password at [account.apple.com](https://account.apple.com), under Sign-In and Security.
4. Run this and enter your Apple Account, that password and your team ID when asked. They're saved in the keychain, not in this project.

   ```bash
   xcrun notarytool store-credentials murmur-notary
   ```

The first Developer ID build has a different signature from the development builds, so macOS asks for Murmur's permissions again.

## Install command

The released app is signed with a development certificate and isn't notarized by Apple. `install.sh` works around that by downloading outside the browser, and only installs an app signed by the author.

## Prices

The list prices used for cost estimates are in `Sources/MurmurCore/Usage.swift`. Update them there if they change.

## Logo

The app icon is `Resources/AppIcon.icon`, which opens in Icon Composer. The same shape is drawn in code for the menu bar, panel and pill: see `Mark` in `Sources/Murmur/Brand.swift`.

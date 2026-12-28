# Building Murmur

```bash
./build.sh            # builds build/Murmur.app
./build.sh --install  # also copies it to /Applications, quitting a running copy first
swift test            # speech tests use the `say` command and need the voices Samantha, Anna and Thomas
```

Needs macOS 27, Xcode 27 and an Apple Development certificate in the keychain. The certificate keeps macOS permissions valid across rebuilds. If you have several, set `MURMUR_SIGN_IDENTITY` to the one to use.

One test sends a made-up key to api.anthropic.com to check that a rejected key falls back to the raw transcript.

## Install command

The released app is signed with a development certificate and isn't notarized by Apple. `install.sh` works around that by downloading outside the browser, and only installs an app signed by the author.

## Prices

The list prices used for cost estimates are in `Sources/MurmurCore/Usage.swift`. Update them there if they change.

## Logo

The app icon is `Resources/AppIcon.icon`, which opens in Icon Composer. The same shape is drawn in code for the menu bar, panel and pill: see `Mark` in `Sources/Murmur/Brand.swift`.

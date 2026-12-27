# Murmur

A personal macOS menu bar dictation app. Hold Right Option, speak, release: the text is pasted into the app you're in.

- English and German, transcribed on the Mac with Apple's Speech framework
- Optional cleanup by Claude Haiku 5.5: filler words, punctuation, spoken self-corrections
- If Claude can't be reached for any reason, the raw transcript is pasted instead

## Build

```bash
./build.sh            # builds build/Murmur.app
./build.sh --install  # also copies it to /Applications, quitting a running copy first
swift test            # speech tests use the `say` command and need the voices Samantha and Anna
```

Requires macOS 27, Xcode 27 and an Apple Development certificate in the keychain. The certificate keeps macOS permissions valid across rebuilds. If you have several, set `MURMUR_SIGN_IDENTITY` to the one to use.

One test sends a made-up key to api.anthropic.com to check that a rejected key falls back to the raw transcript.

## Set up

1. Open Murmur from /Applications. A microphone icon appears in the menu bar.
2. Allow the two permissions it asks for, under System Settings > Privacy & Security:
   - **Microphone**, to hear you
   - **Accessibility**, to notice Right Option in other apps and to paste into them
3. For polishing, create an API key at [platform.claude.com/keys/api-keys](https://platform.claude.com/keys/api-keys), scoped to one workspace. Then choose **Set API Key…** in Murmur's menu. API use is billed to your Claude Console account.

The first time you use a language, macOS may need to download its speech model. The menu shows when that's happening.

## Use

| | |
|---|---|
| Dictate | Hold Right Option, speak, release |
| Cancel | Press any other key while holding |
| Change language, turn polish on or off | Menu bar icon |
| Get the last text again | **Copy Last Dictation** |

The icon is a microphone when idle, a red microphone while recording, and three dots while working. If something went wrong, the menu says what.

Holds shorter than 0.3 seconds are ignored, and a recording stops by itself after 10 minutes. The text goes to the app that was in front when you started. If that app has closed, the text stays on the clipboard.

If another dictation app also uses Right Option, quit it or change its hotkey.

## Privacy

- Audio never leaves the Mac. With polish on, the transcript is sent to Anthropic's API; with polish off, nothing is sent.
- Audio and transcripts are kept in memory only, never written to disk or logged.
- The API key is stored in the login keychain.

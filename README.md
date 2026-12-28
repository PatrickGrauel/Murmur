# Murmur

A macOS menu bar dictation app. Hold fn, speak, release: the text is pasted into the app you're in.

- Transcribed on the Mac with Apple's Speech framework, in up to five languages of your choice
- Optional cleanup by Claude Haiku 5.5 or Sonnet 5.6: filler words, punctuation, spoken self-corrections
- A writing style for each kind of app, and shortcuts that rewrite selected text
- Screen capture: copy the text in any part of the screen, or a picture of it
- Word counts, token use and cost, with an optional monthly spending cap
- If Claude can't be reached for any reason, the raw transcript is pasted instead

## Install

Needs a Mac with Apple silicon and macOS 27. Paste this into Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/PatrickGrauel/Murmur/main/install.sh | bash
```

Then follow [Set up](#set-up). Run the same command again to update.

The app is signed with a development certificate and isn't notarized by Apple. The command works around that by downloading outside the browser. If you download the zip from the Releases page in a browser instead, macOS will block it until you allow it under System Settings > Privacy & Security.

## Build it yourself

```bash
./build.sh            # builds build/Murmur.app
./build.sh --install  # also copies it to /Applications, quitting a running copy first
swift test            # speech tests use the `say` command and need the voices Samantha, Anna and Thomas
```

Needs macOS 27, Xcode 27 and an Apple Development certificate in the keychain. The certificate keeps macOS permissions valid across rebuilds. If you have several, set `MURMUR_SIGN_IDENTITY` to the one to use.

One test sends a made-up key to api.anthropic.com to check that a rejected key falls back to the raw transcript.

## Set up

1. Open Murmur from /Applications. Its M-shaped icon appears in the menu bar, and the panel opens if a permission is missing.
2. Allow the two permissions it asks for, under System Settings > Privacy & Security:
   - **Microphone**, to hear you
   - **Accessibility**, to notice fn and the capture shortcuts in other apps and to paste into them
3. In System Settings > Keyboard, set **Press 🌐 key to** to **Do Nothing**. Otherwise fn also does what's chosen there, such as opening the emoji picker.
4. For polishing, create an API key at [platform.claude.com/keys/api-keys](https://platform.claude.com/keys/api-keys), scoped to one workspace. Then click the menu bar icon and choose **Add Key…**. API use is billed to your Claude Console account.

The first time you use a language, macOS may need to download its speech model. The panel shows when that's happening.

## Use

| | |
|---|---|
| Dictate | Hold fn, speak, release |
| Dictate hands-free | Tap fn twice, speak, press fn again |
| Cancel | Press any other key while holding, or Escape when hands-free |
| Rewrite selected text | Option+1 Polish, Option+2 Prompt Engineer, Option+3 Grammar Ninja |
| Copy text from the screen | Left Cmd+D, then drag over an area |
| Copy a picture of the screen | Left Cmd+S, then drag over an area |
| See what Claude changed last | Option+O |
| Change language or model, turn polish on or off | Menu bar icon |
| Add languages and dictionary words, set styles, edit transforms, see usage, change the theme | Menu bar icon, then the matching row or **+** |
| Get the last text again | Menu bar icon, then **Copy** under Last dictation |

While you speak, a pill at the bottom of the screen moves with your voice and shows the language it's listening for. It sways while the text is being prepared, then settles into the Murmur logo when the text is in. If something went wrong, the pill says what.

If Claude can't be used because of your account or key (no credit, a spend limit, an invalid or expired key), the panel also shows what to do, until Claude works again or you change the key.

**Theme** under Settings changes the panel, the settings window and the recording pill: light, black, glass, or auto to follow your Mac.

To hide the pill, turn off **Show recording pill** under Settings. The menu bar icon still shows when you're recording, and problems still appear in the pill.

The menu bar icon is an M when idle, a gold wave that follows your voice while recording, and a row of dots while working.

A single tap shorter than 0.3 seconds is ignored, and a recording stops by itself after 10 minutes. The text goes to the app that was in front when you started. If that app has closed, the text stays on the clipboard.

If another dictation app uses fn or the same Option shortcuts, quit it or change its hotkeys.

### Styles

Murmur picks a style by the app in front: personal messages, work messages, email or everything else. For websites it reads the browser window's title. You can assign more apps to a group. Styles are part of polishing, so they need it turned on.

### Dictionary

For names and words that come out wrong. Each has its correct spelling and, optionally, what it's often heard as. Those mishearings are replaced on the Mac every time, even without Claude. Claude also gets the list with each dictation, so it can fix ones you didn't list where the sentence makes the word clear.

Murmur also suggests words. If you fix a name by typing within a minute of dictating it, a question appears at the bottom of the screen: **Add** or **No**. Nothing is saved without your answer, and an unanswered question waits in the menu bar panel. A word added this way is a hint for Claude, not a fixed replacement. This works in apps that let other apps read their text fields; in others nothing happens. Turn it off with **Suggest words I correct** on the Dictionary page.

### Transforms

While transforms are on, Option+O and the Option+digit keys in use don't type their usual characters. On a German keyboard, Option+2 is “. Change or remove a shortcut by clicking its transform. "Apply after every dictation" runs one transform in place of polishing and styles.

### Screen capture

After pressing the shortcut, drag over an area, or press Space to pick a whole window. Escape cancels. The result replaces what's on the clipboard; if no text is found, the clipboard stays as it was.

The first capture asks for the **Screen Recording** permission, under System Settings > Privacy & Security. macOS may want to reopen Murmur afterwards.

The left Cmd key matters: Murmur keeps left Cmd+D and left Cmd+S from other apps, so **use the right Cmd key to save** with Cmd+S. To change a shortcut, click it under Settings and press the new keys. The left and right modifier keys count as different there too. The button next to it turns the shortcut off.

### Usage and cost

Costs are calculated from the tokens Claude reports and the list prices in `Sources/MurmurCore/Usage.swift`; update them there if prices change. The spending cap is per calendar month and checked before each request, so the request that crosses it still completes. After that, dictations are pasted unpolished.

## Logo

The app icon is `Resources/AppIcon.icon`, which opens in Icon Composer. The same shape is drawn in code for the menu bar, panel and pill: see `Mark` in `Sources/Murmur/Brand.swift`.

## Privacy

- Audio never leaves the Mac. Transcripts go to Anthropic's API only if polish or "Apply after every dictation" is on, and selected text only when you use a transform. Your dictionary goes along with each transcript.
- Screen captures are read on the Mac and never sent. macOS hands each one over as a temporary file, which Murmur deletes right after reading it.
- Audio, transcripts and changes are kept in memory only, never written to disk or logged. Usage is saved as daily counts without any text.
- If **Suggest words I correct** is on, Murmur reads the text field you dictated into for up to a minute after pasting. The text is compared on the Mac, kept in memory only and never sent. Password fields are skipped.
- Browser window titles are used on the Mac to pick a style and aren't stored or sent.
- The API key is stored in the login keychain.

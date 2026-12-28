# Murmur guide

Everything Murmur does, in detail. New here? Start with the [README](../README.md).

## All shortcuts and actions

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

## Setup

The first launch opens a setup window: microphone, Accessibility, the fn key, your language, a test dictation, and an optional API key. Only the two permissions are required. If you close it early, it opens again the next time Murmur starts, and the menu bar panel has a **Continue…** button. To go through it again later, use **Open Setup…** under Settings.

## Styles

Murmur picks a style by the app in front: personal messages, work messages, email or everything else. For websites it reads the browser window's title. You can assign more apps to a group. Styles are part of polishing, so they need it turned on.

## Dictionary

For names and words that come out wrong. Each has its correct spelling and, optionally, what it's often heard as. Those mishearings are replaced on the Mac every time, even without Claude. Claude also gets the list with each dictation, so it can fix ones you didn't list where the sentence makes the word clear.

Murmur also suggests words. If you fix a name by typing within a minute of dictating it, a question appears at the bottom of the screen: **Add** or **No**. Nothing is saved without your answer, and an unanswered question waits in the menu bar panel. A word added this way is a hint for Claude, not a fixed replacement. This works in apps that let other apps read their text fields; in others nothing happens. Turn it off with **Suggest words I correct** on the Dictionary page.

## Transforms

While transforms are on, Option+O and the Option+digit keys in use don't type their usual characters. On a German keyboard, Option+2 is “. Change or remove a shortcut by clicking its transform. "Apply after every dictation" runs one transform in place of polishing and styles.

## Screen capture

After pressing the shortcut, drag over an area, or press Space to pick a whole window. Escape cancels. The result replaces what's on the clipboard; if no text is found, the clipboard stays as it was.

The first capture asks for the **Screen Recording** permission, under System Settings > Privacy & Security. macOS may want to reopen Murmur afterwards.

The left Cmd key matters: Murmur keeps left Cmd+D and left Cmd+S from other apps, so **use the right Cmd key to save** with Cmd+S. To change a shortcut, click it under Settings and press the new keys. The left and right modifier keys count as different there too. The button next to it turns the shortcut off.

## Usage and cost

Costs are calculated from the tokens Claude reports and Anthropic's list prices. The spending cap is per calendar month and checked before each request, so the request that crosses it still completes. After that, dictations are pasted unpolished.

## Privacy

- Audio never leaves the Mac. Transcripts go to Anthropic's API only if polish or "Apply after every dictation" is on, and selected text only when you use a transform. Your dictionary goes along with each transcript.
- Screen captures are read on the Mac and never sent. macOS hands each one over as a temporary file, which Murmur deletes right after reading it.
- Audio, transcripts and changes are kept in memory only, never written to disk or logged. Usage is saved as daily counts without any text.
- If **Suggest words I correct** is on, Murmur reads the text field you dictated into for up to a minute after pasting. The text is compared on the Mac, kept in memory only and never sent. Password fields are skipped.
- Browser window titles are used on the Mac to pick a style and aren't stored or sent.
- The API key is stored in the login keychain.

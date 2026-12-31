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
| See what the AI changed last | Option+O |
| Change language or model, turn polish on or off | Menu bar icon |
| Add languages and dictionary words, set styles, edit transforms, see usage, change the theme | Menu bar icon, then the matching row or **+** |
| Add, replace or remove API keys | Menu bar icon, then any row, then **API Keys** |
| Get the last text again | Menu bar icon, then **Copy** under Last dictation |

While you speak, a pill at the bottom of the screen moves with your voice and shows the language it's listening for. It sways while the text is being prepared, then settles into the Murmur logo when the text is in. If something went wrong, the pill says what.

If Claude or OpenAI can't be used because of your account or key (no credit, a spend limit, an invalid or expired key), the panel also shows what to do, until it works again or you change the key.

Without a key for the chosen model, your words are pasted without cleanup. The pill mentions it once, and **Add Key…** in the panel turns coral.

**Theme** under Settings changes the panel, the settings window and the recording pill: light, black, glass, or auto to follow your Mac.

To hide the pill, turn off **Show recording pill** under Settings. The menu bar icon still shows when you're recording, and problems still appear in the pill.

The menu bar icon is an M when idle, a gold wave that follows your voice while recording, and a row of dots while working.

A single tap shorter than 0.3 seconds is ignored, and a recording stops by itself after 10 minutes. The text goes to the app that was in front when you started. If that app has closed, the text stays on the clipboard.

If another dictation app uses fn or the same Option shortcuts, quit it or change its hotkeys.

## Setup

The first launch opens a setup window: microphone, Accessibility, the fn key, your language, a test dictation, an optional API key, and a few things to try. To see those again, click **Show…** next to **Things to try** under Settings. Only the two permissions are required. If you close it early, it opens again the next time Murmur starts, and the menu bar panel has a **Continue…** button. To go through it again later, use **Open Setup…** under Settings.

## Speech recognition

Apple's speech recognition is the default. It's free, works offline, runs on the Mac and is perfectly fine for everyday language.

OpenAI's is highly recommended for anything more complex, especially jargon, technical terms or several languages in one dictation. In our test with aviation terms in mixed German and English, it clearly outperformed Apple's.

Under Settings you can switch to OpenAI's `gpt-transcribe` with your own OpenAI key. It costs $0.0045 per minute of speech, about $0.27 per hour. It gets your languages and up to 100 dictionary words as hints. The recording is sent when you stop speaking. If OpenAI can't be used, or the spending cap is reached, Apple's recognition takes over. Silent recordings aren't sent.

## Styles

Murmur picks a style by the app in front: personal messages, work messages, email or everything else. For websites it reads the browser window's title. You can assign more apps to a group. Styles are part of polishing, so they need it turned on.

Dictations stay in the language you speak. To get a translation, ask for it and say the text in the same dictation: "Translate the following sentence into Spanish: I would like to buy a cake today." Only the Spanish sentence is pasted.

To change what the AI does with your dictations, click **Edit Prompt…** at the bottom of the Style page. The same prompt is used for Claude and GPT Luna, and the style, your dictionary and the context are added to it. **Reset to Default**, then **Save**, brings the original back. Until you change the prompt, updates to Murmur also update it; your own version stays as it is. Transforms have their own prompts.

## Dictionary

For names and words that come out wrong. Each has its correct spelling and, optionally, what it's often heard as. Those mishearings are replaced on the Mac every time, even without AI. The cleanup AI also gets the list with each dictation, so it can fix ones you didn't list where the sentence makes the word clear.

Murmur also suggests words. If you fix a name by typing within a minute of dictating it, a question appears at the bottom of the screen: **Add** or **No**. Nothing is saved without your answer, and an unanswered question waits in the menu bar panel. A word added this way is a hint for the AI, not a fixed replacement. This works in apps that let other apps read their text fields; in others nothing happens. Turn it off with **Suggest words I correct** on the Dictionary page.

## Transforms

While transforms are on, Option+O and the Option+digit keys in use don't type their usual characters. On a German keyboard, Option+2 is “. Change or remove a shortcut by clicking its transform. "Apply after every dictation" runs one transform in place of polishing and styles.

## Screen capture

After pressing the shortcut, drag over an area, or press Space to pick a whole window. Escape cancels. The result replaces what's on the clipboard; if no text is found, the clipboard stays as it was.

The first capture asks for the **Screen Recording** permission, under System Settings > Privacy & Security. macOS may want to reopen Murmur afterwards.

The left Cmd key matters: Murmur keeps left Cmd+D and left Cmd+S from other apps, so **use the right Cmd key to save** with Cmd+S. To change a shortcut, click it under Settings and press the new keys. The left and right modifier keys count as different there too. The button next to it turns the shortcut off.

## Usage and cost

The Usage page keeps two jobs apart. **Speech to text** turns your voice into words: Apple's is free, and `gpt-transcribe` is billed by the length of your recordings, counted in seconds. **Cleanup and rewriting** improves the text afterwards and is billed by tokens. The table shows both for today, this week, this month or in total.

The chart shows the cost as bars, with a color for each model (left axis), and the words you dictated as a line (right axis). Costs from before Murmur tracked models still count towards the spending cap, but aren't in the table.

**Reset…** sets all statistics back to zero. The spending cap uses the same counts, so it starts from zero too.

Costs are calculated from list prices, using the tokens Anthropic and OpenAI report and the length of recordings sent to OpenAI. The spending cap is per calendar month and checked before each request, so the request that crosses it still completes. After that, Apple recognizes your speech and dictations are pasted unpolished.

## Privacy

- Audio leaves the Mac only if you switch speech recognition to OpenAI. Then each recording goes to OpenAI's API, with your languages and dictionary words.
- Transcripts go to Anthropic's API, or OpenAI's if you chose GPT Luna, only if polish or "Apply after every dictation" is on, and selected text only when you use a transform. Your dictionary goes along with each transcript.
- So the AI can tell which words were misheard, the name of the app you're typing in and your last dictations there also go along: at most three from the past ten minutes, shortened to their last 300 characters. Only dictations the same provider already cleaned up are used. A browser counts as one app, whatever the website.
- Screen captures are read on the Mac and never sent. macOS hands each one over as a temporary file, which Murmur deletes right after reading it.
- Audio, transcripts and changes are kept in memory only, never written to disk or logged. Usage is saved as daily counts without any text.
- If **Suggest words I correct** is on, Murmur reads the text field you dictated into for up to a minute after pasting. The text is compared on the Mac, kept in memory only and never sent. Password fields are skipped.
- Browser window titles are used on the Mac to pick a style and aren't stored or sent.
- GPT Luna is asked not to store its responses. Each provider's own data policy applies to what it receives.
- The API keys are stored in the login keychain. Add, replace or remove them under **API Keys**. While you enter a key, the eye button shows or hides it. A saved key is never shown again.

![Murmur: talk instead of typing. You say a rambling sentence with ums and a correction, and Murmur writes a clean one.](docs/banner.png)

**Murmur turns your voice into text in any Mac app.** Hold the **fn** key, say what you want to write, and let go. The text appears where your cursor is: in an email, a chat, a document or a search box.

It's free and lives quietly in your menu bar.

[Install](#install) · [How to use it](#how-to-use-it) · [Privacy](#your-privacy) · [Questions](#questions)

## What it does for you

- 🎙️ **Write by talking.** It works in the apps you already use, in up to five languages of your choice.
- ✨ **Say it messily, get it clean.** With the optional AI cleanup, the ums disappear, the punctuation is right, and "Thursday, no wait, Friday" becomes "Friday".
- 🌍 **Translate as you speak.** With AI cleanup on, say "Translate into Spanish: I'd like to buy a cake today" and Murmur types "Me gustaría comprar un pastel hoy."
- 💬 **Sound right everywhere.** Relaxed in messages, polished in email. You choose the style for each kind of app.
- 🪄 **Improve what's already written.** Select some text and press a shortcut to make it clearer or fix the grammar.
- 📷 **Copy text you can't select.** Drag over a video, a scan or an error message, and its text is ready to paste.
- 📖 **Get names right.** Teach Murmur the names and words it should know.

## Install

You need a Mac with Apple silicon (M1 or later) and **macOS 26.1** or later.

1. Open **Terminal**: press ⌘ Space, type "Terminal" and press Return.
2. Paste this line and press Return:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/PatrickGrauel/Murmur/main/install.sh | bash
   ```

3. Murmur opens and walks you through the setup: allowing the **Microphone**, to hear you, and **Accessibility**, to type into your apps, freeing the fn key, choosing your language, a first dictation to try it out, and a few examples of what else it can do.

After that, Murmur is the M-shaped icon in your menu bar. Click into any text field, hold **fn** and say something.

To update later, run the same line again.

### Optional: turn on AI cleanup

Dictation works without this, and you can skip it during setup. Cleanup and rewriting use AI, Claude by Anthropic unless you choose otherwise, and need your own key:

1. Create a key at [platform.claude.com](https://platform.claude.com/keys/api-keys).
2. Click Murmur's menu bar icon, choose **Add Key…** and paste it on the **API Keys** page. You can replace or remove it there too.

Anthropic bills you for what you use. From experience, cleanup with the standard model costs half a cent to 3 cents a day. Even 100 dictations, which is a lot for one day, cost only 2 to 3 cents. Murmur shows what you've spent, and you can set a monthly limit.

If you'd rather use OpenAI, choose **GPT Luna** as the model and add a key from [platform.openai.com](https://platform.openai.com/api-keys) on the same page. With the same key, you can also switch **Speech recognition** to OpenAI under Settings. That costs about $0.27 per hour of speech, usually far more than the cleanup, and sends your recordings to OpenAI. Apple's is perfectly fine for everyday language. For anything more complex, especially jargon, technical terms or mixed languages, OpenAI's is highly recommended: it clearly outperformed Apple's in our test.

## How to use it

| To do this | Press |
|---|---|
| **Dictate** | Hold **fn**, speak, let go |
| **Dictate hands-free** | Tap **fn** twice, speak, press **fn** again |
| **Improve selected text** | **⌥ 1** clearer, **⌥ 2** turn into an AI prompt, **⌥ 3** fix grammar |
| **Copy text from the screen** | Left **⌘ D**, then drag over it |
| **Copy a picture of the screen** | Left **⌘ S**, then drag over it |

> [!TIP]
> Murmur uses only the **left** ⌘ key for D and S. To save a file, use the **right** ⌘ key with S, or choose another shortcut in Murmur's settings.

The first screen capture asks for one more permission, **Screen Recording**.

The [guide](docs/GUIDE.md) covers everything else, including styles, your dictionary and your own shortcuts.

## Your privacy

- **Your voice stays on your Mac, unless you choose otherwise.** Speech is turned into text on the Mac itself. Only if you switch speech recognition to OpenAI are recordings sent there, with your languages and dictionary words.
- **Text is sent only for AI features.** With cleanup, or a rewrite applied to every dictation, the text and your dictionary go to Anthropic, or to OpenAI if you chose its model. So the AI knows what you're talking about, the name of the app you're typing in and up to three recent dictations there go along. With both off, the text stays on your Mac. Text you select is sent only when you press a rewrite shortcut.
- **Screen captures are never sent anywhere.**
- **What you say isn't saved.** Murmur keeps your settings, your dictionary and daily counts, such as the number of words.

[All the details](docs/GUIDE.md#privacy)

## Questions

**Does it cost anything?**
Murmur is free. Only the optional AI features cost money, and you pay Anthropic or OpenAI for them directly.

**Does it work offline?**
Dictation does, with Apple's speech recognition, once macOS has downloaded the speech model for your language. AI cleanup needs the internet. Without it, your words are still typed, just not cleaned up.

**Why do I have to use Terminal?**
Murmur isn't registered with Apple's notarization service, so macOS blocks it when it's downloaded in a browser. The install command avoids that and checks that the app really comes from the author. You can [read the script](install.sh) first.

**Nothing happens when I hold fn.**
Click the menu bar icon: it shows if a permission is missing or macOS is using the fn key itself. You can also go through the setup again: click **Settings** there, then **Open Setup…**. Quit other dictation apps that use fn.

**Is there a version for iPhone, Windows or Intel Macs?**
No, only for Macs with Apple silicon.

Found a problem or have an idea? [Open an issue](https://github.com/PatrickGrauel/Murmur/issues).

---

For developers: [how to build Murmur](docs/BUILDING.md).

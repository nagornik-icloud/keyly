# Keyly

**One keystroke and your typos are fixed, your speech is typed, and your text is rewritten the way you asked. Typed a word in the wrong keyboard layout? That's fixed too. In any Mac app.**

**You pick the hotkey: a ⌘ or ⌥ combo, or a single key on its own — even one macOS won't let you remap, like the dictation key.**

Keyly lives in your Mac's menu bar and does what you ask with your text — in one keystroke. Free · open source · Apple Silicon Mac, macOS 15+. Product page with a live demo: **[nagornik.ru/en/p/keyly](https://nagornik.ru/en/p/keyly)** · [Русская версия](README.ru.md)

<p align="center">
  <img src="docs/screenshots/hero.gif" width="760" alt="Keyly in TextEdit: a phrase typed with the wrong keyboard layout turns into English in one keystroke; the microphone key types what was said into the field">
</p>
<p align="center"><sub>In TextEdit: “Руддщб рщц фку нщг?” → one keystroke → “Hello, how are you?” · the microphone key types what was said</sub></p>

## Download

**[Download Keyly](https://github.com/nagornik-icloud/keyly/releases/latest/download/Keyly.zip)** — latest version · free · Apple Silicon Mac, macOS 15 or later. <sub>[All versions and what changed](../../releases)</sub>

Updating from 3.0? — [the steps are below](#updating-from-30x).

1. Unzip `Keyly.zip` (Safari usually does it for you) and drag Keyly to **Applications**.
2. Open it. Keyly is free and hasn't been through Apple's paid notarization, so macOS stops the first launch — that's expected. Click **Done** (not **Move to Trash**), then open **System Settings → Privacy & Security**, scroll down to the line about Keyly and click **Open Anyway**. Confirm with your Mac password.
3. Keyly walks you through 4 steps: access to the keyboard (the **Accessibility** permission) — without it Keyly can't see your keystrokes or change text in a field; the **Microphone** is needed for voice only → where to recognise speech → the three main hotkeys: try each one right there and set it to a key of your own → what's ready.

Can't see the Keyly icon in the menu bar (for example, it is hidden behind the notch)? Open Keyly again from Applications — its window opens.

Instead of the Privacy & Security steps you can run this in Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/Keyly.app
```

**If it doesn't work:** an exclamation mark on the Keyly icon means macOS isn't passing your keystrokes to Keyly. Open **System Settings → Privacy & Security → Input Monitoring**, remove Keyly with **−** and restart it. Still stuck — message the author [on Telegram](https://t.me/nagornik) or [open an issue](../../issues).

## What it does

### Wrong keyboard layout? One keystroke

If you switch between two layouts — say English and Russian — a word typed in the wrong one is retyped in place. Press again to switch it back; select a phrase and the whole phrase is retyped.

<p align="center">
  <img src="docs/screenshots/layout.gif" width="640" alt="A phrase typed with the Russian layout on turns into English after one keystroke">
</p>
<p align="center"><sub>“Руддщб рщц фку нщг?” → select, press → “Hello, how are you?”</sub></p>

Keyly never guesses on the fly: it only changes what you ask it to, so it never touches a word you didn't mean. No internet, no API key. The pair is any two layouts installed on your Mac — Ukrainian or Dvorak work too.

Try it in your browser: [live demo on the product page](https://nagornik.ru/en/p/keyly).

### Any key can be yours

Put a Keyly action on a combo with ⌘, ⌥, ⌃ or ⇧ — or on a single key: a letter, an F-key, the dictation key, Mission Control, Spotlight, brightness or volume. macOS doesn't let you remap these; Apple points you to third-party tools. In Keyly you press the key in the field and you're done.

<p align="center">
  <img src="docs/screenshots/anykey.gif" width="760" alt="In the Keyly window F5, the microphone key, is assigned to voice; Keyly warns that F5 will stop doing what it does in macOS; the same key starts recording and the spoken text appears in the field">
</p>
<p align="center"><sub>Press F5 in the field — assigned, Keyly warns the key will stop doing its macOS job · F5 — speak · F5 again — text in the field</sub></p>

While Keyly runs, the key's usual action is off — and Keyly tells you so before you assign it.

The system keeps ⌘Q, ⌘W, ⌘Tab, ⌘Space, ⌘Comma, ⌘H and ⌥⌘Esc, plus Fn, Caps Lock and a lone modifier (just ⇧ or just ⌘).

Forgot which key does what? The cheatsheet shows all of yours.

### Speech to text, right on your Mac

Press, talk, press again — the text lands in the field. Recognised on the Mac itself, with no internet and no API key: a ~500 MB model downloads once and understands English, Russian and two dozen other European languages. Pick it and your voice never leaves the Mac. Changed your mind? Esc cancels the recording.

<p align="center">
  <img src="docs/screenshots/voice.gif" width="640" alt="The Keyly recording pill with a waveform, then “Processing…”, then the spoken text in the field and “Inserted”">
</p>
<p align="center"><sub>The recording pill → “Processing…” → the text in the field · Said: “Remind the team that the demo is on Thursday and the report is due on Friday.”</sub></p>

Prefer the cloud? With OpenAI and your API key, your words appear as you speak. Keyly can also tidy up what you said: commas, paragraphs, product names spelled right.

### About the API key

Fixing typos and running your own requests goes through AI — OpenAI, Google Gemini or Claude — with your own API key. An API key is a password-like string from your account with the provider: you create it on their website in a couple of minutes and paste it into Keyly once.

You pay the provider, not Keyly: OpenAI and Claude need $5 up front, and fixing a page of text costs about $0.0003, so $5 lasts thousands of pages. Gemini has a free tier, but Google may use what you send to improve its products. No subscription, no Keyly server. Layout switching and on-device speech need no key.

### Typos fixed in place

Select text and press — spelling and punctuation are fixed right where you're writing. Nothing selected — the whole field.

<p align="center">
  <img src="docs/screenshots/typos.gif" width="640" alt="A field with obvious typos; after one keystroke and “Fixing…” the same text is corrected in place">
</p>
<p align="center"><sub>“Plese send the reprot tomorow…” → one keystroke → “Fixing…” → corrected where it was</sub></p>

Three levels: typos only, spelling and punctuation, or a smooth rewrite. If the AI replies with something else instead of a fix, Keyly inserts nothing. Changed your mind? Undo puts it back.

### Any request about your text, on its own hotkey

Write what you want in plain words — that's the command: translate, make it more polite, cut it to three bullet points, explain it simply, draft a reply.
Keyly takes the selection, the whole window or what you copied — and puts the result in place, copies it, or shows it in a small panel next to your cursor, leaving your text alone.

<p align="center">
  <img src="docs/screenshots/request.gif" width="760" alt="Your own request on a key: the selected phrase is translated in place">
</p>
<p align="center"><sub>Select a phrase → your key → the translation replaces it</sub></p>

<p align="center">
  <img src="docs/screenshots/redaktor-komandy.png" width="640" alt="Keyly's request editor: the instruction written in plain words, where the text comes from and where the result goes">
</p>
<p align="center"><sub>A request from the inside: your instruction in plain words, where the text comes from, where the result goes</sub></p>

To start, there are six ready-made ones — Translate to English, Translate to Russian, More polite, Shorter, In plain words, Business tone — or write your own from scratch. A request without a hotkey runs from the menu bar icon.

### And more

- **Snippets:** type `@@mail` and your address appears in its place; a snippet can hold today's date, the time or what you copied, and set where the cursor lands.
- **macOS Text Replacements** come over into snippets in one step.
- **Snippet search on a hotkey:** find one by name or text, insert the one you pick.
- **Launch** an app, file, folder or link by hotkey; press again to hide the app.
- **Undo** the last fix or request — within ten minutes, as long as the text hasn't changed.
- **Pause** — turn off every Keyly hotkey at once with one click in the menu bar.
- **Chrome, Slack, Figma** — works there too: Keyly turns on what they need for their text fields to be read.

### Careful with your text

It acts only on your hotkey and only in a text field. It never touches password fields, puts your clipboard back, and never writes what you type to disk. Your API key, open-source code.

## What it doesn't do

- Doesn't guess the layout as you type — it switches only on your hotkey.
- Only Macs with Apple Silicon, macOS 15 or later — no iPhone, Windows or Intel Macs.
- No double-press hotkeys and no “hold the key and talk”.
- Doesn't fix typos in Terminal.
- Doesn't work in apps that don't let macOS read their text field (Sublime Text, JetBrains IDEs).

## Updating from 3.0.x

1. Quit the old Keyly: menu bar icon → **Quit**.
2. Download `Keyly.zip` and drag the new `Keyly.app` to **Applications** → **Replace**.
3. Open it. macOS treats the new file as a new download: again **Done**, then **System Settings → Privacy & Security → Open Anyway**.
4. If macOS asks for your keychain password for Keyly — that is Keyly reading your saved API keys: enter your Mac password and click **Always Allow**. It asks once: all keys are stored as one keychain item. Until you answer, features that need a key say “Keys are still loading”; the rest works.
5. If hotkeys stay silent and Keyly says “Keyly was updated — macOS reset the permission”: in **System Settings → Privacy & Security → Accessibility** untick Keyly, tick it again and restart Keyly.
6. If hotkeys without Cmd, Ctrl or Option (layout, F-keys) stay silent and Keyly says “macOS is withholding key presses from Keyly”: 3.0 asked for **Input Monitoring**, and Keyly may still be listed there for the old version. In **System Settings → Privacy & Security → Input Monitoring** remove Keyly with **−** and restart Keyly.

Your settings, requests, snippets, app hotkeys and API keys stay as they were. One thing is reset on purpose: if in 3.0.x Voice was on the local model that wasn't downloaded yet and you answered “recognise in the cloud”, that answer is gone — the next press downloads the model (about 500 MB) and says so. To keep the cloud, pick a cloud method on the **Voice** screen.

### What works differently now

- **Layout switching and typo fixing work only in a text field.** Outside one Keyly shows “Keyly can't see a text field here” and types nothing; the hotkey still belongs to Keyly there, so a single key you gave to Keyly doesn't do its usual macOS job there either. Apps that don't show their text field to macOS get the same badge; typos aren't fixed in a terminal.
- **Switches and keys moved.** Each feature is switched on and set up in its own section on the left; API keys live in **AI keys**, and a feature's API key is picked on that feature's screen.

## Requirements

- macOS 15 or later, Apple Silicon (arm64). Tested on macOS 27.
- **Accessibility** — required: reads the text field and inserts text. Without it no text feature works.
- **Microphone** — only for voice. Everything else works without it.
- For typo fixing and your requests: your own OpenAI, Gemini or Anthropic (Claude) API key — created in your OpenAI, Google AI Studio or Claude Console account; what it costs — [About the API key](#about-the-api-key). The Claude API is billed separately from a Claude subscription. Layout switching, snippets, the app launcher and on-device voice work without a key.
- Interface in English and Russian.

## Privacy

Keyly has no server of its own and no account. In short: layout switching, snippets and on-device voice send nothing anywhere; typo fixes, your requests and cloud voice go only to the provider you chose, with your API key; the update check is one request to GitHub, only when you click the button. In full:

| What you do | What is sent | Where |
|---|---|---|
| Layout switching, snippets, snippet search, app launcher, undo, cheatsheet | nothing | stays on the Mac |
| Typo fixing, your requests | the text being processed | only to the provider of the API key you chose: OpenAI (`api.openai.com`), Gemini (`generativelanguage.googleapis.com`) or Anthropic (`api.anthropic.com`) |
| Voice in the cloud | the audio of the recording; the recognised text, if “Tidy up” or “Tidy up and rewrite” is on | audio — to the provider of the recognition API key: OpenAI (`api.openai.com`; “Type while speaking” streams there live) or Gemini (`generativelanguage.googleapis.com`); text — to the provider of the processing API key, by default the same one |
| Voice with the Local model | nothing — or the recognised text, if processing is on | stays on the Mac / the provider of the processing API key |
| Downloading the Local model (once) | a file download, no text or audio | `huggingface.co` — where the model's authors (FluidInference) publish it |
| API key check | a one-word test request (“ping”) with that key | that key's provider — when you add a key, open the Keyly window or open **AI keys** |
| Check for updates | one request, only when you click the button | `github.com` — the page of the latest release |

- That is every address in Keyly's code: no analytics, no crash reports, no background update checks.
- API keys are stored in the macOS Keychain and are never included in settings exports.
- Logs never contain the text you type or dictate, or your API keys.
- Keyly does not insert into password fields.
- Chrome, Edge, Slack, Figma and similar apps keep their text fields hidden from macOS until an assistive app asks. So that layout switching and typo fixing find the field there, Keyly turns on their accessibility mode while it runs and clears it on pause and on quit. On heavy pages these apps may run slower; the switch is **Settings → Advanced → Text field in Chrome, Slack, Figma**.

## Problems and new versions

- Something doesn't work — [open an issue](../../issues). If Keyly says it can't see a text field, name the app.
- To learn about a new version: **Settings → Check for updates** in Keyly (one request to GitHub, only when you click), or **Watch → Custom → Releases** on this page.

## Build from source

```bash
git clone https://github.com/nagornik-icloud/keyly.git
cd keyly
./scripts/build-app.sh            # builds Release (arm64) into /Applications/Keyly.app
```

Requires Xcode 26 or later. The script builds for arm64 only: the FluidAudio dependency (local speech recognition) does not compile for Intel.

Code signing: the script signs the app with the first "Apple Development" certificate in your keychain; without one it signs ad-hoc. `KEYLY_SIGN_IDENTITY=-` forces an ad-hoc signature, `KEYLY_SIGN_IDENTITY=<SHA-1>` picks a certificate (`security find-identity -v -p codesigning` lists them). To have the script check the team, set `KEYLY_TEAM_ID` or create `Config/Local.xcconfig` (git-ignored):

```
DEVELOPMENT_TEAM = <your team id>
CODE_SIGN_IDENTITY = Apple Development
```

Ad-hoc builds change their signature on every rebuild, so macOS may ask again for Accessibility and Keychain access after an update. Building into /Applications closes a running Keyly and starts the new build in its place; building into another folder (`./scripts/build-app.sh ~/Desktop`) leaves a running Keyly alone.

Unit tests of the pure logic:

```bash
swift test
```

## License

[GPL-3.0](LICENSE)

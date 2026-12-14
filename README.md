# Keyly

**Wrong layout, typos and voice to text — on a single key, even F4 or dictation.**

Text hotkeys for Mac, for people who type in Russian and English. Fixes text right where you type it. Product page with a live demo: **[nagornik.ru/en/p/keyly](https://nagornik.ru/en/p/keyly)** · [Русская версия](README.ru.md)

<p align="center">
  <img src="docs/screenshots/lico.png" width="760" alt="Keyly window, Overview: sections on the left — Layout & typos, Voice, Custom commands, Snippets, App launcher, AI keys, Settings; on the right every feature marked “working” with its shortcuts — Layout & typos ⌥⌘L and ⌥⌘E, Voice ⌥⌘R; below, under More, Undo last action ⌥⌘Z, Snippet palette ⌥⌘S and Cheatsheet ⌥⌘/">
</p>

## Download

**[Download Keyly.zip](https://github.com/nagornik-icloud/keyly/releases/latest/download/Keyly.zip)** — free, macOS 15 or newer, Apple Silicon. <sub>[All versions and what changed](../../releases)</sub>

Updating from 3.0? — [the steps are below](#updating-from-30x).

1. Unzip `Keyly.zip` (Safari usually does it for you) and drag `Keyly.app` to **Applications**.
2. Open Keyly. The app is not notarized by Apple, so macOS stops the first launch with a warning. Click **Done** — not **Move to Trash**.
3. Open **System Settings → Privacy & Security**, scroll down to the message about Keyly (“Keyly” was blocked to protect your Mac.) and click **Open Anyway**. Confirm with your Mac password.
4. Keyly opens a short setup in 4 steps: permissions, where to recognise speech, the main shortcuts — you try each one right there — and what works and what's left. Only **Accessibility** is required; the **Microphone** is needed for voice only.

Can't see the Keyly icon in the menu bar (for example, it is hidden behind the notch)? Open Keyly again from Applications — its window opens.

Instead of steps 2–3 you can run this in Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/Keyly.app
```

## What it does

### Wrong layout, fixed with one shortcut

Typed “Ghbdtn” instead of “Привет”? Press **⌥⌘L** — the word left of the cursor is retyped and the keyboard layout has already switched. Select a phrase and the whole phrase is retyped. No key, no internet.

<p align="center">
  <img src="docs/screenshots/raskladka.png" width="640" alt="One field before and after ⌥⌘L: the selected “Ghbdtn! Pfdnhf d 10 ghbtle” became “Привет! Завтра в 10 приеду”">
</p>

The direction comes from the letters of the text, not from the current layout. Works only when the cursor is in a text field.

### One key — even F4 or dictation

Unique: Keyly puts an action on a single key with no ⌘ or ⌥ — even keys macOS won't let you remap. F5 with the microphone starts voice, F4 with the magnifier opens the Claude app, F3 fixes typos. Brightness, sound, player keys and F1–F19 too.

<p align="center">
  <img src="docs/screenshots/fklavishi.png" width="640" alt="Keyly Cheatsheet, grouped by section: Typo correction on F3, Voice on F5, the Claude app on F4 — a single key, no ⌘ or ⌥">
</p>

A bare key stops doing its macOS job while it is assigned — Keyly warns you when you set it. ⌘Q and ⌘Tab can never be taken.

### Typos fixed by a model

Select text, press **⌥⌘E**, and it is replaced with the corrected version right in the field. Three levels — spelling, plus punctuation, plus light style; if the model answers instead of editing, Keyly keeps your text.

<p align="center">
  <img src="docs/screenshots/opechatki.png" width="640" alt="One field before and after ⌥⌘E: text with typos, and the same text fixed by the model">
</p>

Needs your own OpenAI, Gemini or Anthropic (Claude) key. The default level is spelling plus punctuation. Not in a terminal — there Keyly says “Typos aren't fixed in a terminal”.

### Speak, and it's typed

Press **⌥⌘R** and speak, press again — the text lands where the cursor was. By default recognition runs on your Mac, no internet and no key; the cloud is more accurate and can type as you speak, with your own key.

<p align="center">
  <img src="docs/screenshots/golos.png" width="640" alt="Keyly voice recording pill — red dot, waveform and a 0:07 timer — above a window with sample text">
</p>

Esc cancels. The on-device model (about 500 MB) downloads once. Cloud recognition: OpenAI or Gemini — Claude doesn't recognise speech; typing while you speak works with OpenAI only. Tidying up the recognised text has its own key — Claude can do that part.

### Your own AI command on a hotkey

Select a phrase, press **⌃⌥E** — and an English translation takes its place. You write the instruction yourself: “translate to English”, “make it polite”, “summary in three bullets”. It takes the selection, the whole window text or the clipboard; the result is inserted, copied or shown in a pop-up.

<p align="center">
  <img src="docs/screenshots/svoy-modul.png" width="640" alt="One field before and after ⌃⌥E: a Russian phrase replaced with its English translation">
</p>
<p align="center">
  <img src="docs/screenshots/redaktor-komandy.png" width="640" alt="Custom command “Translate to English”: command shortcut ⌃⌥E, key and model, instruction for the AI, text source “Selection”, result “Insert”, a Run button to try it">
</p>

Each command has its own key and model, and a **Run** button to try it.

## Also

- **App launcher** — your own shortcut for an app, folder, file or link; press again to hide the app.
- **Snippets** — type `@@mail` in any app: the trigger is erased and the text is in its place; or put a snippet on a hotkey. Placeholders for date, time, clipboard and cursor position.
- **Snippet palette** ⌥⌘S — search by name, text and trigger, Enter inserts.
- **Undo** the last Keyly edit ⌥⌘Z — refuses if you have already changed the text.
- **Pause** from the menu bar — all hotkeys off at once, for example while you share your screen.
- **Cheatsheet** ⌥⌘/ — all your shortcuts, grouped by section, in a floating window; Esc or pressing again closes it.

Also good to know: leaves password fields alone and puts your clipboard back as it was; the Overview's **Readiness** list tells you when a permission is missing, and a newcomer gets **First steps** there; interface in English and Russian.

Where a key is needed and where it isn't:

- Layout switching, snippets, the palette, app launcher, undo, cheatsheet, pause — always on your Mac, no key.
- Voice with the **Local model** in “As spoken” mode (the default) — no internet, no key, free. “Tidy up” and “Tidy up and rewrite” send the recognised text to the cloud and need a key.
- Cloud voice — OpenAI or Gemini; “Type while speaking” works with OpenAI only. Tidying up the text can go through a separate key, Anthropic (Claude) included.
- Typo correction and custom commands — always cloud, always your key.

## What it doesn't do

- Only the Russian ⇄ English layout pair.
- Doesn't guess the layout as you type — only on ⌥⌘L.
- Works only in a text field: not in apps that hide their field from macOS (for example, Sublime Text); typos aren't fixed in a terminal.
- Doesn't insert into password fields and doesn't keep what you type.
- Only Macs with Apple Silicon and macOS 15 or newer.

## Updating from 3.0.x

1. Quit the old Keyly: menu bar icon → **Quit**.
2. Download `Keyly.zip` and drag the new `Keyly.app` to **Applications** → **Replace**.
3. Open it. macOS treats the new file as a new download: again **Done**, then **System Settings → Privacy & Security → Open Anyway**.
4. If macOS asks for your keychain password for Keyly — that is Keyly reading your saved AI keys: enter your Mac password and click **Always Allow**. It asks once: all keys are stored as one keychain item. Until you answer, features that need a key say “Keys are still loading”; the rest works.
5. If shortcuts stay silent and Keyly says “Keyly was updated — macOS reset the permission”: in **System Settings → Privacy & Security → Accessibility** untick Keyly, tick it again and restart Keyly.
6. If shortcuts without Cmd, Ctrl or Option (layout, F-keys) stay silent and Keyly says “macOS is withholding key presses from Keyly”: 3.0 asked for **Input Monitoring**, and Keyly may still be listed there for the old version. In **System Settings → Privacy & Security → Input Monitoring** remove Keyly with **−** and restart Keyly.

Your settings, custom commands, snippets, app shortcuts and keys stay as they were. One thing is reset on purpose: if in 3.0.x Voice was on the local model that wasn't downloaded yet and you answered “recognise in the cloud”, that answer is gone — the next press downloads the model (about 500 MB) and says so. To keep the cloud, pick a cloud method on the **Voice** screen.

### What works differently in 3.1

- **Layout switching and typo correction work only in a text field.** Outside one Keyly shows “Keyly can't see a text field here” and types nothing; the shortcut still belongs to Keyly there, so a bare F3 set for Keyly doesn't open Mission Control there either. Apps that don't show their text field to macOS get the same badge; typos aren't fixed in a terminal.
- **Switches and keys moved.** Each feature is switched on and set up in its own section on the left; keys live in **AI keys**, and a feature's key is picked on that feature's screen.

## Requirements

- macOS 15 or newer, Apple silicon (arm64). Tested on macOS 27.
- **Accessibility** — required: reads the text field and inserts text. Without it no text feature works.
- **Microphone** — only for voice. Everything else works without it.
- For AI features: your own OpenAI, Gemini or Anthropic API key — created in your OpenAI, Google AI Studio or Claude Console account. OpenAI and Anthropic are paid in advance: you top up credits there (from $5) and they are spent as you use them — with the default OpenAI or Claude model a short edit costs a fraction of a cent. Gemini has a free tier with limits; on it Google uses what you send to improve its products. The Claude API is billed separately from a Claude subscription. Layout switching, snippets, the app launcher and on-device voice work without a key.

## Privacy

Keyly has no server of its own and no account. What leaves your Mac and where:

| What you do | What is sent | Where |
|---|---|---|
| Layout switch, snippets, palette, app launcher, undo, cheatsheet | nothing | stays on the Mac |
| Typo correction, custom commands | the text being processed | only to the provider of the key you chose: OpenAI (`api.openai.com`), Gemini (`generativelanguage.googleapis.com`) or Anthropic (`api.anthropic.com`) |
| Voice in the cloud | the audio of the recording; the recognised text, if “Tidy up” or “Tidy up and rewrite” is on | audio — to the provider of the recognition key: OpenAI (`api.openai.com`; “Type while speaking” streams there live) or Gemini (`generativelanguage.googleapis.com`); text — to the provider of the processing key, by default the same one |
| Voice with the Local model | nothing — or the recognised text, if processing is on | stays on the Mac / the provider of the processing key |
| Downloading the Local model (once) | a file download, no text or audio | `huggingface.co` — where the model's authors (FluidInference) publish it |
| Key check | a one-word test request (“ping”) with that key | that key's provider — when you add a key, open the Keyly window or open **AI keys** |
| Check for updates | one request, only when you click the button | `github.com` — the page of the latest release |

- That is every address in Keyly's code: no analytics, no crash reports, no background update checks.
- API keys are stored in the macOS Keychain and are never included in settings exports.
- Logs never contain the text you type or dictate, or your keys.
- Keyly does not insert into password fields.
- Chrome, Edge, Slack, Figma and similar apps keep their text fields hidden from macOS until an assistive app asks. So that layout switching and typo correction find the field there, Keyly turns on their accessibility mode while it runs and clears it on pause and on quit. On heavy pages these apps may run slower; the switch is **Settings → Advanced → Text field in Chrome, Slack, Figma**.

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

# Changelog

## 3.1.4

Settings, keys, snippets and commands carry over from 3.1.3 as they are.

- Live typing: the last words are no longer lost when recording stops right after the speech.
  Keyly waits for them for up to a second and a half and finishes as soon as they come.
- "What's new" on the Overview describes the version it names: in 3.1.1 it still told about 3.1.0.

## 3.1.3

Settings, keys, snippets and commands carry over from 3.1.2 as they are.

- Live typing: a short phrase stopped before the first words appeared used to vanish. Now the
  recording is recognized as a whole and inserted. Silence and an accidental press insert nothing.

## 3.1.2

Settings, keys, snippets and commands carry over from 3.1.1 as they are.

- Live typing through OpenAI opens a transcription-only channel instead of a chat session on
  `gpt-realtime-2`. The recognition model is the same (`gpt-realtime-whisper`), so are speed and
  accuracy, but there is no chat model behind the channel that could answer the speech.
- Live typing: the first moments of a phrase wait until the connection is set up instead of being
  sent early, so the dictation language picked in Keyly applies to the first words too. With
  "Auto" the first words can still be misheard, as before; picking the language helps.
- OpenAI shuts `gpt-realtime-2` down on June 1, 2027. From then on live typing in Keyly 3.1.1 and
  earlier stops working: the text is inserted all at once after the recording. Update to keep it.

## 3.1.1

Fixes. Settings, keys, snippets and commands carry over from 3.1.0 as they are.

- Snippet palette: opens and takes typing every time, not only the first time. The arrow keys
  move through the list, Esc returns to the document you were in, the window keeps its width
  and stays centred, and search finds a snippet typed in the other keyboard layout. With
  nothing found, the palette offers to create a snippet with that name; with all snippets
  turned off, it opens the list.
- Snippet palette: no longer brings the Keyly window up over your document.
- "Create" from the palette could keep creating empty snippets in a loop. Fixed.
- Snippet preview no longer shows the `{cursor}` marker.
- Cheat sheet: the bottom rows were cut off when there were many shortcuts; all rows are shown.
- Menu bar: the pause item no longer shows a misleading checkmark, and it stays in step with
  the main window.
- Overview: dictation without microphone access is no longer called "ready"; it says that
  dictation will work once the microphone is allowed.
- A new notice could be hidden by the old one fading out. Fixed.

## 3.1.0

### What works differently

For anyone updating from 3.0.x:

- Keyboard layout and typo correction act only when the cursor is in a text field. Anywhere
  else — a list of files, plain text on a web page, the desktop, an open menu — they touch
  nothing and show a badge instead, such as "Keyly can't see a text field here". The shortcut
  still belongs to Keyly there: a bare F3 set for the layout switch doesn't open Mission
  Control outside a field either. An app that doesn't show its text field to macOS can get the
  same badge even with the cursor in a field.
- Typos aren't corrected in a terminal (a badge says so). The layout switch still works there.
- Chrome, Edge, Slack, Figma and similar apps: to find the text field in them, Keyly turns on
  their accessibility mode while it runs and turns it off on pause and on quit. On heavy pages
  these apps may run slower; the switch is in Settings → Advanced → "Text field in Chrome,
  Slack, Figma".
- The window is arranged by task, with sections on the left: Overview, Layout & typos, Voice,
  Custom commands, Snippets, App launcher, AI keys, Settings. Feature switches moved from the
  table on the Overview into each section. API keys moved from Settings to "AI keys", where
  keys are only added: the key a feature uses is picked on that feature's screen. Keys already
  picked for features stay as they were.
- "Custom modules" are now "Custom commands"; the built-in ones (layout, typos, voice, app
  launcher) are "features".
- Dictation with "Local model": 3.0 could ask once "download the model or recognise in the
  cloud?" and remember "cloud". That answer is erased. With "Local model" chosen, speech is
  never sent to the cloud; if the model isn't downloaded yet, pressing the voice shortcut starts
  the download (about 500 MB) and says so.
- Input Monitoring is no longer requested. Accessibility is the one permission Keyly needs; the
  microphone is needed only for voice. If Keyly is still listed in Input Monitoring from 3.0 and
  macOS withholds key presses because of that entry, the Overview says "Key presses are not
  arriving" and how to fix it: remove Keyly there with "−" and restart. Setup's first step says
  the same and offers "Restart" next to "Open".
- OpenAI models: OpenAI shuts down gpt-4.1-mini (Keyly's default until now), gpt-4.1, gpt-4o and
  gpt-4o-mini on 14 January 2027 and has already shut down gpt-5, gpt-5-mini and gpt-5-nano. Text
  features now default to gpt-6-luna, with reasoning off — as fast and about three times cheaper;
  the list offers gpt-6-luna, gpt-6.1-terra and gpt-5.5. Cloud voice recognition uses
  gpt-transcribe: gpt-4o-mini-transcribe, gpt-4o-transcribe and whisper-1 shut down on
  26 February 2027. A saved choice of an old model reads as the new one: gpt-5, gpt-5-mini and
  gpt-5.1 as gpt-6.1-terra, the rest as gpt-6-luna.

### What's new

- First launch: a four-step introduction — permissions, voice, the main shortcuts (each one
  tried right there), and a summary of what works and what's left. An AI key can be added
  there or later. Launch at login is asked on the last step and stays off unless chosen.
- Overview: a "First steps" card shows what already works and what's left (download the
  model, add a key) and goes away once everything is done, or with "Hide".
- Anthropic (Claude) keys: typo correction, custom commands and voice text processing can run
  on Claude Haiku 5.5 (default), Sonnet 5.5 or Opus 5.5. The add-key sheet links to the Claude
  Console and says up front that the API is billed apart from a Claude plan (Max, Ultra and Team
  include monthly API credits, linked on claude.ai). No credit, a billing problem, a spend
  limit set in the console and the tier's monthly cap are each reported as such, with what to do,
  not as a broken key. A Claude key pasted under OpenAI or
  Gemini can't be saved there (the sheet says whose key it is), and one saved there before this
  version is never sent to that provider.
- Voice: Esc during dictation cancels it and is no longer passed to the app in front (it used to
  take that app out of full screen). A held Esc and the second Esc that closes the "Cancelled"
  badge are swallowed too; ⌘⌥Esc and other Esc combinations pass through untouched. Esc while
  recognising is a real cancel: nothing gets inserted afterwards. Esc during processing after
  live typing keeps the typed text as spoken and says so.
- Voice screen in three steps: where to recognise, processing, keys. "Record a phrase" sits at
  the bottom and now processes the text the same way a real dictation does — same key, same
  model — and says why when processing was skipped.
- Voice: recognition and processing have separate keys. Processing follows the recognition key
  by default ("Same as recognition"); pick another one — Claude included — and one dictation
  goes audio to one provider and text to another, which the screen says. Claude can't recognise
  speech, so it is never offered for recognition; with only a Claude key the recognition row
  offers "Add an OpenAI or Gemini key" in place of the model picker and points to the free
  Local model, instead of failing on the first dictation. The add-key sheet says what a Claude
  key is for.
- Voice: a recognition method that can't work right now switches itself to one that can —
  "Type while speaking" without an OpenAI key to "Insert all at once", a cloud method without a
  key to the Local model if it is downloaded. The Voice screen says what was switched and why,
  and the chosen method comes back by itself once it works again.
- Voice: if the cursor leaves the text field during "Type while speaking", typing stops there,
  nothing is typed into or erased from the other app, and the whole dictation goes to the
  clipboard.
- The add-key sheet says what each provider's key can do, how it is paid for and where to get
  one.
- Settings → "Check for updates": one request to github.com, made only when the button is
  clicked; nothing is checked in the background. If macOS resets the Accessibility permission
  after an update, Keyly says so and how to restore it.
- Keyly no longer hangs at launch while macOS asks for the Keychain password: keys are read in
  the background, and a shortcut pressed meanwhile says "Keys are still loading".
- Opening a newer Keyly while an older one is still running quits the older one and goes on
  starting, instead of quietly handing over to the old version. Same or newer version running —
  the new launch brings it forward and quits, as before.
- Custom commands: a list screen with "Add command"; a new command can start from a ready one.
  The "Show" result opens a panel next to the cursor that stays until closed, with Insert, Copy
  and Close.
- Snippets: macOS text replacements can be brought over in one step (the macOS list stays as it
  was). An abbreviation set to "After space or Enter" no longer fires at the end of another
  word, and Tab and Enter now fire it as its hint promised.
- Shortcut fields: Esc cancels recording and keeps the old shortcut, Backspace removes it; the
  built-in shortcuts have "Restore default" in the field's menu.
- The cheatsheet groups shortcuts by section and closes with Esc, a click outside or a switch to
  another app.
- Keyly's own icon in the menu bar; a grey focus ring instead of the system one; switches and
  text fields have names for VoiceOver.

### Fixes

- "Type while speaking" types word by word again: the live session no longer sends a field the
  live model rejects, which silently turned every such dictation into "Insert all at once".
- "Tidy up" and "Tidy up and rewrite" split text longer than three sentences into paragraphs.
- A Claude answer cut off by the length limit, or a refusal, is reported and never inserted
  as if it were the edit.
- Voice tips: Esc cancels recording and recognition. With live typing, Esc during recording erases
  the typed text; after recording stops, the text stays, unprocessed.
- AI keys screen: says that only recognition retries the other keys of the same provider (it
  used to promise that for every feature).
- Drop-down menus (keys, models, language, microphone) show a checkmark next to the selected
  item again — current macOS doesn't draw the icon the old mark was made of.
- Custom commands: picking a model for a new command no longer drops the key it was showing.
- OpenAI: gpt-4.1-nano, which OpenAI has shut down, is no longer offered; a choice of it reads as
  the default model.
- Typo correction and voice cleanup no longer add a final period you didn't type or say.
- "Launch at login" stays on after an update: when macOS reports Keyly's login item as missing,
  Keyly registers it again instead of turning the switch off.
- The window's close cross sits in the corner where macOS puts its own close button, the same
  distance from the top and the left edge.

## 3.0.2

- API keys screen: says correctly that keys are stored in the macOS Keychain.
- A Debug build and the release build can no longer run at the same time (both would grab
  the same hotkeys).
- Debug builds use their own id (`app.keyly.Keyly.debug`) and Keychain item, so development
  and screenshot runs never touch your real settings or keys.
- README: screenshots of the main window.

## 3.0.1

- Custom modules: a translation module could return the text untranslated or a refusal —
  the request no longer tells the model to "keep the text's language". The text is treated
  as data to transform, never as a message to answer.

## 3.0 — first public release

Features: layout switch (RU ⇄ EN), typo correction, voice to text (cloud or local model),
custom AI modules, snippets with trigger mode and search palette, app launcher, undo of the
last change, pause of all hotkeys from the menu bar, settings export/import.

Changes before the public release:

- API keys moved from settings to the macOS Keychain; plain-text copies are removed.
- The app is now `app.keyly.Keyly`; settings from the previous id are migrated on first launch.
- "Copy recognized text to the clipboard" option for dictation (on by default); the dictation
  indicator shows "Done · copied to clipboard".
- Custom module with the "selected text" source no longer sends the old clipboard to the AI
  when nothing is selected.
- A switched-off custom module no longer turns itself back on after restart and no longer
  fires on its hotkey.
- Settings import no longer resets every switch to its default; 7 more settings are exported.
- Undo, snippet palette and cheatsheet work on a bare or media key.
- Clipboard writes used only to paste are marked transient, so clipboard managers don't keep them.
- Dictation: a bad request is no longer retried on every key; the audio race on stop is fixed;
  leftover recordings are deleted at launch.
- The Gemini key is sent in a header, not in the request URL.
- All interface texts are in English and Russian.

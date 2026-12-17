# SharpenVoice

Speak rough. Send sharp.

**Website:** https://gabeperez.github.io/sharpen-voice/

SharpenVoice is a native macOS menu bar app that turns unstructured voice rambles (or text you just dictated with VoiceOS, Aqua Voice, or Apple Dictation) into deeper, sharper prompts and ready-to-send messages.

It brings [poteto's `pstack/skills/sharpen`](https://github.com/cursor/plugins/blob/main/pstack/skills/sharpen/SKILL.md) and [`unslop`](https://github.com/cursor/plugins/blob/main/pstack/skills/unslop/SKILL.md) workflow to voice dictation across macOS.

## What It Does

1. **Standalone Multilingual Voice (`⌥⇧Space`):** Hold or tap to record in any language (including mixed-language code-switching). Silence is trimmed locally and sent directly to Gemini.
2. **Overlay on Existing Dictation Tools (`⌥⇧S`):** Dictate with VoiceOS, Aqua Voice, or macOS Dictation into any app, then click **Sharpen** on the floating pill (or press `⌥⇧S`) to sharpen what you just dictated in place.
3. **Automatic Context Routing:**
   - In coding and AI tools (Cursor, Terminal, Xcode, Claude, Codex, Antigravity), it runs the 4-point `pstack sharpen` diagnosis first (top pro move, rawest material, named tools, external verification) and rewrites your ramble into a deeper agent prompt.
   - In chat, email, and notes (Slack, Superhuman, Mail, Messages, Beeper, Notion), it strips filler and tightens your message into clean, human prose.
4. **Multilingual + Translate:** Matches your spoken language by default, or translates natively into another language with the sharpen method intact. Optional read-aloud via Gemini TTS.
5. **Preview or Instant Paste:** Review in a compact Liquid Glass card (`Return` to paste, `Why?` for the 4-point diagnosis, `•••` for Shorter/Deeper/Translate), or toggle **Instant Paste** with 1-click **Undo**.

## Requirements

- macOS 14+ (native Liquid Glass styling on macOS 26+)
- Swift 6 / Xcode Command Line Tools (to build from source)
- A Google Gemini API key (free tier supported via [Google AI Studio](https://aistudio.google.com/apikey))

## Build & Run

```bash
git clone https://github.com/gabeperez/sharpen-voice.git
cd sharpen-voice
./scripts/bundle-app.sh release
open dist/SharpenVoice.app
```

To run the unit tests:

```bash
swift test
```

On first launch, the Setup Guide walks through Microphone permission, Accessibility permission, and connecting your Gemini API key.

## Privacy & Security

- Zero third-party dependencies, zero telemetry, zero intermediary servers.
- API key stored in macOS Keychain (`WhenUnlockedThisDeviceOnly`) and sent via `x-goog-api-key` header.
- Local history stored with owner-only (`0600`) permissions.

See [SECURITY.md](SECURITY.md) for details.

## Credits

Inspired by [poteto's `pstack`](https://github.com/cursor/plugins/tree/main/pstack) (`sharpen` and `unslop` skills).

## License

MIT

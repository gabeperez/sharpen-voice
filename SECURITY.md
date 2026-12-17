# Security & Privacy

SharpenVoice is a local macOS app with zero third-party SDKs, zero analytics, and zero telemetry.

## How Your Data Is Handled
- **Direct API calls only:** Audio recordings and text are sent directly from your Mac over HTTPS to Google's Gemini API (`generativelanguage.googleapis.com`) using your own API key. No proxy server is involved.
- **API key storage:** Stored in your macOS Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`) and sent via the `x-goog-api-key` HTTP header rather than URL query parameters.
- **Local history:** Saved locally to `~/Library/Application Support/SharpenVoice/history.json` with `0600` (owner-only) file permissions. You can clear it anytime from the History window.
- **Audio buffers:** Captured in memory, silence-trimmed before upload, and discarded immediately after the request completes. No audio files are written to disk.

## Reporting a Vulnerability
Please open a GitHub Security Advisory or contact the maintainer through GitHub rather than posting exploit details in a public issue.

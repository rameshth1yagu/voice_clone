# voice_clone

iOS front end for a private voice-cloning setup. The app records voice samples from people
(with their consent) and sends them to a server running on your own machine on the same
Wi-Fi. That server clones the voice and speaks typed text in it. No audio goes to the cloud.

- **This repo:** the SwiftUI iPhone/iPad app only.
- **Server:** lives only in `~/Documents/local/genai/voice_clone` on the home machine and is
  never committed here. The contract between the two is in [docs/API.md](docs/API.md).

## Screens

1. **People.** Everyone you're collecting voices for. The round **+** button adds a person
   (name and a consent toggle). Swipe a row to delete the person and all their recordings.
2. **Person.** Their recordings, each playable, swipe to delete. The round red **mic** button
   records a new sample: it shows a sentence to read (or "own words"), a timer and level meter,
   and lets you listen back before saving. Swipe right on a recording and choose **Use as voice**
   to pin your best take (shown with a star). Generated clips are listed below the recordings.
   **Type text to hear it in their voice** opens…
3. **Speak.** Type text, tune Expressiveness, Pace and Randomness (remembered per person),
   generate and play. Every clip is saved on the server and can be replayed, shared (Messages,
   AirDrop, Save to Files…) or deleted. Touch and hold a clip to reuse its text or settings.
4. **Settings** (gear icon). Server address, access key (kept in the Keychain), a connection
   test, and a warning if the address isn't on your home network. **Demo mode** runs the app
   with in-memory storage so you can try it without the server (no voice generation).

## Build and run (Mac)

Requires Xcode 16 or newer and iOS 17 or newer.

1. Open `VoiceClone.xcodeproj`.
2. Select the **VoiceClone** target › **Signing & Capabilities** and pick your Team
   (a free Apple ID works for your own phone). Change the bundle ID if Xcode asks.
3. Plug in your iPhone, select it as the run destination and press **Run**.
4. On first launch allow **Microphone** and **Local Network** access.
5. In Settings enter the server address (default `http://192.168.5.40:8000`) and access key,
   then tap **Test connection**. Until the server exists, turn on **Demo mode**.

## Privacy

- The app only talks to the address in Settings; plain HTTP is allowed for local-network
  addresses only (`NSAllowsLocalNetworking`).
- Recordings are written to a temporary file only until they're uploaded, then deleted.
  Network requests use an ephemeral session (no disk cache).
- `.gitignore` blocks audio and model files from ever being committed.

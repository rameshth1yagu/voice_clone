# Voice server API (contract between the iOS app and the local server)

The server runs only on the home machine (`~/Documents/local/genai/voice_clone`) and is
reached over the home Wi-Fi, e.g. `http://192.168.5.40:8000`. It is not part of this repo.

## Conventions

- Every request carries the header `X-API-Key: <key>`. Wrong or missing key → `401`.
- JSON keys are `snake_case`. Timestamps are Unix seconds (float).
- Errors return a non-2xx status with `{"detail": "human readable message"}`.
- IDs are opaque strings.

## Objects

```jsonc
// Person
{ "id": "p_8f2c", "name": "Asha Kumar", "created_at": 1763745600.0,
  "sample_count": 3, "total_seconds": 41.7,
  "voice_sample_id": "s_19ab",   // recording pinned as the voice, or null = automatic mix
  "generation_count": 5 }

// VoiceSample
{ "id": "s_19ab", "person_id": "p_8f2c", "prompt": "The quick brown fox…",  // prompt may be null
  "duration_seconds": 12.4, "created_at": 1763745700.0 }

// Generation (every speak result is saved on the server)
{ "id": "g_77c1", "person_id": "p_8f2c", "text": "Happy birthday!",
  "exaggeration": 0.4, "cfg_weight": 0.3, "temperature": 0.7,
  "duration_seconds": 2.1, "created_at": 1763745800.0 }
```

## Endpoints

| Method | Path | Body | Returns |
|---|---|---|---|
| GET | `/health` | | `{"status":"ok","model":"chatterbox","device":"cuda","model_loaded":true}` |
| GET | `/people` | | `[Person]` |
| POST | `/people` | `{"name": str, "consent_given": true}` | `Person` (`400` if consent is false) |
| GET | `/people/{id}` | | `Person` |
| DELETE | `/people/{id}` | | `204`; removes the person, all samples, generated clips and cached voice |
| PUT | `/people/{id}/voice` | `{"sample_id": str \| null}` | `Person`; pins one recording as the voice, null = automatic mix |
| GET | `/people/{id}/samples` | | `[VoiceSample]`, newest first |
| POST | `/people/{id}/samples` | multipart: `audio` (WAV, mono 16-bit 44.1 kHz), optional `prompt` | `VoiceSample` |
| GET | `/people/{id}/samples/{sid}/audio` | | `audio/wav` |
| DELETE | `/people/{id}/samples/{sid}` | | `204` |
| POST | `/people/{id}/speak` | `{"text": str ≤1000, "exaggeration": 0.25–1.5, "cfg_weight": 0–1, "temperature": 0.3–1.2}` | `Generation` (saved); `409` if no samples |
| GET | `/people/{id}/generations` | | `[Generation]`, newest first |
| GET | `/people/{id}/generations/{gid}/audio` | | `audio/wav` (24 kHz mono) |
| DELETE | `/people/{id}/generations/{gid}` | | `204` |

## Server-side notes

- Uploads are cleaned (70 Hz high-pass, stationary noise reduction, silence trim, loudness
  normalised to -20 LUFS); the untouched original is kept next to the cleaned file.
- The reference voice is the pinned recording, or up to 10 s from the longest recordings
  (Chatterbox only uses the first 10 s). It is cached and rebuilt when recordings or the pin change.
- Split long text into sentences, generate each, and join them.
- Load the model with networking disabled (`HF_HUB_OFFLINE=1`) so nothing leaves the machine.

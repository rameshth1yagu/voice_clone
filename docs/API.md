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
  "sample_count": 3, "total_seconds": 41.7 }

// VoiceSample
{ "id": "s_19ab", "person_id": "p_8f2c", "prompt": "The quick brown fox…",  // prompt may be null
  "duration_seconds": 12.4, "created_at": 1763745700.0 }
```

## Endpoints

| Method | Path | Body | Returns |
|---|---|---|---|
| GET | `/health` | | `{"status":"ok","model":"chatterbox","device":"cuda","model_loaded":true}` |
| GET | `/people` | | `[Person]` |
| POST | `/people` | `{"name": str, "consent_given": true}` | `Person` (`400` if consent is false) |
| DELETE | `/people/{id}` | | `204`; removes the person, all samples and cached voice |
| GET | `/people/{id}/samples` | | `[VoiceSample]`, newest first |
| POST | `/people/{id}/samples` | multipart: `audio` (WAV, mono 16-bit 44.1 kHz), optional `prompt` | `VoiceSample` |
| GET | `/people/{id}/samples/{sid}/audio` | | `audio/wav` |
| DELETE | `/people/{id}/samples/{sid}` | | `204` |
| POST | `/people/{id}/speak` | `{"text": str (≤1000 chars), "exaggeration": float 0.25–1.5}` | `audio/wav` of the text in that person's voice (`409` if they have no samples) |

## Server-side notes

- Build the reference voice from the person's samples (e.g. the longest clean sample, or
  several concatenated to ~10–20 s) and cache it; invalidate when samples change.
- Split long text into sentences, generate each, and join them.
- Load the model with networking disabled (`HF_HUB_OFFLINE=1`) so nothing leaves the machine.

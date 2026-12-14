# Garmin Personal API — verification record (TASKS 0.5)

Purpose: decide, with evidence, whether Project Sub-3 may (a) sync Garmin data and (b) send Garmin data to any AI.
Never put the API key, an access token, or raw health data in this file.

Status: **in progress** · Started 2026-12-14

## Already confirmed (public Garmin pages, read 2026-12-14)

| Question | Answer | Source |
|---|---|---|
| Who can get a key? | Individual Garmin users, for their own data. "Not intended for commercial applications serving multiple end users." | Personal API page |
| How? | Garmin Connect Web → Personal API Key page → Create Key → accept Terms → choose expiry (30 / 90 / 180 days / 1 year). Shown once only. | Personal API FAQ |
| How is it used? | POST to `https://personal.connectapi.garmin.com/personalapitoken-service/personal-api/personal-api-key/token` with header `Authorization: ApiKey <key>` → access token valid 24 h. No refresh tokens. | Personal API FAQ |
| Revocation | Deleting the key invalidates it and all its access tokens immediately. | Personal API FAQ |
| AI / third-party processing | **Not mentioned** on the public pages. Must come from the Terms (0.5a). | — |
| Endpoints, history, rate limits | **Not listed** publicly; Swagger docs require a browser. | — |

## 0.5a — Terms and Conditions

_Paste the relevant clauses here (third parties, automated processing/AI, storage, deletion)._

| Clause | Says | Implication |
|---|---|---|
| | | |

## 0.5b — Endpoints

| Data | Endpoint | Available? |
|---|---|---|
| Activity list | | |
| Activity detail / laps | | |
| FIT file download | | |
| Sleep | | |
| HRV | | |
| Resting HR | | |
| Stress / Body Battery | | |

## 0.5c — Access test

- Date:
- Token exchange succeeded (yes/no):
- Error, if any:

## 0.5d — History depth

- Oldest activity returned:
- Oldest sleep/HRV returned:
- Per-request date-range limit:
- Rate limit observed or documented:

## 0.5e — Decision

- Sync Garmin data in Phase 3: ☐ yes ☐ no — because:
- Allow Garmin data in AI prompts/exports (`data_source_policies.garmin`): ☐ yes ☐ no — because:
- Same for `fit_import`: ☐ yes ☐ no — because:
- Decided by / date:

# Multi-pickup booking: proposed API contract (DRAFT for backend)

Goal: one booking (`tripId`) = N pickups (4) + intermediate stops (2) + final drop,
completed strictly in sequence. Single-pickup bookings must keep working unchanged.

## What the driver app has today
- Trip-level pickup: `POST /trips/{id}/otp/pickup` (+ `/resend`), v3 variant exists.
- Intermediate stops already have ids and status:
  `POST /trips/{id}/stops/{stopId}/status` (`arrived` | `completed`),
  `POST /trips/{id}/stops/{stopId}/epod` (photo, optional OTP/recipient).
- Stops are read from `GET /trips/{id}` -> `stops[]` (`stopId|id`, `sequence|order`,
  `type|stopType`, `address`, `status`, lat/lng). Progress is cached per phone.
- No pickup list, no per-pickup OTP/photos/status.

## Proposed: one ordered `locations[]` on `GET /trips/{id}` and in the offer payload
```json
{
  "tripId": "T1",
  "locations": [
    { "locationId": "L1", "sequence": 1, "type": "pickup", "address": "...",
      "latitude": 0, "longitude": 0,
      "contactName": "...", "contactPhone": "...",
      "status": "pending|active|arrived|completed|skipped",
      "otpRequired": true, "arrivedAt": null, "completedAt": null },
    { "locationId": "L5", "sequence": 5, "type": "stop", "...": "..." },
    { "locationId": "L7", "sequence": 7, "type": "drop", "...": "..." }
  ],
  "activeLocationId": "L1",
  "completedCount": 0, "totalCount": 7
}
```
- Server owns sequence and `activeLocationId`; the next location becomes `active`
  only after the current one is `completed`.
- Old single-pickup trips: omit `locations` (app falls back to today's fields).
- OTPs are never sent to the driver; only the customer/contact sees them.

## Endpoints (per location)
| Action | Request | Notes |
|---|---|---|
| Arrive | `POST /trips/{id}/locations/{locId}/status` `{status:"arrived"}` + lat/lng | rejects out of sequence (409) |
| Verify pickup OTP | `POST /trips/{id}/locations/{locId}/otp/verify` `{otp}` | independent OTP per pickup |
| Resend OTP | `POST /trips/{id}/locations/{locId}/otp/resend` | rate limited |
| Pickup photos / checklist | `POST /trips/{id}/locations/{locId}/pickup-proof` multipart | up to 3 photos |
| Complete | `POST /trips/{id}/locations/{locId}/status` `{status:"completed"}` | idempotent |
| Skip | needs authorization (support/customer approval) | not driver-callable |

Stops/drop may keep their existing endpoints; `locations[]` just unifies reads.

## Requirements for the backend
- Idempotent complete/arrive (retry after network loss returns the current state,
  never a duplicate completion); 409 with current status when out of sequence.
- Status changes pushed on the driver socket and to the Customer App
  (`trip:status` with `locationId`, `status`, `activeLocationId`).
- Per-location OTP, coordinates, contact, completion stored separately.
- Fare for the whole route computed once on the booking.
- State survives app restart: `GET /trips/{id}` is the source of truth.

## Driver-app plan once confirmed (reuse existing screens)
1. `TripOfferData`: parse `locations[]` into `TripLocation` (generalises `TripStop`),
   fall back to current fields when absent.
2. `TripProvider`: replace the single pickup phase with an index over `locations`;
   loop `pickup_direction` -> `pickup_otp` -> `loading_checklist` per pickup, then
   existing stop screens, then drop/receiver/epod.
3. Map: numbered markers, completed vs pending styling, route to active location only.
4. Progress widget: "Pickup 2 of 4" + completed/pending list on request, trip and tracking screens.
5. Tests: single-pickup regression, out-of-sequence, offline retry, restart resume.

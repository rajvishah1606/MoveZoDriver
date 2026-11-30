# Driver Surepass KYC

This repository implements the Flutter client, not the NestJS routes. Deploy the
backend routes described in the supplied driver KYC guide before sandbox testing.

## Driver-authenticated calls

| Method | Route | Client behavior |
| --- | --- | --- |
| POST | `/api/v3/users/me/kyc/digilocker/initiate` | Empty JSON body. Validate `data.clientId`, `sdkToken`, `gateway`, `expiresAt`. |
| GET | `/api/v3/users/me/kyc/digilocker/status` | Refresh on every SDK return, or with the Refresh status button. |
| GET | `/api/v3/users/me/kyc/digilocker/documents/aadhaar` | Retrieve private XML bytes without logging, redirects or persistent app storage. Display only on explicit user request. |
| POST | `/api/v3/users/me/kyc/driving-license/verify` | Empty JSON body. Backend checks saved licence and profile DOB, not unsaved form values. |

`SurepassKycService` uses the existing MoveZo driver access token. Never include
the Surepass server API credential in Flutter configuration, SDK HTML or logs.

## Browser integration

The native WebView loads Surepass DigiBoost Web SDK version 1.1.8 and supports its
popup window. SDK tokens remain in memory; the SDK itself sends its short-lived
token to its HTTPS verification popup. Production release requires a real-device
sandbox check on both Android and iOS, including popup completion/cancellation,
expired sessions, and any provider origin-whitelisting requirements.

The SDK callback only closes the browser and triggers a backend status read.
It cannot approve KYC. A pending webhook result can be refreshed later manually.
The status UI reads `sessions` or `recentSessions` lists; confirm the deployed
status response shape since the PDF does not contain its JSON example.

Both KYC tabs submit PAN, driving licence number/expiry/photo and next of kin
through `POST`/`PATCH /api/v3/users/me/kyc`, then run the licence check. The
Manual tab also requires the Aadhaar front and back photos (no Aadhaar number or
PAN API call, as the guide documents neither); the DigiLocker tab sends no
Aadhaar fields because the server already holds the verified DigiLocker result.
Admin review remains required. This does not add PAN or vehicle RC APIs, which are outside the
documented contract. Licence verification becomes available for saved KYC when
editing existing details. It does not auto-submit unsaved changes.

## Manual uploads when Surepass fails

On the Manual tab, an admin approves each upload, so a failed or unavailable
Surepass check (any verify-endpoint error except 401/403) is never shown to the
driver. Instead `KycProvider.uploadManualDocument` falls back to admin review:

- Driving licence: the number and photo are saved on the KYC record
  (`PATCH /users/me/kyc`, `drivingLicenceFile`) and the licence shows as
  Pending review.
- PAN / Aadhaar: the KYC status is re-read; if the server holds the document
  for review it shows as Pending. Otherwise the generic `kyc_upload_failed`
  message is shown (never the Surepass text) so the driver can retry.

Network failures and signed-out sessions still show an error, since nothing
was sent.

## Backend configuration

Configure `SUREPASS_ENVIRONMENT`, `SUREPASS_BASE_URL`, `SUREPASS_API_TOKEN` and
`SUREPASS_WEBHOOK_URL` on the server; apply the guide's session/document migrations.
No backend secret or provider credentials are required in the mobile build.

Reference: https://github.com/surepassio/surepass-digiboost-web-sdk

The Aadhaar XML viewer is not an export to public Downloads; no sensitive file
is written automatically. A separate explicit export flow would be needed for that.

The stable Android WebView package is vendored in `third_party` with only its
default ProGuard configuration updated for AGP 9. See `MOVEZO_PATCH.md` there.
The iOS plugin currently uses CocoaPods rather than Swift Package Manager.

## DigiLocker PAN and driving licence (backend work pending)

The guide fetches Aadhaar only. The app is ready for the backend to also fetch
PAN and driving licence from the driver's DigiLocker and return them from
`GET /api/v3/users/me/kyc/digilocker/status`:

```json
"documents": {
  "pan": { "status": "verified", "number": "ABCPE1234F" },
  "drivingLicence": { "status": "verified", "number": "MH1420110062821", "expiryDate": "2030-12-31" }
}
```

Only a verified DigiLocker session's documents are used, and only entries with
`status: "verified"` and a `number`. The app fills and locks PAN, licence number
and expiry (marked "Fetched from DigiLocker"). Values that fail local format or
expiry checks, and anything missing, stay editable. Next of kin is always typed.
The backend should save fetched values to `driver_kyc` itself, not rely on the
app's echo in `POST`/`PATCH /kyc`. Until the backend returns `documents`, the
DigiLocker tab behaves as before.

# Developer handover — partner app branch `feature/movezo-partner-complete-engineering-audit`

Base: `main` @ `64af60c` ("First"). Not merged; for review. Built with Flutter 3.44.9 (see `local-setup-macos.md`). `pubspec.lock` is not in the repo; it was generated locally and left uncommitted.

## Changes (one commit each)

| Commit | Change | Tests | Device check (30 Nov, OnePlus 7T, Live) |
|---|---|---|---|
| docs | `architecture-overview.md`, `partner-app-audit.md` (defects with file:line + 29 Nov QA mapping), `api-inventory.md` (99 paths, 9 not in Swagger) | — | — |
| fix(offers) | load:accepted / unavailable / cancelled close only the request with that load id; an offer closed while loading is never shown (QA A1/X5/D3 false "You missed this order") | — | Offer 184 shown and closed by its own timer only |
| fix(session) | An expired session keeps trip step, stop progress and pending payment for the same account (dropped if another account signs in); access-token print is opt-in (`--dart-define=PRINT_ACCESS_TOKEN=true`) | `session_trip_state_test.dart` | D-38: tokens broken on Payment screen → Session expired → sign in → Payment ₹159 reopened |
| feat(api) | All JSON calls: 30 s timeout, readable offline/timeout errors, 401 → one shared `POST /v3/auth/refresh` → resend once. Timeouts never retried | `api_service_refresh_test.dart`, timeout test | D-06: two 401s → one refresh 201 → both resent |
| fix(home) | Active Job Search says "Waiting for vehicle verification" (en/hi/gu) instead of "Scanning…" when no vehicle is verified | — | Rajat (unverified) — text change built after that test |
| fix(security) | `allowBackup=false` + data extraction rules | — | not re-verified |
| fix(scope) | `LaunchScope.withdrawals` off: Payouts switch, Payout history, Withdrawals tab and duplicate payout row hidden; Bank details kept | all tests pass | D-48–D-50 |
| fix(privacy) | `debugPrint` is a no-op in release builds (payloads carried customer phone/email) | — | needs a release build |
| fix(flex15) | "Flex 15 · Flexible pickup" instead of "Wait & Save" (en/hi/gu) | — | not rebuilt |
| feat(design) | Request-closed cards (taken / time's up / customer cancelled) use the Figma DA-15 titles, text, 3D art, green "No penalty" chip, 2 s "Back to Job Board" bar and a 32 px close button | `request_closed_overlay_test.dart` | not yet on the OnePlus |
| feat(trip) | `pickupOtpRequired` / `deliveryOtpRequired` read from the trip, offer or shipment (missing = required). False skips the pickup OTP screen (straight to the loading checklist) and the receiver OTP (ePOD without OTP). Live never sends false yet (G-10) | `trip_otp_flags_test.dart` | needs G-10 on Live |
| feat(design) | A timed-out offer shows the Figma DA-15 "Time's up" card like taken / cancelled, instead of the older top "You missed this order" card (removed with its texts; file renamed `timed_out_request.dart`). `tool/preview_request_closed.dart` shows all three cards on a phone without the server | all tests pass | OnePlus preview 30 Nov: taken, time's up, customer cancelled (D-101) |

`flutter analyze` on changed files: no issues. `flutter test test/core/services`: 8 pass.

## Active-trip persistence (ORD-184, in-place APK updates with `adb install -r`)

After accept, after arrival, after pickup OTP, in transit (+ force-stop + Back), at drop, after drop OTP: **trip restored every time**. Before Complete: step restored but the selected photo and unload ticks were lost (D-33). Payment screen survives update and force-stop (D-37).

## Open issues for the team (not fixed here)

1. Release build signed with the debug keystore.
2. Offer popup capped at 10 s although the server allows 60 s (`TripOfferData.newRequestResponseSeconds`) — owner to confirm; see backend G-6.
3. Server sends offers to unverified vehicles (G-5).
4. Delivery photo can come from the Gallery; delivery OTP stored on the phone and re-sent automatically after restart (D-34, D-35).
5. Photo and unload checklist not kept across restart before Complete (D-33).
6. Finished order shows server total ₹163 vs ₹159 collected (G-4); "Fuel type Petrol" for an EV (D-42).
7. Saved Addresses uses sample data; the dead `WithdrawMoneyScreen` and payout endpoints remain in code (hidden).
9. Maps tiles blank on builds not signed with the original developer key (G-8).

Backend contracts needed: `backend-api-gaps.md`.

# Movezo Partner app: engineering audit

Static reading of branch `feature/movezo-partner-complete-engineering-audit` (commit `64af60c`), 30 Nov 2026. The app was not built or run (Flutter SDK upgrade in progress), and no live API was called. Every claim cites `file:line` relative to the repo root. "Branch" means this branch's code. QA runs on 29 Nov used older builds, so some QA findings already look fixed in code. These are marked "fixed in code, verify on device".

Severity: **C** critical (data loss, money, or a stuck or unsafe job), **H** high, **M** medium, **L** low.

Architecture map: [architecture-overview.md](architecture-overview.md).

---

## 0. Most important problems

1. **C, release build is signed with the debug keystore** (`android/app/build.gradle.kts:30-34`). It can't go to Play, and anyone with the default debug key can sign an "update".
2. **C, any 401 wipes the in-flight job's local state.** `AuthSessionManager.handleUnauthorized` → `AppPreferences.clearSession` (`lib/core/services/auth_session_manager.dart:22`, `lib/core/services/shared_preferences.dart:549-567`) deletes `pending_payment_collection`, `trip_progress` and the delivery OTP. There's no token refresh, so this happens whenever the access token expires mid-trip. A delivered trip waiting for "Received" is then forgotten.
3. **C, trip GPS stops whenever the driver is "offline".** The customer's live location and ETA feed only posts while `_isOnline` is true (`lib/screens/driver/provider/driver_home_provider.dart:348,358`). On-job offline is blocked only when the order list loaded correctly (section 2.4).
4. **H, the app can trust a server-sent delivery OTP.** If the trip payload carries `deliveryOtp`/`receiverOtp`/`dropOtp`, the ePOD screen verifies it on the partner's behalf without the receiver (`lib/screens/trip_module/screens/delivery_verification_screen.dart:234-251`, `lib/screens/trip_module/models/trip_offer_data.dart:360-368`). The OTP the partner typed is also kept in plain `SharedPreferences` (`receiver_verification_screen.dart:202`).
5. **H, wrong "missed / taken" popups.** Any `load:unavailable`, `load:accepted` or `load:cancelled` event closes the open offer **without checking its loadId** (`lib/screens/driver/provider/driver_socket_provider.dart:195-216`, `lib/screens/driver/widgets/driver_request_overlay.dart:177-211`). The client also caps every instant offer at 10 s whatever the server's window (`trip_offer_data.dart:1005,1014-1018`).
6. **H, Flex 15 contradicts the owner rules.** The copy says "Wait & Save" and "customers … save on their fare … Movezo pays the customer's saving" (`lib/screens/flex15/flex15_screen.dart:73-84`). The provider says there is no waiting for the partner (`flex15_provider.dart:7-9`). There is no reservation timer and no ₹15 wait pay anywhere, and all `flex.*` socket events go to a stream nobody listens to (`lib/core/services/driver_socket_service.dart:162-180`).
7. **H, no HTTP timeouts.** Every `ApiService` call except private documents can hang forever (`lib/core/services/api_service.dart:203,213,227,257,298,337,466,494,514`). That includes Accept, Arrived, Start, Complete and Received.
8. **H, payout and withdrawal surface still visible** in a Phase 1 app with no withdrawals: Settings "Payouts · Withdrawals, settlements and dues" switch, Wallet "Payout history", Transactions "Withdrawals" tab, and a dead 437-line `WithdrawMoneyScreen` (section 10).

---

## 1. Security

| ID | Sev | Finding | Evidence |
|---|---|---|---|
| SEC-1 | C | Release build signed with the **debug** keystore | `android/app/build.gradle.kts:30-34` |
| SEC-2 | H | Google Maps / Directions API key hard-coded in source (value not reproduced). The same key is also used from Dart for the **Directions web-service API**, where Android app restrictions don't apply. A leaked key can be billed | `android/app/src/main/AndroidManifest.xml:64-66`; `lib/core/services/road_route_service.dart:196-199,208-215` |
| SEC-3 | M | A second Google Maps key is hard-coded for iOS | `ios/Runner/AppDelegate.swift:15` |
| SEC-4 | L | Firebase config files are committed. Their API keys aren't secrets, but keep them restricted to the app's package or bundle id | `android/app/google-services.json:18,37`; `ios/Runner/GoogleService-Info.plist:6` |
| SEC-5 | H | Access and refresh tokens stored in plain `SharedPreferences` (readable on rooted devices and in unencrypted backups). No `flutter_secure_storage` | `lib/core/services/shared_preferences.dart:17-18,90-113` |
| SEC-6 | H | Refresh token is stored but **never used**: no refresh call exists, so expiry means a forced logout (and SEC-7). `isLoggedIn()` reads the refresh token but is never called. Startup checks the access token instead | `shared_preferences.dart:105-113,573-576`; `lib/screens/starting/screen/starting_screen.dart:80-81` |
| SEC-7 | C | A 401 on any authenticated call clears the session **including trip progress, the stored delivery OTP and the pending payment** (section 2) | `api_service.dart:119-127`; `auth_session_manager.dart:22`; `shared_preferences.dart:549-567` |
| SEC-8 | M | Logout is local only. `POST /auth/logout` (`api_endpoints.dart:164`) is never called and the FCM device isn't unregistered, so the phone keeps getting the old account's pushes | `lib/screens/profile/provider/profile_provider.dart:801`; `lib/screens/profile/screens/profile_screen.dart:54-71` |
| SEC-9 | M | The access token is printed to the console in debug builds on every save and at every app start | `shared_preferences.dart:85-94`; `starting_screen.dart:39` |
| SEC-10 | M | `debugPrint` **also prints in release builds** (there's no `debugPrint` override), and these lines dump full offer, trip and push payloads (customer name and phone, addresses, possibly OTP fields): `[Driver Socket] booking:status received=$event`, `normalized offer=$normalized`, `ignored incomplete trip:status=$event`, `[FCM] background message … data=…`, `[FCM] foreground message … data=…`, `[FCM] notification opened data=$data` | `driver_socket_provider.dart:226,238,251,285,327`; `lib/core/services/push_notification_service.dart:277-279,629-631,794` |
| SEC-11 | L | Debug socket logger redacts only token, password and secret keys, not `otp`, `deliveryOtp`, `phone` or `mobile`. The HTTP logger redacts only the exact key `otp`, so `deliveryOtp` and `pickupOtp` are logged | `driver_socket_service.dart:195-242`; `lib/core/services/api_response_logger.dart:77-95` |
| SEC-12 | H | Delivery OTP entered by the partner is saved in plain prefs and reused later. The app also auto-uses any OTP present in the trip payload (see TRIP-9) | `receiver_verification_screen.dart:202`; `shared_preferences.dart:327-354`; `delivery_verification_screen.dart:234-251` |
| SEC-13 | M | Trip ETA calls the public OSRM demo server (`router.project-osrm.org`), which isn't meant for production traffic, every 15 s while on a trip. The route cache is keyed by exact coordinates, so it never hits and grows without bound | `road_route_service.dart:53-54,72-84,295`; `driver_home_provider.dart:411-426` |
| SEC-14 | L | Customer's real phone number is dialled (no masked-call flow) | `lib/screens/trip_module/widgets/customer_dialer.dart:10-57` |
| SEC-15 | L | Socket token is captured once at connect and reused on every automatic reconnect. After expiry the socket keeps failing silently (`onError` only sets a message) | `driver_socket_service.dart:70-88`; `driver_socket_provider.dart:217-221` |

---

## 2. Active trip persistence

### 2.1 How the route is chosen on cold start

1. `StartingScreen._checkLoginStatus` (`starting_screen.dart:38-78`):
   - no access token → logo for 5 s → onboarding/login;
   - otherwise `screenToResume(TripProvider)` with an **8 s timeout** (`:25,83-92`).
2. `screenToResume` (`lib/screens/orders/screens/order_navigation.dart:29-37`):
   1. **Pending payment first**: if prefs hold `pending_payment_collection`, it opens `PostDeliveryPaymentScreen(locked: true)` (`:16-25`).
   2. Otherwise `TripProvider.loadLiveTrip()` (`lib/screens/trip_module/provider/trip_provider.dart:433-449`):
      - `GET /api/v3/trips/active` (`api_endpoints.dart:211`), retried once on a transient network error (`trip_provider.dart:534-551`);
      - if that yields nothing, `GET /loads/history?status=active` (`trip_provider.dart:440-446`).
   3. The first active order with a tripId goes to `tripScreenFor` (`order_navigation.dart:55-131`). It maps the **server status** to a stage, then takes the **locally saved stage** (`trip_progress`) when that is further ahead, unless the server status is in transit (`:90-103`).
3. Home's `initState` then runs `_resumeLiveTrip()` (`lib/screens/driver/screens/driver_home_screen.dart:74,108-146`) **once per app start**. It does nothing when another route is on top.

| Server status | Screen opened |
|---|---|
| anything else (`assigned`, `arriving_pickup`, …) | `PickupDirectionScreen` |
| `at_pickup` / `arrived` / `pickup_arrived` | `PickupOtpScreen`, or `LoadingChecklistScreen` if `pickupOtp.verified` |
| `picked_up`, `*loading*`, `*otp_verified*`, `*checklist*` | `LoadingChecklistScreen` |
| `in_transit` / `at_stop` / `started` / `on_trip` | `LiveTrackingScreen` |
| `reached*` / `at_drop` / `arrived_at_drop` | `ReceiverVerificationScreen` (or `DeliveryVerificationScreen` if saved locally) |
| contains `deliver` or `complete` | nothing (null) |

### 2.2 Restore after force-stop, reboot, APK update, re-login

| Scenario | What happens (from code) |
|---|---|
| Force-stop, then reopen | Prefs survive. The cold-start path above runs. GPS tracking restarts only when Home loads the profile and the stored online flag is true (`driver_home_screen.dart:209-219`) |
| Reboot | Same as force-stop. Nothing restarts location or socket until the app is opened. The only boot receiver re-arms local notifications (`AndroidManifest.xml:46-55`) |
| APK update | Prefs survive, same path. `MY_PACKAGE_REPLACED` only re-arms notifications |
| Network down at start | `loadLiveTrip` swallows errors (`trip_provider.dart:437-445`). `screenToResume` returns null and Home opens. Home's single `_resumeLiveTrip` also runs only once. **No retry when the network comes back**, so the driver sits on Home with a live job until they open it from My Orders (TRIP-3) |
| Token expired (401) | `clearSession` deletes `trip_progress`, `trip_delivery_otp` and `pending_payment_collection` (`shared_preferences.dart:557-560`). After re-login only the server status is left. A delivered-but-not-received trip never comes back (TRIP-1) |
| Reinstall / clear data | Same as 401. Pickup arrival time and detention clock are lost, and the waiting card shows "—" |

### 2.3 Local persistence of the trip step

- `trip_progress` is a map of tripId to `TripResumeStage` name. It is written only after a successful API call and never moves backwards:
  - accept (`trip_provider.dart:1129`);
  - arrived (`:1141`);
  - OTP verified (`:1244`);
  - start (`:1401`);
  - reached (`:671-676`);
  - delivery OTP (`receiver_verification_screen.dart:203-206`);
  - completed (`:910`).
  The save itself is in `saveResumeStage`, `trip_provider.dart:190-194`.
- Also stored: delivery OTP, pickup arrival time, detention record, per-stop progress, and the pending-payment blob with the full offer data (`shared_preferences.dart:297-543`).
- `UnloadChecklistScreen` has no stage of its own. After a restart at `reached` the driver goes straight to receiver verification (`order_navigation.dart:81-85`).

### 2.4 Guards: going offline or logging out during an active trip

- **Online switch on a job**: while `DriverAvailability.onJob`, the switch only toggles "stop after this job" (`driver_home_screen.dart:425-428,268-284`).
  - `onJob` comes from `hasLiveJob`, which reads the **loaded order lists** (`lib/screens/driver/driver_availability.dart:22-55`).
  - If orders failed to load or are reloading, `hasLiveJob` is false and the normal online/offline switch is offered.
  - Going offline then stops the trip GPS feed (C-3).
- **Logout, delete account, change vehicle/bank/documents** are blocked by `JobLock.blocks` (`lib/screens/driver/job_lock.dart:12-23`). Call sites: `profile_screen.dart:55,278,300,353`; `settings_screen.dart:364`; `withdraw_money_screen.dart:104,414`. It has the same dependency on loaded orders.
- **Server-forced offline**: the server answering `isOnline:false`, a 403 onboarding error or a 401 also stops the trip feed (`driver_home_provider.dart:224-228,249-253,399,613-619,623`).

### 2.5 Android back and home on trip screens

- `TripFlowLock` wraps Pickup direction, Pickup OTP, Loading checklist, Live tracking, Unload checklist, Receiver verification and Delivery verification. It sets `canPop:false` and shows a snackbar on back (`lib/screens/trip_module/widgets/trip_flow_lock.dart:133-148`).
- The Payment screen blocks back while `locked` (`post_delivery_payment_screen.dart:611-613`).
- Home key: the app is backgrounded. Tracking continues through the foreground service only if the driver is online. `TripFlowLock` re-polls on resume (`trip_flow_lock.dart:58-60`).

### 2.6 Defects

| ID | Sev | Finding | Evidence |
|---|---|---|---|
| TRIP-1 | C | Pending payment lives only in prefs and is wiped by any 401 or reinstall. Nothing on the server side is used to reopen "Collect payment" | `order_navigation.dart:16-25`; `shared_preferences.dart:446-493,559` |
| TRIP-2 | H | Pending payment is saved **after** `completeTrip()` returns. `completeTrip` itself awaits `loadOrders()` (3 history calls + bids). A crash or kill in that window loses the payment screen, because the server trip is then "completed" and the resume returns null | `delivery_verification_screen.dart:314-342`; `trip_provider.dart:900-915` |
| TRIP-3 | H | Resume runs once per app start (`_resumedTrip`, `initState` only) with no retry on network recovery or app resume. A failed start leaves the driver on Home with a live job, able to receive new offers | `driver_home_screen.dart:74,107-146`; `starting_screen.dart:83-92` |
| TRIP-4 | C | Trip GPS (`/tracking/{tripId}/location`) is gated on `_isOnline`. An on-job driver who is offline (switch shown because orders failed to load, server set offline, stored flag false after restart) stops feeding the customer's tracking and ETA | `driver_home_provider.dart:345-358` |
| TRIP-5 | H | Job lock and on-job switch depend on `TripProvider` lists. A failed `loadOrders` lets the driver go offline or log out mid-trip | `driver_availability.dart:30-55`; `job_lock.dart:13` |
| TRIP-6 | M | `status.contains('deliver')` means "finished": any status like `out_for_delivery` or `delivering` would drop the trip from resume | `order_navigation.dart:86`; `driver_socket_provider.dart:138` |
| TRIP-7 | M | `clearSession` keeps `trip_pickup_arrived_at`, `trip_detention`, `received_payment_trips` and `driver_stop_after_job` (on the 401 path), so they leak to the next account on the same phone | `shared_preferences.dart:29-30,495-511,549-567` |
| TRIP-8 | M | Pickup arrival time is the **phone's** clock at the moment the API returned, not the server's | `trip_provider.dart:1133-1142` |
| TRIP-9 | H | ePOD screen takes the delivery OTP from the trip payload or prefs and calls `verifyDeliveryOtp` itself ("A resumed flow may arrive here without the receiver screen") | `delivery_verification_screen.dart:232-260` |
| TRIP-10 | M | Every stacked trip screen runs its own `TripFlowLock` poll of `GET /trips/active` every 10 s. The stack reaches 2-3 screens (OTP pushed over Direction; Delivery over Receiver over Live), so 2-3 polls run in parallel plus the GPS posts | `trip_flow_lock.dart:31,42`; `pickup_direction_screen.dart:101`; `live_tracking_screen.dart:168`; `receiver_verification_screen.dart:208` |
| TRIP-11 | H | `cancelByDriver` marks the trip "cancelled by driver" **before** the API answers. If the cancel fails (409 not eligible), later customer cancellations are ignored by `TripFlowLock` on that trip | `trip_provider.dart:955-990`; `trip_flow_lock.dart:72,129` |
| TRIP-12 | M | Instant offers are not suppressed during a live job: `_noNewRequests` checks vehicle, head-out, suspension and stop-after-job only. The Job Board does block instant accepts on a job | `driver_request_overlay.dart:162-170`; `lib/screens/active_search/screens/active_job_search_screen.dart:271` |

---

## 3. Offer flow (popup, timer, accept, skip, missed, taken, cancel)

Flow:
1. Socket `load:offer`/`load:new` or FCM → `DriverSocketProvider._loadCompleteOffer` → `GET /loads/{id}/offer` (`driver_socket_provider.dart:319-387`).
2. `DriverRequestOverlay` rings and shows the popup (`driver_request_overlay.dart:172-277`). Instant jobs get the top card `LoadOfferPopup`. Scheduled jobs get the full `NewRequestScreen` (`driver_home_screen.dart:464-569`).
3. Accept → `TripProvider.acceptLoad` → `POST /loads/{id}/accept {vehicleId}` → push `PickupDirectionScreen`.
4. Skip → `POST /loads/{id}/reject {reason:'not_interested'}`.
5. Job Board accepts go through `ActiveSearchProvider.accept` (`lib/screens/active_search/provider/active_search_provider.dart:182-223`).

| ID | Sev | Finding | Evidence |
|---|---|---|---|
| OFF-1 | H | Dismiss events aren't matched to the open offer. `load:accepted`, `load:unavailable` and `load:cancelled` for **any** load clear `_offer`. The overlay then closes the visible popup and shows "taken", "missed" or "cancelled" | `driver_socket_provider.dart:195-216,538-542`; `driver_request_overlay.dart:177-211` |
| OFF-2 | H | Instant offer window is forced to at most **10 s** on the client even when the server sends more (QA saw 0:25 left on the board). Figma DA-08 shows 30 s | `trip_offer_data.dart:1005,1009-1018` |
| OFF-3 | M | Overlay "missed" path doesn't check app lifecycle. The popup-timer path does (`missed_order_dialog.dart:20-27`), so "You missed this order" can appear while the phone is locked | `driver_request_overlay.dart:202-206` |
| OFF-4 | M | Offer card error line shows `trip.errorMessage ?? socket.errorMessage` verbatim. `TripProvider._errorMessage` is shared by all trip actions, so a stale message from an earlier step can show on a new offer. A 404 from the offer GET shows "Load offer not found" | `lib/screens/driver/widgets/load_offer_popup.dart:179-180,284-294`; `driver_socket_provider.dart:365-366`; `trip_provider.dart:1405-1422` |
| OFF-5 | H | Job Board: when the accept reply lacks `data.tripId`, the driver stays on the board with only a "accepted" toast and no trip screen (QA A2) | `active_search_provider.dart:204-206`; `active_job_search_screen.dart:236-242` |
| OFF-6 | M | Job Board: a second Accept while one is in flight returns silently (no message), which looks like "Accept did not stick" (QA M8) | `active_job_search_screen.dart:226-227`; `active_search_provider.dart:183` |
| OFF-7 | M | Accept from the popup sends `vehicleId` = `recommendedVehicleId` or the first `eligibleVehicles` id, else empty string. `acceptLoad` doesn't refuse an empty id | `trip_offer_data.dart:1024-1032`; `trip_provider.dart:1105-1131` |
| OFF-8 | L | A customer cancel after accept is detected by socket or a 10 s poll, then shows an **English-only** dialog ("Trip cancelled" / "The customer cancelled this trip.") | `trip_flow_lock.dart:100-117`; `trip_provider.dart:1225-1229`; neither string is in `lib/core/utlis/ui_text_keys.dart` |
| OFF-9 | M | Partner cancel: reasons are picked in the sheet but **not sent** (bodyless POST, by design comment). The copy promises "The job goes back to the Job Board", but QA Y1 saw the booking cancelled outright | `lib/screens/trip_module/widgets/cancel_job_sheet.dart:16-24,295-317`; `trip_provider.dart:961-967`; `assets/translations/en.json:1623` |
| OFF-10 | L | Cancel sheet still has a "Reward points" cost row (rewards withdrawn) | `cancel_job_sheet.dart:247-251`; `en.json:1516-1517,1619-1620` |

---

## 4. Duplicate-action protection

| Action | Guard | Gap |
|---|---|---|
| Popup Accept | `_accepting` flag (`load_offer_popup.dart:127-135`) plus `TripSwipeButton._submitting` (`lib/screens/trip_module/widgets/trip_swipe_button.dart:28-43`) | OK |
| Popup Skip | Button disabled while `socket.isSubmitting` (`load_offer_popup.dart:304`) | `DriverSocketProvider._submit` has no re-entry check (`driver_socket_provider.dart:485-509`). A banner "Reject" and a tap can both fire |
| Job Board Accept | `_acceptingKey` (`active_search_provider.dart:183`) | Silent ignore (OFF-6) |
| Arrived at pickup | `TripPrimaryButton(loading: provider.isLoading)` (`pickup_direction_screen.dart:84-93`) | No local flag; relies on a rebuild. A retry after a lost response gets a server error and the driver stays on the screen (no "already arrived" check, unlike stops at `trip_provider.dart:742-758`) |
| Pickup OTP verify | `loading: provider.isLoading` (`pickup_otp_screen.dart:239-243`) | Same rebuild reliance |
| Start trip | Swipe guard plus `isLoading` (`loading_checklist_screen.dart:279-305`) | Not idempotent: checklist PUT then start POST (`trip_provider.dart:1369-1400`). If start succeeded but its reply was lost, the retry re-PUTs the checklist and may fail with a generic "Unable to complete this action" |
| Arrived at drop | Swipe guard, `_sendingLocation`, `isLoading` (`live_tracking_screen.dart:110-121`) | OK |
| Complete delivery | Swipe guard plus `busy` (`delivery_verification_screen.dart:389,554-559`) | `_submitting` is reset in `finally` **before** `completeTrip` (`:309-314`). Protection then rests on `provider.isLoading` only |
| Payment "Received" | `_submitting`/`_asking` (`post_delivery_payment_screen.dart:416-431`) | Screen is locked. If the server answers "already received" as an error, the driver can't leave (no idempotent success path) |
| Detention start/stop | `_detentionBusy` (`trip_provider.dart:1038-1040`) | OK |

---

## 5. Trip steps

| Step | Code | Notes and defects |
|---|---|---|
| Arrive pickup | `pickup_direction_screen.dart:79-118`; `ArrivalGate` 150 m (`arrival_gate.dart:40-42`) | Scheduled jobs are blocked until 15 min before the slot, but only if `scheduledAt` is present (`pickup_direction_screen.dart:83`; QA S2/S3 show the server doesn't send it). STEP-1 (M): no fresh GPS is sent before `arrived`, unlike the drop |
| Pickup OTP | `trip_provider.dart:1198-1246` (v3 `/otp/pickup`, 5 digits, 3 attempts locally, lock codes) | Wrong-OTP vs cancelled is handled (`:1223-1231`). The waiting card counts from local arrival automatically (`lib/screens/trip_module/widgets/pickup_waiting_card_state.dart:21-31`), separate from the detention "Start" button (QA A16) |
| Loading checklist | `loading_checklist_screen.dart:84-150,316-343` | Two-wheeler copy and crew item handled (`:85-91,118,137`). Photos optional. Start is blocked unless the server confirms pickup OTP verified (`trip_provider.dart:1366-1368`) |
| Start | `POST /trips/{id}/start` after checklist PUT | See section 4 |
| Arrive drop | `live_tracking_screen.dart:107-186` | Sends a fresh GPS fix, then `status: reached`. STEP-2 (H): client radius is **150 m** (`arrival_gate.dart:41-42`). QA reports the server and copy were 500 m and refused at 211-352 m, so the client and server rules need one number. GPS fixes worse than 100 m accuracy are dropped, keeping the last (possibly stale) fix (`arrival_gate.dart:44-45,101-103,156`). Multi-stop: final drop is locked until every stop is done (`:61-63,116-117`) |
| Delivery OTP | `receiver_verification_screen.dart:177-218` | Saved to prefs (SEC-12). The `delivery:otp` socket event only refreshes (`:44-54`) |
| ePOD photo | `delivery_verification_screen.dart:195-223` | **Required**: at least 1 photo (2 for full-checklist jobs), with snackbar and label "Required" (`en.json:1600,1853`). QA S10 "Optional / silent fail" looks fixed in code, verify. Images are capped at 500 KB (`:156`) |
| Signature | `receiver_verification_screen.dart:141`, `trip_provider.dart:836` | `TODO(backend): confirm the signature file field` |
| Complete | `trip_provider.dart:900-915` | Then payment or earnings (`delivery_verification_screen.dart:330-370`) |
| Payment collection | `post_delivery_payment_screen.dart:399-469` | STEP-3 (H): "Received" posts an **empty body**, so no cash/UPI method is recorded (QA A23). A confirm sheet exists now (`:419-430`). The API call is made straight from the screen (`:400`). UPI QR is commented out (`HIDDEN(upi)` blocks) |
| After payment | `post_delivery_payment_screen.dart:493-502` | Goes Home after 5 s. The earnings summary only shows when there was nothing to collect (`delivery_verification_screen.dart:345-365`) |
| Total time on payment card | `lib/screens/trip_module/widgets/payment_trip_card.dart:85-102` | Uses `acceptedAt ?? startedAt` → `completedAt`. `completedAt` may come from the ePOD GPS fix time (`trip_provider.dart:883-884`), a likely cause of QA T17 "2 min" |

---

## 6. Flex 15

Owner rules: normal fare; no customer discount; no referral unlock; partner reserved up to 15 min; ₹15 wait pay only if no second order is matched and the customer didn't cancel.

| ID | Sev | Finding | Evidence |
|---|---|---|---|
| FLEX-1 | H | Screen copy is the old money model: "Wait & Save deliveries", "save on their fare", "Movezo pays the customer's saving" | `lib/screens/flex15/flex15_screen.dart:73-84` |
| FLEX-2 | H | Provider comment states the window ends **before** assignment and there's no waiting. That is the opposite of "partner reserved up to 15 min" | `lib/screens/flex15/flex15_provider.dart:7-9` |
| FLEX-3 | H | No reservation or hold timer UI and no ₹15 wait-pay display anywhere. A search for `waitPay`/`hold`/`reserv`/`₹15` finds nothing in UI code | — |
| FLEX-4 | H | All 10 `flex.*` socket events and FCM Flex messages go into streams with **no subscriber** | `driver_socket_service.dart:18,30,162-180`; `push_notification_service.dart:435-439,633,796` |
| FLEX-5 | M | Terms: opt-in posts `documentSlug: partner-flex-rules` plus version from `GET /driver/flex/terms`. It is disabled while `available != true` and says "not available for you" (`flex15_screen.dart:117-134`). There's no link to read the rules text | `flex15_provider.dart:80-108` |
| FLEX-6 | M | Strikes, appeals and evidence upload are built (`flex15_provider.dart:117-182`). The Figma review says strikes are out of date, so confirm they're still wanted | — |
| FLEX-7 | L | The whole Flex screen uses English literals not in `ui_text_keys.dart`, so they stay English in Hindi and Gujarati | `flex15_screen.dart:49-83,103-160` |
| FLEX-8 | L | Offer and trip show a gold "⭐ Flex 15 Order" badge and the note "A 2nd Flex order on your route may be offered…" (`en.json:1567,1632`). There's no referral-unlock logic in the partner app (good) | `load_offer_popup.dart:417-429`; `lib/screens/trip_module/widgets/trip_scheduled_slot_card.dart:200-258` |

---

## 7. Error handling (raw or untranslated text)

| ID | Sev | Finding | Evidence |
|---|---|---|---|
| ERR-1 | H | `ApiException.message` is the server's text and is shown as is in many places (snackbars, offer card, notifications page). Examples: "Load offer not found", "Required role: shipper" | `api_service.dart:179-194`; `load_offer_popup.dart:284-294`; `lib/screens/notifications/screens/notifications_screen.dart:85-87` |
| ERR-2 | M | Validation errors use `validationErrors.first.toString()`. If the item is an object this prints `{field: …, message: …}` | `api_service.dart:184-187` |
| ERR-3 | M | Missing token throws a plain `Exception("Access token not found")`, not an `ApiException`, so there's no route to Login, only a generic error | `api_service.dart:71-73` |
| ERR-4 | M | Chat shows raw server error text after stripping `Exception:` (timeouts are now mapped to keys) | `lib/screens/trip_module/provider/trip_chat_provider.dart:59-71,168-176` |
| ERR-5 | M | Missing translation key shown raw: `'add_address'.tr()` (no `add_address` in `en.json`) | `lib/screens/saved_addresses/screens/saved_addresses_screen.dart:137`; `lib/screens/saved_addresses/widgets/address_form_sheet.dart:105,206` |
| ERR-6 | L | Order status label is the raw status title-cased ("Rejected"), not translated | `lib/screens/orders/models/driver_order.dart:82-84,120-124` |
| ERR-7 | L | Hard-coded English not in `ui_text_keys`: "Something went wrong. Please try again." (`flex15_provider.dart:70`), "Waiting timer response was empty…" (`trip_provider.dart:1059`), trip-cancelled dialog (OFF-8), "Bad request", "Server error (…)" fallbacks (`api_service.dart:116,173`) | as cited |
| ERR-8 | L | `MaterialApp.title: "Flutter Demo"`, shown in Android recents | `lib/main.dart:150` |

---

## 8. Hard-coded or fake data

| ID | Sev | Finding | Evidence |
|---|---|---|---|
| DATA-1 | H | **Saved Addresses** (reachable from Profile) uses an in-memory sample repository ("Home/Office/Warehouse"). Edits are lost on restart | `lib/screens/saved_addresses/provider/saved_addresses_provider.dart:9,18-19`; `saved_address_repository.dart:15-55`; `profile_screen.dart:376` |
| DATA-2 | L | Team Members uses `SampleTeamRepository` with a sample phone number. The Profile row is commented out, but `Routes.teamMembers` is still registered | `lib/screens/team/provider/team_provider.dart:9`; `team_repository.dart:18-56`; `app_pages.dart:46`; `profile_screen.dart:320` |
| DATA-3 | L | `Routes.driverPayment` builds a screen from `DriverDelivery.sample`. Nothing navigates there | `app_pages.dart:31`; `driver_payment_screen.dart:13`; `lib/screens/driver/models/driver_delivery.dart:40` |
| DATA-4 | L | `driver_profile_screen.dart` has a hard-coded sample phone number (`:59`) and is unused | `lib/screens/driver/screens/driver_profile_screen.dart:14,59` |
| DATA-5 | L | `SampleWalletRepository` (design preview) has a fake UTR. The real app uses `ApiWalletRepository` | `lib/screens/wallet/data/wallet_repository.dart:31,238`; `wallet_provider.dart:12` |
| DATA-6 | M | Production API, socket and S3 are hard-coded with no flavours or `--dart-define`. The ngrok URL is commented out | `api_endpoints.dart:3-13` |
| DATA-7 | L | Version `1.0.0+1` was never bumped, so builds can't be told apart (QA F5) | `pubspec.yaml:19` |
| DATA-8 | L | Copy says "Verify GSTIN with **Surepass**" (vendor name) and a customer-facing GSTIN text ("claim Input Tax Credit") | `en.json:63,234` |

---

## 9. Dead code and duplicate folders

- **`lib/core/utils` vs `lib/core/utlis`** (misspelt).
  - `utils/` has 5 helpers, imported 23 times.
  - `utlis/` has 4 files, imported 4 times: `ui_text_keys.dart` and `input_validators.dart` are used; `utlis.dart` (13 lines) and `localization_extension.dart` (25 lines) are unused.
  - Merge into `utils/`.
- **Files not imported anywhere in `lib/`** (lines):

| File | Lines |
|---|---|
| `lib/screens/vehicle/screens/vehicle_manage_screen.dart` | 1179 |
| `lib/screens/wallet/screens/withdraw_money_screen.dart` | 437 |
| `lib/core/services/razorpay_payment_service.dart` | 255 (referenced only in commented code) |
| `lib/screens/orders/widgets/home_orders_section.dart` | 204 |
| `lib/screens/kyc/widgets/manual_identity_form.dart` | 201 |
| `lib/screens/trip_module/widgets/razorpay_qr_card.dart` | 172 |
| `lib/screens/driver/screens/driver_profile_screen.dart` | 147 |
| `lib/core/constants/app_strings.dart` | 73 |
| `lib/screens/trip_module/data/delivery_dues.dart` | 64 |

- Commented-out code to remove or restore deliberately:
  - 13 providers in `main.dart:98-110`;
  - 8 routes in `app_pages.dart:48-59`;
  - `HIDDEN(upi)` blocks throughout `post_delivery_payment_screen.dart`;
  - Withdraw buttons (`driver_home_screen.dart:38,1898-1912`; `my_wallet_screen.dart:15,77-84`).
- Out-of-scope features still compiled in and listening: office/home shifting (socket events, `ShiftingDriverProvider`, overlay routing at `driver_request_overlay.dart:217-231,279-300`) and bids/"My Bids".
- Repo hygiene:
  - `design/` (40 MB PNG) and `android/build/reports/problems/problems-report.html` are committed;
  - `README.md` is the Flutter template;
  - `test/` has only `widget_test.dart`;
  - `MainActivity.kt` sits in `kotlin/com/movezo/app/` but declares package `com.movezo.partner`.

---

## 10. Withdrawals and payouts (Phase 1: no partner withdrawals; dues paid in-app with Razorpay)

| ID | Sev | Finding | Evidence |
|---|---|---|---|
| PAY-1 | H | Settings has a "Payouts · Withdrawals, settlements and dues" notification switch | `lib/screens/settings/screens/settings_screen.dart:257-261`; `en.json:1316-1317` |
| PAY-2 | M | Wallet has a "Payout history" row | `lib/screens/wallet/screens/my_wallet_screen.dart:209-216`; `en.json:1250` |
| PAY-3 | M | Transactions has a "Withdrawals" tab | `lib/screens/wallet/screens/transactions_screen.dart:27`; `en.json:1037` |
| PAY-4 | L | `WithdrawMoneyScreen` (437 lines) and `walletWithdrawals` endpoint are still in the code (dead). Withdraw buttons are commented out | `withdraw_money_screen.dart`; `api_endpoints.dart:138`; `my_wallet_screen.dart:77-84`; `driver_home_screen.dart:1898-1912` |
| PAY-5 | M | Payout-account endpoints are placeholders ("TODO(backend): placeholder path", "Proposed backend route (not yet deployed)"). The Profile shows **two** rows that both open `PayoutAccountScreen` ("Bank details" and "Bank & UPI Details · The account for your payouts") | `api_endpoints.dart:93-108`; `profile_screen.dart:273-286,340-358`; `en.json:1860-1861` |
| PAY-6 | OK | Dues payment through Razorpay exists: `walletDuesPayIntent`/`walletDuesVerify` (`api_endpoints.dart:120-121`), "Pay now" in `outstanding_dues_screen.dart:160,322,574`, reached from the Wallet's Outstanding Dues card (`my_wallet_screen.dart:134-152`) | — |

---

## 11. Other notable items

- **HTTP has no timeouts (H)** (`api_service.dart`, see Top-7). Startup wraps resume in 8 s, but a hung Accept keeps `_accepting` true past the offer expiry (`load_offer_popup.dart:103-106`).
- **`TripProvider` shares one `_isLoading` and `_errorMessage` for every action (M)** (`trip_provider.dart:1405-1422`). A spinner or error from one step leaks into another screen, including the offer popup.
- **Trip ETA calls a router every 15 s (M)** with an ever-growing cache (SEC-13).
- **Partner SOS only dials 112 after a confirm (M).** Movezo's SOS API isn't called, so ops gets no alert (`lib/screens/trip_module/widgets/trip_support_actions.dart:48-73`). QA Y6 asks for a Movezo support call.
- **`third_party/flutter_inappwebview_android` is vendored for an AGP 9 ProGuard fix** (`third_party/flutter_inappwebview_android/MOVEZO_PATCH.md`). The project pins AGP 8.11.1 (`android/settings.gradle.kts:22`), so recheck whether the override is still needed.

---

## 12. Phase 3 mapping: QA findings on the partner app

Sources:
- `MovezoApiQA/reports/app-run-2026-11-29/findings.md`: original IDs.
- `MovezoApiQA/reports/figma-comparison/figma-vs-app.md`: its rows have no IDs. They are named `FG-<section>-<screen>`, with the "20 most important" item number in brackets where it applies.

Columns: "Fix" = frontend-fixable? (**yes** / **needs backend** / **needs design asset**). "Fixed in code" means this branch's code already differs from what QA saw on the older build; verify on device. No personal data is reproduced.

### 12.1 App-run findings (29 Nov 2026)

| Finding ID | Short issue | Likely file(s) / widget | Root cause if visible in code | Fix |
|---|---|---|---|---|
| A1 | "You missed this order" within seconds; board still showed 0:25 | `load_offer_popup.dart`, `driver_request_overlay.dart`, `trip_offer_data.dart` | Client caps instant window at 10 s (`trip_offer_data.dart:1005,1014-1018`). Dismiss events aren't matched to loadId (`driver_socket_provider.dart:195-216`, `driver_request_overlay.dart:177-211`) | yes |
| A2 | After Accept stayed on empty job board; trip missing until restart | `active_job_search_screen.dart:236-242`, `active_search_provider.dart:204-206` | Trip screen opens only if the accept reply has `data.tripId`; otherwise silent. Lists refresh unawaited | yes (fallback to `GET /trips/active`) + needs backend (always return tripId) |
| A3 | Fare composition wrong (old caps, flat ₹50) | `payment_fare_card.dart` shows server lines | Server pricing | needs backend |
| A7 | No "Payment collected" step before Start | `loading_checklist_screen.dart`, `post_delivery_payment_screen.dart` | App collects after delivery, and only when `needsPostDeliveryPayment` (`delivery_verification_screen.dart:330-365`) | yes, after product decision on placement |
| A8 | Scooter loading checklist mentions truck, blankets, crew | `loading_checklist_screen.dart:84-150` | Fixed in code: `isTwoWheelerJob` copy and crew skip (`:85-91,118,137`). Depends on `vehicleClass` mapping (`trip_offer_data.dart:190-196`) | yes (verify) |
| A12 | Home "Scanning…" while offline; odd Online Hours / % | `driver_home_screen.dart:1798-1805`, `daily_performance_provider.dart:53-92` | Scanning text fixed in code (`scanning_offline`). Hours and % come from the server dashboard | needs backend (stats); frontend done |
| A13 | Withdraw button, "Payment Methods UPI, Cards…" | `my_wallet_screen.dart`, `settings_screen.dart`, `profile_screen.dart` | Withdraw is commented out now. Payout wording is still in Settings/Wallet/Transactions (PAY-1…PAY-5) | yes |
| A14 | Vehicle "Pending verification" yet job received and accepted | `driver_request_overlay.dart:162-170`, `active_job_search_screen.dart:196-205` | Client gates on `awaitingVehicleVerification` now; the server must refuse too | needs backend (frontend done) |
| A16 | Waiting timer ran on its own at arrival | `pickup_waiting_card_state.dart:21-31` | Card counts from the local `markArrived` time (`trip_provider.dart:1137-1140`), not the detention Start | yes |
| A17 | Delivery OTP fixed 12345 | server; also `delivery_verification_screen.dart:234-251` | Static OTP on Live. App would also auto-use a server-sent OTP (TRIP-9) | needs backend (+ remove auto-use: yes) |
| A18 | "Goods Handling ₹50" on scooter | `payment_fare_card.dart` | Server line | needs backend |
| A19 | Launch offer 25% instead of 20% | display only | Server | needs backend |
| A23 | "Received" records no method, no confirmation | `post_delivery_payment_screen.dart:399-469` | Confirm sheet exists now. POST body is empty, with no cash/UPI choice | yes + needs backend (method field) + needs design asset (DA-39) |
| A24 | Phantom "Dues Payment, Online Payment +₹" credit | `api_wallet_repository.dart` (labels only) | Server ledger entry | needs backend |
| A25 | Today's Earnings stays ₹0 | `daily_performance_provider.dart` | Server dashboard; app reloads every 30 s (`driver_home_screen.dart:88-101`) | needs backend |
| A29 | Scooter unload checklist "transferred from truck" | `delivery_verification_screen.dart:424-440`, `unload_checklist_screen.dart` | Fixed in code: two-wheeler / truck subtitles | yes (verify) |
| X5 | Missed popup for open or already-cancelled orders | as A1 | OFF-1, OFF-2 | yes |
| X6 | After customer cancel, stayed on OTP screen; wrong-OTP message | `trip_flow_lock.dart:69-120`, `trip_provider.dart:1223-1231` | Fixed in code: 10 s poll and cancel check on OTP rejection. Still suppressed if an earlier driver-cancel attempt failed (TRIP-11) | yes |
| X7 | Job silently vanished after customer cancel before arrival | `trip_flow_lock.dart:87-120` | Fixed in code: dialog then Home. Dialog text English-only (OFF-8) | yes |
| X8 | No confirmation after cancelling (Both) | `cancel_job_sheet.dart` (partner side) | Partner shows `cancel_job_done` toast; the customer side isn't in this repo | yes (customer app) |
| X11 | List "Rejected" vs details "Cancelled" | `driver_order.dart:47-55,82-84,120-124` | List label is the raw load `uiStatus`/`status` title-cased; details use the trip status | yes |
| X16 | Today's Earnings 0 → ₹163 after restart | `daily_performance_provider.dart` | Server figure | needs backend |
| Y1 | Partner cancel after arrival cancels the booking; sheet promises "back to Job Board" | `cancel_job_sheet.dart`, `en.json:1623` | Server behaviour; app copy promises re-release | needs backend (+ copy yes) |
| Y2 | No cancel reason asked | `cancel_job_sheet.dart:16-24,295-317`, `trip_provider.dart:961-967` | Fixed in code: reasons asked. **Not sent**: endpoint is bodyless | needs backend (accept reason) + yes (send it) |
| Y3 | No cancellation amount shown | `cancel_job_sheet.dart:177-260` | Shows amounts only if the offer carries `driverCancellationPenalty`, else generic text. "Reward points" row (OFF-10) | needs backend (amount) + yes |
| Y4 | 60-min suspension after cancel | `driver_home_provider.dart:115-157`, `active_search_provider.dart:72-86` | App follows server `rideSuspendedUntil` | needs backend (owner Q6) |
| Y5 | Unknown whether cancel charge applied | — | Server | needs backend |
| Y6 | After start, only SOS; no Movezo support call | `trip_support_actions.dart:48-73` | SOS dials 112 only; no support number or SOS API | yes (+ support number) |
| Y7 | Phantom dues credit (= A24) | — | Server | needs backend |
| Y8 | Today's Earnings jumped | — | Server | needs backend |
| M5 | No multi-stop on partner side | `live_tracking_screen.dart:58-100`, `trip_provider.dart:686-799`, `load_offer_popup.dart:231-234` | In code now: stops card, per-stop arrive/complete, drop locked until stops done. Depends on `GET /trips/{id}` returning stops. No per-stop OTP (`completeStop` sends photo only, `:762-789`) | yes (verify) + needs backend (per-stop OTP) |
| M6 | Customer charged for unserved stops | — | Server | needs backend |
| M8 | Re-offered job; first Accept didn't stick | `active_job_search_screen.dart:226-227`, `active_search_provider.dart:183` | Second tap silently ignored while busy (OFF-6); server re-offer | yes (feedback) + needs backend |
| M9 | Exact vehicle-type matching | — | Dispatch | needs backend |
| M10 | Vehicle reads "Two Wheeler EV, 2 Wheeler · Petrol" | `vehicle_list_screen.dart` | Fuel comes from the saved vehicle record | needs backend (data) / yes (hide fuel for EV) |
| M11 | Test device drops ADB | — | Not an app bug | — |
| F5 | Builds all report 1.0.0 (1) | `pubspec.yaml:19` | Version never bumped | yes |
| S2 | Scheduled booking behaves as instant on partner side | `driver_home_screen.dart:477-490,539-558`, `trip_offer_data.dart` (`isScheduled`) | App routes on `isScheduled`/`scheduledAt` from payload; server sends instant / no slot (S8) | needs backend |
| S3 | "Arrived at pickup" allowed hours before slot | `arrival_gate.dart:31-35,189-193`, `pickup_direction_screen.dart:83` | Gate exists in code but needs `scheduledAt`, which the server omits | needs backend (frontend done) |
| S5 | Drop arrival refused at 352 m though text says 500 m | `arrival_gate.dart:40-42` | Branch radius is **150 m** for pickup and drop (copy now says 150), stricter than the server's 500 m, so 352 m is still refused | yes (align to one policy number, ideally from server) |
| S7 | Refused at 211 m; distance didn't update | `arrival_gate.dart:41-48,88-109,156,168-183` | Same radius. Fixes worse than 100 m accuracy are dropped, keeping a stale fix | yes |
| S10 | ePOD "Optional" but required; Complete slider fails silently | `delivery_verification_screen.dart:195-223`, `en.json:1600,1853` | Fixed in code: ≥1 photo required with message, label "Required" | yes (verify) |
| S13 | Today's Earnings stuck | — | Server | needs backend |
| D1 | Order never reached the nearby partner's board | — | Dispatch settings not on Live (P3) | needs backend |
| D2 | Missed order never returns to available | — | Dispatch | needs backend |
| D3 | Missed popup while locked; "Try a bigger radius" with no control | `driver_request_overlay.dart:202-206`; `en.json:1460` | Overlay path doesn't check lifecycle (OFF-3). Empty-state copy now "We'll keep scanning…"; radius is automatic per vehicle (`active_search_provider.dart:120-135`) | yes |
| D5 | Two-wheeler category matching | — | Dispatch | needs backend |
| T1 | Call button on Direction to Pick-up did nothing | `customer_dialer.dart:15-57` | Uses the payload phone, else `POST /trips/{id}/call`, snackbar on failure. If both are empty the call fails | needs backend (phone in payload) / yes (verify) |
| T3 | Raw "TimeoutException…" in Trip Chat | `trip_chat_provider.dart:43,59-62,168-176` | Fixed in code for timeouts. Other errors still raw (ERR-4) | yes |
| T12 | Customer's real number dialled (no masking) | `customer_dialer.dart:10-14` | By design: plain dialler | needs backend (masked calling) |
| T13 | 3-min wait timer and "compensation" before arrival | `cant_reach_customer_sheet.dart:10-14` | Fixed in code: timer and compensation removed. Unused key `ui_you_will_get_compensation_for_waiting_time` remains (`ui_text_keys.dart:790`) | yes (verify) |
| T16 | Wallet ₹0, negative dues hidden | `my_wallet_screen.dart:134-152`, `api_wallet_repository.dart` | Card shows only if `summary.outstanding > 0`, from server summary | needs backend |
| T17 | Payment screen "Total Time 2 min" for a 25 min job | `payment_trip_card.dart:85-102` | `acceptedAt ?? startedAt` → `completedAt`; `completedAt` can be the ePOD GPS fix time (`trip_provider.dart:883-884`) | yes (+ backend times) |
| T18 | SOS tile right under "Unable to Verify?" and beside Cancel | `trip_support_actions.dart:177-209` | Layout; the partner SOS has a confirm dialog (`:48-73`) | needs design asset |

### 12.2 Figma comparison (partner rows)

| Finding ID | Short issue | Likely file(s) / widget | Root cause if visible in code | Fix |
|---|---|---|---|---|
| FG-1b-home [4.12, 4.19] | No Activity tabs/job cards on Home; extra Refer & Earn card; no amber On-a-job state | `driver_home_screen.dart`, `driver_availability.dart:17-25` | `onJob` state exists in code; depends on loaded orders (TRIP-5) | yes / needs design asset (decide reference) |
| FG-1b-profile [4.4, 4.10] | Old section layout; "Payment Methods" customer wording; version row | `profile_screen.dart:273-358` | Two rows open the same `PayoutAccountScreen` | yes |
| FG-1b-offer-popup [4.5, 4.8] | Compact card, no 30 s ring, no earnings split, Skip chip, raw "Load offer not found" | `load_offer_popup.dart:179-180,284-317`, `trip_offer_data.dart:1005` | 10 s cap; raw `socket.errorMessage` from GET offer (`driver_socket_provider.dart:365-366`) | yes + needs backend (pickup/drop earnings) + needs design asset |
| FG-1b-gstin | Add GSTIN sheet uses customer wording | `profile_screen.dart` `_showAddGstin`, `en.json:234` | Copy | yes |
| FG-1b-business-details | No business type chips; "Verify GSTIN with Surepass" | `business_details_screen.dart`, `en.json:63` | Old design; vendor name in copy | yes |
| FG-1b-bank-details / payment-methods [4.10] | Old Bank/UPI tabs, "Primary payout" | `lib/screens/payout/screens/payout_account_screen.dart` | Built from old design; payout endpoints placeholders (PAY-5) | yes + needs backend |
| FG-1b-vehicles | Name-first card, EV + Petrol | `vehicle_list_screen.dart` | Data plus old layout | yes / needs backend (data) |
| FG-1b-language | Flag cards instead of native-script radio list | `language_screen.dart` | Old design | yes |
| FG-1b-saved-addresses | Raw "add_address" key; no partner design | `saved_addresses_screen.dart:137`, `saved_addresses_provider.dart:9` | Missing key (ERR-5); sample data (DATA-1) | yes (hide row or wire API) |
| FG-1b-settings [4.10] | "Payouts · Withdrawals…" switch; Promotions; job updates can be off; Flex link name | `settings_screen.dart:257-261,316-322` | PAY-1 | yes |
| FG-1b-help-support | Single document link; no topics, chat, call | `lib/screens/settings/screens/help_support_screen.dart` | Content from server topics | needs backend + needs design asset |
| FG-1b-wallet [4.10] | Old card; dues card without Pay now; "Payout history" | `my_wallet_screen.dart:134-152,209-216` | Pay now is one level down (`outstanding_dues_screen.dart:160`); PAY-2 | yes |
| FG-1b-notifications [4.5] | "Required role: shipper", list never loads | `notifications_screen.dart:85-87`, `notification_repository.dart:30` | `/notifications` refuses driver role; app shows raw message | needs backend (+ friendly error: yes) |
| FG-1b-orders-all | "My Orders" title, My Bids tab, no Cancelled tab, "Rejected" | `driver_orders_screen.dart`, `order_tabs.dart`, `driver_order.dart:120-124` | Old Activity Box design; ERR-6 | yes |
| FG-1b-orders-upcoming | Upcoming shows finished orders; no countdown | `order_tabs.dart` | Grouping uses server lists; needs device check | yes (verify) |
| FG-1b-order-detail | No "You earned", no payment method | `order_details_screen.dart` | Partner net and method not in payload | needs backend + needs design asset |
| FG-1d-job-board [4.8] | No earnings on card; no radius chip | `active_job_search_screen.dart` | Earnings not shown; radius auto | needs backend (earnings field) + yes |
| FG-1d-direction-to-pickup | Button instead of slider; crew instructions on 2W; no scheduled slot | `pickup_direction_screen.dart:79-185` | `TripPrimaryButton` used; slot card only when `isScheduled` | yes |
| FG-1d-cant-reach [4.6] | Timer and compensation | `cant_reach_customer_sheet.dart` | Fixed in code (T13) | yes (verify) |
| FG-1d-verify-otp [4.11] | 5 digits vs 4; SOS and Cancel tiles; "compensation for waiting" card | `pickup_otp_screen.dart`, `trip_provider.dart:1204` | OTP length enforced as 5 (server-defined) | needs backend (length decision) + needs design asset |
| FG-1d-loading-checklist [4.17] | Generic 4 ticks on scooter | `loading_checklist_screen.dart` | See A8 | yes |
| FG-1d-trip-to-drop | Long page vs compact sheet; Share Tracking has no design | `live_tracking_screen.dart` | Layout | needs design asset |
| FG-1d-delivery-otp | OTP on tracking page; 5 digits | `receiver_verification_screen.dart` | Layout | needs design asset |
| FG-1d-epod [4.17] | "Optional" though required; no signature step | `delivery_verification_screen.dart` | Fixed in code (S10); signature field TODO(backend) | yes + needs backend |
| FG-1d-collect-payment [4.9] | No Cash/UPI choice | `post_delivery_payment_screen.dart` | A23 | yes + needs backend + needs design asset |
| FG-1d-after-delivery [4.19] | No "Delivery complete · You earned" | `delivery_verification_screen.dart:345-365`, `post_delivery_payment_screen.dart:493-502` | Earnings screen only when nothing to collect; payment goes straight Home | yes |
| FG-1d-home-after-accept [4.19] | Home still "Online / Scanning" after accept | `driver_availability.dart`, `driver_home_screen.dart` | `onJob` needs loaded lists (accept path refreshes unawaited) | yes |
| FG-1d-partner-cancel [4.18] | No reasons or amounts; "reward points" | `cancel_job_sheet.dart` | Y2, Y3, OFF-10 | yes + needs backend |
| FG-1d-suspended | "rides" instead of jobs | `en.json:1725` | Copy | yes |
| FG-1d-customer-cancelled [4.19] | No "Customer cancelled · No penalty" state | `trip_flow_lock.dart:87-120` | Plain English dialog now | yes + needs design asset |
| FG-1d-trip-chat [4.5] | Raw TimeoutException | `trip_chat_provider.dart` | T3 | yes |
| FG-4.15 | Partner gets no scheduled request or reminder | `driver_home_screen.dart:477-490`, `scheduled_job_reminders.dart` | Built; needs `isScheduled`/`scheduledAt` from server (S2) | needs backend |

---

## 13. Top 10 frontend fixes by impact

1. **Keep the active job across session expiry.** Add a refresh-token flow, stop `clearSession` from wiping trip and payment keys on 401, and derive "collect payment" from the server trip, not prefs only (SEC-6, SEC-7, TRIP-1, TRIP-2).
2. **Post trip GPS whenever a trip is live**, independent of the online switch, and make `hasLiveJob` fall back to `TripProvider.activeTrip` and prefs when lists fail (TRIP-4, TRIP-5).
3. **Match offer dismissals to the shown loadId**, use the server's response window instead of the 10 s cap, and check lifecycle before "missed" (OFF-1, OFF-2, OFF-3; QA A1, X5, D3).
4. **Release signing config** and move the Maps key to `--dart-define`/`local.properties` with API restrictions. Proxy Directions through the backend (SEC-1, SEC-2, SEC-13).
5. **Add request timeouts and idempotent retries** for Accept, Arrived, Start, Complete and Received ("already done" = success) (section 4, Top-7).
6. **Stop auto-verifying any delivery OTP from the payload** and stop storing it; require entry on the receiver screen (TRIP-9, SEC-12).
7. **Rewrite Flex 15 to the owner rules**: reservation and wait timer from `flex.*` events, ₹15 wait-pay line, normal-fare copy, translations (FLEX-1…FLEX-4, FLEX-7).
8. **Job Board accept**: open the trip from `GET /trips/active` when the reply lacks `tripId`, and tell the driver when a second Accept is ignored (OFF-5, OFF-6; QA A2, M8).
9. **Remove the payout and withdrawal surface** (Settings switch, Payout history, Withdrawals tab, dead `WithdrawMoneyScreen`, duplicate Bank rows), and hide or wire Saved Addresses (PAY-1…PAY-5, DATA-1, ERR-5).
10. **Remove release `debugPrint` payload dumps and the debug token print**, set `debugPrint` to a no-op in release, and map server errors to translated messages (SEC-9, SEC-10, ERR-1…ERR-3).

# Backend API gaps — proposed contracts

Status: **proposals for the backend team, not existing endpoints.** Found while testing the customer app (`com.movezo.app`) and partner app (`com.movezo.partner`) against Live (`https://api.movezo.in`, Swagger snapshot 30 Nov 2026, 468 paths) on two Android phones. Field names below follow the shapes the apps already parse; the backend team owns the final contract.

Each gap lists the evidence from the 30 Nov device run (`MovezoApiQA/reports/device-2026-11-30/results.md`, IDs D-xx).

---

## G-1 Document the refresh-token request

- **Feature:** keep users signed in when the access token expires.
- **Today:** `POST /api/v2/auth/refresh` and `POST /api/v3/auth/refresh` are in Swagger with no request body and no response schema. Both apps now call them (branches of 30 Nov) and send the refresh token **both** as `Authorization: Bearer <refreshToken>` and as `{"refreshToken": "..."}`. Live answered **201** and returned a new token pair (D-04 customer, D-06 partner).
- **Needed:** document which of the two the server reads, the response shape, refresh-token rotation, and the error code for an expired/revoked refresh token, so the apps can send only one.
- **Proposed:**
  - Request: `POST /api/v{2|3}/auth/refresh`, body `{"refreshToken": "<jwt>"}`, no access token required.
  - 201 response: `{"status":true,"data":{"accessToken":"…","refreshToken":"…","expiresIn":900}}`.
  - 401 response: `{"status":false,"error":{"code":"REFRESH_TOKEN_INVALID","message":"…"}}`.
- **Idempotency:** a refresh token reused after rotation should return 401, never a second pair.
- **Acceptance:** Swagger shows the body and responses; both apps' tests (`api_service_refresh_test.dart`) still pass with the Bearer duplicate removed.

## G-2 Customer: list my open bookings (searching for a driver)

- **Feature:** after an app restart, show and cancel a booking that is still searching (QA M7/X9/D4).
- **Today:** trips exist only after a partner accepts. `GET /api/v2/trips/active` and `/trips/history` never return a load that is `searching_driver`. The customer app now remembers load IDs on the phone and checks `GET /api/v2/loads/{id}` (D-11, D-13), so a booking made on **another phone** (or after reinstall without backup) is still invisible.
- **Proposed:** `GET /api/v2/loads/mine?status=searching_driver,scheduled&limit=5` (customer token).
  - 200: `{"status":true,"data":[{"id":183,"status":"searching_driver","type":"instant","vehicleClass":"two_wheeler_scooter","createdAt":"…","searchExpiresAt":"…","fare":{"amount":168,"currency":"INR","unit":"major"},"route":{"pickup":{…},"drop":{…}}}],"meta":{"total":1}}`
  - Customer sees only own loads (403/empty otherwise).
- **Customer impact:** Home card works for every booking. **Admin impact:** fewer stuck searches (loads #166, #167, #174, #177 stayed searching in earlier tests).
- **Acceptance:** a load created on phone A appears on phone B for the same customer until accepted, cancelled or expired.

## G-3 Customer: fetch the delivery (drop) OTP again

- **Feature:** the receiver/customer must give the drop OTP to the partner.
- **Today:** the customer app receives it only from the socket event `delivery:otp`, sent once when the partner arrives at the drop. If the app is opened after that, the OTP shows `-----` and cannot be fetched (D-29). Pickup has `POST /api/v2/trips/{tripId}/otp/pickup`; drop has nothing for customers.
- **Proposed:** `GET /api/v2/trips/{tripId}/otp/delivery` (customer token, trip owner only, only while status is `reached_destination`/`arrived_at_drop`).
  - 200: `{"status":true,"data":{"tripId":40,"otp":"•••••","expiresAt":"…"}}`
  - 409 when the partner has not arrived; 404 when the trip is not the caller's.
- **Security:** never return it to the partner; rate-limit; audit-log reads.
- **Acceptance:** customer reopens Live Tracking after the partner arrives and sees the OTP without the partner pressing Send Again.

## G-4 Final fare after completion differs from the fare collected

- **Feature:** one amount everywhere: quote, Payment screen, collected cash, invoice, earnings.
- **Today (D-41):** ORD-184 (trip 40) was quoted and collected at **₹159** (Trip fare 150.69, Movezo fee 7.05, GST 1.26). After completion the partner's order history returns `totalAmount: 163` with `distance_fare` **5858** (paise, while the other lines are rupees), `platform_fee` 7.32, `platform_fee_gst` 1.31 and a `fare_adjustment` line.
- **Needed:** decide whether completion re-prices (actual distance) or keeps the accepted quote. Owner rule: the customer pays the shown fare directly to the partner (Phase 1). If re-pricing is allowed, the Payment screen must show the re-priced amount **before** "Received".
- **Also:** use one unit per breakdown (all rupees or all paise with `unit`).
- **Acceptance:** for a completed trip, `GET /api/v3/loads/history`, `GET /api/v2/trips/{id}`, the invoice and the payout ledger return the same total as the Payment screen.

## G-5 Do not offer jobs to unverified vehicles

- **Today (D-07):** partner Rajat's only vehicle has `rcVerified:false, rcVerificationStatus:"pending"`, yet Live sent him load 183 (socket `load:offer`, FCM, `GET /v3/loads/183/offer` 200). The app hides it, so a real partner sees nothing and the load waits.
- **Needed:** dispatch filters on a verified, active vehicle of a compatible class. Optionally return `403 VEHICLE_NOT_VERIFIED` from `/loads/{id}/offer` and `/accept`.
- **Acceptance:** an unverified partner never receives `load:offer`.

## G-6 Offer response window

- **Today (D-15):** the server sets `expiresAt` 60 s after `offeredAt`; the partner app caps the popup at 10 s (`TripOfferData.newRequestResponseSeconds`). The owner should confirm the intended window; the app should then use the server value.
- **Proposed:** add `offer.responseSeconds` (int) to `load:offer` and `GET /v3/loads/{id}/offer`; the app shows exactly that.

## G-7 Dispatch configuration (hexagonal zones, two-wheeler matching)

- **Today:** dispatch settings and surge endpoints returned 404 on Live in the 29 Nov audit; owner rules (missed orders stay available + next hex zone/inbox; any two-wheeler serves a two-wheeler booking; no customer cancel after arrival) cannot be checked or configured from admin.
- **Proposed:** `GET/PUT /api/v1/admin/dispatch/settings` with `{ringExpansionSeconds, maxRings, offerResponseSeconds, vehicleCompatibility: {"two_wheeler":["two_wheeler_scooter","two_wheeler_ev"]}}`; admin only; audit-logged.

## G-8 Google API keys locked to one developer's signing key

- **Today (D-09, D-21):** Places, Routes and Maps calls return **403 PERMISSION_DENIED** for any build not signed with the original developer's debug key. Builds from any other machine (CI, QA, a second developer) cannot search addresses, and the customer sees the raw error text.
- **Needed:** add each team signing certificate (and the Play App Signing certificate) to the key restrictions, or proxy Places/Routes through the backend. QA Mac debug key SHA-1: `E7:F2:56:90:15:3D:E8:6C:DF:34:BE:F7:23:13:7B:9D:3F:C0:F1:21`.
- **Also:** move keys out of source (`google_places_service.dart`, `road_route_service.dart`, `AndroidManifest.xml`) into build config.

## G-3 addendum (30 Nov evening)

On arrival at the drop the server sent **no** `delivery:otp` to the customer socket (connected and receiving `trip:location`/`eta:update`). It arrived only after the partner called `POST /api/v3/trips/{id}/epod/otp/resend` (D-63). Emit `delivery:otp {tripId, otp}` to the customer when the trip reaches the drop, in addition to SMS.

## G-9 Partner order queue near the drop (owner item 5)

- **Rule:** within 100 m of the drop on an active trip the partner starts receiving new orders; an accepted one waits in a queue and becomes the active trip as soon as the current one completes. The partner can cancel a queued order with no suspension or penalty.
- **Today:** one active trip only (`GET /v3/trips/active`); `POST /v3/loads/{id}/accept` → 200 or 409; `POST /v3/trips/{id}/cancel` suspends ride discovery for one hour; instant offers are paused on a job. The app already has texts `load_queued` / `trip_next_activated` but no event carries them.
- **Proposed:**
  - Dispatch: a partner whose active trip is `in_transit`/`arrived_drop` and within 100 m of the drop is eligible; offers carry `queueEligible: true`.
  - `POST /api/v3/loads/{id}/accept` `{vehicleId, queue: true}` → 200 `{status:"queued", queuedBehindTripId, position:1}`; 409 `QUEUE_NOT_ELIGIBLE` / `QUEUE_FULL` (max 1).
  - `GET /api/v3/trips/active` adds `queuedTrip: {tripId, loadId, pickup, drop, fare, status:"queued"} | null`.
  - On complete of the current trip the server activates the queued one: socket `trip:next_activated {tripId}` to the partner, `driver:assigned` to its customer; `load:queued {loadId, tripId}` on queue accept.
  - `POST /api/v3/trips/{id}/queue/cancel {reason?}` only while `queued`: 200 `{status:"cancelled", penalty:false}`, no suspension, no strike; the load returns to dispatch.
- **Customer impact:** the queued customer sees "Partner assigned — finishing a delivery nearby" with ETA after the current drop.

## G-10 OTP optional per booking (owner item 6)

- **Rule:** while booking, the customer chooses With OTP or Without OTP; without OTP no OTP screen appears for pickup or drop.
- **Today:** `pickupOtpRequired` / `deliveryOtpRequired` appear only in socket payloads, decided by the server; no input in estimate, CreateLoadDto, ChooseVehicleDto or admin. The partner app ignores both and always shows the OTP screens.
- **Proposed:** add `pickupOtpRequired?: boolean`, `deliveryOtpRequired?: boolean` (default true) to the estimate, CreateLoadDto and ChooseVehicleDto; store on the load; return on `/trips/active`, `/loads/{id}/offer`, `driver:assigned`, `trip:status`; when false the server accepts `picked` without `/otp/pickup` and `/epod` without `deliveryOtp`. Optional admin defaults `GET/PATCH /api/v1/admin/settings/otp {pickupOtpDefault, deliveryOtpDefault, customerCanOptOut}`.
- **Frontend once available:** customer toggle on Add More Details; partner skips PickupOtpScreen and ReceiverVerificationScreen when the flags are false.
- **Frontend built (30 Nov):** the partner app now skips the pickup OTP screen and the receiver OTP when the trip carries an explicit false (missing = required). The customer switch exists behind `OTP_CHOICE`; Live's estimate rejects both fields today with `400 VALIDATION_ERROR` ("property pickupOtpRequired should not exist", device test 30 Nov).

## G-11 Goods handling only for fragile / documents (owner item 11)

- **Rule:** the ₹50 Goods Handling applies only when the customer marks fragile items (or important documents); the customer sees why; the partner earns the extra ₹50.
- **Today:** a fixed `preservedExistingExtrasPaise 5000` is added to every booking (trucks too); `PricingRateItemDto` and goods types have no handling field; no admin screen.
- **Proposed:** goods types get `{handlingChargeInr, isFragile}` (admin POST/PATCH `/api/v1/admin/goods-types`, returned on `GET /api/v2/goods-types`); `PricingRateItemDto.fragileHandlingFee`; the estimate adds `fragileHandlingCharge` only when `fragileItems=true` and `goodsHandlingCharge` from the goods type, each with a `reason` string; remove the fixed extra; the partner breakdown shows the same line as earning.

## G-12 Missed offers on the Job Board

`POST /api/v3/loads/189/accept` returned 409 "This load offer is no longer available" while the Job Board (`/loads/active-search`) still listed load 189 (D-57). Owner rule: missed orders stay available. Either keep the load acceptable from the board until it is assigned, or stop listing it.

## G-13 Scheduled bookings are priced and dispatched as instant

- **Rule (C-06 v1.3, spec v1.3):** scheduled pickup in 2-hour slots 8 AM–8 PM, ≥60 min ahead, ≤7 days; pickup charge is half the base fare; the job goes to partners as a scheduled job (Job Board → Scheduled) and is assigned before the slot.
- **Today (D-74, D-75):** the estimate with `scheduledAt` returns `fareMode:"instant"` and the instant total, although `modes.scheduled` is calculated (₹25 less for a 2-wheeler). `POST /api/v2/loads/choose-vehicle` (`{estimateId, vehicleClass, paymentMethod, searchRadiusKm}`) has no schedule field, and the created load is `searching_driver` with the 3-minute instant search, so a partner could be sent now for tomorrow's slot.
- **Proposed:** when the estimate has `scheduledAt`, return `fareMode:"scheduled"` and `total` from that mode; `choose-vehicle` keeps the estimate's `scheduledAt` (or accepts `scheduledAt`) and creates the load with `status:"scheduled"`, listed by `GET /api/v3/loads/active-search` as `isFutureJob:true`; return `scheduledAt` and `slotEnd` on `GET /api/v2/loads/{id}`; no instant search for scheduled loads.
- **Frontend after the fix:** a "Booked for Tue 1 Dec, 10 AM–12 PM" confirmation instead of the search screen, and a scheduled card on Home (Figma CA-128).

## G-14 Flex 15 on the server still follows the old rules

- **Owner rules (28 Nov):** normal fare, no saving, no referral unlock, no monthly limit; partners opt in to the partner rules; ₹15 wait pay.
- **Today (D-69, D-71, D-72):** customer eligibility still requires `three_successful_referrals_required`, is locked by `flex15_expired_or_not_activated`, a disabled zone, `vehicle_not_supported` and `parcel_size_not_supported`; quotes still price `modes.flex15` at a 30% saving; `GET /api/v3/driver/flex/terms` returns `available:false, partnerRulesVersion:null` (partner rules not published).
- **Needed:** drop the referral and activation locks; enable a Flex zone for Gandhinagar/Ahmedabad (admin `/api/v1/admin/flex15/zones`); allow all two-wheeler classes and parcel sizes up to 20 kg; price `modes.flex15` equal to instant; publish the partner Flex rules document so partners can opt in. These are Live configuration changes for the owner/backend team.

## G-15 Legal documents to publish and an admin-panel bug (audit 30 Nov)

Full table: `MovezoApiQA/reports/legal-audit-2026-11-30.md`.

- **Live today:** `/api/v2/terms-and-conditions` → customer Terms of Use v1.9 (22 policies as schedules); `/api/v2/privacy-policy` → customer policy v1.2; `/api/v3/privacy-policy` → Partner Privacy Notice v1.4; `/api/v3/legal-documents` has only `flex-15` (O-05 v1.6) — every other slug returns 404.
- **Publish (admin › Legal documents):** customer `prohibited-goods`, `cancellation`, `refund`, `grievance`, `payments`, `refer-and-earn`; partner `partner-terms`, `partner-grievance`, `partner-rewards`, `partner-cancellation`, `partner-payouts`, `partner-code-of-conduct`, `goods-acceptance`, `partner-loss-recovery`, `partner-suspension`, `anti-circumvention`; new `partner-flex-rules` (audience partner) so partners can opt in to Flex 15 (see G-14).
- **Fix:** `flex-15` title/description still say "Wait & Save … save 10%, or up to 30%" while the content says normal fare.
- **Public route:** `GET /api/v3/terms-and-conditions` needs a token, so the Partner Agreement cannot open from partner sign-up (before OTP). Make it public or publish `partner-terms`.
- **Admin panel bug:** App Terms / Privacy / Help pages ignore audience; activating one record deactivates the other app's (editing the customer Terms switches off the Partner Agreement): `MovezoSuperAdmin/src/pages/legal/LegalContentPage.tsx:186-199`, `src/api/privacyPolicy.ts:81-93`; payloads have no audience (`legalContent.ts:25-29`, `privacyPolicy.ts:28-33`).
- **Consent not recorded:** neither app records sign-up or booking consent (`termsAccepted: true` is hard-coded in the estimate). Use `POST /api/v3/users/me/legal-acceptances` (and a v2 equivalent for customers) with slug + version.
- **Referral reward:** `GET /api/v2/referrals/me` returns `rewardAmount: 250` for customers; the customer offer is ₹10 in Movezo Credits per referred friend.

## G-16 Customer referrals counted too early and paid at the partner rate

- **Owner rules:** a customer referral counts (and earns ₹10 Movezo Credits, max 10 a month) only when the friend's first paid delivery is completed; 3 successful referrals unlock Flex 15 (confirmed 30 Nov); no self-referral.
- **Live (D-79, D-80):** three friends who only signed up with code RQYU834 — on the same phone as the referrer — gave `successfulReferrals: 3`, `pendingReferrals: 0`, `totalRewardsEarned: 750` (`rewardAmount: 250`).
- **Needed:** a referral is `pending` at sign-up and becomes `successful` on the friend's first completed paid delivery; customer reward ₹10 credits (cap 10/month); reject or hold referrals from the referrer's own device/phone; return `pendingReferrals` accordingly. The Flex unlock should use the successful count.
- **Flex after unlock (D-81):** still locked by zone disabled, vehicle_not_supported, parcel_size_not_supported → enable a Flex zone and two-wheeler classes ≤20 kg in admin (see G-14).

## G-17 Two-wheeler dispatch: Bike / Scooter for customers, any two-wheeler partner

- **Owner rule (30 Nov 2026):** the customer chooses only Bike or Scooter. Every verified two-wheeler partner (bike, scooter or EV) gets every two-wheeler order, whatever the customer picked.
- **Today:** since about 17:30 on 30 Nov the estimate lists `two_wheeler_petrol` and `two_wheeler_scooter` but not `two_wheeler_ev` (`/v3/vehicle-types` still shows it active). Loads are offered only to partners with the exact `vehicleClass`: bookings #206 (petrol) and #207 (scooter) reached no partner, because the only verified test partner is `two_wheeler_ev` (its record says fuelType Petrol).
- **Proposed:** treat all `two_wheeler_*` classes as one dispatch group in offer matching and the Job Board; keep the quoted class only for the fare. Fix vehicle records whose class and fuel type disagree.
- **Frontend:** the customer app shows two-wheelers as Bike or Scooter and hides an EV quote when a petrol bike is quoted. The partner app needs no change.

# Device results — 30 Nov 2026 (branch builds)

Builds: customer `feature/movezo-complete-engineering-audit` @ 9c4877d, partner `feature/movezo-partner-complete-engineering-audit` @ 951b956, Flutter 3.44.9 debug, signed with this Mac's debug key.
Phones: Samsung S10 SM-G973W (Android 12) customer, 192.168.31.227:5555 · OnePlus 7T HD1901 (Android 12) partner, 192.168.31.157:5555.

| # | Test | Result | Evidence |
|---|---|---|---|
| D-01 | Installed apps' signing key vs this Mac | Installed apps signed with the developer's own debug key (SHA-256 85db7d85…); this Mac 8f540d0e… → no in-place update possible; reinstalled with owner approval | apksigner output |
| D-02 | Customer reinstall: data restored by Android backup | Opened signed in after uninstall + install: `allowBackup` not set, so tokens come back from the cloud backup | c01-after-install.small.png |
| D-03 | Customer cold start: token in logcat | PASS — no access token in logcat (old build printed it on every start) | logcat grep = 0 |
| D-04 | Customer expired access token → refresh | PASS — 401 on /config/devices → POST /api/v2/auth/refresh HTTP 201 → request resent 201 → Home loads (7 calls 200), no Session expired dialog, new token saved | logcat, c02-after-token-refresh.small.png |
| D-05 | Customer cold start time | Not measured reliably (log markers not precise enough); code waits 1.2 s minimum instead of 5 s | — |
| D-06 | Partner expired access token → refresh | PASS — two concurrent 401s (/trips/active, /users/me/device) shared ONE POST /api/v3/auth/refresh (HTTP 201); both resent OK; no logout | logcat |
| D-07 | Partner offer to unverified vehicle (Rajat, two_wheeler_scooter, rcVerified=false / pending) | Server SENDS the offer (socket load:offer + FCM + GET /loads/183/offer 200); app correctly hides it. Partner Home still says "Scanning for nearby requests" — misleading | p01, p02, p03, logcat |
| D-08 | Customer Find Driver tapped 3× in ~0.3 s | PASS — one POST /loads/choose-vehicle, one booking (Trip #183) | logcat, c04 |
| D-09 | Places search on a build not signed with the developer key | FAIL (config) — places.googleapis.com 403 PERMISSION_DENIED; key restricted to developer's SHA-1. Customer message wrongly blames internet | logcat |
| D-10 | Search window expiry (3 min) | Shows "Taking a little longer" with Cancel Trip / Search again; the line "No driver has accepted yet" is printed twice | c05 |
| D-11 | Searching booking after app restart (old behaviour, branch @9c4877d) | FAIL — #183 absent from Home and My Orders; could not be cancelled (QA M7/X9) | c06, c07 |
| D-12 | In-place update customer 9c4877d → a299864 | PASS — `adb install -r`, session kept, no sign-in | dumpsys lastUpdateTime |
| D-13 | Searching booking after restart (fix a299864) | PASS — Home card "Still looking for a driver · Order #183"; Cancel → confirm → POST /loads/183/cancel 201 → card gone | c08, c09 |

## Full delivery ORD-184 (trip 40) — S10 customer (branch a299864) ↔ OnePlus partner Harsh (branch 9e95318), Two Wheeler Ev, 9.79 km, ₹159

| # | Step | Result | Evidence |
|---|---|---|---|
| D-14 | Partner in-place update (Harsh signed in) | PASS — session kept | ui dump |
| D-15 | Offer popup | Shown 15:03:45, auto-closed 15:03:55 (10 s client cap) although server window was 60 s (expiresAt) | logcat |
| D-16 | Missed order on Job Board → Accept | PASS — Available Now (1), Accept 200 | p05 |
| D-17 | Customer sees assignment | PASS — "Driver assigned" | c10 |
| D-18 | Update in place after accept | PASS — reopens Direction to Pick-up | p06 |
| D-19 | Arrive at pickup | PASS — status 201 (button, not swipe) | p07 |
| D-20 | Customer cancel after arrival | PASS — no Cancel offered | c11 |
| D-21 | Customer tracking shows raw "Google Routes 403: PERMISSION_DENIED…" | Debug builds only (`kDebugMode` overlay in `live_tracking_screen.dart`); release customers do not see it. Underlying cause is G-8 | c11 |
| D-22 | Update in place after arrival | PASS — Verify Trip, waiting timer continues | ui dump |
| D-23 | Pickup OTP entry | PASS (201); typing fast into the auto-advancing boxes dropped a digit | logcat |
| D-24 | Update in place after pickup OTP | PASS — Loading Checklist | p08 |
| D-25 | Start trip; update in place + force-stop + Back in transit | PASS — trip restored each time; Back does not leave | ui dumps |
| D-26 | Customer Home after restart during trip | PASS — Active Orders ORD-184 In Transit, Call + Chat | c12 |
| D-27 | Arrive at drop (mock GPS) | PASS — after the app received the mock fused location; 150 m guard shown correctly when 9.8 km away | ui dumps |
| D-28 | Update in place at drop | PASS | ui dump |
| D-29 | Customer drop OTP after reopening tracking | FAIL — shows "-----": OTP only arrives via one-time socket `delivery:otp`; no customer REST endpoint. Partner "Send Again!" (POST /v3/trips/40/epod/otp/resend 201, sentToCustomer) made it appear | c-screens |
| D-30 | "Send Again!" link not exposed to accessibility (uiautomator) | Minor a11y | p10 crop |
| D-31 | Drop OTP verify | PASS — 201 | logcat |
| D-32 | Update in place after drop OTP | PASS — Delivery Verification | ui dump |
| D-33 | Update in place before Complete | PARTIAL — step restored, but chosen photo and unload checklist ticks lost | p12, p13 |
| D-34 | ePOD photo may be picked from Gallery | Risk — old photos can be used as proof | ui dump |
| D-35 | After update the app re-sent the stored drop OTP by itself (epod/otp 201) | Risk — delivery OTP kept on device | logcat |
| D-36 | Complete delivery | PASS — epod 201, complete 201, Payment ₹159 | p14 |
| D-37 | Payment screen after update + force-stop | PASS | ui dump |
| D-38 | Session expiry on Payment screen (both tokens broken) | PASS (fix) — refresh 401 → Session expired → tokens cleared, pending payment + trip progress KEPT with owner; after Harsh signed in again the Payment screen reopened and the owner tag was removed | p15, prefs key names |
| D-39 | Payment received | PASS — POST /trips/40/payment/received 200; customer sees Delivery Completed + ePOD & Invoice | c14 |
| D-40 | Contact visibility after completion | PASS — partner finished order shows receiver name only; customer screens show no partner phone | p16 |
| D-41 | Final fare record vs collected | FAIL (backend) — after completion server returns totalAmount 163 (distance_fare 5858 paise = ₹58.58, platform 7.32, GST 1.31) while quote, Payment screen and customer show ₹159 | p16, logcat |
| D-42 | Partner finished order says "Fuel type Petrol" for a two-wheeler EV | Data mismatch | p16 |
| D-43 | Customer quote distance 9.79 km vs partner route 16.09 km | Mismatch to check (route source) | c10, ui dump |
| D-44 | Customer Payment screen says "Cancellation charges may apply" | Conflicts with no-cancellation-charge decision — confirm wording | c13 |

## Second round of fixes — 30 Nov evening (customer 2822361, partner e4fac51, in-place updates)

| # | Check | Result | Evidence |
|---|---|---|---|
| D-45 | Place search when Google refuses the key | PASS — "Address search isn't working right now. Choose a saved address or set the spot on the map." (was: check your internet) | ui dump |
| D-46 | Add More Details without Eco / Smart Return / Capacity Share | PASS — rows gone, loader question kept (tests) | c15 |
| D-47 | Vehicle cards | PASS — "2 Wheeler · Scooter / EV — Up to 20 kg, 40 × 40 × 40 cm", "3 Wheeler · EV / Cargo — Up to 500 kg" (was "Capacity on request", "Two Wheeler Ev") | c16 |
| D-48 | Partner Profile payout rows | PASS — only "Bank Details" (duplicate payout row gone) | ui dump |
| D-49 | Partner Settings notifications | PASS — Payouts switch gone (Job updates → Promotions) | p17 |
| D-50 | Partner Wallet | PASS — no Payout history row | ui dump |
| D-51 | Expired-search hint shown once | Covered by tests; not re-run on device | — |
| D-52 | Android backup off | Built and installed; not re-verified with an uninstall (would sign the test accounts out) | manifest |
| D-53 | Partner release builds print nothing | Code change only (debug builds still log); needs a release build to verify | — |
| D-54 | Partner Flex 15 label | Changed in code (7000a54); not rebuilt on device | — |

## Third round — owner list of 30 Nov (customer c9e9f47→2c863a3, partner b44c8f8→0890b93), ORD-189/190

| # | Owner item | Check | Result |
|---|---|---|---|
| D-55 | 7 negative wallet in red | Partner Home | PASS — "-₹18.42" red |
| D-56 | 8 popup with screen off/locked | OnePlus screen off (dozing), booking from S10 | PASS — screen woke in 3 s, same request popup over the lock screen |
| D-57 | — missed offer on Job Board | Accept #189 after the 60 s server window | FAIL (backend) — Job Board lists it with Accept, POST /loads/189/accept → 409 "This load offer is no longer available" |
| D-58 | — searching booking card | Restart, Home card Cancel #189 | PASS |
| D-59 | 3 partner contact on Home | Customer Home active ORD-190 | PASS — "Partner: Harsh Prajapati · +91…" instead of own sender/receiver |
| D-60 | 4 pickup OTP on Home | Partner arrives | PASS (after fix 2c863a3) — card refreshes every 15 s; server gives the pickup OTP only at pickup |
| D-61 | 1, 2 pickup Verify OTP | Partner Verify Trip | PASS — pinned bottom bar; disabled at 0 and 4 digits, enabled at 5; verify 201 |
| D-62 | — Google Location Accuracy dialog | Accuracy off on OnePlus | FAIL before fix (dialog back within 10 s, covering the trip) → PASS after 0890b93 (no dialog in 30 s) |
| D-63 | 4 drop OTP on Home | Partner arrives at drop | Server sends no `delivery:otp` on arrival; after partner "Send Again!" (201) the Home card showed the Drop OTP within 2 s |
| D-64 | 1, 2 drop Verify OTP | Receiver verification | PASS — pinned, disabled until 5 digits; verify 201 |
| D-65 | 10 POD photo optional | Complete with no photo | PASS — label "Optional, up to 4 photos"; completed, Payment ₹159 |
| D-66 | 9 no call/chat after delivery | Customer Home + completed ORD-190 details | PASS — no Active Orders, no Call/Chat |
| D-67 | — "Send Again!" position | Screen reader places the row ~100 px above the link | Minor a11y (same as D-30) |

## Flex 15 and scheduled delivery — 30 Nov 17:40–17:55 (customer dcace4c, partner 7a6c8c1)

| # | Check | Result | Evidence |
|---|---|---|---|
| D-68 | Partner Flex 15 screen text | FAIL before fix: "customers… save on their fare", "Movezo pays the customer's saving" → fixed 7a6c8c1 (normal fare, full fare per order, ₹15 wait pay rules); subtitle "Flexible pickup deliveries" shown | p25 |
| D-69 | Partner opt-in | BLOCKED (server) — `GET /api/v3/driver/flex/terms` → `{available:false, partnerRulesVersion:null}`; "Accept & Opt in" disabled, "Flex 15 is not available for you right now" | logcat |
| D-70 | Customer "How soon" sheet | PASS — "Flex 15 · Flexible pickup … Normal fare" | ui dump |
| D-71 | Customer Flex eligibility | BLOCKED (server) — `GET /api/v2/flex/eligibility` → eligible:false, locked: three_successful_referrals_required, flex15_expired_or_not_activated, outside flex zone / zone disabled, vehicle_not_supported, parcel_size_not_supported, customer_flex_terms_required. The app shows the reasons in a toast (PASS) | c22 |
| D-72 | Live still prices Flex with a saving | FAIL (server) — quote `modes.flex15` transportFare ₹76 vs instant ₹108.74 (savingVsInstant 33, 30%) | logcat |
| D-73 | Schedule pickup screen | PASS — 2-hour slots 8 AM–8 PM; today at 17:50 "No slots left on this day" (60-min lead); days Today…Mon 7 Dec (7 ahead) | c23 |
| D-74 | Scheduled quote | FAIL (server) — request `scheduledAt 2026-12-01T04:30Z`, reply `fareMode:"instant"`, total ₹168 (same as instant); the reply's `modes.scheduled` has pickupCharge ₹25 / transportFare ₹84 (half base, ₹25 less) but it is not used | logcat |
| D-75 | Scheduled booking after Find Driver | FAIL — load 200 created `searching_driver` with the 3-minute instant search; partner Job Board Scheduled (0). `choose-vehicle` has no `scheduledAt`, and the server does not carry it from the estimate. Customer app also shows the instant search screen, not a scheduled confirmation (sheet New CA-14). Cancelled from the Home card | c24 |
| D-76 | Vehicle list | 2 Wheeler · EV missing from Live quotes since ~17:30 (only Petrol/Scooter); dispatch matches the exact class, so a Petrol booking never reaches an EV partner (owner rule: any 2W serves 2W) | ui dumps |

## Referral → Flex 15 unlock — 30 Nov 18:35–18:45 (customer branch with Refer & Earn, ab1ed53+)

| # | Check | Result | Evidence |
|---|---|---|---|
| D-77 | Refer & Earn screen (new) | PASS — code RQYU834 from GET /v2/referrals/me, 0 of 3 before | c25 |
| D-78 | Sign-up with referral code (new field) | PASS — friend 1 `/auth/register` body had `referralCode: "RQYU834"`, 201; friends 2 and 3 signed up the same way (owner typed OTPs) | logcat, c26/c28/c29 |
| D-79 | Referral counts after 3 sign-ups | Server: totalReferrals 3, **successfulReferrals 3**, pending 0, **totalRewardsEarned 750** (₹250 each); app shows "Flex 15 is unlocked" | c30 |
| D-80 | Server rule vs owner rule | FAIL (backend) — counted as successful at sign-up with no delivery (rule: after the friend's first paid delivery); ₹250 per referral (rule: ₹10 Movezo Credits); 3 referrals from the same phone accepted (no device check) | logcat |
| D-81 | Flex eligibility after the referrals | Referral and activation locks gone. Still locked by: flex zone disabled, vehicle_not_supported (2 Wheeler · Scooter), parcel_size_not_supported, customer_flex_terms_required | logcat, c31 |
| D-82 | New customer cannot enter a drop on builds signed by this Mac | Places 403 (G-8) and the drop screen has no map pick when there are no saved addresses → dead end for new accounts on non-developer builds | c27 |

## Figma round 2 on device — 30 Nov 19:00 (customer acce7e4, partner 403c0f5)

| # | Check | Result | Evidence |
|---|---|---|---|
| D-83 | Launch Offer strip on Home for a customer with >3 completed bookings | PASS — hidden, no gap | ui dump |
| D-84 | Launch Offer strip / sheet / vehicle saving for a new customer | Not seen on device: new accounts cannot enter a drop on this build (D-82); strip logic: shown while fewer than 3 completed bookings | code |
| D-85 | Prohibited Goods Policy link | PASS — Figma Restricted Items sheet with banner art, 20 items, Okay understood, link to the full policy; banner text was cut off → fixed | c32 |
| D-86 | Partner Settings Flex 15 row | PASS — purple timer badge and OFF chip | p26 |
| D-87 | Home active-trip card | Compact (no progress row) — tests; not re-shot on device (no active trip) | tests |
| D-88 | Restricted-items banner after fix (customer a8a3d6d) | PASS — full text "Your order should not contain any of these restricted items." beside the art | c33 |
| D-89 | New assets in the APKs | PASS — 6 customer and 10 partner files bundled at 1x/2x/3x (unzip of both APKs) | apk listing |
| D-90 | Live vehicle list (19:10) | two_wheeler_ev and three_wheeler_ev missing from quotes; EV partners receive no offers, so the new request-closed art was verified by widget test only (G-17) | logcat |

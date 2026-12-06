# Apex Ride Passenger App

Flutter app for booking rides and deliveries with Apex Ride. Talks to [Apex-ride-backend](https://github.com/agyinjohn/Apex-ride-backend).

## Features

- Phone sign-in with SMS code
- Home: services (Ride, Schedule, Send), "Where to?" search, recent destinations
- Upfront prices for every category, with live offers shown as before and after prices
- Up to 2 extra stops before booking, priced in the quote
- Payment choice: cash, Mobile Money or Apex Wallet, plus promo codes
- Scheduled rides (20 minutes to 30 days ahead)
- Live trip: driver card with plate and rating, live car position, pickup PIN, add a stop mid-trip with re-pricing
- Safety: share a live tracking link, masked calls, SOS alert, police shortcut
- Rating after every trip
- Activity: history grouped by month, service and date filters, rebook, rate later
- Account: wallet with top-up, saved places, light and dark theme

## Project layout

```
lib/
  core/      api client, session, socket, models, theme, popular places
  screens/   login, home, place search, ride options, trip, activity, account
  widgets/   route map and pins, illustrations, shared UI pieces
test/        model and route decoding tests
```

## Design

- One accent (`Brand.accent`, orange) for what to act on: the main button, the selected option, links. Everything else is ink, white and soft grey (`surfaceMuted`).
- Flat grey tiles with large radii instead of borders and shadows; tokens live in `lib/core/theme.dart` (`Radii`, `AppText`).
- Big, heavy headings that answer the question first ("Pickup in 2 min", "Dropoff at 14:50").
- The map fills the trip screens. Pins carry labels ("Pickup 3 min", "Dropoff 15:05"), drawn in code in `route_map.dart`.
- Vehicle and service illustrations are drawn in code (`lib/widgets/art.dart`) so the app ships without image assets. Replace them with commissioned artwork through `ServiceArt`.

State is kept simple: one `Session` (`ChangeNotifier` with `provider`) holds the API client, the signed-in user and the Socket.IO connection. Screens call the API directly and listen to `trip:updated` and `trip:driver_location` streams.

## Run it

1. Start the backend (see its README). For a solo demo run `npm run simulate` there with `DEMO_MODE=true`.
2. Get a Google Maps API key with **Maps SDK for Android** and **Maps SDK for iOS** enabled.
3. In this folder:

```bash
bash tool/setup_platforms.sh YOUR_MAPS_API_KEY   # creates android/ and ios/, adds permissions and the key
flutter run --dart-define=API_URL=http://10.0.2.2:3000            # Android emulator
flutter run --dart-define=API_URL=http://192.168.1.20:3000        # real phone on the same Wi-Fi
```

Sign in with any Ghana number. In development the backend returns the SMS code and the app shows it under the input.

## Notes

- Place search uses saved places and a list of popular Accra places. Add Google Places Autocomplete for full address search.
- Without a Google Directions key on the backend, routes are drawn as straight lines between points and distances are estimated.
- The pickup PIN, masked calls and share links are enforced by the backend, not just the UI.

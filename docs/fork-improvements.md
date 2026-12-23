# What this fork improves

Compared with [godot-x/revenuecat](https://github.com/godot-x/revenuecat) 2.7.0. The full signal and method reference is in the [README](../README.md).

## Smaller

The native paywall UI is now an optional second plugin, so games that draw their own shop no longer ship it.

Measured on the same game (Kingdom Siege, Godot 4.7.2, unsigned iPhone release build), against this fork's previous 2.6.0-ks.1:

| | 2.6.0-ks.1 | 2.7.0-ks.1 | Saved |
|---|---|---|---|
| App size | 255.8 MB | 250.9 MB | 4.9 MB |
| App, zipped | 126.2 MB | 124.5 MB | 1.7 MB |
| iOS plugin folder, unpacked | 982 MB | 64 MB | 918 MB |

The app saves less than the paywall UI's 8 MB because the RevenueCat core SDK grew by about 3 MB between 5.81.1 and 5.114.0. Most of the folder saving is Apple platform slices that a Godot iOS export never uses.

## Purchases that are harder to lose

- **Purchase history.** `transactions` lists every non-subscription purchase with the store's own transaction id. A game can deliver a purchase that finished after its sheet closed (Ask to Buy, app killed mid-payment) and restore products that have no entitlement.
- **Sandbox flag.** Each transaction has `is_sandbox`, so an App Store install can ignore TestFlight purchases.
- **Server time.** `request_date` is RevenueCat's clock, not the phone's.
- **Storefront.** `storefront` is the store country.
- **Restore reports consumables.** `restored` is true when any purchase came back, not only when an entitlement is active.

## Clearer results

- **Error codes.** Results carry `error_code` with the official RevenueCat name, such as `NetworkError`, next to the readable `error`.
- **Full customer info.** Every entitlement with its dates, store and renewal state, plus active subscriptions, the management URL and more.
- **Customer info on results.** Purchase, restore, login and logout results include `customer_info`.
- **Same on both platforms.** iOS and Android use the same keys and the same rule for `is_subscriber`.

## Upgrading from 2.6.0

- `present_paywall` needs the optional UI plugin. Without it, `paywall_result` reports `ui_plugin_absent`. Release ZIPs hold the core plugin only; build the UI plugin with `make build-apple-ui` and `make build-android-ui`.
- A cancelled purchase has an empty `error`. Check `cancelled` first.
- `fetch_products` reports `not_found` when the store returns none of the requested products.
- `customer_info` has an `error` key only when the fetch failed.

## Which ZIP

A native iOS plugin must match the engine it was compiled for. Pick the [release](https://github.com/uGokalp/revenuecat/releases) that names your Godot version. 2.7.0-ks.1 is out for Godot 4.7.2; a 4.8 build comes later, or build it from source.

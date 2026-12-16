---
path: platform/versions
nav_order: 25
---
# Versions

These docs describe the versions in this page. A page that depends on a later
version says so.

| Component | Version | Where its own docs are |
| :--- | :--- | :--- |
| Control Plane and console (`stone-age`) | v0.25.0 | The Platform section. [CHANGELOG](https://github.com/stone-age-io/platform/blob/main/CHANGELOG.md) |
| `stone` CLI | v0.13.0 | [Stone CLI](./stone-cli.md) |
| Agent | v0.11.1 | [Agent docs](./vendor/agent/README.md) |
| `rule-router` | v0.25.1 | [Rule Router docs](./vendor/rule-router/README.md) |
| Services (Watchdog and creds-keeper) | v0.5.0 | [Services docs](./vendor/services/README.md). The Watchdog page describes the next release: its endpoints are `watchdog.{code}.cmd.*`, and v0.5.0 serves `watchdog.status`, `.checks` and `.validate` ([CHANGELOG](https://github.com/stone-age-io/services/blob/main/CHANGELOG.md)) |
| Access Control | v0.4.0 | [Access Control docs](./vendor/access-control/README.md). [CHANGELOG](https://github.com/stone-age-io/access-control/blob/main/CHANGELOG.md) |
| Helpdesk | v0.3.0 | [Helpdesk docs](./vendor/helpdesk/README.md). [CHANGELOG](https://github.com/stone-age-io/helpdesk/blob/main/CHANGELOG.md) |
| Kiosk | v0.2.0 | [Kiosk docs](./vendor/kiosk/README.md). [CHANGELOG](https://github.com/stone-age-io/kiosk/blob/main/CHANGELOG.md). The timeclock pages describe the next release: the punch time is `punched_at`, and v0.2.0 sends `occurred_at` |
| Application kit (`stone-age-io/kit`) | v0.2.0 | [README](https://github.com/stone-age-io/kit#readme). A Go library the applications build on, not something you run |
| `stone-esp32` (an ESP32 as a Thing) | v0.2.0 | [Firmware docs](./vendor/stone-esp32/README.md). The firmware pages describe the next release: a device can get its credential from the platform (`stone_platform_bootstrap()`, and `web_config` in ESPHome), and it pins nats-esp32 v3.0.0. v0.2.0 has neither and pins v2.0.0 |
| `nats-esp32` (the NATS client it uses) | v3.0.0 | [nats-esp32 docs](./vendor/nats-esp32/README.md). v3.0.0 drops libsodium. `stone-esp32` v0.2.0 pins v2.0.0 |

Platform v0.25.0 is built on these upstream versions:

| Upstream | Version |
| :--- | :--- |
| PocketBase | v0.41.1 |
| nats-server (embedded with `serve --nats`) | v2.15.4 |
| Nebula | v1.12.0 |
| pb-nats | v0.5.4 |
| pb-nebula | v0.8.0 |
| pb-audit | v0.3.1 |

Each vendored section has a `SOURCE` file in the docs repository with the exact
commit of its copy.

How these components depend on each other, and the order to upgrade them, is in
[Operations §6](./operations.md#6-component-version-compatibility).

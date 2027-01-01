---
path: platform/reference/versions
nav_order: 40
---
# Versions

These docs describe the versions in this page. A page that depends on a later
version says so.

| Component | Version | Where its own docs are |
| :--- | :--- | :--- |
| Control Plane and console (`stone-age`) | v0.39.0 | The Platform section. [CHANGELOG](https://github.com/stone-age-io/platform/blob/main/CHANGELOG.md) |
| `stone` CLI | v0.16.0 | [Stone CLI](./stone-cli.md) |
| Agent | v0.14.0 | [Agent docs](./vendor/agent/README.md) |
| `rule-router` | v0.30.0 | [Rule Router docs](./vendor/rule-router/README.md) |
| Services (Watchdog, creds-keeper and history) | v0.8.0 | [Services docs](./vendor/services/README.md). [CHANGELOG](https://github.com/stone-age-io/services/blob/main/CHANGELOG.md) |
| Access Control | v0.11.1 | [Access Control docs](./vendor/access-control/README.md). [CHANGELOG](https://github.com/stone-age-io/access-control/blob/main/CHANGELOG.md) |
| Helpdesk | v0.6.0 | [Helpdesk docs](./vendor/helpdesk/README.md). [CHANGELOG](https://github.com/stone-age-io/helpdesk/blob/main/CHANGELOG.md) |
| Kiosk | v0.9.0 | [Kiosk docs](./vendor/kiosk/README.md). [CHANGELOG](https://github.com/stone-age-io/kiosk/blob/main/CHANGELOG.md) |
| Application kit (`stone-age-io/kit`) | v0.5.0 | [README](https://github.com/stone-age-io/kit#readme). A Go library the applications build on, not something you run |
| `stone-esp32` (an ESP32 as a Thing) | v0.3.3 | [Firmware docs](./vendor/stone-esp32/README.md). A device can get its credential from the platform (`stone_platform_bootstrap()`, and `web_config` in ESPHome). It pins nats-esp32 v3.0.2 |
| `nats-esp32` (the NATS client it uses) | v3.0.2 | [nats-esp32 docs](./vendor/nats-esp32/README.md). v3.0.0 drops libsodium. v3.0.2 is a security fix for TLS: update if you use `tls_config` |

**A 1.0 release candidate is out for testing:** v1.0.0-rc.1 of the platform,
`stone` and the Agent, and v1.0.0-rc.2 of `rule-router`. These are not the
versions to install for real work yet.
[Upgrade Notes](./upgrade-notes.md#try-the-10-release-candidate) says how to try
it.

Platform v0.39.0 is built on these upstream versions:

| Upstream | Version |
| :--- | :--- |
| PocketBase | v0.43.3 |
| nats-server (embedded with `serve --nats`) | v2.15.4 |
| Nebula | v1.12.0 |
| pb-nats | v0.9.0 |
| pb-nebula | v0.11.0 |
| pb-audit | v0.4.0 |

Each vendored section has a `SOURCE` file in the docs repository with the exact
commit of its copy.

How these components depend on each other, and the order to upgrade them, is in
[Operations §6](./operations.md#6-component-version-compatibility). What to do
when you upgrade past a given version is in [Upgrade Notes](./upgrade-notes.md).

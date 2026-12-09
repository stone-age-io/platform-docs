---
path: ""
access: public
---
# Stone-Age.io Docs

![](https://docs.stone-age.io/api/files/pbc_1321337024/urd2kzkc487yapc/16_9_scaled_hero_y3ftmippef.png)

Documentation for Stone-Age.io and the tools that run beside it. Pick a section
below, or use search in the sidebar.

Start with **[Concepts](./concepts/index.md)** if NATS, JWTs, PocketBase or
Nebula are new to you. It explains messaging, credentials and storage on NATS,
message design, the PocketBase HTTP API, and the Nebula overlay.

## The platform

These two sections describe the platform itself.
[Stability](./stability.md) lists the surfaces that 1.0 keeps stable, for both.

| Section | What it covers |
| :--- | :--- |
| **[Platform](./index.md)** | The Control Plane, the console and the `stone` CLI: tenants, inventory, identities, NATS and Nebula, and how to run it all in production. |
| **[Agent](./vendor/agent/README.md)** | The daemon on each device and site gateway: telemetry, remote commands, credential sync, the Nebula overlay and leaf nodes. |

## Built on the platform

Each section below is code that connects to a tenant's NATS bus. Each one has
its own repository, its own version numbers and its own contract. The
platform's 1.0 contract does not cover them
([Stability §3](./stability.md#3-what-is-not-part-of-the-contract)).

The Helpdesk, Access Control, the Kiosk and the Services are also worked
examples of [how to build an application](./building-an-app.md).

| Section | What it covers |
| :--- | :--- |
| **[Rule Router](./vendor/rule-router/README.md)** | The rule engine: NATS routing, HTTP webhooks in and out, and scheduled publishes, all as YAML rules. |
| **[Helpdesk](./vendor/helpdesk/README.md)** | The operator's service desk: support tickets and planned field work, machine-generated tickets over NATS, a requester portal, dispatch and time tracking. |
| **[Access Control](./vendor/access-control/README.md)** | Physical access control on NATS: doors, schedules and access groups decided at the edge, intrusion-lite areas, alarms and notifications, and a phone badge for cardholders and visitors. |
| **[Kiosk](./vendor/kiosk/README.md)** | Self-service checkout for tool cribs and storerooms: badge-scan checkouts and returns that keep working offline, RFID, a timeclock with tool interlocks, and an optional controller for a fleet. |
| **[Services](./vendor/services/README.md)** | Small NATS services that run in a tenant's account, starting with the Watchdog, which reports when targets stop sending messages. |
| **[Firmware](./vendor/stone-esp32/README.md)** | A microcontroller as a Thing, with no agent in front of it: `stone-esp32` for ESP-IDF, an ESPHome component for a device described in YAML, and the NATS client both are built on. |

## Start here

- **New to the platform:** [Getting Started](./getting-started.md) runs it in one
  container and seeds a demo.
- **Adding a customer:** [Onboard a Tenant](./onboard-a-tenant.md).
- **Connecting a device:** [Connect Your First Device](./first-device.md).
- **New to NATS:** [Messaging](./concepts/messaging.md), then
  [NATS Security](./concepts/nats-security.md).
- **Installing an agent:** the [Linux](./vendor/agent/docs/linux.md),
  [Windows](./vendor/agent/docs/windows.md) and
  [FreeBSD](./vendor/agent/docs/freebsd.md) guides.
- **Writing device firmware:** the [Firmware](./vendor/stone-esp32/README.md)
  section, or [ESPHome](./vendor/stone-esp32/docs/esphome.md) for a device
  described in YAML.
- **Writing your first rule:** [Rule Router core concepts](./vendor/rule-router/docs/01-core-concepts.md).
- **Running the service desk:** the [Helpdesk overview](./vendor/helpdesk/docs/overview.md),
  then its [wire protocol](./vendor/helpdesk/docs/protocol.md) for machine-generated tickets.
- **Alerting when devices go quiet:** the [Watchdog](./vendor/services/docs/watchdog.md).
- **Controlling doors:** the [Access Control README](./vendor/access-control/README.md),
  then its [central service](./vendor/access-control/docs/accessd.md) and
  [edge controller](./vendor/access-control/docs/controller.md) pages.
- **Running a tool crib:** the [Kiosk overview](./vendor/kiosk/docs/overview.md),
  then its [central controller](./vendor/kiosk/docs/controller.md) for a fleet of kiosks.
- **Going to production:** the [Operations checklist](./operations.md#7-production-checklist).
- **Looking up a term:** [Glossary](./glossary.md).

---
path: platform/device-firmware
nav_order: 56
---
# Device Firmware

[Connect Your First Device](./first-device.md) stands in for the device with
the `nats` CLI, so the credential and the permissions can be seen working
before any hardware exists. This page is about the device itself: firmware
that holds the Thing's credential and speaks the platform's conventions
without a gateway in front of it.

A device has two ways onto the bus. Behind [the Agent](./agent.md), which
holds the site's identity and runs a leaf node; or on its own, with its own
Thing credential, which is what this page covers. A device on its own needs no
agent and no leaf node, but it also gets none of what a leaf node provides:
no JetStream to hold messages while the link is down, and no local bus when
the site is cut off. The client buffers what it cannot send and replays it on
reconnect, but that buffer is RAM on the device and goes with a restart.

---

## 1. stone-esp32

[stone-esp32](https://github.com/stone-age-io/stone-esp32) makes an ESP32 a
Thing. It is a header-only ESP-IDF component over
[nats-esp32](https://github.com/stone-age-io/nats-esp32), a NATS client for
the ESP32.

The split matters when something goes wrong: nats-esp32 is a general-purpose
NATS client and knows nothing about this platform, while stone-esp32 is the
thin layer that speaks the platform's conventions — the same conventions the
Agent uses, and it invents none of its own.

What the layer gives a device:

| | |
| :--- | :--- |
| Identity | The Thing's `.creds`, its code and its subject prefix, read from NVS |
| Events | `publish()` under the Thing's own prefix |
| Reported state | `report()` writes the `twin` bucket |
| Desired state | `on_desired()` watches `twin_desired` |
| Commands and health | A NATS micro service, answering on the Thing's `cmd` subjects |

The digital twin is the platform's, not the library's:
[Architecture §4](./architecture.md#4-the-digital-twin-concept-live-state)
owns what belongs in `twin` and `twin_desired`, and the rule that the device
writes the first while operators write the second.

There is also an ESPHome component, for a device whose sensors are better
described in YAML than written in C++.

::: note A Thing, not a special case
A device running this firmware is an ordinary Thing: an inventory record, a
NATS identity, and permissions. Nothing on the platform side knows or cares
that the client is a microcontroller.
:::

---

## 2. The permissions a Thing needs

Every subject names the Thing's own code, so one Thing cannot write another's
twin, read its desired state, or take its replies. For Thing `S01` with prefix
`sensor.S01`:

| | Subject |
| :--- | :--- |
| Publish | `sensor.S01.>` |
| Publish | `$KV.twin.thing.S01.>` |
| Publish | `$JS.API.DIRECT.GET.KV_twin_desired.$KV.twin_desired.thing.S01.>` |
| Subscribe | `sensor.S01.cmd.>` |
| Subscribe | `$KV.twin_desired.thing.S01.>` |
| Subscribe | `$SRV.>` |
| Subscribe | `_INBOX_S01.>` |
| Responses | allowed, one per request |

Because the code appears in every subject, the list is per Thing and goes in
the Thing's own NATS user rather than in a shared role. A shared role with the
code wildcarded (`$KV.twin.thing.*.>`) is less work and lets every Thing of
that type write every other's twin. For how roles and users relate, see
[Authorization](./authorization.md).

---

## 3. Giving the device its identity

The credential does not belong in the firmware image. stone-esp32 reads it
from the NVS partition, so one build serves every device of a type and the
identity is written per board. The keys live in NVS namespace `stone`:
`creds`, `code`, `prefix`, `servers`, and optionally `ca`.

The repository's own README is the reference for writing that partition.

---

## 4. The server's TLS handshake budget

A device dialling `tls://` has one requirement the platform must meet, and it
is not obvious from either side.

A NATS server closes any connection whose TLS handshake outlasts
`tls.timeout`, which defaults to **2 seconds**, and **500 ms** for a leaf
node. An ESP32 verifying a public certificate chain does not finish inside
that. Measured on ESP-IDF 6.0 against a public server: **3255 ms** on an
ESP32-S3 at 160 MHz, **2278 ms** at 240 MHz, and **2883 ms** on an ESP32-C6.
The same boards finish in about **350 ms** against a private CA with a single
certificate.

So a server left at the default refuses a device that is working correctly,
and the device cannot tell you why: it completes its own side of the
handshake, reports success, and only discovers the connection is gone when its
next read fails.

Raise the budget on any server devices dial directly:

```
tls {
    cert_file: "server-cert.pem"
    key_file:  "server-key.pem"
    timeout: 10
}
```

Faster silicon is not a substitute — a 50% clock increase bought about a
third, and the C6's hardware ECC about a tenth, with both still over a
2-second budget. A private CA with a short chain is the only arrangement that
finishes inside the default, which is what a device behind a leaf node is
usually doing.

---

## 5. Where to Go Next

- The Thing, its identity and its permissions: [Connect Your First Device](./first-device.md)
- What the device writes, and what operators write: [Architecture §4](./architecture.md#4-the-digital-twin-concept-live-state)
- A site that works when its link is down: [Leaf Nodes](./leaf-nodes.md)
- A device you manage remotely, with store and forward: [The Agent](./agent.md)
- Declare what the device publishes: [Thing Types](./thing-types.md)
- The versions these docs describe: [Versions](./versions.md)

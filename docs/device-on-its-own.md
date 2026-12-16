---
path: platform/device-on-its-own
nav_order: 125
---
# A Device on Its Own

A Thing has two ways onto the bus. Behind a site's
[gateway](./leaf-nodes.md), whose Agent runs a leaf node the device connects to;
or on its own, with its own Thing credential. This page is the second one.

It applies to any client that holds a Thing's credential and speaks to the
platform with no gateway in front of it: firmware you write, a Go or Python
service on a single-board computer, or a script in a cabinet. For an ESP32,
the [Firmware](./vendor/stone-esp32/README.md) section has a library that does
all of this.

::: note A Thing, not a special case
A device that connects on its own is an ordinary Thing: an inventory record, a
NATS identity, and permissions. Nothing on the platform side knows or cares
that the client is a microcontroller.
:::

---

## 1. What the device gives up

A device on its own needs no agent and no leaf node. It also gets none of what
a leaf node provides: no JetStream to hold messages while the link is down,
and no local bus when the site is cut off.

A NATS client buffers what it cannot send and replays it on reconnect, but
that buffer is memory on the device and goes with a restart. If the device
must not lose readings across an outage, put a [leaf node](./leaf-nodes.md) at
the site instead.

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

A device that only publishes events needs the first row. The rest are for a
device that reports live state, takes desired state, or answers commands.
[Architecture §4](./architecture.md#4-the-digital-twin-concept-live-state) owns
what belongs in `twin` and `twin_desired`, and the rule that the device writes
the first while operators write the second.

Because the code appears in every subject, the list is per Thing and goes in
the Thing's own NATS user rather than in a shared role. A shared role with the
code wildcarded (`$KV.twin.thing.*.>`) is less work and lets every Thing of
that type write every other's twin. For how roles and users relate, see
[Authorization](./authorization.md).

---

## 3. The credential is per device, not per build

The credential does not belong in a firmware image or a container image. One
build serves every device of a type, and the identity is written per device.

Where it goes is the client's business: a file with `0600` on a Linux box, or
a partition the firmware reads at boot. The
[Firmware](./vendor/stone-esp32/README.md) section describes what stone-esp32
does.

[Connect Your First Device §4](./first-device.md#4-give-the-device-its-credential)
shows how to get the `.creds` file out of the platform. A device can also
fetch it itself: it signs in as its Thing with the Thing's email and password,
as the Agent does, and takes the credential its NATS identity carries.
stone-esp32 does this from its next release
([Firmware](./vendor/stone-esp32/README.md#from-the-platform)).

---

## 4. The server's TLS handshake budget

A device dialling `tls://` has one requirement the platform must meet, and it
is not obvious from either side.

A NATS server closes any connection whose TLS handshake outlasts
`tls.timeout`, which defaults to **2 seconds**, and **500 ms** for a leaf
node. A small device verifying a public certificate chain does not finish
inside that. Measured on ESP-IDF 6.0 against a public server: **3255 ms** on
an ESP32-S3 at 160 MHz, **2278 ms** at 240 MHz, and **2883 ms** on an
ESP32-C6. The same boards finish in about **350 ms** against a private CA with
a single certificate.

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

- An ESP32, in C++ or in ESPHome: the [Firmware](./vendor/stone-esp32/README.md) section
- The Thing, its identity and its permissions: [Connect Your First Device](./first-device.md)
- What the device writes, and what operators write: [Architecture §4](./architecture.md#4-the-digital-twin-concept-live-state)
- A site that works when its link is down: [Leaf Nodes](./leaf-nodes.md)
- A device you manage remotely, with store and forward: [The Agent](./agent.md)
- Declare what the device publishes: [Thing Types](./thing-types.md)
- The versions these docs describe: [Versions](./versions.md)

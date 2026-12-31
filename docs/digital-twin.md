---
path: platform/design/digital-twin
nav_order: 30
---
# The Digital Twin

PocketBase stores the **inventory** of a Thing or Location. The **NATS KV
store** holds its live **state**. This live state is the digital twin.

- **PocketBase** holds data that changes slowly or seeds a new Thing: serial
  number, type, location, owner.
- **NATS KV** holds data that changes fast: current temperature, switch status,
  last heartbeat, firmware version.

The console connects to NATS over WebSocket. When a KV value changes, the
console updates with no database polling. How buckets work in general is in
[Persistence §3](./concepts/persistence.md#3-kv-buckets).

```mermaid
graph LR
    subgraph Control["Control Plane"]
        PB_DB[("PocketBase SQLite<br/>Inventory")]
    end
    
    subgraph Data["Data Plane"]
        KV[("NATS KV Store<br/>Live State")]
    end
    
    subgraph Thing["Thing: temp_sensor_01"]
        Meta["Metadata:<br/>• Serial: ABC123<br/>• Location: Building A"]
        State["Live State:<br/>• Temperature: 23.5°C<br/>• Last Heartbeat: 2s ago<br/>• Firmware: v2.1.0"]
    end
    
    PB_DB -->|"Seed/Bootstrap"| Meta
    KV <-->|"Real-time Updates"| State
    
    UI["Browser UI"] -.->|"WebSocket"| KV
    UI -.->|"REST API"| PB_DB
```

---

## 1. Two buckets, one writer each

Each organization has **two** KV buckets, split by who writes the data:

| Bucket | Who writes it | Direction |
| :--- | :--- | :--- |
| `twin` | the device | edge to hub (**reported** state) |
| `twin_desired` | people and rules, at the hub | hub to edge (**desired** state) |

Keys are `<kind>.<code>.<prop>`, for example `thing.S01.temp` or
`location.CHI-W-A.occupancy`. The two buckets use the *same* key for a
property. The bucket gives the direction, so keys carry no sync data. These
buckets are per organization, keyed by code. There is no bucket per Location or
Thing.

**One writer per bucket is what keeps the data safe.** "One writer" means one
end of the leaf link: the edge writes `twin`, and the hub writes
`twin_desired`. If both ends write one
bucket, a conflict has no winner. The two values swap back and forth across the
leaf link with no end.

Reported state is written by the edge, so **it is read-only in the console.**
An edit to a reported key would be overwritten on the next sync. `twin_desired`
is the writable bucket.

---

## 2. What belongs in `twin_desired`, and what does not

| Job | Where it goes |
| :--- | :--- |
| Reported state | `twin` KV, written by the device |
| Setpoints and configuration | `twin_desired` KV. It is durable, so a device that boots after three days offline reads the current value from its local mirror. |
| Commands (`reboot`) | A NATS message on a command subject, such as `camera.CA-9KD-4PX.cmd.ptz`, **not** a KV value. A "reboot now" that stays in a bucket is a bug. |
| Ranges, thresholds, alarms, hysteresis | A [rule](./automation.md) over `twin`, not a desired value. |

**Pair a desired key with an echo, not a measurement.** Put a desired value on
a property the device echoes back to acknowledge an instruction, such as
`setpoint` or `mode`. Those values match exactly when the device accepts the
instruction, so a difference means the device has not accepted it. A desired
`temp = 20` against a reported `temp = 20.3` compares an instruction to a
continuous reading. It differs permanently, and no single tolerance fixes that
for all properties, devices and seasons. "Alarm when temp leaves 18 to 22" is a
rule over reported state.

A desired value is a **partial assertion**. Only the keys in the desired object
are compared, and extra fields in the reported object are ignored. With full
equality, one new reported field would make every older assertion "differ".
Objects use subset comparison. Arrays and scalars must match exactly.

---

## 3. Nothing applies desired values

No hook, agent or subscription pushes a desired value into a device.
`twin_desired` only delivers it to the edge's local KV, and your firmware or
rules act on it. So the console shows that the two **differ** and never says
"pending".

---

## 4. Who creates the buckets

The Control Plane cannot create these buckets. It holds the NATS Operator key
but cannot act inside an organization's own account. The console's
**Initialize** button or the Agent at the edge creates them. Whichever runs
first defines the bucket, so the two use the same retention settings.

---

## 5. At a site

A gateway keeps its own copy of both buckets, so the site works while its link
is down. `sync.twin: true` in the Agent's config turns this on. Any
site of an organization can write any key of its `twin` bucket. See
[Leaf Nodes §6](./leaf-nodes.md#6-offline-autonomy-and-kv-bucket-sync).

---

## 6. Where to Go Next

- The twin in the console: [The Console §3](./console.md#3-the-digital-twin)
- Rules that read and write it: [Automation](./automation.md)
- Its NATS subjects, for a device with no Agent: [A Device on Its Own](./device-on-its-own.md)
- Its history: [Observability](./observability.md)

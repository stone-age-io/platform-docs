---
path: platform/reference/decisions/0012-positions-and-tracking
nav_order: 120
---
# ADR 0012: One Position Format, and No Tracking Service

**Status:** Proposed, 2026-12-24. Nothing is built.
**Date:** 2026-12-24

> This ADR is ecosystem-scoped, like [ADR 0008](./0008-application-namespace.md). It decides where the last known position of a Thing is kept, how a phone reports its own, and how a reader reports a Thing that cannot report itself. It adds four small KV buckets and one channel by convention, and three rules. It adds no code to the platform and no service.
>
> Rule 6 lists what is left out. [Questions to settle](#questions-to-settle-before-accepting) lists what must be decided before this is accepted.

---

## Context

Tracking was a feature of the kiosk until v0.5.0, which removed it: a kiosk records who has a tool, and where a tool was last seen is a different question. The dashboard's map widget now draws any KV bucket that holds coordinates, with [marker state](../dashboards.md#map-marker-state) and [trails](../dashboards.md#map-trails). So the display exists, and what is missing is an agreement about what to put in the bucket.

Things get a position in two ways.

- **Some know where they are.** A phone or a GPS tracker sends its own coordinates.
- **Some are only seen.** A pallet with an RFID tag, or a tool with a BLE beacon, sends nothing to the platform. A reader sees the tag, and the reader's place is the best that anyone knows. RFID and BLE are the same case here: a tag, and a reader that has a location.

They look like two systems. They are one, if both end in the same record.

**Phones already work without new code.** OwnTracks publishes over MQTT, the NATS server accepts MQTT, and one rule turns the message into a KV entry.

**Seen things need one lookup more**, from a tag to a Thing. Where the ranges of two readers overlap, as with a receiver in each room of a house, something must also decide which one is right.

---

## Decision

Six rules.

### 1. A position is one KV entry

The bucket is `positions`. The key is `{kind}.{code}`. The code is the Thing's. The kind is a word that the rule writes: `phone` for a Thing that reports itself, and `tag` for one that readers see.

```json
{"lat": 39.0997, "lon": -94.5786, "observed_at": "2026-12-24T18:30:00Z", "seen_by": "RR-2", "location": "WH-DOCK"}
```

| Field | |
|---|---|
| `lat`, `lon` | Required. Degrees, as numbers. |
| `observed_at` | Required. When the Thing was there: RFC 3339, or Unix seconds when a rule copies it from a source that sends those. It is not `ts` or `time`, by [ADR 0008 rule 3](./0008-application-namespace.md#3-one-event-shape). |
| `acc` | Accuracy in metres, when the source gives one. |
| `seen_by` | The code of the reader that saw the Thing. Absent when the Thing reported itself. |
| `location` | The code of the location, when it is known. |

- **A Thing has one source of position**, so each key has one writer. Two sources would make the marker jump between them.
- **The kind is in the key** so that a role or a map can take tags and leave out phones: `$KV.positions.tag.>`.
- **It is not the twin.** The twin keeps 10 revisions, its settings must match the Agent's, and any role that reads the twin would read where people are.
- **It never changes the inventory.** `things.location` says where a Thing belongs, and `positions` says where it was last seen. The difference between the two is often the answer somebody wants.

### 2. The bucket forgets after 30 days, except what a writer keeps

```sh
nats kv add positions --history 64 --ttl 720h --marker-ttl 1h
```

- **The bucket has a maximum age**, 30 days unless the organization chooses less. This is what removes a person's old positions. It needs nothing from a writer, so a rule that forgets about it cannot keep somebody's track for ever.
- **A writer that reports assets can keep them**, with the header `Nats-TTL: never` on each entry. Without it, a pallet that passed one portal and then stood still for a month has no position left, and that is the pallet somebody is looking for. A tag that never changes rooms needs it too, because rule 5 writes only when the reader changes.
- **The history limits the size, not the age.** The bucket keeps 64 revisions of a key and drops the oldest, whatever the age is. The most it can hold is 64 small entries for each Thing.
- **So a trail is 64 positions and not 30 days.** At one position every 5 minutes, that is about 5 hours of movement. The age matters for a phone that stops reporting: its last positions go after 30 days.
- **The marker TTL** lets an entry carry its own expiry, and tells an open dashboard to remove the pin when the last entry goes.

Positions are not sent to the [history service](./0010-history-service.md). An organization that wants a month of tracks for its vehicles can publish them as `telemetry`, by its own decision. The bucket is the wrong place for it, because a key cannot keep more than 64 revisions.

### 3. A phone is a Thing, and runs OwnTracks over MQTT

Each phone is a Thing of type `phone`, with its own NATS user. A lost phone is then revoked alone, and the key names a device and not a person.

- **The app is [OwnTracks](https://owntracks.org)**, on iOS and Android, in MQTT mode, connected to the NATS server's MQTT listener with a bearer JWT ([Connectivity](../connectivity.md#mqtt-clients)). TLS is required.
- **The topic is the app's own default**, `owntracks/{username}/{device id}`, with the Thing's code as the username. That is the subject `owntracks.{code}.{device id}`. The NATS server accepts any username beside a bearer JWT. The device id can stay as the app made it: a rule reads the code and ignores it.
- **The `phone` type's subject prefix is `owntracks.{thing}`.** The application's Things are its scope, as `kiosk.{thing}` is for a kiosk ([ADR 0011 rule 1](./0011-application-roots-and-managed-apps.md#1-token-0-has-exactly-one-owner)).
- **These are raw messages.** Token 2 is a device id and not `telemetry` or `evt`, so the history service stores none of them.
- **The phone's own NATS user allows only its own subjects**: publish `owntracks.{code}.>`, and subscribe to `owntracks.{code}.*.cmd`.
- **One rule for all phones writes the position**, from `owntracks.*.*` to `$KV.positions.phone.{code}`. It names the fields it copies, and never passes the whole message through. On iOS the message carries the name and address of the Wi-Fi access point.

**Setup, and MDM.** An MDM can install OwnTracks as it does any store app. We found no support for settings that an MDM pushes, in the OwnTracks documentation or in either app's source (2026-12-24). So:

1. Each phone opens one [configuration link](https://owntracks.org/booklet/features/remoteconfig). It carries the phone's credential, so send it as you would a password.
2. Later changes go over MQTT as a [`setConfiguration` command](https://owntracks.org/booklet/tech/json/), if the link allowed remote configuration.
3. On iOS, the person must allow location access "Always" by hand. An MDM cannot do it for them.

This is enough for tens of phones. Making the links by hand is not enough for hundreds. `stone` would then print them, and that is a small feature and not a new app.

**What to expect.** In its normal iOS mode, OwnTracks reports [after about 500 metres, and at most every 5 minutes](https://owntracks.org/booklet/features/location/). Its move mode reports more often and uses much more battery. This shows where a van is. It does not follow somebody along a street.

### 4. A reader reports sightings, and its place is the position

A reader is a Thing. Every 10 seconds or so it publishes the tags it heard, each with its strongest signal, on `{type}.{code}.sighting`:

```json
{"ts": "2026-12-24T18:30:00Z", "tags": [{"tag": "C31A22904B07", "rssi": -60}]}
```

- **The reader sends the strongest signal and not every one.** This is the only smoothing there is. Our [AtomS3 example](https://github.com/stone-age-io/stone-esp32/blob/main/esphome/atoms3-ble.yaml) already does it.
- **`sighting` is a raw channel** under [ADR 0008 rule 2](./0008-application-namespace.md#2-a-short-fixed-list-of-channels). No stream captures it and nothing stores it.
- **The position is the reader's own**: its location's code and coordinates. It answers with a door, a room, a zone or a yard. Nothing calculates a point between readers.
- **The kind of reader does not matter.** A portal, a reader over a zone and a BLE receiver in a room send the same message.
- **A BLE receiver sends only the tags it was told about.** Any other address is somebody's phone or watch.

Two buckets, written by operators, say what the codes mean:

| Bucket | Key | Value |
|---|---|---|
| `tags` | The tag's id, in upper case with no separators | The Thing's code, as plain text: `DOG-1` |
| `readers` | The reader's Thing code | `{"location": "KITCHEN", "lat": 39.1, "lon": -94.5}` |

`readers` repeats a little of the inventory. [ADR 0010 rule 1](./0010-history-service.md#1-inventory-stays-in-the-platform-and-stored-data-carries-codes) allows that when a rule needs a fact that is in neither the subject nor the payload, and this is that case. A tag or a reader that is not listed writes no position.

A reader that has its own message format is adapted by a rule, at the edge or at the hub:

| Reader | How it connects |
|---|---|
| Zebra FX7500, FX9600, ATR7000 | [MQTT 3.1.1](https://zebradevs.github.io/rfid-ziotc-docs/other_cloud_support/MQTT/index.html), which the NATS server accepts |
| Impinj R700 | [MQTT, webhook, HTTP stream or Kafka](https://support.atlasrfidstore.com/article/68-exporting-data-from-the-r700). We have not confirmed its MQTT version. The NATS server refuses MQTT 5. |
| ESP32 with ESPresense | [MQTT](https://espresense.com/configuration/mqtt/), with one JSON message for each device and room |
| ESP32 with our own firmware | NATS, through [`stone-esp32`](../vendor/stone-esp32/README.md) |

### 5. The reader that hears a tag best holds it

A rule sees one message at a time, but it can compare that message with what is in KV. So the present holder of each tag is a KV entry, in a bucket that forgets quickly:

```sh
nats kv add nearest --ttl 45s --marker-ttl 1s
```

**Rule one: a reader takes the tag** if nobody holds it, if it holds it already, or if it hears it more strongly than the holder did.

**Rule two: a new holder is a new position.** It runs on each write to `nearest`, and writes `positions` only when the reader changed.

```yaml
- trigger:
    nats: {subject: "*.*.sighting", mode: core}
  action:
    nats:
      forEach: "{tags}"
      filter:
        operator: or
        items:
          - {field: "{@kv.nearest.{tag}:reader}", operator: not_exists}
          - {field: "{@kv.nearest.{tag}:reader}", operator: eq, value: "{@subject.1}"}
          - {field: "{rssi}", operator: gt, value: "{@kv.nearest.{tag}:rssi}"}
      subject: "$KV.nearest.{tag}"
      payload: '{"reader": "{@subject.1}", "rssi": {rssi}}'

- trigger:
    nats: {subject: "$KV.nearest.*", mode: core}
  conditions:
    operator: and
    items:
      - {field: "{@kv.tags.{@subject.2}}", operator: exists}
      - {field: "{@kv.readers.{reader}:location}", operator: exists}
    groups:
      - operator: or
        items:
          - {field: "{@kv.positions.tag.{@kv.tags.{@subject.2}}:seen_by}", operator: not_exists}
          - {field: "{@kv.positions.tag.{@kv.tags.{@subject.2}}:seen_by}", operator: neq, value: "{reader}"}
  action:
    nats:
      subject: "$KV.positions.tag.{@kv.tags.{@subject.2}}"
      headers: {Nats-TTL: "never"}
      payload: |
        {
          "lat": {@kv.readers.{reader}:lat},
          "lon": {@kv.readers.{reader}:lon},
          "location": "{@kv.readers.{reader}:location}",
          "seen_by": "{reader}",
          "observed_at": "{@timestamp.iso}"
        }
```

- **The age is what makes it simple.** A tag that left, or a reader that lost power, is forgotten after 45 seconds, and the next reader to hear the tag takes it. There is no timer and no list of readers.
- **The two buckets answer two questions.** `nearest` says that a tag is here now, or is not heard. `positions` says where it was last.
- **It is the same for every reader.** Portals, zones and rooms use these two rules. Whether ranges overlap does not have to be known.
- **Each revision is a change of place**, so 64 of them are the last 64 moves.

**Tested on 2026-12-24** with rule-router and nats-server, and simulated radio: six rooms of 4 by 4 metres, a receiver in each, 30% of the adverts lost, for 22 minutes of house time.

| | Noise 6 dB | Noise 10 dB |
|---|---|---|
| A tag that moves between rooms, share of the time right | 98% | 95% |
| Time to follow it to a new room, median and worst | 8 s and 15 s | 10 s and 25 s |
| A tag that lies in one room, share of the time right | 100% | 100% |
| A tag on the line between two rooms, changes a minute | 2.6 | 3.7 |

Taking the last reader that heard the tag would have changed rooms more than 30 times a minute. A simulation is not a house: walls, bodies and antennas are worse than noise.

**A tag on the line between two rooms still changes sides.** First move the reader. If that is not enough, the reader sends a second number, its signal less 6 dB, and rule one compares that number, so a challenger has to be clearly stronger. In the test this more than halved the changes. We do not start with it.

### 6. What we do not build

- **A tracking screen.** The map widget is the screen.
- **A tracker service.** The two rules above do its job. An earlier draft of this ADR had one.
- **Calculated indoor positions**, by triangulation or fingerprinting. They need a survey of every site, and most questions are answered by a room.
- **Geofences.** OwnTracks has [regions](https://owntracks.org/booklet/features/location/) and publishes when a phone enters or leaves one. For a seen Thing, a change of `location` is the same event.
- **Playback.** The trail shows recent movement.
- **Our own phone app.** It would need two app stores, each store's review of background location, and years of battery work that OwnTracks has already done.

---

## Questions to settle before accepting

This has the answer that the draft assumes.

1. **How long do people's positions stay?** *Assumed: 30 days, in the bucket only.* It is a default that an organization shortens, and its own legal and employment rules may require that.

## Implementation order

1. **Phones.** A `stone` template with the `phone` type and its NATS role, the rule, and a guide in these docs. Check that the app accepts a role that refuses it other people's topics. Test MQTT over WebSocket on port 443, for networks that block 8883.
2. **BLE in a house.** Change the AtomS3 example from `evt.ble`, which a stream may keep, to `sighting`, with the tag's id. Put a receiver in each of a few rooms and compare the result with the table in rule 5.
3. **One RFID reader**, a portal or a zone, with real hardware, to check the vendor payload and the tag's format.

## Consequences

### Good

- Nothing new runs. Phones, RFID and BLE need rules and buckets.
- One map shows everything that has a position, whatever found it.
- A new source needs one rule. Nothing that reads positions changes.
- A person's positions expire by default, and an asset can keep its last one, in one bucket.

### Costs we are accepting

- **Each phone is set up once by hand.** No MDM setting replaces the link.
- **A bearer JWT is on each phone**, and whoever copies it can connect as that phone. Its permissions are only its own subjects, and it is revoked on its own.
- **`tags` and `readers` are kept by hand**, outside the inventory. A reader's coordinates are then written twice.

### Sharp edges

- **The bucket needs its marker TTL when it is created.** Without it, the server refuses an entry that carries `Nats-TTL`. A rule that publishes in `core` mode does not see the refusal.
- **`Nats-TTL: never` keeps a position for ever.** Never put it in the phones' rule, and take it out of the rule for tags if people carry the tags.
- **An open dashboard keeps the trail that it has already loaded.** Expired points go when the page loads again.
- **The console draws by write time, not `observed_at`.** A phone that was offline sends its queued positions together, so the trail joins them with no break.
- **Reading `positions` is reading where people are.** Give `$KV.positions.phone.>` only to roles that need it. A role with `>` has it.
- **`nearest` needs its marker TTL too.** rule-router keeps a copy of the bucket, and the marker is what tells it that an entry expired.
- **Signal strengths compare only between readers of one kind.** An RFID reader's number is always larger or smaller than a BLE receiver's, so a tag belongs to one kind.
- **Readers miss tags.** A tag that was not read is not proof that the Thing is absent.

## What would make us revisit this

- **Hundreds of phones.** `stone` prints the links, or OwnTracks supports MDM settings.
- **A Thing with two sources**, such as a vehicle with a phone and a gate tag. Rule 1 says to choose one.
- **A site that must show positions while it is offline.** The bucket is at the hub.
- **Keeping `tags` and `readers` by hand hurts.** The tag then becomes a field of the Thing, and `GET /api/me/inventory` gives each location's coordinates.
- **Rooms that the two rules cannot tell apart**, after the readers are moved and the 6 dB is on. That is when a service that looks at many sightings together would earn its place.

## Rejected alternatives

- **A tracking application with its own database and screen.** Its screen would be a second map, and its database a copy of a bucket.
- **Tracking in the kiosk.** It was there, and v0.5.0 removed it.
- **OwnTracks over HTTP.** On iOS the [booklet](https://owntracks.org/booklet/tech/http/) says that it works the same as MQTT, but it signs in with HTTP Basic, which the rule-router gateway does not check. It stays the fallback if a network allows nothing else.
- **Traccar Client.** It sends over HTTP only, and its [settings](https://www.traccar.org/client-configuration/) show no login for the server.
- **No age on the bucket, and an expiry on each phone entry.** A writer that forgets the header would keep a person's positions for ever. With the age on the bucket, the same mistake loses an old asset position.
- **A key for each person**, as the platform's OwnTracks demo has. Two phones would share an entry, and the inventory would not know the phone.
- **One bucket for people and one for assets.** The map widget reads one bucket, so one map could not show both.

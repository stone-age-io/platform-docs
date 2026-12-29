---
path: platform/operate/move-nats
nav_order: 40
---
# Move NATS Out of the Control Plane

This moves you from `serve --nats` to a `nats-server` that runs as its own
process
([Operations §2.1](./operations.md#21-where-the-nats-server-runs)). Most of it
costs nothing. The NATS Operator JWT, every account and every user credential are in the Control
Plane database and are generated again, not migrated. Devices keep their
credentials.

**JetStream data is the exception.** Streams, consumers and KV buckets, the twin
included, are in the server's store directory.

::: danger A server that joins a cluster deletes the streams it already has
A `nats-server` with no `cluster` block runs JetStream in standalone mode. When
you add a `cluster` block and restart it, the cluster does not know its
existing streams. The server logs `Detected orphaned stream ... will cleanup`
and deletes them, KV buckets included, within about 30 seconds.

You cannot add a node to a server that holds data and keep the data. Use path
A, which adds no node. For a cluster, back up first (path B).
:::

> **If you expect to need a cluster, form it before you create streams and buckets.** A new install that starts as a cluster has nothing to lose, and this page is then only a config edit.

## Path A: one external server, and no data moves

The embedded server and a `nats-server` process read the same `nats.conf` and
the same store directory. Only the process that runs the file changes.

1. Stop the Control Plane. The bus stops with it.
2. Start `nats-server -c ./nats-config/nats.conf` under your service manager.
   Use a `nats-server` version that is the same as, or newer than, the one in
   your `stone-age` release.
3. Remove `--nats`, or set `nats.embedded: false`. Start the Control Plane.
4. Check that devices reconnect and twins update.

In the container, the entrypoint always passes `--nats`, and the flag wins over
`nats.embedded`. Start the container with `--entrypoint stone-age` and the
command `serve --http 0.0.0.0:8090 --dir /data/pb_data`. Mount the same volume
at `/data` for `nats-server`, because the paths in `nats.conf` are absolute. If
`nats-server` runs in another container, set `STONE_AGE_NATS_SERVER_URL` to its
address.

The outage is as long as one Control Plane restart. After this, a Control Plane
restart does not stop the bus.

## Path B: a cluster, by backup and restore

This path applies to any cluster, including the two-node cluster of option 2
in [Operations §2.1](./operations.md#21-where-the-nats-server-runs). Streams and buckets with
`replicas: 3` need three or more nodes.
The streams on the embedded server do not survive the change, so back them up
and restore them. Do this in a maintenance window, because a message stored
after the backup is not in the backup.

1. **Back up every stream and KV bucket.** A KV bucket is a stream with the
   prefix `KV_`, so the `twin` bucket is the stream `KV_twin`.

    ```sh
    nats stream backup <stream> ./backup/<stream>
    ```

    A backup reads from inside one account. The Control Plane has no credential
    in an organization's account, so each organization needs an Owner or Admin
    credential for this step.

2. **Stop the Control Plane.**
3. **Start the cluster nodes.** Give every node the exported `nats.conf`, its
   own `server_name`, an empty store directory and a matching `cluster` block.
   Check that `nats server list` shows every node.
4. **Start the Control Plane against the cluster.** Remove `--nats`, or set
   `nats.embedded: false`, and point `nats.server_url` at the cluster.
5. **Restore, then raise the replicas.**

    ```sh
    nats stream restore ./backup/<stream>
    nats stream update <stream> --replicas 3
    ```

6. **Verify before you delete anything.**
    - Check that devices reconnect and twins update.
    - Check that `nats stream report` shows every stream with the expected
      message counts.
    - Remove the old store directory. Do this last, and only when both checks
      pass.

## Removing the embedded node from a cluster you already run

If you run option 2, the embedded node is a cluster member and can hold stream
replicas. Remove it in this order:

1. **Add the other external nodes first.** The cluster must keep a quorum
   without the embedded node.
2. **Move each stream off the embedded node while every node is up.**
    - Make an external node the stream's leader. Run
      `nats stream cluster step-down <stream>` until `nats stream info` shows
      an external leader.
    - Set the replica count you want. A stream that goes to `replicas: 1` stays
      on its leader.
    - Check that `nats stream info` no longer lists the embedded node.
3. **Stop the embedded server.** Remove `--nats`, or set `nats.embedded: false`,
   point `nats.server_url` at an external node, and restart the Control Plane.
4. **Remove the embedded node from the cluster's peer list.** Use a System
   Account credential:

    ```sh
    nats server cluster peer-remove <embedded server name>
    ```

Two things fail if you change the order:

- **Do not stop the embedded node while a stream has `replicas: 2` on the two
  nodes.** The stream loses its quorum and refuses writes. The JetStream API
  also refuses the change back to `replicas: 1`, because the cluster has no
  leader.
- **Do not leave one clustered node to run alone.** A node with a `cluster`
  block waits for its route after a restart, and JetStream does not start.

> **Rehearse this on a copy first** ([Operations §5.3](./operations.md#53-rehearse-on-staging-with-real-data)). A matching message count is the proof, not "it looked fine".

The reasons behind these limits are in
[ADR 0001](./decisions/0001-embedded-nats-server.md).

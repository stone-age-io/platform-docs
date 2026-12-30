---
path: platform/reference/decisions/0009-thing-credentials-in-kit-implementation
nav_order: 91
---
# ADR 0009: Implementation Notes

> The implementation log of [ADR 0009](./0009-thing-credentials-in-kit.md). The decision is there, and "§" and "rule" numbers here refer to it.

Implemented on 2026-11-22 in `stone-age-io/kit` (`credskeeper`), `stone-age-io/services`
(the binary and the watchdog) and the platform's e2e suite. The helpdesk
adopted it the same day (helpdesk `4c9b915`), and so did access control, in
both binaries (access-control `1a9e180`), and the kiosk, in all three
(kiosk `f0fa847`).

**Verified against the real platform binary and NATS server.** The platform's
`e2e/credskeeper_test.go` runs the kit's keeper against the real routes. It is
the contract test §1 calls for, and it covers most of the run above:

- Platform-held key: a first start through `Run`, `WaitForCreds` and
  `natsx.Connect`; a restart without the password; a Regenerate; and a Revoke
  that locks out the old file while the new one connects.
- Device-held key: enrollment, with no `creds_file` on the platform; a Revoke
  that empties the key, a new seed, a new enrollment, and the old file refused;
  and a lost seed stopping with `ErrForeignKey`, with no seed made over the key.
- §6 end to end: a copied session enrolls first after a Revoke, the real host
  stops on `ErrForeignKey`, and the recovery steps lock the copy out while the
  host reconnects with the new password.

**Verified by unit tests against a fake platform** (`kit/credskeeper`): a failed
enrollment followed by a new seed on the next sync, losing an enrollment race
(409) to another client, and `WaitForCreds` on a first start, on a file left
from an earlier run, and with the platform down.

**The helpdesk, against a local platform.** Its `contract/` was applied with
`stone apply --template`, a Thing was provisioned on the `helpdesk` role, and
the helpdesk was configured from `helpdesk.yaml` with the password given only
by environment variable. A first start wrote the creds file and the session
and connected. A restart without the password connected from the session. A
Revoke reached the running process: the creds file was rewritten within one
sync, the server cut the old connection, and the client reconnected with the
new file two seconds later, with no restart. That run did not reach JetStream,
because the test machine lacked the account's storage. A later run with
storage exercised the JetStream grants the helpdesk uses. It
created `HELPDESK_EVENTS` and `HELPDESK_NOTIFICATIONS` and started its
durable consumer. A `helpdesk.ops.cmd.tickets.create` from another Thing
became a ticket, and its `ticket.created` event was published on
`helpdesk.ops.evt.ticket.created` and stored in `HELPDESK_NOTIFICATIONS`.

**Access control, against a local platform.** Its `contract/` was applied and a
Thing provisioned for accessd and for a controller, each on its own role.
accessd wrote its credentials outside its data directory and created
`ACC_POLICY`, `ACC_STATUS` and `ACC_EVENTS` under the `accessd` role, so a
contract role's JetStream grants have now run under a live process. The
controller waited for its first file, connected and synced policy. A Revoke
reached the running controller, which reconnected with the new file within a
second. A reboot with the platform and NATS down booted at once from the
file it had.

**The kiosk, against a local platform.** Its `contract/` was applied and a
Thing provisioned for the kiosk controller and for a kiosk node. The
controller wrote its credentials outside its data directory, restarted
without the password on its session, and served every readiness check `ok`.
A Revoke reached the running node, which reconnected with the new file two
seconds later. The run found a defect outside the keeper: the
`kiosk-controller` role's user JWT is 4,745 bytes, over nats-server's default
`max_control_line` of 4,096, so the server refuses the connect whichever way
the creds file arrives. Raising the limit in `nats.conf` and reloading it with
`SIGHUP` let the run finish. Kiosk `0cb9895` fixed it at the source: its six
KV buckets became two with key families inside, as accessd keeps
`ACC_POLICY`, and the roles were trimmed to the grants a KV bucket needs. The
controller's JWT is 1,886 bytes. On a server back at the default limit, the
role update reached the running controller through its keeper: its next
connect was refused with the old JWT, the keeper fetched the re-signed one,
and it reconnected. A role change reaches a connection only when it next
connects, since NATS fixes permissions at connect; a Revoke forces that, a
role edit does not. Nothing checks a role's JWT size yet, so the next role to
outgrow 4 KB will fail the same way, at its first connect. (Since platform
v0.36.0 a role over 4,096 bytes is refused when it is saved. The embedded
nats-server, 2.15.4, also accepts a larger connect in operator mode.)

**Before the releases, against a local platform:**

- **The watchdog binary with the keeper inside it.** It wrote its creds file
  and session, connected, created its buckets, and served every readiness
  check `ok` after its first evaluation, with no sync error.
- **A PocketBase application's backup, as a backup.** A backup of a running
  helpdesk with platform credentials holds `data.db` and `auxiliary.db`
  only, and neither database contains the session token, the user JWT or the
  seed.
- **The kiosk's timeclock terminal.** A first start wrote its credentials,
  its watchers started on `KIOSK_CATALOG` and `KIOSK_STATE` and projected
  the users, and a restart without the password served `ok`.

**Not yet verified:**

- **An access controller on its hardware.** The run used the mock driver.

**Deviations from the text above:**

1. **No `Enabled`.** §2's application fills `Config` from its own configuration
   and checks its own platform URL. The watchdog, configured by environment,
   checks `PLATFORM_URL` itself.
2. **The seed path comes from the creds file:** `user.creds` becomes `user.nk`.
   `New` refuses a session file at that path.
3. **A lost seed is `ErrForeignKey` too.** It is the same case as a pasted key
   (the platform holds a key this host cannot use), with the same fix.
4. **The lapsed-session `fix` text says "the platform password"**, not
   `PLATFORM_PASSWORD`, because an application names it in its own
   configuration.
5. **The application makes the credential directory.** The keeper writes only
   into a directory that exists, because a directory it made for the
   standalone binary could have the wrong owner. The helpdesk creates it
   (0700) before `New`, as PocketBase creates `data_dir`. §2's snippet
   leaves this out, and the next application needs the same few lines.
6. **How long a first start waits is the application's choice.** §2's
   snippet returns the `WaitForCreds` error. The helpdesk serves without NATS
   anyway, so it waits up to 30s and then serves without NATS, with
   `credentials` failing, until a restart. accessd waits 30s and exits, as it
   does when NATS is unreachable. An access controller waits without a bound,
   since before its first file it has no policy or bindings to arm; a reboot
   that finds the file never waits. A kiosk node or timeclock waits 30s and
   serves without NATS, like the helpdesk; the kiosk controller waits 30s and
   exits, like accessd.

#!/usr/bin/env bash
# Copy the agent, rule-router, helpdesk, access-control, kiosk, services,
# stone-esp32 and nats-esp32 repository docs into docs/vendor/ as wiki pages,
# each under its own top-level wiki section. stone-esp32 and nats-esp32 share
# the Firmware section.
#
#   scripts/vendor-docs.sh [agent-checkout] [rule-router-checkout] \
#     [helpdesk-checkout] [access-control-checkout] [services-checkout] \
#     [kiosk-checkout] [stone-esp32-checkout] [nats-esp32-checkout]
#
# The checkouts default to ../agent, ../rule-router, ../helpdesk,
# ../access-control, ../services, ../kiosk, ../stone-esp32 and ../nats-esp32
# beside this repo. The script replaces docs/vendor/<repo>/ completely, so a
# page deleted upstream goes away here too. Files keep their repository
# layout, which keeps the docs' own relative links working; `pb-wiki import`
# turns them into wiki links. Do not edit the copies: change the docs
# upstream, then run this again.
set -euo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
agent_src=${1:-$here/../agent}
rr_src=${2:-$here/../rule-router}
hd_src=${3:-$here/../helpdesk}
ac_src=${4:-$here/../access-control}
sv_src=${5:-$here/../services}
ki_src=${6:-$here/../kiosk}
se_src=${7:-$here/../stone-esp32}
ne_src=${8:-$here/../nats-esp32}

# repo -> "checkout|GitHub repo"
source_of() {
  case $1 in
    agent) echo "$agent_src|stone-age-io/agent" ;;
    rule-router) echo "$rr_src|skeeeon/rule-router" ;;
    helpdesk) echo "$hd_src|stone-age-io/helpdesk" ;;
    access-control) echo "$ac_src|stone-age-io/access-control" ;;
    services) echo "$sv_src|stone-age-io/services" ;;
    kiosk) echo "$ki_src|stone-age-io/kiosk" ;;
    stone-esp32) echo "$se_src|stone-age-io/stone-esp32" ;;
    nats-esp32) echo "$ne_src|stone-age-io/nats-esp32" ;;
  esac
}

# repo | checkout | GitHub repo | file | wiki path | nav_order | extra frontmatter
pages() {
cat <<EOF
agent|$agent_src|stone-age-io/agent|README.md|agent|20|access: public
agent|$agent_src|stone-age-io/agent|docs/architecture.md|agent/architecture|10|
agent|$agent_src|stone-age-io/agent|docs/linux.md|agent/linux|20|
agent|$agent_src|stone-age-io/agent|docs/windows.md|agent/windows|30|
agent|$agent_src|stone-age-io/agent|docs/freebsd.md|agent/freebsd|40|
agent|$agent_src|stone-age-io/agent|docs/credentials.md|agent/credentials|50|
agent|$agent_src|stone-age-io/agent|docs/script-development.md|agent/script-development|60|
agent|$agent_src|stone-age-io/agent|docs/nebula.md|agent/nebula|70|
agent|$agent_src|stone-age-io/agent|docs/leaf-node.md|agent/leaf-node|80|
agent|$agent_src|stone-age-io/agent|docs/nebula-design.md|agent/nebula-design|100|
rule-router|$rr_src|skeeeon/rule-router|README.md|rule-router|30|access: public
rule-router|$rr_src|skeeeon/rule-router|docs/01-core-concepts.md|rule-router/core-concepts|10|
rule-router|$rr_src|skeeeon/rule-router|docs/02-gateway.md|rule-router/gateway|20|
rule-router|$rr_src|skeeeon/rule-router|docs/03-scheduler.md|rule-router/scheduler|30|
rule-router|$rr_src|skeeeon/rule-router|docs/04-system-variables.md|rule-router/system-variables|40|
rule-router|$rr_src|skeeeon/rule-router|docs/05-array-processing.md|rule-router/array-processing|50|
rule-router|$rr_src|skeeeon/rule-router|docs/06-primitive-messages.md|rule-router/primitive-messages|60|
rule-router|$rr_src|skeeeon/rule-router|docs/07-security.md|rule-router/security|70|
rule-router|$rr_src|skeeeon/rule-router|docs/08-kv-rule-store.md|rule-router/kv-rule-store|80|
rule-router|$rr_src|skeeeon/rule-router|docs/09-patterns.md|rule-router/patterns|90|
rule-router|$rr_src|skeeeon/rule-router|docs/10-troubleshooting.md|rule-router/troubleshooting|100|
rule-router|$rr_src|skeeeon/rule-router|docs/11-configuration.md|rule-router/configuration|110|
rule-router|$rr_src|skeeeon/rule-router|docs/12-observability.md|rule-router/observability|120|
rule-router|$rr_src|skeeeon/rule-router|docs/13-nex.md|rule-router/nex|125|
rule-router|$rr_src|skeeeon/rule-router|cmd/rule-router/README.md|rule-router/rule-router-binary|130|title: The rule-router Binary
rule-router|$rr_src|skeeeon/rule-router|cmd/rule-cli/README.md|rule-router/rule-cli|140|
rule-router|$rr_src|skeeeon/rule-router|cmd/nats-auth-manager/README.md|rule-router/nats-auth-manager|150|
rule-router|$rr_src|skeeeon/rule-router|web/README.md|rule-router/web-ui|160|
helpdesk|$hd_src|stone-age-io/helpdesk|README.md|helpdesk|40|access: public
helpdesk|$hd_src|stone-age-io/helpdesk|docs/overview.md|helpdesk/overview|10|
helpdesk|$hd_src|stone-age-io/helpdesk|docs/data-model.md|helpdesk/data-model|20|
helpdesk|$hd_src|stone-age-io/helpdesk|docs/protocol.md|helpdesk/protocol|30|
helpdesk|$hd_src|stone-age-io/helpdesk|docs/notifications.md|helpdesk/notifications|40|
helpdesk|$hd_src|stone-age-io/helpdesk|docs/email-ingestion.md|helpdesk/email-ingestion|50|
helpdesk|$hd_src|stone-age-io/helpdesk|docs/configuration.md|helpdesk/configuration|60|
access-control|$ac_src|stone-age-io/access-control|README.md|access-control|50|access: public
access-control|$ac_src|stone-age-io/access-control|docs/accessd.md|access-control/accessd|10|
access-control|$ac_src|stone-age-io/access-control|docs/controller.md|access-control/controller|20|
access-control|$ac_src|stone-age-io/access-control|docs/protocol.md|access-control/protocol|30|
access-control|$ac_src|stone-age-io/access-control|docs/configuration.md|access-control/configuration|40|
access-control|$ac_src|stone-age-io/access-control|docs/operators.md|access-control/operators|50|
access-control|$ac_src|stone-age-io/access-control|docs/choosing-a-controller.md|access-control/choosing-a-controller|55|
access-control|$ac_src|stone-age-io/access-control|docs/f8.md|access-control/f8|57|
access-control|$ac_src|stone-age-io/access-control|docs/hardware.md|access-control/hardware|60|
access-control|$ac_src|stone-age-io/access-control|demo/README.md|access-control/demo|70|
kiosk|$ki_src|stone-age-io/kiosk|README.md|kiosk|55|access: public
kiosk|$ki_src|stone-age-io/kiosk|docs/overview.md|kiosk/overview|10|
kiosk|$ki_src|stone-age-io/kiosk|docs/controller.md|kiosk/controller|20|
kiosk|$ki_src|stone-age-io/kiosk|docs/protocol.md|kiosk/protocol|30|
kiosk|$ki_src|stone-age-io/kiosk|docs/api.md|kiosk/api|40|
kiosk|$ki_src|stone-age-io/kiosk|docs/schema.md|kiosk/schema|50|
kiosk|$ki_src|stone-age-io/kiosk|docs/ledger.md|kiosk/ledger|60|
kiosk|$ki_src|stone-age-io/kiosk|docs/configuration.md|kiosk/configuration|70|
kiosk|$ki_src|stone-age-io/kiosk|docs/operations.md|kiosk/operations|80|
kiosk|$ki_src|stone-age-io/kiosk|docs/notifications.md|kiosk/notifications|90|
kiosk|$ki_src|stone-age-io/kiosk|docs/rfid.md|kiosk/rfid|100|
kiosk|$ki_src|stone-age-io/kiosk|docs/troubleshooting.md|kiosk/troubleshooting|110|
kiosk|$ki_src|stone-age-io/kiosk|docs/development.md|kiosk/development|120|
kiosk|$ki_src|stone-age-io/kiosk|docs/roadmap.md|kiosk/roadmap|130|
kiosk|$ki_src|stone-age-io/kiosk|contract/README.md|kiosk/contract|140|title: The Kiosk Contract
services|$sv_src|stone-age-io/services|README.md|services|60|access: public
services|$sv_src|stone-age-io/services|docs/watchdog.md|services/watchdog|10|
services|$sv_src|stone-age-io/services|docs/creds-keeper.md|services/creds-keeper|20|
services|$sv_src|stone-age-io/services|docs/history.md|services/history|25|
services|$sv_src|stone-age-io/services|docs/decisions/0005-watchdog-service.md|services/decisions/0005-watchdog-service|30|
services|$sv_src|stone-age-io/services|docs/decisions/0006-history-services.md|services/decisions/0006-history-services|40|
services|$sv_src|stone-age-io/services|docs/decisions/0007-creds-keeper.md|services/decisions/0007-creds-keeper|50|
stone-esp32|$se_src|stone-age-io/stone-esp32|README.md|firmware|70|access: public\ntitle: Firmware
stone-esp32|$se_src|stone-age-io/stone-esp32|docs/esphome.md|firmware/esphome|10|
nats-esp32|$ne_src|stone-age-io/nats-esp32|README.md|firmware/nats-esp32|20|
EOF
}

# Start each repo's copy from empty, and note which commit it came from.
for repo in agent rule-router helpdesk access-control kiosk services stone-esp32 nats-esp32; do
  IFS='|' read -r src gh <<<"$(source_of "$repo")"
  rm -rf "$here/docs/vendor/$repo"
  mkdir -p "$here/docs/vendor/$repo"
  printf 'https://github.com/%s @ %s\n' "$gh" "$(git -C "$src" rev-parse HEAD)" \
    > "$here/docs/vendor/$repo/SOURCE"
done

pages | while IFS='|' read -r repo src gh file path order extra; do
  dest="$here/docs/vendor/$repo/$file"
  mkdir -p "$(dirname "$dest")"
  {
    printf -- '---\npath: %s\nnav_order: %s\n' "$path" "$order"
    [ -n "$extra" ] && printf '%b\n' "$extra"  # %b: \n separates several keys
    printf -- '---\n'
    # pb-wiki renders no raw HTML, so a <details> block becomes a plain
    # heading. Only a link to another vendored page becomes a wiki link, so a
    # relative link to any other repo file (LICENSE, an example rule, a .md
    # that is not vendored) points at GitHub instead.
    # An anchor keeps GitHub's form. GitHub keeps a double hyphen where a
    # heading had " & " or " / " (#requestreply--responses); pb-wiki's ids
    # collapse it, and pb-wiki collapses a link's fragment the same way when
    # it renders, so the copy stays as upstream wrote it.
    sed -e 's/\r$//' \
        -e '/^<\/\{0,1\}details>$/d' \
        -e 's|^<summary><b>\(.*\)</b></summary>$|### \1|' \
        "$src/$file" |
      # A GitHub alert (`> [!NOTE]` or `> [!WARNING]`, then a `> **Title**`
      # line) becomes a pb-wiki callout, so the same source reads well in both.
      awk '
        /^> \[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\][[:space:]]*$/ {
          kind = ($0 ~ /WARNING|CAUTION/) ? "warning" : "note"
          inbox = 1; head = 1; next
        }
        inbox && /^>/ {
          line = $0; sub(/^> ?/, "", line)
          if (head) {
            head = 0
            if (line ~ /^\*\*.*\*\*$/) {
              gsub(/^\*\*|\*\*$/, "", line); print "::: " kind " " line; next
            }
            print "::: " kind
          }
          print line; next
        }
        inbox { if (head) print "::: " kind; print ":::"; inbox = 0 }
        { print }
        END { if (inbox) { if (head) print "::: " kind; print ":::" } }' |
      GH=$gh DIR=$(dirname "$file") \
      VENDORED=$(pages | awk -F'|' -v r="$repo" '$1 == r { print $4 }') perl -pe '
        BEGIN { %v = map { $_ => 1 } split /\s+/, $ENV{VENDORED} }
        # An image needs the file itself, not the GitHub page about it.
        s{(!\[[^\]]*\])\((?![a-z]+:|[#/])([^)\s]+)}{
          my ($alt, $p) = ($1, $2);
          my @out;
          for (split m{/}, "$ENV{DIR}/$p") {
            next if $_ eq "" || $_ eq ".";
            $_ eq ".." ? pop @out : push @out, $_;
          }
          "$alt(https://raw.githubusercontent.com/$ENV{GH}/main/" . join("/", @out);
        }ge;
        s{\]\((?![a-z]+:|[#/])([^)\s#]+)(#[^)\s]*)?\)}{
          my ($p, $f) = ($1, $2 // "");
          my @out;
          for (split m{/}, "$ENV{DIR}/$p") {
            next if $_ eq "" || $_ eq ".";
            $_ eq ".." ? pop @out : push @out, $_;
          }
          my $r = join("/", @out);
          $v{$r} ? "]($p$f)" : "](https://github.com/$ENV{GH}/blob/main/$r$f)";
        }ge'
  } > "$dest"
done

echo "vendored into docs/vendor/:"
cat "$here"/docs/vendor/*/SOURCE

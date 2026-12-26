#!/usr/bin/env bash
# assert-sextant-env.sh — does the sextant env file carry exactly sextant's figure keys?
# (SERV-242, SERV-368, SERV-374, SXT-97, SXT-162). Usage: assert-sextant-env.sh [file]
#
# sextant is the one service in this stack with an `env_file:` (SXT-1 Ruling 5):
# /home/magos/.config/sextant/sextant.env carries the figures about one person
# (and the ratios applied to them) that the host CLI and the container must
# read IDENTICALLY, Signet-managed under project `sextant`, never in this repo
# or in PROD_ENV_FILE.
#
# `want` is sextant's `envFigures` (internal/profile/profile.go), the source of
# truth. A sextant PR that adds or retires a key there edits this list in the same
# ordered change: add the name here BEFORE the Signet key lands in the file, remove
# it here only AFTER the key leaves the file, or every deploy fails at this step
# (SERV-368).
#
# SEXTANT_PROFILE_KEY (SXT-66) is a SECRET, not a figure: a random HMAC key that
# Signet generates and renders into the same file. It is OPTIONAL: present or absent
# both pass, so this guard can merge before the key lands and the key can land any
# time after, in either order, without a SERV-368-style outage. If present it must
# have a non-empty value. It becomes REQUIRED once the sextant release that requires
# it is promoted; moving it from `optional` to `want` is a follow-up (SERV-403).
#
# SEXTANT_UNMARKED_TITLE_COMP_KEEP (SXT-161) is a figure added here ahead of the sextant
# release that reads it. It is OPTIONAL on the same terms, so this guard can merge before
# the key is in the file and that release can follow. Once that release is
# promoted, moving it from `optional` to `want` is a follow-up (SERV-505). Do not
# remove it from this script while the key is in the file.
#
# Compose refuses to load a project whose env_file is missing, so without the file
# EVERY later deploy step fails with a message naming a path and not the reason. This
# says the reason, before anything pulls or recreates. The figures have no default, so
# the compose block does NOT use `required: false`.
#
# Names only, never a value and never a length: the file is mode 600 for a reason.
# The set check exists because `environment:` in the block wins over env_file, so a
# key outside the lists (a stray SEXTANT_SNAPSHOT_AT, say) would be silently ignored
# rather than applied.
set -uo pipefail
f="${1:-/home/magos/.config/sextant/sextant.env}"
if [ ! -r "$f" ]; then
  echo "Error: $f is missing or not readable by $(id -un)."
  echo "It is Signet-managed: signet render --project sextant   (SXT-1 Ruling 5, SERV-242)"
  exit 1
fi
want="SEXTANT_FLOOR_BASE SEXTANT_ONSITE_PREMIUM SEXTANT_LATERAL_PREMIUM SEXTANT_DESIGN_LIFT_START SEXTANT_DESIGN_LIFT_FULL"
optional="SEXTANT_PROFILE_KEY SEXTANT_UNMARKED_TITLE_COMP_KEEP"
have="$(grep -vE '^[[:space:]]*(#|$)' "$f" | cut -d= -f1 | sort -u)"
rc=0
for k in $want; do
  if ! grep -qE "^${k}=[^[:space:]]+" "$f"; then
    echo "Error: $f does not set $k (names only are printed here)."; rc=1
  fi
done
for k in $optional; do
  if grep -qE "^${k}=" "$f" && ! grep -qE "^${k}=[^[:space:]]+" "$f"; then
    echo "Error: $f sets the optional key $k with an empty value (names only are printed here)."; rc=1
  fi
done
allowed="$(printf '%s %s' "$want" "$optional" | tr ' ' '|')"
extra="$(printf '%s\n' "$have" | grep -vxE "($allowed)" || true)"
if [ -n "$extra" ]; then
  echo "Error: $f carries keys outside sextant's envFigures list; compose's environment: would silently win over them:"
  printf '%s\n' "$extra" | sed 's/^/  - /'; rc=1
fi
[ "$rc" -eq 0 ] && echo "sextant env file present, exactly the envFigures keys set (optional: $optional)."
exit "$rc"

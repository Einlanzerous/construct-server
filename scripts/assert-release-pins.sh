#!/usr/bin/env bash
# assert-release-pins.sh — does every first-party image in production sit on a numbered release?
# (SERV-604, SERV-88). Usage:
#
#   docker compose config --images | assert-release-pins.sh     image refs on stdin
#   assert-release-pins.sh --tag VALUE                          exit 0 if VALUE is a release, else 1
#
# Rule (magos, 2026-12-31): production only ever runs a numbered version, never a branch
# build such as `dev`. A first-party tag must be X.Y or X.Y.Z. Everything else is refused:
# `dev`, `main`, `latest`, a commit sha, `sha-2f641bd`, `1.2.3-rc.1`, `1.2.3+abc`, and an
# empty tag (a bare trailing `:`, which is an unset pin interpolated in).
#
# "First-party" is a registry prefix, ghcr.io/einlanzerous/, the same scope deploy.yml's
# check has always used. Third-party images (dozzle and cloudflared float on `latest`, others
# are digest-pinned) never start with it, so they are not looked at. The dev tier is another
# compose project and another workflow (deploy-dev.yml), which does not call this. Signet has
# no image, so no ref here names it; promote.yml's `route` job is the only guard for it.
#
# The shape is defined once for promote.yml in tools/promote-gate-app/src/release.ts (that
# one also knows signet's `v` and satlink's full version). test/release.test.ts runs both
# over the same values, so a change to one that is not made to the other fails CI.
#
# The regex is matched against the WHOLE string, so a value with a line break is refused
# (`grep -E` checks line by line and would pass `5.2` followed by a second line).
#
# Exit codes: 0 all release pins, 1 at least one is not, 2 usage error.

set -euo pipefail

# No leading zeros, matching release.ts.
readonly RELEASE='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*))?$'
readonly FIRST_PARTY='ghcr.io/einlanzerous/'

is_release() { [[ "$1" =~ $RELEASE ]]; }

if [ "${1:-}" = "--tag" ]; then
  [ $# -eq 2 ] || { echo "usage: assert-release-pins.sh --tag VALUE" >&2; exit 2; }
  is_release "$2"
  exit $?
fi
[ $# -eq 0 ] || { echo "usage: docker compose config --images | assert-release-pins.sh" >&2; exit 2; }

bad=()
count=0
while IFS= read -r ref || [ -n "$ref" ]; do
  case "$ref" in "$FIRST_PARTY"*) ;; *) continue ;; esac
  count=$((count + 1))
  tag=""
  # A digest ref has no tag to be a release; the last colon of a tagged ref is its tag.
  case "$ref" in *@*) ;; *:*) tag="${ref##*:}" ;; esac
  is_release "$tag" || bad+=("$ref")
done

if [ "${#bad[@]}" -gt 0 ]; then
  echo "Error: these first-party images are not pinned to a numbered release:"
  printf '  - %s\n' "${bad[@]}"
  echo
  echo "Production takes numbered releases only: X.Y or X.Y.Z, in the matching <SERVICE>_TAG"
  echo "in versions.env. A branch build (dev, main), latest, a commit sha or a pre-release"
  echo "(1.2.3-rc.1) is refused, and so is an empty tag. An empty tag or latest means a"
  echo "tag var was dropped and compose fell back to its default (SERV-88)."
  echo "Fix the pin and merge it: the pins are tracked in git, not in PROD_ENV_FILE (SERV-96)."
  exit 1
fi
if [ "$count" -eq 0 ]; then
  echo "Error: no first-party image found in the compose output, so nothing was checked." >&2
  exit 1
fi
echo "All $count first-party images are pinned to a numbered release."

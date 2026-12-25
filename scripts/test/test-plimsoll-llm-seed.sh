#!/usr/bin/env bash
# test-plimsoll-llm-seed.sh — prove the seed refuses what it should (PLIM-14, criterion 4).
#
# Runs the real scripts/plimsoll-llm-seed.sh against small FAKE models in temp
# directories (no real weights, no estate volume): a good seed must verify, and a
# wrong manifest digest, a corrupted blob and a missing blob must each fail before
# anything unverified lands in the destination.
#
# Then it starts the image docker-compose.yml pins for plimsoll-llm, with that
# service's env and hardening and no network, on a store the seed just wrote, mounted
# READ-ONLY, and asks it for the model (SERV-501). The store must come from the seed
# alone: a store any Ollama has written to already holds whatever that version creates
# at start, and hides that the seed does not. It loads no weights (the fake model has
# none), so a write Ollama might only attempt at load is not covered here.
#
# Needs docker, python3 with PyYAML, the pinned alpine and the pinned Ollama (about
# 1.6 GB to pull where it is not present).
#
# Usage: scripts/test/test-plimsoll-llm-seed.sh   (or `make plimsoll-llm-seed-test`)

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
SEED="$SCRIPT_DIR/../plimsoll-llm-seed.sh"
COMPOSE="$SCRIPT_DIR/../../docker-compose.yml"
ALPINE="alpine:3.23@sha256:fd791d74b68913cbb027c6546007b3f0d3bc45125f797758156952bc2d6daf40"
WORK="$(mktemp -d)"
SERVE="plimsoll-llm-seed-test-$$"
cleanup() {
	docker rm -f "$SERVE" >/dev/null 2>&1 || true
	# Files written by the container are root-owned; remove them from a container too.
	docker run --rm -v "$WORK:/w" "$ALPINE" \
		sh -c 'rm -rf /w/*' >/dev/null 2>&1 || true
	rm -rf "$WORK"
}
trap cleanup EXIT

fails=0
make_src() { # $1 = dir; prints the manifest digest
	local d="$1" b1 b2
	mkdir -p "$d/models/blobs" "$d/models/manifests/registry.ollama.ai/library/fake"
	printf 'SYNTHETIC weights one\n' >"$d/b1"
	printf 'SYNTHETIC config\n' >"$d/b2"
	b1="$(sha256sum "$d/b1" | cut -d' ' -f1)"
	b2="$(sha256sum "$d/b2" | cut -d' ' -f1)"
	mv "$d/b1" "$d/models/blobs/sha256-$b1"
	mv "$d/b2" "$d/models/blobs/sha256-$b2"
	printf '{"schemaVersion":2,"config":{"digest":"sha256:%s"},"layers":[{"digest":"sha256:%s"}]}' "$b2" "$b1" \
		>"$d/models/manifests/registry.ollama.ai/library/fake/1b"
	sha256sum "$d/models/manifests/registry.ollama.ai/library/fake/1b" | cut -d' ' -f1
}

run_seed() { # $1 = case dir, $2 = digest; returns the seed's exit code
	SEED_SRC="$1/src" SEED_DST="$1/dst" PLIMSOLL_LLM_MODEL=fake:1b PLIMSOLL_LLM_MODEL_DIGEST="$2" \
		"$SEED" >"$1/out" 2>&1
}

expect() { # $1 = name, $2 = want exit, $3 = got exit
	if [[ "$2" == "$3" ]]; then echo "ok    $1"; else echo "FAIL: $1 exited $3, want $2"; sed 's/^/      /' "$4"; fails=1; fi
}

# good
c="$WORK/good"; mkdir -p "$c/dst"; d="$(make_src "$c/src")"
rc=0; run_seed "$c" "$d" || rc=$?
expect "a good seed verifies" 0 "$rc" "$c/out"
[[ -f "$c/dst/manifests/registry.ollama.ai/library/fake/1b" ]] || { echo "FAIL: good seed wrote no manifest"; fails=1; }
rc=0; run_seed "$c" "$d" || rc=$?
expect "a second run re-verifies and succeeds" 0 "$rc" "$c/out"

# wrong digest
c="$WORK/digest"; mkdir -p "$c/dst"; make_src "$c/src" >/dev/null
rc=0; run_seed "$c" "$(printf '0%.0s' {1..64})" || rc=$?
expect "a manifest that is not the pinned digest is refused" 1 "$rc" "$c/out"
[[ -z "$(ls -A "$c/dst")" ]] || { echo "FAIL: a refused seed wrote to the destination"; fails=1; }

# corrupted blob
c="$WORK/corrupt"; mkdir -p "$c/dst"; d="$(make_src "$c/src")"
for f in "$c"/src/models/blobs/*; do printf 'tampered' >>"$f"; break; done
rc=0; run_seed "$c" "$d" || rc=$?
expect "a blob whose bytes do not match its name is refused" 1 "$rc" "$c/out"
[[ ! -e "$c/dst/manifests/registry.ollama.ai/library/fake/1b" ]] || { echo "FAIL: a manifest landed beside a bad blob"; fails=1; }

# missing blob
c="$WORK/missing"; mkdir -p "$c/dst"; d="$(make_src "$c/src")"
for f in "$c"/src/models/blobs/*; do rm -f "$f"; break; done
rc=0; run_seed "$c" "$d" || rc=$?
expect "a missing blob is refused" 1 "$rc" "$c/out"

# not a digest
c="$WORK/usage"; mkdir -p "$c/dst"; make_src "$c/src" >/dev/null
rc=0; run_seed "$c" "not-a-digest" || rc=$?
expect "a malformed digest is a usage error" 2 "$rc" "$c/out"

# manifests-v2: present and empty after a seed, and never allowed to shadow the pin
c="$WORK/good"
if [[ -d "$c/dst/manifests-v2" && -z "$(ls -A "$c/dst/manifests-v2")" ]]; then
	echo "ok    a seed leaves an empty manifests-v2"
else
	echo "FAIL: the seed did not leave an empty manifests-v2"; fails=1
fi
c="$WORK/shadow"; mkdir -p "$c/dst/manifests-v2/ollama.com/library/fake"; d="$(make_src "$c/src")"
echo '{}' >"$c/dst/manifests-v2/ollama.com/library/fake/1b"
rc=0; run_seed "$c" "$d" || rc=$?
expect "a manifests-v2 entry that would shadow the pin is refused" 1 "$rc" "$c/out"
[[ ! -e "$c/dst/blobs" ]] || { echo "FAIL: a refused seed wrote to the destination"; fails=1; }

# the pinned Ollama serves the seeded store read-only
c="$WORK/serve"; mkdir -p "$c/dst"
python3 - "$COMPOSE" "$c" <<'PY'
import hashlib, json, os, struct, sys, yaml
compose, case = sys.argv[1:]
svc = yaml.safe_load(open(compose))["services"]["plimsoll-llm"]
open(f"{case}/image", "w").write(svc["image"])
open(f"{case}/env", "w").write("".join(f"{e}\n" for e in svc["environment"]))

# The smallest file Ollama reads as a model: a GGUF header with metadata, no tensors.
def text(s):
    return struct.pack("<Q", len(s)) + s.encode()
kv = [text("general.architecture") + struct.pack("<I", 8) + text("llama")]
kv += [text(f"llama.{k}") + struct.pack("<II", 4, v)
       for k, v in (("context_length", 32), ("embedding_length", 8), ("block_count", 1))]
gguf = b"GGUF" + struct.pack("<IQQ", 3, 0, len(kv)) + b"".join(kv)
config = json.dumps({"model_format": "gguf", "model_family": "llama", "model_type": "1B",
                     "file_type": "F16", "architecture": "amd64", "os": "linux"}).encode()

root = f"{case}/src/models"
os.makedirs(f"{root}/blobs")
os.makedirs(f"{root}/manifests/registry.ollama.ai/library/fake")
def blob(data, media):
    digest = hashlib.sha256(data).hexdigest()
    open(f"{root}/blobs/sha256-{digest}", "wb").write(data)
    return {"mediaType": media, "digest": f"sha256:{digest}", "size": len(data)}
manifest = json.dumps({
    "schemaVersion": 2, "mediaType": "application/vnd.docker.distribution.manifest.v2+json",
    "config": blob(config, "application/vnd.docker.container.image.v1+json"),
    "layers": [blob(gguf, "application/vnd.ollama.image.model")]}, separators=(",", ":")).encode()
open(f"{root}/manifests/registry.ollama.ai/library/fake/1b", "wb").write(manifest)
open(f"{case}/digest", "w").write(hashlib.sha256(manifest).hexdigest())
PY
d="$(cat "$c/digest")"
rc=0; run_seed "$c" "$d" || rc=$?
expect "the model for the pinned Ollama seeds" 0 "$rc" "$c/out"
docker run -d --name "$SERVE" --network none --read-only --cap-drop ALL \
	--security-opt no-new-privileges:true --tmpfs /root/.ollama --tmpfs /tmp --memory 2g \
	--env-file "$c/env" -v "$c/dst:/models:ro" "$(cat "$c/image")" >/dev/null
for _ in $(seq 60); do
	docker logs "$SERVE" 2>&1 | grep -q 'Listening on' && break
	sleep 1
done
serves() { # $1 = name, rest = a command that must succeed
	local name="$1"; shift
	if "$@" >"$c/out" 2>&1; then echo "ok    $name"; else echo "FAIL: $name"; sed 's/^/      /' "$c/out"; fails=1; fi
}
# What the healthcheck runs, then what Plimsoll's readiness check reads, then the
# model's own metadata.
serves "the pinned Ollama lists models from a read-only seeded store" docker exec "$SERVE" ollama list
# shellcheck disable=SC2016 # expanded by the container's shell
serves "/api/tags reports the seeded model at the pinned digest" \
	docker run --rm --network "container:$SERVE" -e DIGEST="$d" "$ALPINE" \
	sh -c 'out=$(wget -qO- http://127.0.0.1:11434/api/tags) && echo "$out" && echo "$out" | grep -q "\"name\":\"fake:1b\".*\"digest\":\"$DIGEST\""'
serves "it reads the seeded model's metadata" docker exec "$SERVE" ollama show fake:1b
if docker exec "$SERVE" touch /models/x 2>/dev/null; then echo "FAIL: the store was writable, so this proved nothing"; fails=1; fi

[[ $fails -eq 0 ]] && echo "OK: the seed refuses every bad input, and the pinned Ollama serves what it writes." || exit 1

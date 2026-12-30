#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")/../.."
: "${BENCH_NETWORK:?Specify an isolated Docker network with the large bench fixture and reader}"
: "${BENCH_DB:?Specify the disposable database container name}"
: "${BENCH_CACHE:?Specify the disposable Memcached container name}"
[[ $(docker network inspect "$BENCH_NETWORK" --format '{{.Internal}}') == true ]]
out=$(mktemp -d)
echo "Benchmark output: $out"
export SECRET_KEY_BASE=$(openssl rand -hex 64)
measure() {
  local label=$1 image=$2
  cat script/performance/lists.rb script/performance/shares.rb |
    docker run --rm -i --network "$BENCH_NETWORK" --entrypoint bash -e SECRET_KEY_BASE \
      -e "DATABASE_URL=postgresql://postgres@$BENCH_DB/bench" -e RAILS_ENV=production \
      -e OPENPROJECT_HTTPS=false -e OPENPROJECT_HOST__NAME=127.0.0.1:18085 \
      -e "OPENPROJECT_CACHE__MEMCACHE__SERVER=$BENCH_CACHE:11211" -e OPENPROJECT_RAILS__CACHE__STORE=memcache \
      "$image" -ec 'cat >/tmp/lists.rb; bundle exec rails runner /tmp/lists.rb' | tee "$out/$label.log"
}
measure stock "${BASE_IMAGE:-openproject/openproject:18.0.3-slim}"
measure candidate "${CANDIDATE_IMAGE:-ghcr.io/eaopen/openproject:18.0.0-beta.2}"
measure previous "${PREVIOUS_IMAGE:-ghcr.io/eaopen/openproject:18.0.0-beta.1}"
python3 script/performance/compare_lists.py "$out/stock.log" "$out/previous.log" "$out/candidate.log"

#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")/../.."
base=${BASE_IMAGE:-openproject/openproject:18.0.3-slim}
db=$(docker run --rm -d --network none --tmpfs /var/lib/postgresql:rw,size=1g \
  -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_DB=bench "${PG_IMAGE:-postgres:18}")
trap 'docker stop -t 3 "$db" >/dev/null' EXIT
for i in {1..60}; do
  if docker exec "$db" pg_isready -h 127.0.0.1 -U postgres -d bench >/dev/null; then break; fi
  sleep 1
done
docker exec "$db" pg_isready -h 127.0.0.1 -U postgres -d bench
export SECRET_KEY_BASE=$(openssl rand -hex 64)
app=(docker run --rm -i --network "container:$db" --entrypoint bash
  -e SECRET_KEY_BASE -e RAILS_ENV=production -e SYNTHETIC_BENCH=1
  -e OPENPROJECT_HOST__NAME=localhost -e DATABASE_URL=postgresql://postgres@127.0.0.1/bench)
"${app[@]}" "$base" -ec 'cat >/tmp/fixtures.rb; bundle exec rake db:schema:load db:seed; bundle exec rails runner /tmp/fixtures.rb' <script/performance/seed.rb
out=$(mktemp -d)
echo "Benchmark output: $out"
measure() {
  local label=$1 image=$2
  shift 2
  "${app[@]}" "$@" "$image" -ec 'cat >/tmp/bench.rb; bundle exec rails runner /tmp/bench.rb' \
    <script/performance/bench.rb | tee "$out/$label.log"
}
if [[ "${LARGE:-0}" = 1 ]]; then
  docker exec -i "$db" psql -U postgres -d bench -v ON_ERROR_STOP=1 <script/performance/large.sql
fi
measure stock "$base"
mounts=()
for path in app/components/activities/item_component.rb app/components/activities/item_subtitle_component.rb app/models/activities/fetcher.rb lib/api/v3/activities/activity_eager_loading_wrapper.rb lib_static/plugins/acts_as_journalized/lib/journal_formatter/base.rb; do
  mounts+=(-v "$PWD/$path:/app/$path:ro")
done
measure candidate "$base" "${mounts[@]}"
if [[ -n "${EXTRA_IMAGE:-}" ]]; then measure extra "$EXTRA_IMAGE"; fi
python3 script/performance/check.py "$out"

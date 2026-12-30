#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
[[ ${BENCH_DISPOSABLE_CACHE:-} == 1 ]]
case "$1" in
  18086) id=0 ;;
  18087) id=1 ;;
  18085) id=2 ;;
  18088) id=3 ;;
  *) exit 1 ;;
esac
cache=oepb4cache$id
[[ $(docker network inspect oepb4qa -f '{{.Internal}}') == true ]]
[[ $(docker inspect "$cache" -f '{{range $k,$v := .NetworkSettings.Networks}}{{$k}}{{end}}') == oepb4qa ]]
[[ $(docker inspect "$cache" -f '{{.Config.Image}}') == memcached:1.6-alpine ]]
docker exec "$cache" sh -c 'printf "flush_all\r\nquit\r\n" | nc localhost 11211' | grep -q '^OK'

#!/usr/bin/env bash
# L7 · Redis : places restantes des sessions pendant le pic de la rentrée de septembre.
# Besoin : le 10/09/2026, 16 068 opérations en une journée (C4) ; Oracle doit verrouiller
# la ligne de la session (L4) : Redis absorbe la réservation (atomique, en mémoire),
# Oracle reçoit ensuite l'inscription confirmée.
# Kit : cd C:\bdd-kit\3-nosql && docker compose --profile redis up -d
set -euo pipefail
cd "$(dirname "$0")"
export MSYS_NO_PATHCONV=1
R() { docker exec -i redis redis-cli "$@"; }

R FLUSHALL >/dev/null
echo "== chargement des sessions de septembre 2026 (places restantes = capacité - confirmées)"
docker exec -i redis redis-cli --pipe < generes/redis_sessions.txt
R DBSIZE

# Script Lua : réservation d'un PARCOURS (plusieurs sessions) tout ou rien, atomique.
# KEYS = places:<id> ... ; ARGV[1] = id du panier ; ARGV[2] = durée de garde en secondes
LUA='for i, k in ipairs(KEYS) do
  local r = tonumber(redis.call("GET", k))
  if r == nil then return {-2, k} end
  if r < 1 then return {-1, k} end
end
for i, k in ipairs(KEYS) do redis.call("DECR", k) end
redis.call("SET", "panier:" .. ARGV[1], table.concat(KEYS, ","), "EX", tonumber(ARGV[2]))
return {1, "ok"}'
SHA=$(R SCRIPT LOAD "$LUA")
echo "script chargé : $SHA"

S1=$(R --raw KEYS 'places:*' | head -1)
echo "== démonstration sur $S1 : on la ramène à 2 places, puis 20 clients simultanés"
R SET "$S1" 2 >/dev/null
for i in $(seq 1 20); do (R EVALSHA "$SHA" 1 "$S1" "client$i" 600 | head -1 > /tmp/r07_$i.txt) & done; wait
echo "acceptés : $(cat /tmp/r07_*.txt | grep -c '^1$')   refusés : $(cat /tmp/r07_*.txt | grep -c '^-1$')   places restantes : $(R GET "$S1")"
rm -f /tmp/r07_*.txt

echo "== parcours sur 3 sessions dont une pleine : rien n'est décompté"
A=$(R --raw KEYS 'places:*' | sed -n 2p); B=$(R --raw KEYS 'places:*' | sed -n 3p)
echo "avant : $A=$(R GET $A) $B=$(R GET $B) $S1=$(R GET $S1)"
R EVALSHA "$SHA" 3 "$A" "$B" "$S1" parcoursX 600
echo "après : $A=$(R GET $A) $B=$(R GET $B) $S1=$(R GET $S1)"

echo "== panier gardé 10 minutes puis expiré automatiquement (TTL)"
P=$(R --raw KEYS "panier:client*" | head -1); echo "$P : TTL $(R TTL "$P") s"
R --raw KEYS 'panier:*' | wc -l

echo "== débit mesuré (100 000 réservations, 50 clients) sur une session de test"
R SET places:bench 100000000 >/dev/null
docker exec redis redis-benchmark -q -n 100000 -c 50 EVALSHA "$SHA" 1 places:bench __rand_int__ 600 | tr "\r" "\n" | tail -1
echo "== mémoire utilisée"
R INFO memory | grep -E '^used_memory_human'

#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

# Mesma versão do CI: a 3.x recusa o `[inbucket]` do config.toml.
cli() { npx --yes supabase@2.117.0 "$@"; }

# Sem isto o Docker publica Kong (:54321) e Postgres (:54322) em 0.0.0.0, e o
# schema REST inteiro responde à rede sem chave.
BIND_ADDRESS="${SUPABASE_BIND_ADDRESS:-127.0.0.1}"
NETWORK="deskcomm-supabase-${BIND_ADDRESS//./-}"

ensure_network() {
  docker network inspect "$NETWORK" >/dev/null 2>&1 && return 0
  docker network create \
    -o "com.docker.network.bridge.host_binding_ipv4=$BIND_ADDRESS" "$NETWORK" >/dev/null
}

json_value() {
  local key="$1"
  node -e 'let s=""; process.stdin.on("data", c => s += c).on("end", () => {
    const v = JSON.parse(s)[process.argv[1]];
    process.stdout.write(v == null ? "" : String(v));
  })' "$key"
}

start_without_legacy_migrations() {
  local backup_dir
  backup_dir="$(mktemp -d "${TMPDIR:-/tmp}/deskcomm-migrations.XXXXXX")"
  restore() {
    # O EXIT trap pode executar depois que esta função saiu do escopo. Não
    # dependa de uma variável local no trap: com `set -u`, isso mascara o erro
    # real do `supabase start` como "backup: unbound variable".
    if [[ -d "${DESKCOMM_MIGRATIONS_BACKUP_DIR:-}/migrations" ]]; then
      rm -rf supabase/migrations
      mv "$DESKCOMM_MIGRATIONS_BACKUP_DIR/migrations" supabase/migrations
    fi
    if [[ -n "${DESKCOMM_MIGRATIONS_BACKUP_DIR:-}" ]]; then
      rmdir "$DESKCOMM_MIGRATIONS_BACKUP_DIR" 2>/dev/null || true
    fi
    DESKCOMM_MIGRATIONS_BACKUP_DIR=""
  }
  DESKCOMM_MIGRATIONS_BACKUP_DIR="$backup_dir"
  trap restore EXIT

  # A cadeia histórica contém migrations fora de ordem e dependências que só
  # existiam no Supabase Cloud. O baseline é o artefato de instalação fresca.
  mv supabase/migrations "$backup_dir/migrations"
  mkdir supabase/migrations
  cli start --network-id "$NETWORK" "$@"
  restore
  trap - EXIT
}

status_json() { cli status -o json; }

database_url() {
  local db_url
  db_url="$(status_json | json_value DB_URL)"
  [[ -n "$db_url" && "$db_url" != "null" ]] || {
    printf 'Supabase não retornou DB_URL.\n' >&2
    return 1
  }
  printf '%s' "$db_url"
}

# O baseline tem `drop column` e `delete from`: sozinho, só roda em banco sem usuário.
apply_baseline_if_fresh() {
  local db_url has_users
  db_url="$(database_url)"
  has_users="$(docker run --rm --network host postgres:15-alpine \
    psql "$db_url" -v ON_ERROR_STOP=1 -tAc 'select exists (select 1 from auth.users)')"
  case "$has_users" in
    f) apply_baseline ;;
    t) printf 'Banco já tem dados: baseline não reaplicado. Para atualizar o schema, faça backup e rode: %s apply-baseline\n' "$0" >&2 ;;
    *)
      printf 'Não deu para saber se o banco tem dados; baseline não aplicado.\n' >&2
      return 1
      ;;
  esac
}

apply_baseline() {
  local db_url
  db_url="$(database_url)"
  docker run --rm --network host postgres:15-alpine \
    psql "$db_url" -v ON_ERROR_STOP=1 -c \
    'create extension if not exists "uuid-ossp";
     create extension if not exists pgcrypto;
     create extension if not exists vector;
     create extension if not exists citext;
     create extension if not exists pg_trgm;'
  docker run --rm --network host \
    -v "$ROOT_DIR/supabase/baseline.sql:/tmp/deskcomm-baseline.sql:ro" \
    postgres:15-alpine \
    psql "$db_url" -v ON_ERROR_STOP=1 -f /tmp/deskcomm-baseline.sql
}

case "${1:-}" in
  start)
    ensure_network
    start_without_legacy_migrations
    apply_baseline_if_fresh
    ;;
  status)
    status_json
    ;;
  apply-baseline)
    apply_baseline
    ;;
  stop)
    cli stop
    ;;
  *)
    printf 'Uso: %s {start|status|apply-baseline|stop}\n' "$0"
    exit 2
    ;;
esac

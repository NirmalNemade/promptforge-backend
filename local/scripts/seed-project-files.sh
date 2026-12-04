#!/usr/bin/env bash
# Upload seed files for a project into MinIO + workspace DB (local dev helper).
set -euo pipefail

PROJECT_ID="${1:-2}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SEED_DIR="${SCRIPT_DIR}/../seed/project-${PROJECT_ID}"
POSTGRES_CONTAINER="${POSTGRES_CONTAINER:-lovable-postgres}"
MINIO_CONTAINER="${MINIO_CONTAINER:-lovable-minio}"
MINIO_USER="${MINIO_ROOT_USER:-minioadmin}"
MINIO_PASS="${MINIO_ROOT_PASSWORD:-minioadmin123}"
BUCKET="projects"

if [[ ! -d "$SEED_DIR" ]]; then
  echo "Seed directory not found: $SEED_DIR"
  exit 1
fi

echo "Seeding project ${PROJECT_ID} from ${SEED_DIR}"

docker exec "$MINIO_CONTAINER" mc alias set local http://localhost:9000 "$MINIO_USER" "$MINIO_PASS" >/dev/null

while IFS= read -r -d '' file; do
  rel="${file#"$SEED_DIR"/}"
  object_key="${PROJECT_ID}/${rel}"
  echo "  -> ${object_key}"

  docker cp "$file" "${MINIO_CONTAINER}:/tmp/seed-file"
  docker exec "$MINIO_CONTAINER" mc cp "/tmp/seed-file" "local/${BUCKET}/${object_key}" >/dev/null
  docker exec "$MINIO_CONTAINER" rm -f /tmp/seed-file

  docker exec "$POSTGRES_CONTAINER" psql -U user -d lovable-workspace-db -v ON_ERROR_STOP=1 -c \
    "INSERT INTO project_files (path, minio_object_key, project_id, created_at, updated_at)
     VALUES ('${rel}', '${object_key}', ${PROJECT_ID}, now(), now())
     ON CONFLICT DO NOTHING;" 2>/dev/null || \
  docker exec "$POSTGRES_CONTAINER" psql -U user -d lovable-workspace-db -v ON_ERROR_STOP=1 -c \
    "DELETE FROM project_files WHERE project_id = ${PROJECT_ID} AND path = '${rel}';
     INSERT INTO project_files (path, minio_object_key, project_id, created_at, updated_at)
     VALUES ('${rel}', '${object_key}', ${PROJECT_ID}, now(), now());"
done < <(find "$SEED_DIR" -type f -print0)

echo "Done. Files in DB:"
docker exec "$POSTGRES_CONTAINER" psql -U user -d lovable-workspace-db -c \
  "SELECT path FROM project_files WHERE project_id = ${PROJECT_ID} ORDER BY path;"

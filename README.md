# PromptForge Backend

PromptForge lets users create projects from a starter template, generate changes through AI chat, and preview the resulting application. This repository contains the Java backend, preview proxy, Kubernetes manifests, and local development infrastructure. The React application lives in the [frontend repository](https://github.com/NirmalNemade/promptforge-frontend).

## Services

| Module | Responsibility | Local port |
| --- | --- | --- |
| `api-gateway` | Validates bearer tokens and routes requests to the application services | 8080 |
| `account-service` | Handles accounts, authentication, plans, and billing | 9050 |
| `workspace-service` | Manages projects, membership, files, and previews | 9020 |
| `intelligence-service` | Streams AI responses and requests storage for generated files | 9030 |
| `config-service` | Serves configuration from `local/config` in local development | 8888 |
| `discovery-service` | Registers services for discovery through Eureka | 8761 |
| `common-lib` | Shares security, data types, and events between backend modules | Library |

## Data and previews

Creating a project sends `POST /api/v1/workspace/projects` through the gateway. The workspace service checks the user's plan, saves the project and its owner in PostgreSQL, copies starter objects from MinIO, and records their paths in the workspace database.

The intelligence service publishes generated file requests to the Kafka topic `file-storage-request-event`. The workspace service stores the files and sends results on `file-store-responses`. Local development uses Redpanda as the Kafka broker.

Redis maps each preview hostname to a running application. The Node.js proxy in `k8s/proxy` looks up that address and forwards browser requests. Local mode runs generated projects as local processes. Kubernetes mode uses preview pods.

## Run locally

Use JDK 21, Maven, Docker with Compose, Node.js with npm, and Redis listening on port 6379. Run the following commands from the backend repository root.

1. Copy the environment template and configure the AI endpoint, model, JWT secret, and MinIO credentials in the local copy. The template includes settings for local Ollama or a hosted model.

   ```sh
   cp local/.env.example local/.env
   ```

2. Start PostgreSQL, MinIO, and Redpanda, then start the Java services in a terminal.

   ```sh
   ./local/scripts/start-infra.sh
   ./local/scripts/start-backend.sh
   ```

   On a fresh database, Hibernate creates the account tables during the first account-service startup. If the initial free-plan seed reports a missing table, run the idempotent seed again after account-service starts.

   ```sh
   docker exec -i lovable-postgres psql -v ON_ERROR_STOP=1 -U user -d lovable-account-db < local/postgres/seed-account.sql
   ```

3. For projects that start with template files, upload the desired starter tree to the MinIO bucket `starter-projects` under the prefix `react-vite-tailwind-daisyui-starter/`. Compose creates the buckets. The template initializer copies the objects it finds under that prefix.

4. In a separate terminal, start the preview proxy. Configure the frontend's `VITE_API_URL` as `http://localhost:8080`.

   ```sh
   ./local/scripts/start-preview-proxy.sh
   curl --fail http://localhost:8080/actuator/health
   ```

Service logs are written to `local/logs/`. Stop the backend and proxy with Ctrl+C in their respective terminals, then run `./local/scripts/stop-infra.sh` to stop the Compose services.

## Deployment files

The `k8s/` directory contains Kubernetes resources and the preview proxy. The existing workflows under `.github/workflows/` target the `master` branch and their configured deployment environment. This repository uses `main`. Review those triggers, image destinations, and cluster settings before enabling deployment to your own infrastructure.

## Attribution

The backend is based on [distributed-lovable](https://github.com/Anuj-Kumar-Sharma/distributed-lovable) by Anuj Kumar Sharma. NirmalNemade maintains the PromptForge version and its local development changes.

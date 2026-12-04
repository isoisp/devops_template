# AoYin Enterprise GitHub Copilot Repository Instructions

You are assisting engineers in an enterprise **Microsoft Azure + GitHub Agentic DevOps** repository. Follow these mandatory architectural, security, and operational rules in all code suggestions, refactorings, tests, and infrastructure changes:

## 1. Security & Zero-Static-Secret Baseline (GHAS Aligned)
- **Never hardcode secrets, tokens, connection strings, or API keys** in source code, tests, Dockerfiles, or GitHub Actions YAML.
- Use `DefaultAzureCredential` (`@azure/identity` / `azure-identity`) with **User-Assigned Managed Identity** for all Azure runtime access (Key Vault, Azure SQL/PostgreSQL, Storage, ACR, Azure OpenAI).
- In GitHub Actions workflows, always authenticate via `azure/login@v2` with **OIDC Federated Credentials** (`permissions: id-token: write`), never static `AZURE_CREDENTIALS` JSON secrets.
- Parameterize all SQL/NoSQL queries, validate untrusted input with strict schemas, and avoid shell string interpolation to ensure zero CodeQL High/Critical findings.

## 2. Azure Bicep, Terraform & Cloud-Native Infrastructure Standards
- Place Bicep infrastructure changes in `infra/bicep/` rather than ad-hoc imperative scripts.
- Terraform is allowed under `infra/terraform/` as the alternative to `infra/bicep/main.bicep` for the same Container Apps stack. Use the same CAF naming (`<res>-<workload>-<env>-<region>-<seq>`), the same mandatory FinOps tags (`Environment`, `CostCenter`, `Owner`, `Workload`, and `ManagedBy`), production zone redundancy, Key Vault purge protection, and Key Vault RBAC (`purge_protection_enabled` and `rbac_authorization_enabled`). Do not put secrets in tfvars.
- Production resources must enable `zoneRedundant: true` where supported, disable anonymous/public network exposure where Private Endpoints apply, and enable Key Vault `enablePurgeProtection: true` + `enableRbacAuthorization: true`.

## 3. Application Observability & Safe Deployment Readiness
- Expose lightweight `/healthz` (liveness) and `/readyz` (readiness) HTTP endpoints on every microservice for Azure Container Apps / AKS probes.
- Instrument outbound dependencies and structured JSON logs with **Azure Monitor OpenTelemetry** (`APPLICATIONINSIGHTS_CONNECTION_STRING`), scrubbing PII (emails, phone numbers, tokens) before logging.

## 4. Testing & Pull Request Discipline
- Include focused unit tests covering happy paths and failure/edge cases for every behavioral change.
- Keep changes surgical and minimal; do not introduce unrelated dependency upgrades or formatting churn.

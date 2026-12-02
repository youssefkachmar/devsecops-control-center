# DevSecOps Control Center (DSOC)

**Secure container delivery, infrastructure as code, and deployment visibility on Microsoft Azure.**

[![Azure](https://img.shields.io/badge/Cloud-Microsoft%20Azure-0078D4?logo=microsoftazure&logoColor=white)](https://azure.microsoft.com/)
[![Terraform](https://img.shields.io/badge/IaC-Terraform-7B42BC?logo=terraform&logoColor=white)](https://www.terraform.io/)
[![Docker](https://img.shields.io/badge/Containers-Docker-2496ED?logo=docker&logoColor=white)](https://www.docker.com/)
[![GitHub Actions](https://img.shields.io/badge/CI%2FCD-GitHub%20Actions-2088FF?logo=githubactions&logoColor=white)](../../actions)
[![Trivy](https://img.shields.io/badge/Security-Trivy-1904DA?logo=trivy&logoColor=white)](https://trivy.dev/)
[![FastAPI](https://img.shields.io/badge/Dashboard-FastAPI-009688?logo=fastapi&logoColor=white)](https://fastapi.tiangolo.com/)

## Overview

DSOC is a cloud security and DevSecOps project that integrates vulnerability scanning into the container delivery lifecycle. Docker images are built and evaluated by automated security gates before release. Approved GLPI images are deployed to Azure Container Apps, while an intentionally vulnerable inventory application demonstrates automated rejection.

A custom web dashboard centralizes real vulnerability reports, CI/CD outcomes, Azure revision states, container events and remediation recommendations. The project uses actual cloud and pipeline data rather than simulated monitoring results.

## Architecture

```mermaid
flowchart TD
    Git[GitHub repository] --> G[GLPI CI/CD]
    Git --> I[Inventory lab CI]
    Git --> T[Terraform validation and IaC scan]
    G --> GS[Docker build and Trivy scan]
    I --> IS[Docker build and Trivy scan]
    GS --> GG{Security gate}
    IS --> IG{Security gate}
    GG -->|Accepted| Hub[Docker Hub]
    GG -->|Rejected or error| B1[Release blocked]
    IG -->|Rejected or error| B2[Release blocked]
    IG -->|Accepted| Lab[Lab eligibility only]
    Hub --> Deploy[Azure deployment via OIDC]
    Deploy --> GLPI[GLPI Container App]
    G --> Reports[(Azure Blob Storage)]
    I --> Reports
    subgraph Azure[Microsoft Azure]
        GLPI -->|Private TLS connection| DB[(MySQL Flexible Server)]
        GLPI --> Files[(Azure Files)]
        GLPI --> Logs[Log Analytics]
        Dash[DSOC Dashboard] --> Logs
        Dash -->|Read-only managed identity| Reports
        Dash -->|Read-only ARM queries| ARM[Azure Resource Manager]
        ARM -. Revision status .-> GLPI
    end
    User[Authorized operator] -->|HTTPS + IP restriction + authentication| Dash
```

The Container Apps environment and storage resources are in France Central. MySQL is hosted in Poland Central, connected through virtual network peering and private DNS. GLPI configuration, files and marketplace data use persistent Azure File shares. Terraform manages the infrastructure; infrastructure plans and applies are performed locally, while GitHub Actions validates and scans the IaC configuration.

## Technology stack

| Layer | Technologies |
| --- | --- |
| Cloud infrastructure | Azure Container Apps, Virtual Network, VNet Peering, Private DNS |
| Infrastructure as Code | Terraform, AzureRM provider, Azure Blob remote state |
| Applications | GLPI (PHP / Apache), Inventory Manager (Node.js / JavaScript) |
| Containers and registry | Docker, Docker Hub |
| CI/CD | GitHub Actions |
| Security | Trivy image and IaC scanning, security gates |
| Persistence | Azure Database for MySQL Flexible Server, Azure Files |
| Observability | Azure Monitor, Log Analytics, Azure Resource Manager |
| Dashboard | Python, FastAPI, HTML, CSS, JavaScript |
| Access control | Azure managed identities, OIDC, RBAC, HTTPS, IP allowlists |

## CI/CD workflows

| Workflow | Purpose |
| --- | --- |
| [`devsecops.yml`](.github/workflows/devsecops.yml) | Build GLPI, scan, enforce the security gate, publish the approved image, deploy and verify Azure revision readiness, archive results. |
| [`inventory.yml`](.github/workflows/inventory.yml) | Build and scan the intentionally vulnerable image, enforce the same gate and archive the result. No production deployment target is configured. |
| [`terraform.yml`](.github/workflows/terraform.yml) | Terraform formatting, initialization, validation and Trivy IaC security scanning. No automated infrastructure apply. |

The workflows use application-specific path filters to avoid unnecessary builds. GitHub Actions authenticates to Azure using OpenID Connect (OIDC), without a long-lived Azure client secret. Image publishing uses Docker Hub credentials stored in GitHub Actions secrets.

### Security gate policy

The image scan archives HIGH and CRITICAL findings in JSON format. The release gate rejects images containing **CRITICAL vulnerabilities with a reported fix** (`ignore-unfixed: true`). Scanner errors also prevent release. HIGH findings and critical findings without a reported fix remain visible for review.

- **Accepted:** GLPI can be published and deployed when the gate and other required jobs succeed.
- **Rejected:** the release job is blocked; the security report is still archived when available.
- **Unknown:** historical reports without matching CI outcome metadata retain an unknown status rather than an inferred decision.

Passing the gate does not imply an image is vulnerability-free or suitable for unrestricted production use.

## Demonstration results

Snapshot from the verified project demonstration on **2 December 2026**:

| Application | Critical findings | High findings | Critical with fix | Gate | Deployment |
| --- | ---: | ---: | ---: | --- | --- |
| GLPI | 4 | 253 | 0 | Accepted | Deployed |
| Inventory Manager | 3 | 51 | 2 | Rejected | Blocked |

These are individual findings from the latest archived scan per application, not unique CVEs. The values may change as vulnerability databases and container images evolve.

- [Successful GLPI CI/CD run](https://github.com/youssefkachmar/devsecops-control-center/actions/runs/46864255810)
- [Inventory security rejection run](https://github.com/youssefkachmar/devsecops-control-center/actions/runs/46864255669)
- [All GitHub Actions runs](https://github.com/youssefkachmar/devsecops-control-center/actions)

The demonstration also verified GLPI ticket persistence after a container restart, dashboard access to 12 archived reports, live Azure revision information, Log Analytics events, HTTP 401 for unauthenticated dashboard API requests, and a Terraform plan with no pending infrastructure changes.

## DSOC dashboard

The read-only security console provides:

| Page | Function |
| --- | --- |
| Overview | Security summary, application-specific vulnerability trends and gate outcomes |
| Applications | Scanned applications and their latest security decisions |
| Pipeline runs | Historical CI/CD outcomes and links to GitHub Actions |
| Deployments | Current Azure image, provisioning status and revision readiness |
| Logs & Events | Searchable container console logs and platform events from Log Analytics |
| Vulnerabilities | CVEs, affected packages, severity and reported fixed versions |
| Remediation | Prioritized findings with available fixes and rebuild/rescan recommendations |
| Problems | Scan-derived security and pipeline issues |
| Data sources | Report collection status and monitoring coverage |

The dashboard reads the latest 40 archived scan reports and matching status files from Blob Storage, using a system-assigned managed identity. It queries Azure Resource Manager and Log Analytics with read-only permissions. It does not perform automatic patching or claim to measure HTTP uptime from revision readiness.

### Report storage format

```text
security-reports/
├── glpi/<run_id>/<commit_sha>.json
├── glpi/<run_id>/<commit_sha>.status.json
├── inventory/<run_id>/<commit_sha>.json
└── inventory/<run_id>/<commit_sha>.status.json
```

The `.json` files contain Trivy findings. The `.status.json` files record actual security gate and deployment outcomes, linking each report to its application, GitHub run and commit.

## Repository structure

```text
.
├── .github/workflows/
│   ├── devsecops.yml        # GLPI CI/CD
│   ├── inventory.yml        # Vulnerable application security test
│   └── terraform.yml        # IaC validation and security scanning
├── glpi-custom/             # GLPI image, Apache config and entrypoint
├── vulnerable-app/          # Inventory Manager lab application
├── dashboard/              # FastAPI backend, web interface and tests
├── terraform/
│   ├── main.tf             # Core Azure resources and applications
│   ├── mysql-poland.tf      # Cross-region networking for MySQL
│   ├── monitoring.tf        # Log Analytics, diagnostics and RBAC
│   ├── variables.tf
│   ├── outputs.tf
│   └── terraform.tfvars.example
└── README.md
```

## Getting started

### Prerequisites

- Git, Docker, Terraform and Azure CLI
- An Azure subscription with permissions to create resources and assign roles
- A Docker Hub account and access to GitHub Actions
- A configured Azure federated identity for the CI/CD workflows

```powershell
git clone https://github.com/youssefkachmar/devsecops-control-center.git
cd devsecops-control-center
```

### Local dashboard smoke test

Build the dashboard and provide a verifier for a local test password. The following commands prompt for a password and compute its SHA-256 verifier without putting the password in the command line.

```powershell
docker build -t dsoc-dashboard:local ./dashboard
$password = Read-Host "Local test password"
$sha = [System.Security.Cryptography.SHA256]::Create()
$hash = [BitConverter]::ToString($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($password))).Replace("-", "").ToLower()
$sha.Dispose()
Remove-Variable password
docker run --rm -p 127.0.0.1:8000:8000 -e "DASHBOARD_PASSWORD_SHA256=$hash" dsoc-dashboard:local
```

Open `http://localhost:8000` and sign in as `admin` using the password entered above. The local interface can load without Azure connectivity, but live data requires configured Azure credentials and storage network access. No sample data is substituted for unavailable live data.

For unit tests with the dashboard dependencies installed:

```powershell
cd dashboard
python -m unittest discover -s tests -v
```

### Azure infrastructure

The Terraform configuration reflects the deployed lab environment, rather than a turnkey multi-tenant template. Before provisioning a new environment, review the region and naming settings, network ranges and ingress allowlists, remote backend configuration, database bootstrap requirements and CI workflow resource names. Update the workflow targets to match the new resources.

Start with `terraform/terraform.tfvars.example`, copy it to a private `terraform.tfvars`, and supply the required variables. The example predates dashboard V4: provide `dashboard_password_sha256` separately, for example through `TF_VAR_dashboard_password_sha256`. Enable MySQL and application deployment only after the appropriate networking, database user and approved images are ready. Do not commit secrets or state files.

```powershell
az login
terraform -chdir=terraform init
terraform -chdir=terraform fmt -check
terraform -chdir=terraform validate
terraform -chdir=terraform plan -out=infra.tfplan
```

Configure the remote state backend as required by your environment before initialization. Review the saved plan carefully; apply it only when all changes are intended:

```powershell
terraform -chdir=terraform apply infra.tfplan
```

The application workflows require these GitHub Actions secrets:

| Secret | Purpose |
| --- | --- |
| `AZURE_CLIENT_ID` | Federated Azure identity client ID |
| `AZURE_TENANT_ID` | Azure tenant ID |
| `AZURE_SUBSCRIPTION_ID` | Target Azure subscription |
| `DOCKERHUB_USERNAME` | Container registry account |
| `DOCKERHUB_TOKEN` | Registry access token |

For the dashboard, the Azure runtime also requires `REPORTS_STORAGE_ACCOUNT`, `REPORTS_CONTAINER`, `GLPI_RESOURCE_ID`, `DASHBOARD_RESOURCE_ID`, `LOG_ANALYTICS_WORKSPACE_ID` and the secret-backed `DASHBOARD_PASSWORD_SHA256`. Terraform configures these for the deployed environment.

## Security and limitations

- The dashboard uses HTTPS, restricted ingress and single-administrator HTTP Basic authentication. The password verifier is supplied through an Azure Container App secret; it is not embedded in the source image. Use a strong unique password and stronger identity management for production.
- Dashboard permissions are read-only for reports and monitoring. GitHub deployment permissions are broader and should be narrowed further for production use.
- Terraform state and saved plans can contain sensitive values and must be protected even when variables are marked `sensitive`.
- GLPI still contains unresolved vulnerabilities. The selected gate is a demonstration policy, not a comprehensive risk acceptance framework.
- Inventory Manager contains intentionally outdated dependencies and is strictly a scan-only lab. Do not publish or expose it publicly.
- Historical reports may lack status metadata; the dashboard preserves these as unknown. Log ingestion can be delayed.
- Some GitHub Actions versions emit Node.js runtime deprecation warnings. These did not prevent the verified demonstration but should be updated and retested.
- Azure resources may incur charges. Review consumption and remove lab resources when no longer needed.

## Author

[Youssef Kachmar](https://github.com/youssefkachmar) — academic project in cloud computing, cybersecurity and DevSecOps.

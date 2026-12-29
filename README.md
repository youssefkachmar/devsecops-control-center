# DevSecOps Control Center

**What happens when a Docker image fails a security check?** In this project, the pipeline blocks the release and keeps the scan report. Our dashboard shows which dependency caused the failure and what happened on the next push.

We built DSOC as a team of three in the Cybersecurity, Cloud and AI program at EST Kénitra. We used GLPI for a full deployment, a deliberately vulnerable inventory app for testing, and a small weather app to demonstrate a fix in one line.

[Run locally](#run-locally) · [See the demo](#the-weather-app-demo) · [Configure Azure](#using-your-own-azure-subscription) · [Workflows](.github/workflows/)

## The weather app demo

We changed only the Lodash version in the [Dockerfile](weather-app/Dockerfile). Both runs used the same security policy.

| Run | Lodash | Critical with a fix | High | Outcome |
| --- | --- | ---: | ---: | --- |
| [#8](https://github.com/youssefkachmar/devsecops-control-center/actions/runs/50275115018) | 4.17.11 | 1 | 28 | Blocked before release |
| [#9](https://github.com/youssefkachmar/devsecops-control-center/actions/runs/50275846351) | 4.18.1 | 0 | 25 | Deployed to Azure |

Trivy identified [CVE-2019-10744](https://www.cve.org/CVERecord?id=CVE-2019-10744) in the first image. The first patched version for this issue was 4.17.12. We used 4.18.1 for the second run.

**Why did the second image pass with 25 high findings?** The report includes high and critical findings. The release check only blocks images with at least one critical vulnerability that has a known fix. The remaining findings still need review. These counts come from our demo and can change as the base image and Trivy database evolve.

## Run locally

To try the weather app, start Docker and run these commands from a terminal with Git installed. You can skip Azure, GitHub Actions and Docker Hub credentials for this step.

```sh
git clone https://github.com/youssefkachmar/devsecops-control-center.git
cd devsecops-control-center
docker build -t dsoc-weather:local ./weather-app
docker run --rm -p 127.0.0.1:8080:80 dsoc-weather:local
```

Open [localhost:8080](http://localhost:8080) and search for a city. The [Node.js server](weather-app/server.js) serves the page and Lodash. The browser fetches live data from [Open-Meteo](https://open-meteo.com/), so you'll need internet access. Press **Ctrl+C** to stop the container.

With the Trivy CLI installed, you can run the two checks locally from another terminal while the image is available.

```sh
trivy image --severity HIGH,CRITICAL dsoc-weather:local
trivy image --severity CRITICAL --ignore-unfixed --exit-code 1 dsoc-weather:local
```

The first command lists findings. The second returns exit code 1 for matching vulnerabilities. If the command fails, read the output to distinguish a security finding from a scanner error.

## How it works

```mermaid
flowchart TD
    A[GitHub Actions] --> B[Build Docker image]
    B --> C[Scan with Trivy]
    C --> D{Fixable critical finding?}
    D -->|Yes| E[Block release]
    D -->|No| F[Publish approved image to Docker Hub]
    F --> G[Azure Container Apps]
    E --> H[Azure Blob Storage]
    G -->|Deployment outcome| H
    C -->|Scan report| H
    H --> I[DSOC dashboard]
    G -->|Logs| J[Log Analytics]
    J --> I
```

The diagram follows the weather app release. GitHub Actions archives reports and outcomes when a report is available, including after a rejection. The inventory lab ends after the security check and reporting.

| Workflow | Purpose |
| --- | --- |
| [Weather app](.github/workflows/weather-app.yml) | Builds, scans and creates the demo app on Azure. Also supports a manual reset. |
| [GLPI](.github/workflows/devsecops.yml) | Builds the [custom image](glpi-custom/) and updates an existing GLPI app on eligible pushes to main. A manual scan skips the deployment. |
| [Inventory](.github/workflows/inventory.yml) | Scans the [vulnerable lab](vulnerable-app/). Keep it isolated and never expose it publicly. |
| [Terraform](.github/workflows/terraform.yml) | Checks formatting and validates the infrastructure configuration. Provisioning is separate. |

## Dashboard

The [FastAPI dashboard](dashboard/) reads archived reports, Azure application status and logs. To follow a deployment, open **Pipeline runs**, filter by **weather-app**, then select **Inspect** on a rejected run. Compare it with the next accepted run. Use **Logs & Events** to check what happened after startup.

To test the dashboard process locally, run these commands from the repository root.

```sh
docker build -t dsoc-dashboard:local ./dashboard
docker run --rm -p 127.0.0.1:8000:8000 dsoc-dashboard:local
```

Open [localhost:8000/health](http://localhost:8000/health). A healthy process returns `{"status":"ok","service":"control-center"}`. This check does not test Azure access. The full interface requires authentication and configured data sources.

## Using your own Azure subscription

> [!IMPORTANT]
> The checked-in workflows contain resource names from our lab. Review them before enabling Actions in a fork. Azure resources can incur charges, and the weather workflow creates a publicly accessible endpoint.

1. **Choose your resource names.** Review [main.tf](terraform/main.tf), [variables.tf](terraform/variables.tf) and the [example variables](terraform/terraform.tfvars.example). Choose a unique suffix of 6–10 lowercase letters or digits. Replace the lab IP allowlists with your own trusted ranges. Check regional availability for France Central and Poland Central.
2. **Prepare Terraform.** The configuration declares an Azure Storage backend. For deployment, configure your own state storage, container and key. Keep state, plans, credentials and local variable files private. The example omits the required `dashboard_password_sha256` input. Supply a SHA-256 hex digest of a strong, unique dashboard password through a protected variable.
3. **Provision in stages.** Start with the application flags disabled. Review the plan before applying. For GLPI, enable `enable_mysql`, prepare a dedicated database user over the private network, then set the image and database credentials before enabling `deploy_glpi`. GLPI uses Azure Files for persistent files and connects to MySQL over TLS through [peered networks and private DNS](terraform/mysql-poland.tf).
4. **Configure the dashboard.** Publish your own dashboard image, set `dashboard_image` and enable `deploy_dashboard`. Review [monitoring permissions](terraform/monitoring.tf). Set `GITHUB_REPOSITORY` to your fork and check the storage, resource and workspace settings in [main.py](dashboard/main.py). Use HTTPS for the admin login.
5. **Connect GitHub Actions.** Configure [Azure OIDC federation](https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-azure) for your repository and branch. Scope deployment and report access to your own resources. Review the temporary storage firewall rules used for report uploads. Replace lab names in all three application workflows before running them.

| GitHub Actions secrets | What to supply |
| --- | --- |
| `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID` | Your federated identity, tenant and target subscription |
| `DOCKERHUB_USERNAME`, `DOCKERHUB_TOKEN` | Your Docker Hub username and a token with permission to push the demo images |

For a configuration check without connecting to a state backend, run the following from a fresh checkout. These commands do not create resources.

```sh
terraform -chdir=terraform fmt -check
terraform -chdir=terraform init -backend=false
terraform -chdir=terraform validate
```

### Reset the weather demo

In **Actions → DevSecOps - Weather App CI/CD → Run workflow**, select `main` and choose `reset`. Check the target resource group and storage account first. This operation deletes the configured weather Container App and **all reports under the weather-app/ prefix** in the configured container. Export reports first if you need the history. Other infrastructure remains in place and may continue to incur charges.

## License

This repository currently has no project-wide open-source license. Please contact the project team for permission to reuse or redistribute our code. Third-party components retain their own licenses.

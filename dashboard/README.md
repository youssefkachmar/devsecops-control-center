# DevSecOps Control Center

Replacement for the old dashboard only. No TaskFlow dependency. No seeded data.

## Runtime
- REPORTS_STORAGE_ACCOUNT (default dsocreports5e183ff8)
- REPORTS_CONTAINER (default security-reports)
- AZURE_CLIENT_ID (only for a user-assigned managed identity; omit for system-assigned)
- GITHUB_REPOSITORY (default youssefkachmar/devsecops-control-center)

Use a managed identity with Storage Blob Data Reader on the reports container and network connectivity from the ACA subnet. No storage keys or SAS tokens needed. Keep dashboard ingress internal or restricted to trusted users; this app does not implement user authentication. Scan data may disclose sensitive vulnerability details.

Existing workflow reports: `<application>/<run_id>/<40-char-sha>.json`. For example `glpi/123/<sha>.json`. The dashboard reads the latest 40 report objects, caches the summary for 45 seconds, and loads selected findings on demand. Report cap: 20 MiB per object. Counts represent individual findings, not unique CVEs. Historical reports only reflect the scan severity filter originally used.

## Future CI metadata contract
Write a sibling `<application>/<run_id>/<sha>.status.json` after the final pipeline outcome is known. Values must come from actual CI gate and deployment verification, not from vulnerability counts alone.

Example schema (illustrative only, not production data):
```json
{"application":"glpi","run_id":"123","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","security":"accepted","deployment":"deployed"}
```
Security values: accepted, rejected, error. Deployment values: deployed, blocked, failed, skipped, not_requested. Without a matching sidecar the status is Unknown. A recorded deployed outcome should only be emitted after verifying the expected Azure revision is ready. Policy preview counts CRITICAL findings with a nonempty FixedVersion; this is not an authoritative Trivy gate outcome.

## Local smoke test
`docker build -t dsoc-dashboard:local .`
`docker run --rm -p 8000:8000 dsoc-dashboard:local`
Open http://localhost:8000 and http://localhost:8000/health. The UI loads without Azure access but the data endpoint may return 503 due to identity and storage firewall. This is expected for an unauthenticated local container. No demo data substitutes for unavailable data.

Unit tests (in an environment with requirements installed): `python -m unittest discover -s tests -v`.

Do not publish this image before Trivy scans it. Do not use old deploy.yml, which deploys TaskFlow and uses an obsolete storage layout. Pipeline and Terraform changes are separate steps.

## Operations console (v2)
A compact, light enterprise console inspired by Wazuh vulnerability inventory and Zabbix monitoring views. Six independent pages: Overview, Applications, Pipeline runs, Vulnerabilities, Problems, Data sources. Problems are scan-derived and are not live intrusion alerts. Application inventory is based on archived scans, not Azure replica health. The trend chart uses individual archived scans (latest 15), not continuous telemetry. The report inventory is capped at 40 scans and may not cover all applications. No live Azure availability or resource utilization is collected. The manual Refresh button reads cached results for up to 45 seconds. Missing status metadata remains unknown. Browser UI checks used isolated test fixtures; these are not included in the running application.

## V3 additions

Set `GLPI_RESOURCE_ID`, `DASHBOARD_RESOURCE_ID`, and `LOG_ANALYTICS_WORKSPACE_ID` in Azure Container Apps. The existing system-assigned identity needs Monitoring Reader on each monitored app and Log Analytics Reader on the workspace. Existing blob settings stay unchanged. Uses read-only ARM GET and bounded Log Analytics queries; no extra SDK dependencies or CPU/RAM graphs. The deployment page reports revision readiness, not HTTP uptime. The logs page shows up to 200 records for explicitly configured apps, with local text search. Remediation uses latest archived reports and reported fixed versions, not automatic patching. Never expose this dashboard without access controls: logs may contain sensitive data. Preserve the ingress IP allowlist; user authentication remains separate. Local fixture tests do not verify live Azure access.

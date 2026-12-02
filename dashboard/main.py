import json
import base64
import binascii
import hashlib
import hmac
import logging
import os
import re
import time
from pathlib import Path
from threading import RLock
from datetime import datetime, timezone
from urllib.request import Request, urlopen
from uuid import UUID
from functools import lru_cache
from fastapi import FastAPI, HTTPException
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles

ROOT = Path(__file__).parent
ACCOUNT = os.getenv('REPORTS_STORAGE_ACCOUNT', 'dsocreports5e183ff8')
CONTAINER = os.getenv('REPORTS_CONTAINER', 'security-reports')
REPO = os.getenv('GITHUB_REPOSITORY', 'youssefkachmar/devsecops-control-center')
LIMIT = 40
MAX_BYTES = 20 * 1024 * 1024
REPORT = re.compile(r'^([a-zA-Z0-9_-]+)/([0-9]+)/([0-9a-fA-F]{40})\.json$')
log = logging.getLogger('dsoc')
lock = RLock()
cache = {'time': 0, 'data': None}
app = FastAPI(title='DevSecOps Control Center', docs_url=None, redoc_url=None, openapi_url=None)
app.mount('/static', StaticFiles(directory=ROOT / 'static'), name='static')


def now():
    return datetime.now(timezone.utc).isoformat()


def get_container():
    from azure.identity import DefaultAzureCredential, ManagedIdentityCredential
    from azure.storage.blob import BlobServiceClient
    client_id = os.getenv('AZURE_CLIENT_ID')
    credential = ManagedIdentityCredential(client_id=client_id) if client_id else DefaultAzureCredential(exclude_interactive_browser_credential=True)
    return BlobServiceClient(account_url=f'https://{ACCOUNT}.blob.core.windows.net', credential=credential, connection_timeout=10, read_timeout=30, retry_total=2).get_container_client(CONTAINER)


def read_json(container, name, size=None):
    if size is None:
        size = container.get_blob_client(name).get_blob_properties().size
    if size > MAX_BYTES:
        raise ValueError('Report exceeds size limit')
    return json.loads(container.download_blob(name).readall())


def parse_report(report):
    if not isinstance(report, dict) or not isinstance(report.get('SchemaVersion'), int) or not report.get('ArtifactName'):
        raise ValueError('Not a recognized Trivy report')
    if not isinstance(report.get('Results'), list) or not report['Results']:
        raise ValueError('No scan targets in report')
    counts = {s: 0 for s in ('CRITICAL', 'HIGH', 'MEDIUM', 'LOW', 'UNKNOWN')}
    findings = []
    for target in report['Results']:
        for v in target.get('Vulnerabilities') or []:
            sev = str(v.get('Severity', 'UNKNOWN')).upper()
            if sev not in counts:
                sev = 'UNKNOWN'
            counts[sev] += 1
            findings.append({'id': str(v.get('VulnerabilityID', '')), 'package': str(v.get('PkgName', '')), 'severity': sev, 'installed': str(v.get('InstalledVersion') or ''), 'fixed': str(v.get('FixedVersion') or ''), 'title': str(v.get('Title') or ''), 'target': str(target.get('Target') or ''), 'status': str(v.get('Status') or '')})
    findings.sort(key=lambda v: (list(counts).index(v['severity']), not bool(v['fixed']), v['id']))
    return counts, findings


def summarize(report, name, modified, status=None):
    match = REPORT.fullmatch(name)
    if not match:
        raise ValueError('Invalid report path')
    application, run_id, sha = match.groups()
    counts, findings = parse_report(report)
    # This estimate is not the actual CI gate outcome. Historical scan and gate
    # can differ due to scanner configuration or vulnerability DB changes.
    fixed_critical = sum(v['severity'] == 'CRITICAL' and bool(v['fixed']) for v in findings)
    status = status if isinstance(status, dict) else {}
    verified = status.get('run_id') == run_id and status.get('sha') == sha and status.get('application') == application
    gate = status.get('security') if verified and status.get('security') in ('accepted', 'rejected', 'error') else 'unknown'
    deployment = status.get('deployment') if verified and status.get('deployment') in ('deployed', 'blocked', 'failed', 'skipped', 'not_requested') else 'unknown'
    return {'application': application, 'run_id': run_id, 'sha': sha, 'timestamp': modified, 'artifact': str(report['ArtifactName']), 'counts': counts, 'total': sum(counts.values()), 'fixable_critical': fixed_critical, 'security': gate, 'deployment': deployment, 'github_url': f'https://github.com/{REPO}/actions/runs/{run_id}', 'policy_preview': 'would_block' if fixed_critical else 'no_fixable_critical_found', 'jobs': {k: status.get(k, 'unknown') if verified and status.get(k) in ('success','failure','skipped','cancelled') else 'unknown' for k in ('build_result','auth_result','deploy_result','release_result')}}


def load_runs():
    with lock:
        if cache['data'] is not None and time.monotonic() - cache['time'] < 45:
            return cache['data']
        container = get_container()
        blobs = list(container.list_blobs())
        reports = sorted((b for b in blobs if REPORT.fullmatch(b.name)), key=lambda b: b.last_modified, reverse=True)
        index = {b.name: b for b in blobs}
        runs, errors = [], []
        for b in reports[:LIMIT]:
            try:
                report = read_json(container, b.name, b.size)
                sidecar = b.name[:-5] + '.status.json'
                status = None
                if sidecar in index:
                    try:
                        status = read_json(container, sidecar, index[sidecar].size)
                    except Exception:
                        errors.append(f'Status unavailable for {b.name}')
                runs.append(summarize(report, b.name, b.last_modified.isoformat(), status))
            except Exception:
                log.exception('Cannot read report %s', b.name)
                errors.append(f'Unreadable or invalid report: {b.name}')
        data = {'runs': runs, 'errors': errors, 'total_reports': len(reports), 'limit': LIMIT, 'fetched_at': now(), 'account': ACCOUNT, 'container': CONTAINER}
        cache.update(time=time.monotonic(), data=data)
        return data


def authenticated(authorization):
    # The verifier is SHA-256 of a randomly generated 256-bit password.
    # No plaintext password is stored in the image or configuration.
    verifier = os.getenv('DASHBOARD_PASSWORD_SHA256', '')
    if not re.fullmatch(r'[0-9a-f]{64}', verifier):
        return False
    try:
        scheme, token = authorization.split(' ', 1)
        if scheme.lower() != 'basic' or len(token) > 512:
            return False
        username, sep, password = base64.b64decode(token, validate=True).partition(b':')
        if not sep:
            return False
        user_ok = hmac.compare_digest(username, b'admin')
        password_ok = hmac.compare_digest(hashlib.sha256(password).hexdigest(), verifier)
        return user_ok and password_ok
    except (ValueError, binascii.Error, TypeError):
        return False


@app.middleware('http')
async def headers(request, call_next):
    if request.url.path == '/health' and request.method == 'GET':
        response = await call_next(request)
    elif not authenticated(request.headers.get('Authorization', '')):
        response = JSONResponse(status_code=401, content={'error': 'Authentication required'}, headers={'WWW-Authenticate': 'Basic realm="DSOC", charset="UTF-8"'})
    else:
        response = await call_next(request)
    response.headers['Cache-Control'] = 'no-store'
    response.headers['X-Content-Type-Options'] = 'nosniff'
    response.headers['X-Frame-Options'] = 'DENY'
    response.headers['Referrer-Policy'] = 'no-referrer'
    response.headers['Content-Security-Policy'] = "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self'; object-src 'none'; frame-ancestors 'none'; base-uri 'none'"
    return response


@app.get('/')
def home():
    return FileResponse(ROOT / 'static' / 'index.html')


@app.get('/health')
def health():
    return {'status': 'ok', 'service': 'control-center'}


@app.get('/api/runs')
def runs():
    try:
        return load_runs()
    except Exception:
        log.exception('Azure storage unavailable')
        return JSONResponse(status_code=503, content={'error': 'Cannot read Azure Blob Storage. Check managed identity, Blob Data Reader and network access.'})


@app.get('/api/runs/{application}/{run_id}/{sha}')
def detail(application: str, run_id: str, sha: str):
    name = f'{application}/{run_id}/{sha}.json'
    if not REPORT.fullmatch(name):
        raise HTTPException(400, 'Invalid report identifier')
    try:
        container = get_container()
        report = read_json(container, name)
        counts, findings = parse_report(report)
        return {'counts': counts, 'findings': findings, 'artifact': report['ArtifactName']}
    except Exception:
        log.exception('Cannot retrieve report')
        raise HTTPException(503, 'Report unavailable or invalid')


@lru_cache(maxsize=1)
def monitoring_credential():
    from azure.identity import ManagedIdentityCredential, DefaultAzureCredential
    if os.getenv('IDENTITY_ENDPOINT'):
        return ManagedIdentityCredential()
    return DefaultAzureCredential(exclude_interactive_browser_credential=True)


def azure_json(url, scope, payload=None):
    token = monitoring_credential().get_token(scope).token
    req = Request(url, data=json.dumps(payload).encode() if payload is not None else None,
                  headers={'Authorization': 'Bearer ' + token, 'Content-Type': 'application/json'})
    with urlopen(req, timeout=20) as response:
        result = json.loads(response.read(8 * 1024 * 1024 + 1))
    if result.get('error'):
        raise ValueError('Azure returned an error or partial results')
    return result


def monitored_apps():
    return {label: os.getenv(key, '') for label, key in (
        ('glpi', 'GLPI_RESOURCE_ID'), ('dashboard', 'DASHBOARD_RESOURCE_ID'))}


def deployment_summary(label, data):
    props = data.get('properties', {})
    latest = props.get('latestRevisionName')
    ready = props.get('latestReadyRevisionName')
    running = props.get('runningStatus')
    provision = props.get('provisioningState')
    containers = props.get('template', {}).get('containers', [])
    return {'application': label, 'name': data.get('name'), 'latest_revision': latest,
            'ready_revision': ready, 'running': running, 'provisioning': provision,
            'image': next((c.get('image') for c in containers if c.get('name') == label), None),
            'revision_ready': bool(latest and latest == ready and running == 'Running' and provision == 'Succeeded')}


@app.get('/api/deployments')
def deployments():
    records, errors = [], []
    for label, rid in monitored_apps().items():
        if not rid or not re.fullmatch(r'/subscriptions/[0-9a-fA-F-]+/resourceGroups/[a-zA-Z0-9_.()-]+/providers/Microsoft.App/containerApps/[a-zA-Z0-9-]+', rid, re.I):
            errors.append(f'{label}: resource ID not configured')
            continue
        try:
            records.append(deployment_summary(label, azure_json('https://management.azure.com' + rid + '?api-version=2024-03-01', 'https://management.azure.com/.default')))
        except Exception:
            log.exception('Deployment lookup failed for %s', label)
            errors.append(f'{label}: Azure Resource Manager unavailable; check Monitoring Reader')
    return {'records': records, 'errors': errors, 'fetched_at': now()}


def logs_query(kind, application, hours):
    names = {k: v.rsplit('/', 1)[-1] for k, v in monitored_apps().items() if v}
    selected = [v for k, v in names.items() if application in ('all', k)]
    if not selected or not all(re.fullmatch('[a-zA-Z0-9-]+', name) for name in selected):
        raise ValueError('No configured application names')
    table = {'console': 'ContainerAppConsoleLogs', 'system': 'ContainerAppSystemLogs'}[kind]
    return (f'{table} | where TimeGenerated > ago({hours}h) | where ContainerAppName in ({", ".join(json.dumps(n) for n in selected)}) '
            '| project TimeGenerated, ContainerAppName, RevisionName=tostring(column_ifexists("RevisionName", "")), '
            'Reason=tostring(column_ifexists("Reason", "")), Log=substring(tostring(Log),0,2000) '
            '| top 200 by TimeGenerated desc')


def log_rows(result):
    table = next((t for t in result.get('tables', []) if t.get('name') == 'PrimaryResult'), None)
    if table is None:
        raise ValueError('Missing primary result')
    columns = [c['name'] for c in table['columns']]
    return [dict(zip(columns, row)) for row in table['rows']]


@app.get('/api/events')
def events(kind: str = 'system', application: str = 'all', hours: int = 24):
    if kind not in ('console','system') or application not in ('all','glpi','dashboard') or hours not in (1, 24, 168):
        raise HTTPException(400, 'Invalid log filter')
    try:
        workspace = str(UUID(os.environ['LOG_ANALYTICS_WORKSPACE_ID']))
        query = logs_query(kind, application, hours)
        result = azure_json(f'https://api.loganalytics.azure.com/v1/workspaces/{workspace}/query',
                            'https://api.loganalytics.io/.default', {'query': query})
        return {'records': log_rows(result), 'limit': 200, 'fetched_at': now()}
    except Exception:
        log.exception('Log Analytics query failed')
        raise HTTPException(503, 'Log Analytics unavailable; check workspace ID, Log Analytics Reader and ingestion')

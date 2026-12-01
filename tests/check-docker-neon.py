"""Read-only smoke checks for the Docker stack connected to shared Neon."""
import base64
import json
from pathlib import Path
import subprocess
import sys
import tempfile
from urllib.error import HTTPError
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / '.tools' / 'neon-check'


def main():
    config_run = subprocess.run(['docker', 'compose', 'config', '--format', 'json'],
                                cwd=ROOT, capture_output=True, text=True, encoding='utf-8')
    if config_run.returncode:
        raise RuntimeError('Configure Neon first, then start docker compose.')
    config = json.loads(config_run.stdout)
    if 'db' in config['services']:
        raise RuntimeError('Expected the shared Neon stack, not the isolated integration database.')
    OUTPUT.mkdir(parents=True, exist_ok=True)
    checks = []
    successful = False

    def record(name, condition):
        checks.append({'check': name, 'passed': bool(condition)})
        print(('PASS ' if condition else 'FAIL ') + name, flush=True)
        if not condition:
            raise AssertionError(name)

    def request(path, token=None):
        headers = {'Accept': 'application/json'}
        if token:
            headers['Authorization'] = 'Bearer ' + token
        # Only GET requests are made to business APIs; all pass through Nginx.
        req = Request('http://localhost:5173' + path, headers=headers)
        try:
            with urlopen(req, timeout=30) as response:
                status, raw = response.status, response.read()
        except HTTPError as error:
            status, raw = error.code, error.read()
        return status, json.loads(raw) if raw else None

    try:
        # Reuse the existing PKCE login helper without loading test-stack credentials.
        # No SystemTest suite, restart operation or database mutation is executed here.
        sys.path.insert(0, str(ROOT / 'tests' / 'integration'))
        import run as integration
        env = config['services']['keycloak']['environment']
        values = {key: str(value).replace('$$', '$') for key, value in env.items()}
        with tempfile.TemporaryDirectory(prefix='transport-neon-check-') as temporary:
            settings = Path(temporary) / 'auth.env'
            settings.write_text(''.join(key + '=' + value + '\n' for key, value in values.items()),
                                encoding='utf-8')
            integration.PRIVATE = settings
            import test_system as helper
            helper.ISSUER = 'http://localhost:8090/realms/transport-ws'
            routes = {'camions': '/camions?page=0&size=1', 'chargements': '/chargements?limit=1',
                      'bons': '/bons?page=0&size=1', 'transports': '/transports?page=0&size=1'}
            agent_data = {}
            for role in ['AGENT', 'LECTEUR', 'ADMIN']:
                token = helper.user_token(role.lower() + '-ws', values['WS_' + role + '_PASSWORD'])
                claim = token.split('.')[1]
                claims = json.loads(base64.urlsafe_b64decode(claim + '=' * (-len(claim) % 4)))
                record('Keycloak login and role ' + role, role in claims.get('roles', []))
                for service, route in routes.items():
                    status, data = request('/api/v1' + route, token)
                    record(role + ' reads ' + service + ' through frontend proxy', status == 200)
                    if role == 'AGENT':
                        agent_data[service] = data
            for service, route in routes.items():
                record(service + ' rejects missing JWT', request('/api/v1' + route)[0] == 401)
                record(service + ' rejects invalid JWT', request('/api/v1' + route, 'invalid.jwt.token')[0] == 401)

            for caller, target, route in [('chargements', 'camions', routes['camions']),
                                          ('bons', 'chargements', routes['chargements'])]:
                token = helper.token_request({'grant_type': 'client_credentials',
                    'client_id': caller + '-service', 'client_secret': values[caller.upper() + '_CLIENT_SECRET']})
                record(caller + ' technical identity reads ' + target,
                       request('/api/v1' + route, token)[0] == 200)
            token = helper.token_request({'grant_type': 'client_credentials',
                'client_id': 'transports-service', 'client_secret': values['TRANSPORTS_CLIENT_SECRET']})
            bons = agent_data['bons']['content']
            route = '/api/v1/bons/' + (bons[0]['id'] if bons else 'smoke-missing')
            record('transports technical identity reads Bons',
                   request(route, token)[0] == (200 if bons else 404))
        successful = True
    finally:
        (OUTPUT / 'resultats.json').write_text(json.dumps({'checks': checks,
            'passed': successful and bool(checks) and all(item['passed'] for item in checks),
            'business_writes': 0}, indent=2), encoding='utf-8')
    print('Shared Neon smoke checks passed. Business records were not changed.')


if __name__ == '__main__':
    main()

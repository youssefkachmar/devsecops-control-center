import hashlib
import os
import unittest
from unittest.mock import patch
from fastapi.testclient import TestClient
from main import app

class Authentication(unittest.TestCase):
    def setUp(self):
        self.password = 'f' * 64  # test fixture only
        self.env = patch.dict(os.environ, {'DASHBOARD_PASSWORD_SHA256': hashlib.sha256(self.password.encode()).hexdigest()})
        self.env.start()
        self.addCleanup(self.env.stop)
        self.client = TestClient(app)

    def test_unauthenticated_routes(self):
        for path in ('/', '/static/index.html', '/static/app.js', '/api/runs', '/api/deployments', '/api/events'):
            with self.subTest(path=path):
                response = self.client.get(path)
                self.assertEqual(response.status_code, 401)
                self.assertIn('Basic', response.headers['www-authenticate'])
                self.assertEqual(response.headers['cache-control'], 'no-store')

    def test_valid_credentials(self):
        self.assertEqual(self.client.get('/', auth=('admin', self.password)).status_code, 200)
        with patch('main.load_runs', return_value={'runs': []}):
            self.assertEqual(self.client.get('/api/runs', auth=('admin', self.password)).json(), {'runs': []})

    def test_bad_credentials(self):
        for user, password in [('admin','wrong'), ('other', self.password)]:
            self.assertEqual(self.client.get('/', auth=(user,password)).status_code, 401)
        self.assertEqual(self.client.get('/', headers={'Authorization':'Basic !!!!'}).status_code, 401)

    def test_missing_config_fails_closed(self):
        with patch.dict(os.environ, {'DASHBOARD_PASSWORD_SHA256': ''}):
            self.assertEqual(self.client.get('/', auth=('admin', self.password)).status_code, 401)

    def test_health(self):
        self.assertEqual(self.client.get('/health').status_code, 200)

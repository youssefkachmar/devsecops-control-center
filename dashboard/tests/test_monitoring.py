import unittest
from unittest.mock import patch
from main import deployment_summary, logs_query, log_rows, events, deployments
from fastapi import HTTPException

class Monitoring(unittest.TestCase):
    def test_revision_status(self):
        data={'name':'app','properties':{'latestRevisionName':'r1','latestReadyRevisionName':'r1','runningStatus':'Running','provisioningState':'Succeeded','template':{'containers':[{'name':'glpi','image':'image:tag'}]}}}
        self.assertTrue(deployment_summary('glpi',data)['revision_ready'])
        data['properties']['latestRevisionName']='r2'
        self.assertFalse(deployment_summary('glpi',data)['revision_ready'])
    @patch('main.monitored_apps',return_value={'glpi':'/some/ca-glpi','dashboard':'/some/ca-dashboard'})
    def test_query_scope(self, _):
        q=logs_query('console','glpi',24)
        self.assertIn('ContainerAppConsoleLogs',q)
        self.assertIn('"ca-glpi"',q)
        self.assertNotIn('ca-dashboard',q)
        self.assertIn('top 200',q)
    def test_invalid_filter(self):
        with self.assertRaises(HTTPException) as exc: events('other','all',24)
        self.assertEqual(exc.exception.status_code,400)
    def test_parse_logs(self):
        self.assertEqual(log_rows({'tables':[{'name':'PrimaryResult','columns':[{'name':'Log'}],'rows':[['example']]}]}),[{'Log':'example'}])
        with self.assertRaises(ValueError): log_rows({'tables':[]})
    @patch('main.monitored_apps',return_value={'glpi':'','dashboard':''})
    def test_missing_configuration(self,_):
        d=deployments()
        self.assertEqual(d['records'],[])
        self.assertEqual(len(d['errors']),2)

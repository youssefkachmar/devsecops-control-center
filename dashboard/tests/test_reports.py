import unittest
from main import summarize, parse_report

SHA = 'a' * 40
NAME = f'glpi/123/{SHA}.json'
REPORT = {'SchemaVersion': 2, 'ArtifactName': 'test:fixture', 'Results': [{'Target': 'fixture', 'Vulnerabilities': [{'VulnerabilityID': 'TEST-001', 'PkgName': 'fixture', 'Severity': 'CRITICAL', 'FixedVersion': '2'}, {'VulnerabilityID': 'TEST-002', 'Severity': 'CRITICAL'}, {'VulnerabilityID': 'TEST-003', 'Severity': 'HIGH'}]}]}

class Reports(unittest.TestCase):
    def test_actual_counts_and_unknown_status(self):
        result = summarize(REPORT, NAME, '2026-12-02T00:00:00Z')
        self.assertEqual(result['counts']['CRITICAL'], 2)
        self.assertEqual(result['counts']['HIGH'], 1)
        self.assertEqual(result['fixable_critical'], 1)
        self.assertEqual(result['security'], 'unknown')
        self.assertEqual(result['deployment'], 'unknown')
    def test_valid_sidecar(self):
        result = summarize(REPORT, NAME, '', {'run_id':'123','sha':SHA,'application':'glpi','security':'rejected','deployment':'blocked'})
        self.assertEqual((result['security'], result['deployment']), ('rejected','blocked'))
    def test_mismatched_sidecar(self):
        result = summarize(REPORT, NAME, '', {'run_id':'124','sha':SHA,'application':'glpi','security':'accepted','deployment':'deployed'})
        self.assertEqual(result['security'], 'unknown')
    def test_empty_valid_findings(self):
        counts, findings = parse_report({'SchemaVersion':2,'ArtifactName':'fixture','Results':[{'Target':'fixture'}]})
        self.assertEqual(sum(counts.values()), 0)
        self.assertEqual(findings, [])
    def test_invalid_report_not_clean(self):
        with self.assertRaises(ValueError): parse_report({})
    def test_invalid_path(self):
        with self.assertRaises(ValueError): summarize(REPORT, '../secret.json', '')

if __name__ == '__main__': unittest.main()

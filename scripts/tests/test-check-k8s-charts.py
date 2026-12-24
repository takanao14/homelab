#!/usr/bin/env python3
"""Offline tests for check-k8s-charts.py (requires PyYAML, helm, kubectl, and promtool)."""

import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent / 'check-k8s-charts.py'

APPLICATION = '''\
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: {name}
spec:
  source:
    repoURL: https://example.com/repo.git
    path: {path}
    helm:
      valueFiles: [{values}]
  destination:
    namespace: test
'''
FILES = {
    'k0s/env/prd.sh': 'export K0S_VERSION=v1.37.4+k0s.0\n',
    'k8s/argocd/prd/root-apps.yaml': APPLICATION.format(
        name='root-apps', path='k8s/argocd/apps', values='../prd/apps-values.yaml'),
    'k8s/argocd/prd/apps-values.yaml': 'kind: Application\n',
    'k8s/argocd/apps/Chart.yaml': 'apiVersion: v2\nname: apps\nversion: 0.1.0\n',
    'k8s/argocd/apps/templates/demo.yaml': APPLICATION.format(
        name='demo', path='k8s/demo/chart', values='../prd/values.yaml',
    ).replace('kind: Application', 'kind: {{ .Values.kind | default "Application" }}'),
    'k8s/demo/prd/values.yaml': 'port: 80\nexpr: up == 0\n',
    'k8s/demo/chart/Chart.yaml': 'apiVersion: v2\nname: demo\nversion: 0.1.0\n',
    'k8s/demo/chart/values.yaml': 'port: 1\nexpr: up\n',
    'k8s/demo/chart/templates/rules.yaml': '''\
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: demo
  annotations:
    release: {{ .Release.Name }}/{{ .Release.Namespace }}
    port: {{ required "port must be set" .Values.port | quote }}
spec:
  groups:
    - name: demo
      rules:
        - alert: Demo
          expr: {{ .Values.expr }}
''',
}


class CheckChartsTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name).resolve()
        for name, content in FILES.items():
            self.write(name, content)
        (self.root / 'scripts').mkdir()
        shutil.copy(SCRIPT, self.root / 'scripts')

    def write(self, name, content):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)

    def check(self):
        return subprocess.run(
            [sys.executable, self.root / 'scripts' / SCRIPT.name, '--output-dir', self.root / 'out'],
            capture_output=True, text=True,
        )

    def assert_fails(self, label, message):
        result = self.check()
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(f'ERROR: {label}: ', result.stderr)
        self.assertIn(message, result.stderr)

    def test_renders_application_options(self):
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('prd: 2 Applications, 2 value files, 1 PrometheusRules', result.stdout)
        rendered = (self.root / 'out/prd/demo.yaml').read_text()
        self.assertIn('release: demo/test', rendered)
        self.assertIn('port: "80"', rendered)

    def test_inline_values_and_parameters(self):
        name = 'k8s/argocd/apps/templates/demo.yaml'
        helm = """helm:
      releaseName: inline
      valuesObject: {port: 81}
      parameters: [{name: expr, value: "up == 1"}]
"""
        self.write(name, FILES[name].replace('helm:\n', helm))
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stderr)
        rendered = (self.root / 'out/prd/demo.yaml').read_text()
        for expected in ('release: inline/test', 'port: "81"', 'expr: up == 1'):
            self.assertIn(expected, rendered)

    def test_non_helm_sources(self):
        application = APPLICATION.partition('    helm:')[0]
        config_map = 'apiVersion: v1\nkind: ConfigMap\nmetadata:\n  name: raw\n'
        for name in ('plain', 'kustomized'):
            self.write(f'k8s/argocd/apps/templates/{name}.yaml',
                       application.format(name=name, path=f'k8s/{name}') + '  destination: {}\n')
            self.write(f'k8s/{name}/config.yaml', config_map)
        self.write('k8s/kustomized/kustomization.yaml', 'namePrefix: my-\nresources: [config.yaml]\n')
        result = self.check()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('name: raw', (self.root / 'out/prd/plain.yaml').read_text())
        self.assertIn('name: my-raw', (self.root / 'out/prd/kustomized.yaml').read_text())
        self.write('k8s/plain/config.yaml', 'kind: [\n')
        self.assert_fails('prd/plain', 'expected the node content')

    def test_broken_values(self):
        self.write('k8s/demo/prd/values.yaml', 'port: [\n')
        self.assert_fails('prd/demo', 'values.yaml')

    def test_missing_value_file(self):
        (self.root / 'k8s/demo/prd/values.yaml').unlink()
        self.assert_fails('prd/demo', 'value file ../prd/values.yaml not found')

    def test_template_error(self):
        self.write('k8s/demo/prd/values.yaml', 'port: null\n')
        self.assert_fails('prd/demo', 'port must be set')

    def test_bad_promql(self):
        self.write('k8s/demo/prd/values.yaml', 'expr: sum(up\n')
        self.assert_fails('prd/demo', 'parse error')
        name = 'k8s/demo/chart/templates/rules.yaml'
        self.write(name, FILES[name].replace('kind: PrometheusRule', 'kind: PrometheusRule # alert'))
        self.assert_fails('prd/demo', 'parse error')

    def test_unsupported_application_set(self):
        self.write('k8s/argocd/prd/apps-values.yaml', 'kind: ApplicationSet\n')
        self.assert_fails('prd/root-apps', 'ApplicationSet is not supported')


if __name__ == '__main__':
    unittest.main()

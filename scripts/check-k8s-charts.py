#!/usr/bin/env python3
"""Lint k8s charts, then render and check every Application as Argo CD would.

Starting from each k8s/argocd/<env>/root-apps.yaml, renders every Application
the rendered manifests contain, using the options its manifest declares.
Requires PyYAML, helm, and promtool (plus kubectl for Kustomize sources).
"""

import argparse
import re
import subprocess
import sys
import tempfile
from pathlib import Path

import yaml

REPO_ROOT = Path(__file__).resolve().parent.parent

# Argo CD passes the APIs served by the cluster to Helm. Both clusters run
# kube-prometheus-stack, and upstream charts gate monitors and rules on its CRDs.
API_VERSIONS = (
    'monitoring.coreos.com/v1',
    'monitoring.coreos.com/v1/PrometheusRule',
    'monitoring.coreos.com/v1/ServiceMonitor',
)

SOURCE_KEYS = {
    'repoURL', 'targetRevision', 'path', 'chart', 'ref', 'name',
    'helm', 'kustomize', 'directory',
}
HELM_KEYS = {
    'releaseName', 'valueFiles', 'ignoreMissingValueFiles', 'values',
    'valuesObject', 'parameters', 'fileParameters', 'skipCrds', 'skipTests',
    'skipSchemaValidation', 'namespace', 'kubeVersion', 'apiVersions',
}
KUSTOMIZATIONS = ('kustomization.yaml', 'kustomization.yml', 'Kustomization')
# Parsing only these kinds avoids PyYAML's slow and incomplete handling of large CRDs.
CHECKED_KIND_RE = re.compile(
    r'^kind: *["\']?(Application|ApplicationSet|PrometheusRule)["\']?(?:\s+#.*)?\s*$', re.MULTILINE
)


class CheckError(Exception):
    pass


def run(*command):
    result = subprocess.run([str(arg) for arg in command], capture_output=True, text=True)
    if result.returncode:
        raise CheckError((result.stderr + result.stdout).strip() or f'{command[0]} failed')
    return result.stdout


def reject_unknown(kind, options, known):
    if unknown := sorted(set(options) - known):
        raise CheckError(f'unsupported {kind} options: {", ".join(unknown)}')


def checked_documents(manifest):
    for document in re.split(r'^---.*$', manifest, flags=re.MULTILINE):
        if CHECKED_KIND_RE.search(document):
            yield yaml.safe_load(document)


def kube_version(env):
    path = REPO_ROOT / 'k0s/env' / f'{env}.sh'
    match = re.search(r'^export K0S_VERSION=(v[\d.]+)', path.read_text(), re.MULTILINE)
    if not match:
        raise CheckError(f'K0S_VERSION not found in {path.relative_to(REPO_ROOT)}')
    return match[1]


def repo_path(base, path):
    """Resolve like Argo CD: a leading slash means the repository root."""
    resolved = (REPO_ROOT / path.lstrip('/') if path.startswith('/') else base / path).resolve()
    if not resolved.is_relative_to(REPO_ROOT):
        raise CheckError(f'path {path} is outside the repository')
    return resolved


class Checker:
    def __init__(self, work_dir, output_dir):
        self.work_dir = work_dir
        self.output_dir = output_dir
        self.failures = []
        self.charts = {}

    def attempt(self, label, function, *args):
        try:
            return function(*args)
        except KeyError as error:
            self.fail(label, f'missing field {error}')
        except (CheckError, OSError, yaml.YAMLError) as error:
            self.fail(label, error)
        return None

    def fail(self, label, message):
        self.failures.append(label)
        print(f'ERROR: {label}: {message}', file=sys.stderr, flush=True)

    def once(self, key, function, *args):
        """Prepare each chart once, reporting a failure to every user of it."""
        if key not in self.charts:
            try:
                self.charts[key] = function(*args)
            except CheckError as error:
                self.charts[key] = error
        if isinstance(self.charts[key], CheckError):
            raise self.charts[key]
        return self.charts[key]

    def local_chart(self, path):
        def prepare():
            if yaml.safe_load((path / 'Chart.yaml').read_text()).get('dependencies'):
                run('helm', 'dependency', 'update', path)
            return path

        return self.once(path, prepare)

    def remote_chart(self, repo, chart, version):
        def pull():
            destination = tempfile.mkdtemp(dir=self.work_dir)
            if repo.startswith(('http://', 'https://')):
                location = [chart, '--repo', repo]
            else:
                location = [f'oci://{repo.removeprefix("oci://")}/{chart}']
            run('helm', 'pull', *location, '--version', version, '--destination', destination)
            return next(Path(destination).glob('*.tgz'))

        return self.once((repo, chart, version), pull)

    def lint(self, chart):
        run('helm', 'lint', self.local_chart(chart))

    def value_file(self, name, chart, refs):
        if name.startswith('$'):
            ref, _, path = name[1:].partition('/')
            if ref not in refs:
                raise CheckError(f'value file {name} uses an undefined ref')
            return repo_path(REPO_ROOT, path.lstrip('/'))
        if '://' in name or not chart.is_dir():
            raise CheckError(f'unsupported value file location: {name}')
        return repo_path(chart, name)

    def render_helm(self, app, chart, helm, refs, env, used):
        reject_unknown('helm', helm, HELM_KEYS)
        args = [
            '--namespace', helm.get('namespace') or app['spec']['destination'].get('namespace', ''),
            '--kube-version', helm.get('kubeVersion') or kube_version(env),
        ]
        for version in helm.get('apiVersions') or API_VERSIONS:
            args += ['--api-versions', version]
        if not helm.get('skipCrds'):
            args.append('--include-crds')
        if helm.get('skipTests'):
            args.append('--skip-tests')
        if helm.get('skipSchemaValidation'):
            args.append('--skip-schema-validation')
        for name in helm.get('valueFiles') or []:
            path = self.value_file(name, chart, refs)
            if path.is_file():
                args += ['--values', path]
                used.append(path)
            elif not helm.get('ignoreMissingValueFiles'):
                raise CheckError(f'value file {name} not found')
        # Inline values override value files; valuesObject replaces values.
        inline = helm.get('values')
        if helm.get('valuesObject'):
            inline = yaml.safe_dump(helm['valuesObject'])
        if inline:
            inline_file = self.work_dir / 'inline-values.yaml'
            inline_file.write_text(inline)
            args += ['--values', inline_file]
        for parameter in helm.get('parameters') or []:
            value = str(parameter.get('value', ''))
            # Argo CD escapes commas except in {a,b} lists.
            if not (value.startswith('{') and value.endswith('}')):
                value = re.sub(r'(?<!\\),', r'\\,', value)
            flag = '--set-string' if parameter.get('forceString') else '--set'
            args += [flag, f'{parameter["name"]}={value}']
        for parameter in helm.get('fileParameters') or []:
            path = self.value_file(parameter['path'], chart, refs)
            args += ['--set-file', f'{parameter["name"]}={path}']
        release = helm.get('releaseName') or app['metadata']['name']
        return run('helm', 'template', release, chart, *args)

    def render_directory(self, path, options):
        reject_unknown('directory', options, {'recurse'})
        files = path.rglob('*') if options.get('recurse') else path.glob('*')
        manifests = [f.read_text() for f in sorted(files) if f.suffix in ('.yaml', '.yml', '.json')]
        if not manifests:
            raise CheckError(f'no manifests in {path.relative_to(REPO_ROOT)}')
        for manifest in manifests:
            for event in yaml.parse(manifest):
                del event
        return '\n---\n'.join(manifests)

    def render_source(self, app, source, refs, repo_url, env, used):
        reject_unknown('source', source, SOURCE_KEYS)
        if 'chart' in source:
            chart = self.remote_chart(source['repoURL'], source['chart'], source['targetRevision'])
            return self.render_helm(app, chart, source.get('helm') or {}, refs, env, used)
        if source['repoURL'] != repo_url:
            raise CheckError(f'unsupported Git repository: {source["repoURL"]}')
        if 'path' not in source:
            if 'ref' not in source:
                raise CheckError('source has no chart, path, or ref')
            return ''
        path = repo_path(REPO_ROOT, source['path'])
        if not path.is_dir():
            raise CheckError(f'source path {source["path"]} not found')
        if (path / 'Chart.yaml').is_file():
            return self.render_helm(app, self.local_chart(path), source.get('helm') or {}, refs, env, used)
        if 'helm' in source:
            raise CheckError(f'{source["path"]} has helm options but no Chart.yaml')
        if any((path / name).is_file() for name in KUSTOMIZATIONS):
            reject_unknown('kustomize', source.get('kustomize') or {}, set())
            return run('kubectl', 'kustomize', path)
        return self.render_directory(path, source.get('directory') or {})

    def render_app(self, app, repo_url, env, used):
        spec = app['spec']
        sources = spec.get('sources') or [spec['source']]
        refs = {source['ref'] for source in sources
                if 'ref' in source and source['repoURL'] == repo_url}
        manifest = '\n'.join(
            self.render_source(app, source, refs, repo_url, env, used) for source in sources
        )
        output = self.output_dir / env / f'{app["metadata"]["name"]}.yaml'
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(manifest)
        return manifest

    def check_rules(self, rules):
        directory = Path(tempfile.mkdtemp(dir=self.work_dir))
        files = []
        for rule in rules:
            files.append(directory / f'{rule["metadata"]["name"]}.yaml')
            files[-1].write_text(yaml.safe_dump(rule['spec']))
        run('promtool', 'check', 'rules', *files)

    def check_env(self, root_file):
        env = root_file.parent.name
        root = yaml.safe_load(root_file.read_text())
        repo_url = root['spec']['source']['repoURL']
        queue, seen, env_values, rule_count = [root], set(), set(), 0
        while queue:
            app = queue.pop(0)
            name = app['metadata']['name']
            label = f'{env}/{name}'
            if name in seen:
                self.fail(label, 'Application is defined more than once')
                continue
            seen.add(name)
            used = []
            manifest = self.attempt(label, self.render_app, app, repo_url, env, used)
            if manifest is None:
                continue
            documents = self.attempt(label, lambda: list(checked_documents(manifest)))
            rules = []
            for document in documents or []:
                if document['kind'] == 'Application':
                    queue.append(document)
                elif document['kind'] == 'PrometheusRule':
                    rules.append(document)
                else:
                    self.fail(label, 'ApplicationSet is not supported')
            if rules:
                self.attempt(label, self.check_rules, rules)
            env_values.update(used)
            rule_count += len(rules)
            values = ' '.join(str(path.relative_to(REPO_ROOT)) for path in used)
            print(f'rendered {label} [{values}]', flush=True)
        if len(seen) == 1:
            self.fail(env, 'root Application rendered no Applications')
        print(f'{env}: {len(seen)} Applications, {len(env_values)} value files, '
              f'{rule_count} PrometheusRules', flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--output-dir', type=Path,
                        help='keep rendered manifests as <dir>/<env>/<application>.yaml')
    args = parser.parse_args()
    roots = sorted((REPO_ROOT / 'k8s/argocd').glob('*/root-apps.yaml'))
    if not roots:
        sys.exit('No k8s/argocd/<env>/root-apps.yaml found')
    with tempfile.TemporaryDirectory(prefix='check-k8s-charts-') as directory:
        work_dir = Path(directory)
        checker = Checker(work_dir, args.output_dir or work_dir / 'rendered')
        for chart in sorted((REPO_ROOT / 'k8s').rglob('Chart.yaml')):
            label = f'lint {chart.parent.relative_to(REPO_ROOT)}'
            checker.attempt(label, checker.lint, chart.parent)
        for root in roots:
            checker.check_env(root)
    if checker.failures:
        sys.exit('Failed: ' + ', '.join(checker.failures))


if __name__ == '__main__':
    main()

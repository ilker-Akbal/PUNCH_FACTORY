"""Offline checks for CI routing. No developer profiles, devices or network."""
import json
from pathlib import Path
import subprocess
import sys
import unittest


def workflow():
    path = Path(__file__).resolve().parents[2] / '.github/workflows/ios.yml'
    try:
        import yaml
    except ImportError:
        # The macOS runner already uses system Ruby for the Xcode project.
        script = 'puts JSON.generate(YAML.safe_load(File.read(ARGV.first), aliases: true))'
        return json.loads(subprocess.check_output(['ruby', '-ryaml', '-rjson', '-e', script, str(path)]))
    return yaml.load(path.read_text(encoding='utf-8'), Loader=yaml.BaseLoader)


class Routing(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.config = workflow()
        cls.jobs = cls.config['jobs']

    def step(self, job, command):
        match, = [s for s in self.jobs[job]['steps'] if command in s.get('run', '')]
        return match

    def test_new_push_only_cancels_fast_checks(self):
        self.assertEqual(self.config['concurrency']['cancel-in-progress'], "${{ github.event_name == 'push' }}")
        self.assertIn("github.event_name == 'push' && 'punch-factory-ios-fast' ||",
                      self.config['concurrency']['group'])
        self.assertIn("inputs.testflight && 'punch-factory-ios'", self.config['concurrency']['group'])
        self.assertIn("github.event_name == 'push' && 'fast' || inputs.testflight && inputs.validation == 'reward-8' && 'reward-8' || inputs.testflight && 'full' ||",
                      self.config['env']['PF_SCOPE'])
        self.assertEqual(self.step('ios', 'build_ios_rc.sh simulator')['if'], "env.PF_SCOPE != 'reward-8'")
        self.assertIn('validate_sandbox.gd', self.step('ios', 'validate_cut_audio.gd')['run'])

    def test_only_explicit_signed_build_eight_can_use_reward_proofs(self):
        for job, family in [('ios', 'iPhone'), ('ipad', 'iPad')]:
            self.assertEqual(self.jobs[job]['env']['PF_FAMILY'], family)
            self.assertNotIn('needs', self.jobs[job])
            self.assertEqual(self.jobs[job]['outputs']['coverage'], '${{ steps.gameplay.outputs.coverage || steps.rewards.outputs.coverage }}')
            rewards = self.step(job, '--reward-wallet')
            self.assertEqual(rewards['id'], 'rewards')
            self.assertEqual(rewards['if'], "github.event_name == 'workflow_dispatch' && inputs.testflight && env.PF_SCOPE == 'reward-8'")
            for marker in ['validate_adpolicy.gd', 'REWARD_WALLET', 'guest apple google', 'SANDBOX', 'GITHUB_SHA']:
                self.assertIn(marker, rewards['run'])
            short = self.step(job, 'simulator.py --iphone-tr')
            both = self.step(job, 'simulator.py --family "$PF_FAMILY"')
            self.assertIn('!inputs.testflight', short['if'])
            self.assertIn("env.PF_SCOPE == 'iphone-tr'", short['if'])
            self.assertIn("env.PF_SCOPE == 'full'", both['if'])
            self.assertIn("steps.simulator.outcome == 'success'", both['if'])
            self.assertEqual(both['id'], 'gameplay')
            for step in (short, both):
                self.assertIn("github.event_name == 'workflow_dispatch'", step['if'])
            for step in self.jobs[job]['steps']:
                for value in step.get('env', {}).values():
                    if 'secrets.' in value:
                        self.assertEqual(value, '${{ secrets.IOS_FIREBASE_PLIST_BASE64 }}')

    def test_device_and_signing_require_both_jobs(self):
        self.assertEqual(self.jobs['device']['needs'], ['ios', 'ipad'])
        for name in ('device', 'ipad'):
            condition = self.jobs[name]['if']
            self.assertIn("github.event_name == 'workflow_dispatch'", condition)
            self.assertIn("inputs.testflight || inputs.validation == 'full'", condition)
            self.assertNotIn('always()', condition)
        sign = self.step('device', 'distribute.py --deliver')['if']
        for marker in ("github.event_name == 'workflow_dispatch'", "github.run_attempt == '1'",
                       'inputs.testflight', "github.ref == 'refs/heads/main'", 'success()'):
            self.assertIn(marker, sign)
        for step in ('coverage', 'keychain', 'device', 'preflight'):
            self.assertIn(f"steps.{step}.outcome == 'success'", sign)
        self.assertTrue(all('continue-on-error' not in s for j in self.jobs.values() for s in j['steps']))

    def test_evidence_is_mandatory_and_separate_from_delivery(self):
        revision = 'cf430e030ddbb5b0abf93d22962f4752f3646cd9'
        for name in ('ios', 'ipad', 'device'):
            steps = self.jobs[name]['steps']
            checkout, upload = steps[-2:]
            self.assertEqual(checkout['uses'], 'actions/checkout@v5')
            self.assertEqual(checkout['with']['repository'], 'actions/upload-artifact')
            self.assertEqual(checkout['with']['ref'], revision)
            self.assertEqual(checkout['with']['path'], '.pf-uploader')
            self.assertEqual(str(checkout['with']['persist-credentials']).lower(), 'false')
            self.assertEqual(upload['uses'], './tools/ios/evidence')
            self.assertEqual(upload['if'], 'always()')
            self.assertNotIn('env', upload)
            self.assertTrue(all(p.startswith('build/ios/evidence/') and p.endswith(('.png','.json'))
                                for p in upload['with']['path'].splitlines()))
            self.assertEqual('PF_FAMILY' in upload['with']['name'], name != 'device')
        self.assertEqual(sum('distribute.py --deliver' in s.get('run', '')
                             for job in self.jobs.values() for s in job['steps']), 1)

    @unittest.skipIf(sys.platform == 'win32', 'Bash check runs on the macOS runner')
    def test_real_shell_guards(self):
        sha = 'a' * 40
        step = self.jobs['device']['steps'][0]
        self.assertEqual(step['id'], 'coverage')
        self.assertEqual(step['env'], {'PHONE': '${{ needs.ios.outputs.coverage }}',
                                       'TABLET': '${{ needs.ipad.outputs.coverage }}'})
        base = dict(GITHUB_SHA=sha, PHONE='iPhone-tr-en-' + sha, TABLET='iPad-tr-en-' + sha,
                    PF_SCOPE='full', GITHUB_RUN_ATTEMPT='1', PF_EXPECTED_BUILD='123')
        def accepts(check, **changes):
            return subprocess.run(['bash', '-eu', '-o', 'pipefail', '-c', check['run']],
                                  env={**base, **changes}, timeout=5).returncode == 0
        self.assertTrue(accepts(step))
        for change in [dict(PHONE=''), dict(TABLET=''), dict(PHONE=base['TABLET']),
                       dict(GITHUB_SHA='b' * 40), dict(PF_SCOPE='fast'), dict(PF_SCOPE='iphone-tr')]:
            self.assertFalse(accepts(step, **change))
        request = self.step('ios', '$GITHUB_RUN_ATTEMPT')
        self.assertTrue(accepts(request))
        self.assertTrue(accepts(request, PF_SCOPE='reward-8', PF_EXPECTED_BUILD='8'))
        for n in ('', '08', '7', '9'):
            self.assertFalse(accepts(request, PF_SCOPE='reward-8', PF_EXPECTED_BUILD=n))
        wallet = 'reward-8-wallet-' + sha
        policy = 'reward-8-policy-' + sha
        self.assertTrue(accepts(step, PF_SCOPE='reward-8', PHONE=wallet, TABLET=policy))
        self.assertFalse(accepts(step, PHONE=wallet, TABLET=policy))
        for a, b in [(wallet, ''), ('', policy), (policy, wallet), (wallet, policy + 'a'), (wallet, base['TABLET'])]:
            self.assertFalse(accepts(step, PF_SCOPE='reward-8', PHONE=a, TABLET=b))
        for change in [dict(GITHUB_RUN_ATTEMPT='2'), dict(PF_EXPECTED_BUILD=''),
                       dict(PF_EXPECTED_BUILD='123; echo test'), dict(PF_SCOPE='iphone-tr')]:
            self.assertFalse(accepts(request, **change))


if __name__ == '__main__':
    unittest.main()

"""Synthetic checks for the boundary between the app and SwiftPM."""
import json
import os
from pathlib import Path
from subprocess import CompletedProcess
import unittest
from unittest.mock import patch
import uuid

import archive_signing as signing
import distribute


class ArchiveScope(unittest.TestCase):
    def setUp(self):
        self.profile = str(uuid.uuid4()).upper()
        settings = dict(PRODUCT_BUNDLE_IDENTIFIER=signing.CONFIG['bundle_id'],
                        DEVELOPMENT_TEAM=signing.CONFIG['team_id'],
                        CODE_SIGN_STYLE='Manual', CODE_SIGN_IDENTITY='Apple Distribution',
                        PROVISIONING_PROFILE_SPECIFIER=self.profile, PRODUCT_TYPE='com.apple.product-type.application')
        self.rows = [dict(target='PunchFactory', buildSettings=settings),
                     dict(target='FirebaseCore_FirebaseCore', buildSettings={})]

    def test_real_archive_has_no_global_signing_override(self):
        stop = RuntimeError('synthetic stop')
        with patch.dict(os.environ, RUNNER_TEMP='synthetic'), \
             patch.object(distribute, 'run', side_effect=stop) as run:
            with self.assertRaisesRegex(RuntimeError, 'synthetic stop'):
                distribute.archive_export(Path('test'), 5, self.profile, None)
        args = [str(v) for v in run.call_args.args]
        self.assertEqual(args[:2], ['xcodebuild', 'archive'])
        self.assertEqual(args.count('PF_APP_PROFILE='+self.profile), 1)
        self.assertFalse(any(v.startswith(('CODE_SIGN', 'DEVELOPMENT_TEAM=', 'PROVISIONING_PROFILE')) for v in args))
        for option in ('-disableAutomaticPackageResolution', 'ARCHS=arm64', 'CURRENT_PROJECT_VERSION=5'):
            self.assertIn(option, args)
        self.assertNotIn('-dry-run', args)

    def test_effective_application_and_package_settings(self):
        signing.check_effective(self.rows, self.profile)
        for key in list(self.rows[0]['buildSettings']):
            with patch.dict(self.rows[0]['buildSettings'], {key: 'wrong'}):
                with self.assertRaises(ValueError):
                    signing.check_effective(self.rows, self.profile)
        self.rows[1]['buildSettings']['PROVISIONING_PROFILE_SPECIFIER'] = self.profile
        with self.assertRaises(ValueError):
            signing.check_effective(self.rows, self.profile)

    def test_probe_is_read_only_and_compares_resource_bundles(self):
        legacy = b"error: FirebaseAuth does not support provisioning profiles.\n"
        current = b"error: No profile for team 'not-public' matching test found"
        responses = [CompletedProcess([], 0, json.dumps(self.rows).encode(), b''),
                     CompletedProcess([], 65, legacy, current), CompletedProcess([], 65, current, b'')]
        with patch.dict(os.environ, RUNNER_TEMP='synthetic'), \
             patch.object(signing.uuid, 'uuid4', return_value=self.profile), \
             patch.object(signing.subprocess, 'run', side_effect=responses) as run:
            result = signing.probe(5, Path('mock'))
        self.assertIn('-showBuildSettings', run.call_args_list[0].args[0])
        for call in run.call_args_list[1:]:
            self.assertEqual(call.args[0][:3], ['xcodebuild', 'archive', '-dry-run'])
            self.assertTrue(call.kwargs['capture_output'])
        self.assertEqual(result['global']['resource_families'], ['Firebase'])
        signing.check_probe(result['app'])
        self.assertNotIn('not-public', json.dumps(result))
        with self.assertRaises(RuntimeError):
            signing.check_probe(result['global'])

    def test_unexpected_dry_run_failures_are_fatal(self):
        for exit_code, categories in [(65, []), (65, ['profile-missing', 'dependency']),
                                      (65, ['resource-profile']), (1, ['profile-missing']), (0, ['codesign'])]:
            with self.assertRaises(RuntimeError):
                signing.check_probe(dict(exit=exit_code, categories=categories, resource_families=[]))

    def test_signed_failures_stay_fatal_and_only_fixed_values_escape(self):
        raw = (b'::warning::secret-token\nerror: GoogleSignIn does not support provisioning profiles. '
               b'Authorization: Bearer secret-token\nerror: GoogleMobileAds does not support provisioning profiles.\n'
               b'error: No profile for team secret-token matching secret-name found\n')
        for label in ('Signed archive', 'IPA export'):
            with patch.object(distribute.subprocess, 'run', return_value=CompletedProcess([], 65, raw, raw)), \
                 patch.object(distribute, 'save') as save:
                with self.assertRaisesRegex(RuntimeError, 'failed') as err:
                    distribute.run('xcodebuild', label=label)
                self.assertNotIn('secret', str(err.exception))
                save.assert_called_once_with(xcode_failure=dict(stage=label, exit=65,
                    categories=['profile-missing', 'resource-profile'],
                    resource_families=['GoogleSignIn', 'GoogleMobileAds']))


if __name__ == '__main__':
    unittest.main()

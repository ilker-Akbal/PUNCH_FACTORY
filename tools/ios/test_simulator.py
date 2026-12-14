"""Exercise real boot orchestration without Xcode, credentials or user devices."""
from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
import uuid

import simulator as sim


class BootChecks(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.out = Path(folder.name)
        self.devices = []
        self.calls = []
        self.failures = set()
        self.runtime = 'com.apple.CoreSimulator.SimRuntime.iOS-26-5'

    def invoke(self, *args, **kwargs):
        self.calls.append(args)
        if args[:2] == ('list', 'runtimes'):
            types = [dict(name=n, identifier=n) for n in ('iPhone 17 Pro Max', 'iPad Pro 13-inch')]
            return json.dumps(dict(runtimes=[dict(identifier=self.runtime, name='iOS 26.5',
                              version='26.5', isAvailable=True, supportedDeviceTypes=types)]))
        if args[0] == 'create':
            self.devices.append(str(uuid.uuid4()))
            return self.devices[-1]
        if args[:2] == ('list', 'devices'):
            row = dict(udid=self.devices[-1], state='Booted', isAvailable=True)
            return json.dumps(dict(devices={self.runtime: [row]}))
        if args[0] in ('shutdown', 'delete', 'boot', 'bootstatus', 'listapps', 'io'):
            self.assertEqual(args[1], self.devices[-1])
        if (len(self.devices), args[0]) in self.failures:
            raise sim.SimError('simulated timeout')
        return 'inventory' if args[0] == 'listapps' else ''

    def exercise(self, failure=None):
        with patch.object(sim, 'OUT', self.out), patch.object(sim, 'sim', self.invoke), \
                patch.object(sim, 'execute', side_effect=failure) as execute, redirect_stdout(io.StringIO()):
            self.execute = execute
            sim.run()

    def record(self, family, attempt):
        return json.loads((self.out / f'{family}-boot-{attempt}.json').read_text())

    def test_recover_once_and_preserve_order_and_evidence(self):
        self.failures = {(1, 'bootstatus')}
        self.exercise()
        first, second, ipad = self.devices
        self.assertEqual([c.args for c in self.execute.call_args_list], [
            (second, 'tr', 'iPhone'), (second, 'en', 'iPhone'), (ipad, 'tr', 'iPad'), (ipad, 'en', 'iPad')])
        failed = self.record('iPhone', 1)
        self.assertEqual(failed['failed_stage'], 'bootstatus')
        self.assertTrue(failed['failure_state']['responding'] and failed['deleted'])
        self.assertEqual(self.record('iPhone', 2)['stage'], 'ready')
        i = self.calls.index(('bootstatus', first, '-b'))
        self.assertEqual(self.calls[i+1][:2], ('list', 'devices'))
        self.assertEqual([c for c in self.calls if c[0] == 'delete'], [('delete', d) for d in self.devices])
        self.assertLess(self.calls.index(('delete', first)), self.calls.index(('boot', second)))

    def test_stop_after_two_timeouts(self):
        self.failures = {(1, 'bootstatus'), (2, 'bootstatus')}
        with self.assertRaises(sim.SimError):
            self.exercise()
        self.assertEqual(len(self.devices), 2)
        self.execute.assert_not_called()
        for n in (1, 2):
            self.assertEqual(self.record('iPhone', n)['failed_stage'], 'bootstatus')

    def test_booted_is_insufficient_and_retry_is_shared(self):
        self.failures = {(1, 'listapps'), (3, 'bootstatus')}
        with self.assertRaises(sim.SimError):
            self.exercise()
        self.assertEqual(self.record('iPhone', 1)['failed_stage'], 'listapps')
        self.assertEqual(len(self.devices), 3)
        self.assertEqual(self.execute.call_count, 2)

    def test_ipad_can_use_an_unused_retry(self):
        self.failures = {(2, 'bootstatus')}
        self.exercise()
        self.assertEqual(self.record('iPad', 1)['failed_stage'], 'bootstatus')
        self.assertEqual(self.record('iPad', 2)['stage'], 'ready')
        self.assertEqual(self.execute.call_count, 4)

    def test_refuse_unscoped_cleanup(self):
        with patch.object(sim, 'OUT', self.out), patch.object(sim, 'sim', return_value='all') as call, \
                redirect_stdout(io.StringIO()), self.assertRaisesRegex(sim.SimError, 'identifier'):
            with sim.ready_device('iPhone', dict(device_type='phone', runtime=self.runtime), True):
                self.fail('invalid UDID was accepted')
        call.assert_called_once_with('create', 'PF-iPhone', 'phone', self.runtime)

    def test_failed_cleanup_blocks_recreation(self):
        self.failures = {(1, 'bootstatus'), (1, 'delete')}
        with self.assertRaises(sim.SimError):
            self.exercise()
        self.assertEqual(len(self.devices), 1)
        self.assertIn('cleanup_error', self.record('iPhone', 1))

    def test_failed_install_is_not_a_boot_retry(self):
        with self.assertRaisesRegex(sim.SimError, 'install'):
            self.exercise(sim.SimError('install failed'))
        self.assertEqual(len(self.devices), 1)
        self.assertEqual(self.calls[-1], ('delete', self.devices[0]))

    def test_timeout_keeps_partial_output_and_reaps_process(self):
        # Replace xcrun only, exercising the production timeout and log filtering.
        popen = subprocess.Popen
        children = []

        def start(cmd, **kwargs):
            self.assertTrue(kwargs['start_new_session'])
            script = "import time; print('Waiting on System App', flush=True); print('password=hidden', flush=True); time.sleep(45)"
            children.append(popen([sys.executable, '-c', script], **kwargs))
            return children[0]

        trace = []
        with patch.object(sim.subprocess, 'Popen', start), self.assertRaisesRegex(sim.SimError, 'timeout'):
            sim.sim('bootstatus', 'synthetic', '-b', timeout=2, trace=trace)
        self.assertTrue(trace[0]['timeout'])
        self.assertEqual(trace[0]['stdout'], 'Waiting on System App')
        self.assertIsNotNone(children[0].poll())


if __name__ == '__main__':
    unittest.main(verbosity=2)

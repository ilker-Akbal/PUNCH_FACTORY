"""Exercise the simulator build through the game's UI methods on disposable devices."""
from contextlib import contextmanager
import json
import os
from pathlib import Path
import signal
import subprocess
import tempfile
import time
import re
import struct
import hashlib

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'build/ios/evidence'
APP = ROOT / 'build/ios/simulator/Derived/Build/Products/Release-iphonesimulator/PunchFactory.app'
BUNDLE = json.loads((ROOT / 'native/ios/application.json').read_text())['bundle_id']
BOOT_TIMEOUT = 720


class SimError(RuntimeError):
    pass


def diagnostic(output):
    # Only boot/cleanup commands are traced. Never log the environment, app list or command line.
    safe = []
    for line in output.splitlines():
        if re.search(r'(?i)password|token|secret|private key|authkey|base64|\.p(?:8|12)\b|[a-z0-9+/_=-]{48,}', line):
            continue
        safe.append(line.replace(str(Path.home()), '~'))
    return '\n'.join(safe)[-16384:]


def sim(*args, check=True, timeout=150, trace=None):
    start = time.monotonic()
    timed_out = False
    # Separate process group for this invocation only. Files keep partial output
    # even on timeout, without waiting for inherited pipes to close.
    with tempfile.TemporaryFile() as out, tempfile.TemporaryFile() as err:
        proc = subprocess.Popen(['xcrun', 'simctl', *map(str, args)], stdout=out, stderr=err,
                                stdin=subprocess.DEVNULL, start_new_session=True)
        try:
            proc.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            try:
                if os.name == 'posix':
                    os.killpg(proc.pid, signal.SIGKILL)
                else:
                    proc.kill()
            except ProcessLookupError:
                pass
            proc.wait(timeout=10)
        out.seek(0)
        err.seek(0)
        stdout = out.read().decode(errors='replace').strip()
        if trace is not None:
            trace.append(dict(command=args[0], seconds=round(time.monotonic()-start, 2),
                              exit_code=proc.returncode, timeout=timed_out, limit=timeout,
                              stdout=diagnostic(stdout), stderr=diagnostic(err.read().decode(errors='replace'))))
    if check and (timed_out or proc.returncode):
        reason = f'timeout after {timeout}s' if timed_out else f'exit {proc.returncode}'
        raise SimError(f'simctl {args[0]}: {reason}')
    return stdout


def device_state(runtime, device, *, timeout=45):
    """Probe CoreSimulator via its API, retaining only our device's state."""
    try:
        devices = json.loads(sim('list', 'devices', '--json', timeout=timeout))['devices']
        row = next((d for d in devices.get(runtime, []) if d['udid'].lower() == device.lower()), {})
        return dict(responding=True, present=bool(row), state=row.get('state'),
                    available=row.get('isAvailable', False))
    except (SimError, ValueError, KeyError) as error:
        return dict(responding=False, error=str(error) if isinstance(error, SimError) else 'invalid device list')


@contextmanager
def ready_device(family, selection, retry_available):
    """Allow one fresh device across both families, only before installing the app."""
    attempts = (1, 2) if retry_available else (1,)
    for attempt in attempts:
        evidence = OUT / f'{family}-boot-{attempt}.json'
        report = dict(**selection, attempt=attempt, commands=[])

        def record(stage, **details):
            report.update(stage=stage, **details)
            evidence.write_text(json.dumps(report, indent=2))
            print(f'{family} boot {attempt}: {stage}', flush=True)

        record('create')
        device = sim('create', 'PF-'+family, selection['device_type'], selection['runtime'])
        if not re.fullmatch(r'(?i)[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}', device):
            raise SimError('Invalid device identifier from simctl create')
        trace = report['commands']
        try:
            try:
                record('preflight', udid=device, before=device_state(selection['runtime'], device))
                if not report['before'].get('available'):
                    raise SimError('New device unavailable in CoreSimulator')
                record('boot')
                sim('boot', device, trace=trace, timeout=180)
                record('bootstatus')
                sim('bootstatus', device, '-b', timeout=BOOT_TIMEOUT, trace=trace)
                record('readiness', after=device_state(selection['runtime'], device, timeout=150))
                state = report['after']
                if not state.get('available') or state.get('state') != 'Booted':
                    raise SimError('Device not booted after bootstatus')
                # Require the install service to respond, in addition to bootstatus.
                record('listapps')
                if not sim('listapps', device, timeout=90):
                    raise SimError('No response from application inventory')
            except SimError as error:
                record('failed', failed_stage=report['stage'], error=str(error),
                       failure_state=device_state(selection['runtime'], device))
                sim('io', device, 'screenshot', evidence.with_suffix('.png'), check=False, timeout=30)
                if attempt < attempts[-1]:
                    continue
                raise
            record('ready')
            # Installation, launch, assertions and screenshots must never trigger a boot retry.
            yield device, attempt
            return
        finally:
            try:
                sim('shutdown', device, check=False, timeout=60, trace=trace)
                sim('delete', device, timeout=60, trace=trace)
                report['deleted'] = True
            except SimError as error:
                report['cleanup_error'] = str(error)
                raise
            finally:
                evidence.write_text(json.dumps(report, indent=2))


def execute(device, locale, family):
    dest = OUT / 'simulator' / family / locale
    dest.mkdir(parents=True)
    sim('uninstall',device,BUNDLE,check=False)
    sim('install',device,APP)
    container = Path(sim('get_app_container',device,BUNDLE,'data'))
    assert container.is_absolute() and container.is_dir()
    records = []
    for index, until in enumerate(('relaunch','complete')):
        sim('launch','--terminate-running-process', '--stdout='+str(dest/f'run{index}.log'),
            '--stderr='+str(dest/f'error{index}.log'), device, BUNDLE,
            '-AppleLanguages', f'({locale})', '-AppleLocale', 'tr_TR' if locale=='tr' else 'en_US')
        # Slow cold boots and shader compilation must not consume the whole test budget.
        deadline = time.monotonic()+360
        last = 0
        status = None
        while time.monotonic()<deadline:
            time.sleep(.25)
            if status is None:
                status = next(container.rglob('pf-ios-check.json'), None)
            if not status or not status.exists(): continue
            try: row = json.loads(status.read_text())
            except json.JSONDecodeError: continue
            if row['sequence'] <= last: continue
            last = row['sequence']
            deadline = time.monotonic()+420
            records.append(row)
            (dest/'checks.json').write_text(json.dumps(records,indent=2))
            print(f"{family} {locale} {row['step']} ({row['language']})",flush=True)
            if row['failed'] or row['language'] != locale:
                raise RuntimeError(f"Validation failed: {row['checks'][-2:]} / {row['language']}")
            if row['step'] == until:
                status.unlink()
                break
            path = dest/(row['step']+'.png')
            sim('io',device,'screenshot','--type=png',path)
            pixels = path.read_bytes()
            width,height = struct.unpack('>II',pixels[16:24])
            assert width < height and len(pixels)>18000
            row.update(pixels=[width,height],sha256=hashlib.sha256(pixels).hexdigest())
            (dest/'checks.json').write_text(json.dumps(records,indent=2))
            status.with_name('pf-ios-next.txt').write_text(str(last))
        else:
            raise TimeoutError(f"{family} {locale} not at {until}")
        sim('terminate',device,BUNDLE)
    assert [r['step'] for r in records] == ['home','tutorial','result','guide','factory','factory_after','collection','shop_coins','shop_diamonds','level35','puzzle','pause','loss','hint','accessible','relaunch','restored','complete']
    assert records[-1]['diamonds']==7


def run():
    OUT.mkdir(parents=True, exist_ok=True)
    runtimes = json.loads(sim('list','runtimes','--json'))['runtimes']
    runtime = max([r for r in runtimes if r.get('isAvailable') and '.iOS-' in r['identifier'] and int(r['version'].split('.')[0])>=26],
                  key=lambda r: tuple(map(int,r['version'].split('.'))))
    types = runtime.get('supportedDeviceTypes') or json.loads(sim('list','devicetypes','-j'))['devicetypes']
    retry_available = True
    for family,pattern in [('iPhone',r'iPhone (?:1[6-9]|2[0-9]) Pro Max'),('iPad',r'iPad Pro 13-inch')]:
        chosen = next(d for d in types if re.search(pattern,d['name']))
        print(runtime['name'],chosen['name'],flush=True)
        selection = {
            'simulator':chosen['name'],'device_type':chosen['identifier'],
            'runtime':runtime['identifier'],'version':runtime['version'],
            'build':runtime.get('buildversion'),'architectures':runtime.get('supportedArchitectures'),
        }
        (OUT/f'{family}.json').write_text(json.dumps(selection, indent=2))
        with ready_device(family, selection, retry_available) as (device, attempt):
            if attempt == 2:
                retry_available = False
            try:
                sim('status_bar',device,'override','--time','9:41','--batteryState','charged','--batteryLevel','100', check=False)
                for locale in ['tr','en']:
                    execute(device,locale,family)
            except Exception:
                sim('io',device,'screenshot',OUT/f'{family}-failure.png',check=False,timeout=30)
                for report in (Path.home()/'Library/Logs/DiagnosticReports').glob('PunchFactory*.ips'):
                    data = json.loads(report.read_text().split('\n', 1)[-1])
                    summary = {k:data.get(k) for k in ['cpuType','translated','exception','termination','faultingThread']}
                    summary['frames'] = [t['frames'][:18] for t in data.get('threads',[]) if t.get('triggered')]
                    (OUT/(family+'-'+report.stem+'.json')).write_text(json.dumps(summary,indent=2))
                for f in (OUT/'simulator'/family).rglob('*.log'):
                    print(f.name, '\n'.join(line for line in f.read_text(errors='replace').splitlines()
                        if 'ERROR' in line or 'Godot Engine' in line or 'OpenGL' in line or 'Exception' in line)[-1500:])
                raise


if __name__ == '__main__':
    run()

"""Exercise the simulator build through the game's UI methods on disposable devices."""
import json
from pathlib import Path
import subprocess
import time
import re
import struct
import hashlib

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'build/ios/evidence'
APP = ROOT / 'build/ios/simulator/Derived/Build/Products/Release-iphonesimulator/PunchFactory.app'
BUNDLE = json.loads((ROOT / 'native/ios/application.json').read_text())['bundle_id']


def sim(*args, check=True, timeout=150):
    proc = subprocess.run(['xcrun','simctl',*map(str,args)], capture_output=True, text=True, timeout=timeout)
    if check and proc.returncode:
        raise RuntimeError(f"simctl {args[0]}: {proc.stderr[-1800:]}")
    return proc.stdout.strip()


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
    assert [r['step'] for r in records] == ['home','tutorial','result','guide','factory','shop','puzzle','loss','hint','relaunch','restored','complete']
    assert records[-1]['diamonds']==7


def run():
    runtimes = json.loads(sim('list','runtimes','--json'))['runtimes']
    runtime = max([r for r in runtimes if r.get('isAvailable') and '.iOS-' in r['identifier'] and int(r['version'].split('.')[0])>=26],
                  key=lambda r: tuple(map(int,r['version'].split('.'))))
    types = runtime.get('supportedDeviceTypes') or json.loads(sim('list','devicetypes','-j'))['devicetypes']
    for family,pattern in [('iPhone',r'iPhone (?:1[6-9]|2[0-9]) Pro Max'),('iPad',r'iPad Pro 13-inch')]:
        chosen = next(d for d in types if re.search(pattern,d['name']))
        print(runtime['name'],chosen['name'],flush=True)
        (OUT/f'{family}.json').write_text(json.dumps({
            'simulator':chosen['name'],'device_type':chosen['identifier'],
            'runtime':runtime['identifier'],'version':runtime['version'],
            'build':runtime.get('buildversion'),'architectures':runtime.get('supportedArchitectures'),
        },indent=2))
        device = sim('create','PF-'+family,chosen['identifier'],runtime['identifier'])
        assert re.fullmatch(r'[A-Fa-f0-9-]{36}',device)
        try:
            sim('boot',device)
            sim('bootstatus',device,'-b',timeout=360)
            sim('status_bar',device,'override','--time','9:41','--batteryState','charged','--batteryLevel','100', check=False)
            for locale in ['tr','en']:
                execute(device,locale,family)
        except Exception:
            sim('io',device,'screenshot',OUT/f'{family}-failure.png',check=False)
            for report in (Path.home()/'Library/Logs/DiagnosticReports').glob('PunchFactory*.ips'):
                data = json.loads(report.read_text().split('\n', 1)[-1])
                summary = {k:data.get(k) for k in ['cpuType','translated','exception','termination','faultingThread']}
                summary['frames'] = [t['frames'][:18] for t in data.get('threads',[]) if t.get('triggered')]
                (OUT/(family+'-'+report.stem+'.json')).write_text(json.dumps(summary,indent=2))
            for f in (OUT/'simulator'/family).rglob('*.log'):
                print(f.name, '\n'.join(line for line in f.read_text(errors='replace').splitlines()
                    if 'ERROR' in line or 'Godot Engine' in line or 'OpenGL' in line or 'Exception' in line)[-1500:])
            raise
        finally:
            sim('shutdown',device,check=False)
            sim('delete',device,check=False)


if __name__ == '__main__':
    run()

#!/usr/bin/env python3
"""Real mobile-emulated Chromium touch UI against a live Godot phone listener.

Optional dev test only: Python Playwright, Linux, Godot. No real device,
account, external host, credentials or runtime dependency.
"""
import argparse
import json
import os
import pathlib
import socket
import subprocess
import sys
import tempfile
import time
from playwright.sync_api import sync_playwright
ROOT: pathlib.Path
path: pathlib.Path
cmdpath: pathlib.Path
SCREENSHOTS: pathlib.Path | None
count=0
def fixture():
    return json.loads(path.read_text())
def until(fn, timeout=7):
    stop=time.monotonic()+timeout
    while time.monotonic()<stop:
        try:
            if fn():return True
        except (FileNotFoundError,json.JSONDecodeError):pass
        time.sleep(.05)
    return bool(fn())
def check(value,label):
    global count
    assert value,label
    count+=1
    print('PASS',count,label,flush=True)
def host_command(action,**kwargs):
    tmp=cmdpath.with_suffix('.tmp')
    tmp.write_text(json.dumps({'action':action,**kwargs}))
    tmp.replace(cmdpath)
    assert until(lambda:not cmdpath.exists())
def wait_text(locator, value, timeout=5000):
    from playwright.sync_api import expect
    expect(locator).to_contain_text(value,timeout=timeout)
def fit(page,w,h):
    page.set_viewport_size({'width':w,'height':h})
    page.evaluate('window.scrollTo(0,0)')
    page.wait_for_timeout(120)
    dims=page.evaluate("""() => ({doc:document.documentElement.scrollWidth, viewport:innerWidth, body:document.body.scrollWidth, board:document.querySelector('.board-scroll').scrollWidth, boardViewport:document.querySelector('.board-scroll').clientWidth, actions:document.getElementById('apply').getBoundingClientRect().width, ready:document.getElementById('ready').getBoundingClientRect().width, boardTiles:document.querySelectorAll('.tile').length, controls:['action','apply','ready'].map(id=>{const r=document.getElementById(id).getBoundingClientRect();return {id,y:r.y,bottom:r.bottom}})})""")
    print('LAYOUT',w,h,dims,flush=True)
    check(dims['doc']<=w+1 and dims['body']<=w+1 and dims['viewport']==w,'No page horizontal overflow '+str(w))
    check(dims['boardTiles']==144 and dims['board']>=dims['boardViewport'],'144 grid cells / internal scroll '+str(w))
    check(dims['actions']>=100 and dims['ready']>=100,'Action and ready controls wide enough '+str(w))
    check(all(x['y']>=0 and x['bottom']<=h for x in dims['controls']),'Action/apply/ready fully in initial viewport '+str(w))
    if w==844 and SCREENSHOTS: page.screenshot(path=str(SCREENSHOTS/'phone-ui-844x390.png'))


def run_browser(executable):
    with sync_playwright() as p:
        browser=p.chromium.launch(executable_path=executable,headless=True,args=['--disable-dev-shm-usage','--no-proxy-server'])
        ctx=browser.new_context(viewport={'width':390,'height':844},device_scale_factor=1,is_mobile=True,has_touch=True,user_agent='Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/141.0 Mobile Safari/537.36')
        page=ctx.new_page()
        errors=[]
        network=[]
        page.on('pageerror',lambda e: errors.append(str(e)))
        page.on('request',lambda r:network.append(r.url))
        start=fixture()
        url,pin=start['url'],start['pin']
        page.goto(url,wait_until='domcontentloaded')
        check(page.locator('#pair').is_visible() and page.locator('#game').is_hidden(),'Pairing page served by actual Godot listener')
        page.locator('#pin').fill('1234');page.locator('#join').tap()
        wait_text(page.locator('#pairError'),'восемь цифр')
        check(True,'Client rejects short PIN')
        bad='99999999' if pin!='99999999' else '88888888'
        page.locator('#pin').fill(bad);page.locator('#join').tap()
        wait_text(page.locator('#pairError'),'Неверный PIN')
        check(True,'Host rejects incorrect PIN')
        page.locator('#pin').fill(pin);page.locator('#join').tap()
        page.locator('#game').wait_for(state='visible')
        check(until(lambda:fixture()['connected']),'Session connected to actual P2 host')
        check(page.locator('#money').inner_text()==str(fixture()['game_money']),'Initial authoritative economy reflected')
        check(page.locator('#board button').count()==144,'All A1–P9 buttons present')
        fit(page,390,844);fit(page,320,720);fit(page,844,390);fit(page,390,844)
        # A separate browser cannot steal an existing P2 role with the PIN.
        other=browser.new_context(viewport={'width':390,'height':844},is_mobile=True,has_touch=True)
        q=other.new_page();q.goto(url);q.locator('#pin').fill(pin);q.locator('#join').tap()
        wait_text(q.locator('#pairError'),'P2 уже закреплён')
        check(True,'Second browser cannot claim occupied role')
        other.close()
        # Touch a road and make sure only non-construction actions remain.
        road=next(x['id'] for x in fixture()['state']['cells'] if x['reason']=='На дороге' and x['id'].startswith('a'))
        page.locator(f'[data-cell="{road}"]').tap()
        wait_text(page.locator('#cell'),road.upper())
        vals=page.locator('#action option').evaluate_all('(xs)=>xs.map(x=>x.value)')
        check(not any(x.startswith('build:') for x in vals),'Road selection excludes builds, remains targetable')
        check('Только поддержка' in page.locator('#tower').inner_text(),'Blocked tile detail is clear')
        # Dropdown address far from first columns, then direct touch cell.
        far=next(x['id'] for x in reversed(fixture()['state']['cells']) if x['build'])
        page.locator('#col').select_option(far[0]);page.locator('#row').select_option(far[1]);page.locator('#select').tap()
        wait_text(page.locator('#cell'),far.upper())
        check(until(lambda:fixture()['state']['p2']['slot']==far),'Coordinate dropdown selects actual P2 cell')
        target='a1'
        page.locator('[data-cell="a1"]').tap()
        wait_text(page.locator('#cell'),'A1')
        check(until(lambda:fixture()['state']['p2']['slot']==target),'Touch tile changes actual host P2 cursor')
        check(fixture()['game_selected']==start['game_selected'],'P2 cursor leaves P1 selection unchanged')
        before=fixture()['game_money']
        page.locator('#action').select_option('build:mg_nest');page.locator('#apply').tap()
        check(until(lambda:target in fixture()['game_towers']),'Touch Apply places actual game tower')
        from playwright.sync_api import expect
        expect(page.locator('#money')).to_have_text(str(fixture()['game_money']))
        check(fixture()['game_money']<before,'Shared authoritative cash deducted')
        check('занята' in page.locator('[data-cell="a1"]').get_attribute('aria-label'),'Occupied tile gets accessible label')
        # Reconnect reload retains exact session and shared state.
        page.reload(wait_until='domcontentloaded')
        page.locator('#game').wait_for(state='visible')
        expect(page.locator('#conn')).to_contain_text('P2 подключён',timeout=7000)
        check(page.locator('#pair').is_hidden() and page.locator('#cell').inner_text()=='A1','Reload reconnects without PIN, retains cursor')
        check(page.locator('#money').inner_text()==str(fixture()['game_money']),'Reload reflects authoritative cash')
        page.locator('[data-cell="b1"]').tap();wait_text(page.locator('#cell'),'B1')
        page.locator('#action').select_option('build:mg_nest')
        # Intercept the phone's real POST and change P1 plan before forwarding it.
        def stale(route):
            old=fixture()['state']['plan_epoch']
            host_command('p1_build',slot='d1')
            assert until(lambda:'d1' in fixture()['game_towers'] and fixture()['state']['plan_epoch']>old)
            route.continue_()
        page.route('**/api/order',stale,times=1)
        page.locator('#apply').tap()
        wait_text(page.locator('#last'),'План обновлён')
        check('b1' not in fixture()['game_towers'] and 'd1' in fixture()['game_towers'],'P1 plan change rejects in-flight stale P2 purchase')
        expect(page.locator('#money')).to_have_text(str(fixture()['game_money']))
        check(True,'Stale response refreshes phone cash')
        # Fresh valid browser command then screenshot (no secret visible).
        page.locator('#action').select_option('build:radar_tower');page.locator('#apply').tap()
        check(until(lambda:'b1' in fixture()['game_towers']),'Next valid purchase works after stale rejection')
        expect(page.locator('#money')).to_have_text(str(fixture()['game_money']))
        page.evaluate('window.scrollTo(0,0)')
        if SCREENSHOTS:
            page.screenshot(path=str(SCREENSHOTS/'phone-ui-390x844.png'))
            page.screenshot(path=str(SCREENSHOTS/'phone-ui-full.png'),full_page=True)
        # Ready and temporary lost connectivity.
        page.locator('#ready').tap()
        check(until(lambda:fixture()['state']['p2']['ready']),'P2 ready reaches host')
        check(not fixture()['wave_active'],'P2 alone cannot start wave')
        ctx.set_offline(True)
        expect(page.locator('#conn')).to_contain_text('Связь потеряна',timeout=7000)
        check(page.locator('#apply').is_disabled() and page.locator('#ready').is_disabled(),'Offline stale UI disables actions')
        check(until(lambda:not fixture()['connected'],timeout=13),'Idle phone disconnect detected on real host')
        check(not fixture()['state']['p2']['ready'] and not fixture()['wave_active'],'Disconnect cancels ready, no wave')
        ctx.set_offline(False)
        expect(page.locator('#conn')).to_contain_text('P2 подключён',timeout=7000)
        check(until(lambda:fixture()['connected']),'Browser poll resumes same paired P2 after network returns')
        check(page.locator('#ready').is_enabled(),'Controls reenabled only on fresh state')
        # Both confirmations start the wave.
        page.locator('#ready').tap()
        check(until(lambda:fixture()['state']['p2']['ready']),'Reconnected P2 can confirm readiness')
        host_command('p1_ready')
        check(until(lambda:fixture()['wave_active']),'Both P1/P2 confirm and actual wave starts')
        expect(page.locator('#ready')).to_be_disabled()
        check(True,'Phone ready control locked during wave')
        # Intentional leave revokes token and rotates PIN. Re-pair with new PIN.
        token=page.evaluate("sessionStorage.getItem('ld-phone-token')")
        page.locator('#leave').tap()
        page.locator('#pair').wait_for(state='visible')
        check(until(lambda:not fixture()['connected'] and fixture()['pin']!=pin),'Leave revokes session and rotates PIN')
        check(page.evaluate("sessionStorage.getItem('ld-phone-token')") is None,'Browser discards token after leave')
        page.locator('#pin').fill(fixture()['pin']);page.locator('#join').tap()
        page.locator('#game').wait_for(state='visible')
        check(until(lambda:fixture()['connected']),'Fresh pairing with rotated PIN works')
        check(page.evaluate("sessionStorage.getItem('ld-phone-token')")!=token,'Fresh pairing receives new session token')
        check(not errors,'No JavaScript exceptions across mobile workflow: '+repr(errors))
        check(all(u.startswith(url) for u in network),'No external network requests')
        print('PHONE_BROWSER_PASS',count,flush=True)
        browser.close()



def run_duel_browser(executable):
    """Touch the actual P2 duel board and compare two independent host states."""
    with sync_playwright() as p:
        browser=p.chromium.launch(executable_path=executable,headless=True,args=['--disable-dev-shm-usage','--no-proxy-server'])
        ctx=browser.new_context(viewport={'width':390,'height':844},device_scale_factor=1,is_mobile=True,has_touch=True)
        page=ctx.new_page()
        errors=[]; network=[]
        page.on('pageerror',lambda e: errors.append(str(e)))
        page.on('request',lambda r:network.append(r.url))
        start=fixture()
        url,pin=start['url'],start['pin']
        page.goto(url,wait_until='domcontentloaded')
        page.locator('#pin').fill(pin);page.locator('#join').tap()
        page.locator('#game').wait_for(state='visible')
        check(until(lambda:fixture()['connected']),'Browser pairs to actual phone duel seat')
        check(page.locator('#map').inner_text().startswith('Дуэль ·'),'Duel-specific title')
        check(page.locator('#moneyLabel').inner_text()=='Касса P2' and page.locator('#hpLabel').inner_text()=='Ваш штаб P2','Explicit independent P2 economy and HQ')
        check(page.locator('#opponent').is_visible() and 'P1 · штаб' in page.locator('#opponent').inner_text(),'Public opponent scoreboard')
        check(page.locator('#board .tile.p1').count()==0,'P1 cursor never overlaid on P2 separate board')
        fit(page,390,844);fit(page,320,720);fit(page,844,390);fit(page,390,844)
        p1_cell=start['game_selected']
        p1_before=fixture()['game_money']
        p2_before=fixture()['p2_money']
        host_command('p1_build',slot=p1_cell)
        check(until(lambda:p1_cell in fixture()['game_towers']),'P1 builds own real tower')
        check(fixture()['p2_money']==p2_before and p1_cell not in fixture()['p2_towers'],'P1 purchase does not affect P2')
        from playwright.sync_api import expect
        expect(page.locator('#money')).to_have_text(str(p2_before))
        expect(page.locator('#opponent')).to_contain_text('касса '+str(fixture()['game_money']))
        check('занята' not in page.locator(f'[data-cell="{p1_cell}"]').get_attribute('aria-label'),'P1 tower not shown on P2 own board')
        # Select same coordinates by the same browser controls used on phones.
        page.locator('#col').select_option(p1_cell[0]);page.locator('#row').select_option(p1_cell[1]);page.locator('#select').tap()
        wait_text(page.locator('#cell'),p1_cell.upper())
        check(until(lambda:fixture()['p2_selected']==p1_cell),'Phone controls P2 independent cursor')
        page.locator('#action').select_option('build:mg_nest');page.locator('#apply').tap()
        check(until(lambda:p1_cell in fixture()['p2_towers']),'Same address creates a separate P2 tower')
        check(fixture()['game_money']<p1_before and fixture()['p2_money']<p2_before and fixture()['game_money']==fixture()['p2_money'],'Each player paid only for their own tower')
        expect(page.locator('#money')).to_have_text(str(fixture()['p2_money']))
        check('занята' in page.locator(f'[data-cell="{p1_cell}"]').get_attribute('aria-label'),'P2 board own occupied marker')
        target=next(c['id'] for c in fixture()['state']['cells'] if c['build'] and c['id']!=p1_cell)
        road=next(c['id'] for c in fixture()['state']['cells'] if c['reason']=='На дороге' and c['id'].startswith('a'))
        page.locator(f'[data-cell="{road}"]').tap();wait_text(page.locator('#cell'),road.upper())
        check(not any(x.startswith('build:') for x in page.locator('#action option').evaluate_all('(xs)=>xs.map(x=>x.value)')),'Road offers only permitted nonconstruction actions')
        page.locator('#col').select_option(target[0]);page.locator('#row').select_option(target[1]);page.locator('#select').tap()
        wait_text(page.locator('#cell'),target.upper())
        page.locator('#action').select_option('build:mg_nest')
        def stale(route):
            old=fixture()['state']['plan_epoch']
            host_command('p1_build',slot=target)
            assert until(lambda:target in fixture()['game_towers'] and fixture()['state']['plan_epoch']>old)
            route.continue_()
        page.route('**/api/order',stale,times=1)
        page.locator('#apply').tap();wait_text(page.locator('#last'),'План обновлён')
        check(target not in fixture()['p2_towers'] and target in fixture()['game_towers'],'Stale P2 purchase rejected after separate P1 plan change')
        page.locator('#action').select_option('build:radar_tower');page.locator('#apply').tap()
        check(until(lambda:target in fixture()['p2_towers']),'Fresh action succeeds on P2 own board')
        page.reload(wait_until='domcontentloaded')
        page.locator('#game').wait_for(state='visible')
        check(page.locator('#pair').is_hidden() and page.locator('#cell').inner_text()==target.upper(),'Reload preserves paired P2 board/cursor')
        check(page.locator('#money').inner_text()==str(fixture()['p2_money']),'Reload retains P2 economy')
        if SCREENSHOTS:
            page.evaluate('window.scrollTo(0,0)')
            page.screenshot(path=str(SCREENSHOTS/'phone-duel-390x844.png'))
        page.locator('#ready').tap()
        check(until(lambda:fixture()['state']['p2']['ready']),'P2 ready reaches duel host')
        check(not fixture()['wave_active'] and not fixture()['p2_wave_active'],'P2 alone starts neither board')
        host_command('p1_ready')
        check(until(lambda:fixture()['wave_active'] and fixture()['p2_wave_active']),'Both confirm and two actual boards begin wave')
        ctx.set_offline(True)
        expect(page.locator('#conn')).to_contain_text('Связь потеряна',timeout=7000)
        check(page.locator('#apply').is_disabled() and page.locator('#ready').is_disabled(),'Lost connection locks browser controls')
        check(until(lambda:not fixture()['connected'],timeout=13),'Idle phone drops from host')
        check(fixture()['p2_paused'] and fixture()['state']['paused'],'Disconnect pauses both live boards')
        ctx.set_offline(False)
        expect(page.locator('#conn')).to_contain_text('P2 подключён',timeout=7000)
        check(until(lambda:fixture()['connected']),'Reconnect same duel')
        check(page.locator('#apply').is_disabled(),'Reconnected duel remains paused until P1 resumes')
        page.locator('#leave').tap();page.locator('#pair').wait_for(state='visible')
        check(until(lambda:not fixture()['connected'] and fixture()['pin']!=pin),'Leave revokes phone token and rotates PIN')
        check(not errors,'No JavaScript exceptions in duel: '+repr(errors))
        check(all(u.startswith(url) for u in network),'No external network in duel')
        print('PHONE_DUEL_BROWSER_PASS',count,flush=True)
        browser.close()

def main():
    """Optional Linux developer browser QA; no game runtime dependency."""
    global ROOT, path, cmdpath, SCREENSHOTS
    parser = argparse.ArgumentParser(description=main.__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--chromium", help="Optional path to Chromium; otherwise Playwright browser")
    parser.add_argument("--duel", action="store_true", help="Exercise the independent local PvP phone mode")
    parser.add_argument("--project", type=pathlib.Path, default=pathlib.Path(__file__).resolve().parents[2])
    parser.add_argument("--screenshots", type=pathlib.Path, help="Optional folder for clean paired UI screenshots")
    args = parser.parse_args()
    if not sys.platform.startswith("linux"):
        raise SystemExit("Use Linux QA to isolate the Godot profile under temporary XDG directories.")
    SCREENSHOTS=args.screenshots
    if SCREENSHOTS:
        SCREENSHOTS.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="ld-phone-qa-") as directory:
        ROOT=pathlib.Path(directory)
        path=ROOT/"phone-fixture.json"
        cmdpath=ROOT/"phone-fixture-cmd.json"
        with socket.socket() as sock:
            sock.bind(("127.0.0.1",0))
            port=sock.getsockname()[1]
        env=os.environ.copy()
        env["LD_PHONE_BROWSER_QA_DIR"]=str(ROOT)
        env["LD_PHONE_PORT"]=str(port)
        env["LD_PHONE_DUEL_QA"]="1" if args.duel else "0"
        for key in ("XDG_DATA_HOME","XDG_CONFIG_HOME","XDG_CACHE_HOME"):
            folder=ROOT/key.lower()
            folder.mkdir()
            env[key]=str(folder)
        # One process environment: the real HTTP listener and browser share
        # loopback even when a development sandbox isolates each tool call.
        with (ROOT/"host.log").open("wt",encoding="utf-8") as log:
            host=subprocess.Popen([args.godot,"--headless","--path",str(args.project.resolve()),"--script",
                                  "res://tests/qa/phone_browser_fixture.gd","--","--primitives"],
                                  env=env,stdout=log,stderr=subprocess.STDOUT)
            try:
                assert until(lambda:path.exists() or host.poll() is not None,20) and path.exists(),"Godot phone test host did not start"
                (run_duel_browser if args.duel else run_browser)(args.chromium)
            finally:
                if host.poll() is None:
                    try:
                        host_command("quit")
                        host.wait(timeout=10)
                    except (AssertionError,subprocess.TimeoutExpired):
                        host.terminate()
                        try:host.wait(timeout=3)
                        except subprocess.TimeoutExpired:
                            host.kill()
                            host.wait()
        if host.returncode != 0:
            raise RuntimeError(f"Godot fixture exit code {host.returncode}; rerun developer host to diagnose")


if __name__=="__main__":
    main()

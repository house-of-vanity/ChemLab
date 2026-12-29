
from playwright.sync_api import sync_playwright
import argparse
parser=argparse.ArgumentParser()
parser.add_argument('url',help='ChemLab local web preview URL')
args=parser.parse_args()
with sync_playwright() as p:
    browser=p.chromium.launch(channel="chrome",headless=True,args=["--use-angle=swiftshader","--enable-unsafe-swiftshader"])
    context=browser.new_context(viewport={"width":430,"height":932},has_touch=True,is_mobile=True,device_scale_factor=1)
    page=context.new_page()
    errors=[]
    page.on('console',lambda msg: errors.append(msg.text) if msg.type=='error' and 'chemlabRegistry' in msg.text else None)
    page.on('pageerror',lambda err: print("PAGE_ERROR",err))
    page.goto(args.url,timeout=120000)
    page.wait_for_selector('#status',state='detached',timeout=120000)
    print("READY",page.locator('#canvas').bounding_box())
    for y in [826,827,893,806]:
        page.touchscreen.tap(48,y);page.wait_for_timeout(400)
        if page.locator('#reg-modal').is_visible():break
    assert page.locator('#reg-modal').is_visible(),"actual Godot Registry entry did not open"
    grid=page.locator('#reg-grid')
    columns=grid.evaluate("e=>getComputedStyle(e).gridTemplateColumns")
    print("REGISTRY_COLUMNS",columns,"cards",grid.locator('.reg-card').count())
    assert len(columns.split())>=2
    assert page.locator('#reg-list').evaluate("e=>e.scrollWidth<=e.clientWidth+1")
    session=context.new_cdp_session(page)
    listbox=page.locator('#reg-list').bounding_box()
    x=int(listbox['x']+50);y=int(listbox['y']+listbox['height']*.7)
    session.send('Input.dispatchTouchEvent',{"type":"touchStart","touchPoints":[{"x":x,"y":y}]})
    for i in range(1,11):
        session.send('Input.dispatchTouchEvent',{"type":"touchMove","touchPoints":[{"x":x,"y":y-i*18}]});page.wait_for_timeout(18)
    session.send('Input.dispatchTouchEvent',{"type":"touchEnd","touchPoints":[]})
    page.wait_for_timeout(380)
    scroll=page.locator('#reg-list').evaluate("e=>e.scrollTop")
    assert scroll>50 and not page.locator('#reg-modal').evaluate("e=>e.classList.contains('show-detail')"),scroll
    print("REGISTRY_DOM_SWIPE",scroll,"no selection")
    page.locator('#reg-search').fill("potassium")
    page.wait_for_timeout(200)
    card=page.locator('[data-id="substance:potassium-metal"]')
    assert card.is_visible()
    card.tap()
    page.locator('#reg-record h3').wait_for(timeout=15000)
    assert "potassium" in page.locator('#reg-record h3').inner_text().lower()
    assert page.locator('#reg-record .reg-field').count()>5
    print("REGISTRY_DOM_TAP",page.locator('#reg-record h3').inner_text(),"fields",page.locator('#reg-record .reg-field').count())
    page.locator('#reg-back').tap()
    assert page.locator('#reg-list').is_visible()
    page.locator('#reg-close').tap()
    assert page.locator('#reg-modal').is_hidden() and page.locator('#canvas').evaluate("e=>!e.inert")
    assert not errors,errors
    print("REGISTRY_WEB_TOUCH_SMOKE true")
    browser.close()

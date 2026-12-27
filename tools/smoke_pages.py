"""Run the exact web export from a repository-like URL with no custom headers."""
import argparse
import functools
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import shutil
import tempfile
import threading
from playwright.sync_api import sync_playwright


class StaticHandler(SimpleHTTPRequestHandler):
    extensions_map = {
        **SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".pck": "application/octet-stream",
    }


def smoke(site):
    required = ("index.html", "index.js", "index.wasm", "index.side.wasm",
                "index.pck", "chemlab_godot.wasm", "index.audio.worklet.js")
    for name in required:
        if not (site / name).is_file() or not (site / name).stat().st_size:
            raise RuntimeError(f"Missing export asset: {name}")
    notices = ("licenses/index.html", "licenses/Godot-LICENSE.txt",
               "licenses/Godot-COPYRIGHT.txt", "licenses/Godot-AUTHORS.md",
               "licenses/Rust-std-COPYRIGHT-library.html", "licenses/Emscripten-LICENSE.txt",
               "licenses/godot-ffi-0.5.6-patched-source.zip")
    for name in notices:
        if not (site / name).is_file() or not (site / name).stat().st_size:
            raise RuntimeError(f"Missing third-party notice: {name}")
    with tempfile.TemporaryDirectory(prefix="chemlab-pages-") as root:
        # Project Pages is served at /repository/, not at hostname root.
        shutil.copytree(site, Path(root) / "chemlab-preview")
        handler = functools.partial(StaticHandler, directory=root)
        server = ThreadingHTTPServer(("127.0.0.1", 0), handler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        url = f"http://127.0.0.1:{server.server_port}/chemlab-preview/"
        try:
            with sync_playwright() as p:
                browser = p.chromium.launch(channel="chrome", headless=True,
                    args=["--enable-unsafe-swiftshader", "--no-first-run"])
                try:
                    for size in [(1280, 800), (390, 844)]:
                        errors, logs = [], []
                        context = browser.new_context(viewport={"width": size[0], "height": size[1]},
                            is_mobile=size[0] < 500, has_touch=size[0] < 500)
                        page = context.new_page()
                        page.on("pageerror", lambda e: errors.append(str(e)))
                        page.on("requestfailed", lambda r: errors.append(f"{r.url}: {r.failure}"))
                        def console(message):
                            logs.append(message.text)
                            if message.type == "error":
                                errors.append(message.text)
                        page.on("console", console)
                        response = page.goto(url, wait_until="domcontentloaded", timeout=60000)
                        assert response.status == 200
                        assert "cross-origin-opener-policy" not in response.headers
                        assert "cross-origin-embedder-policy" not in response.headers
                        page.wait_for_selector("#status", state="detached", timeout=120000)
                        page.wait_for_selector("canvas", state="visible", timeout=10000)
                        assert page.evaluate("window.isSecureContext && !window.crossOriginIsolated")
                        assert page.evaluate("""async () =>
                            (await navigator.serviceWorker.getRegistrations()).length === 0""")
                        # Splash disappearance alone is not enough: the Godot Sandbox must start.
                        assert any("LAB_PRESET" in log for log in logs), logs
                        assert not errors, errors
                        assert page.locator('link[rel="license"]').get_attribute("href") == "licenses/"
                        notice = page.request.get(url + "licenses/")
                        assert notice.ok and "ChemLab — third-party notices" in notice.text()
                        assert "corresponding patched MPL source" in notice.text()
                        print(f"PAGES_READY {size[0]}x{size[1]} crossOriginIsolated=false "
                              f"serviceWorkers=0 errors=0", flush=True)
                        context.close()
                finally:
                    browser.close()
        finally:
            server.shutdown()
            server.server_close()
            thread.join()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("site", type=Path)
    smoke(parser.parse_args().site.resolve(strict=True))

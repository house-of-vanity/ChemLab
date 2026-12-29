# Android web installation

Open **Settings** beside Registry and tap **Add to Android Home Screen**.
When the browser has granted an install prompt, ChemLab opens that real
browser-managed prompt; otherwise the setting explains the browser-menu
fallback. Installation is never requested automatically. Installed/standalone
Android sessions do not offer another install action. Desktop web sessions show
the disabled **Download Desktop Client** placeholder. iOS installation is not
implemented.

The release build copies the manifest, two branded icons, and the install bridge
beside index.html. All manifest URLs are relative to the release path, so Pages
project URLs and standalone launcher URLs resolve to the same game. The
standalone display mode hides normal browser toolbar chrome when supported.
There is no APK, offline mode, service worker, fetch interception, cache
management, or change to cross-origin isolation. Game files still load from the
current server release. An install prompt can be unavailable because of browser
support, prior install/dismissal, user-engagement requirements or browser policy.

References: [Chrome install criteria](https://web.dev/articles/install-criteria),
[Custom install flow](https://web.dev/articles/customize-install), and
[Chrome's service-worker criterion changes](https://developer.chrome.com/blog/update-install-criteria).

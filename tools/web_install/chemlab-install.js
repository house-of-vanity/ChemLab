/* Browser-approved installation, only on explicit Android user action. */
(() => {
  "use strict";

  const platform = navigator.userAgentData?.platform || "";
  const ua = navigator.userAgent || "";
  const android = platform.toLowerCase() === "android" || /Android/i.test(ua);
  const appleMobile = /iPhone|iPad|iPod/i.test(ua) ||
    (/Macintosh/i.test(ua) && Number(navigator.maxTouchPoints || 0) > 1);
  const desktop = !android && !appleMobile &&
    !/Mobile|Tablet/i.test(ua) && !!ua;

  const launchedStandalone = () =>
    ["standalone", "minimal-ui", "fullscreen", "window-controls-overlay"]
      .some(mode => window.matchMedia("(display-mode: " + mode + ")").matches) ||
    document.referrer.startsWith("android-app://");

  let deferredPrompt = null;
  let installedThisVisit = false;
  let pending = false;
  let manual = false;

  // Register before the game starts, including when browser heuristics
  // finish while the WebAssembly loader is still visible.
  window.addEventListener("beforeinstallprompt", event => {
    // Do not advertise installation unsolicited on any platform.
    event.preventDefault();
    if (!android || installedThisVisit || launchedStandalone()) return;
    deferredPrompt = event;
    manual = false;
  });
  window.addEventListener("appinstalled", () => {
    installedThisVisit = true;
    deferredPrompt = null;
    pending = false;
  });

  window.chemlabInstallState = () => {
    if (android) {
      if (installedThisVisit || launchedStandalone()) return "android-installed";
      if (pending) return "android-prompting";
      if (deferredPrompt) return "android-ready";
      return manual ? "android-manual" : "android-waiting";
    }
    if (desktop) return "desktop";
    return "unsupported";
  };

  // Returns synchronously to preserve the real user activation from
  // the game Settings button. Never creates a synthetic install event.
  window.chemlabRequestAndroidInstall = () => {
    const state = window.chemlabInstallState();
    if (state === "android-installed" || state === "android-prompting" ||
        state === "desktop" || state === "unsupported") return state;
    if (!deferredPrompt) {
      manual = true;
      return "android-manual";
    }
    const prompt = deferredPrompt;
    deferredPrompt = null; // each browser event is single-use
    pending = true;
    manual = false;
    try {
      const result = prompt.prompt();
      Promise.resolve(result).then(() => prompt.userChoice).then(choice => {
        pending = false;
        if (choice?.outcome === "accepted") {
          // Consent is not actual installation. Wait for appinstalled rather
          // than promising a launcher icon if installation was interrupted.
          if (!installedThisVisit) {
            pending = true;
            setTimeout(() => {
              if (!installedThisVisit) { pending = false; manual = true; }
            }, 8000);
          }
        } else {
          manual = true;
        }
      }, () => { pending = false; manual = true; });
    } catch (_) {
      pending = false;
      manual = true;
    }
    return window.chemlabInstallState();
  };
})();

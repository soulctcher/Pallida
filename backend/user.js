// SPDX-License-Identifier: MPL-2.0
// Private, single-application profile. The runtime has no audio devices.
user_pref("media.volume_scale", "0.0");
user_pref("media.default_volume", "0.0");
user_pref("media.autoplay.default", 5);
user_pref("media.autoplay.blocking_policy", 2);
user_pref("media.webaudio.enabled", false);
// Restore the standard web APIs for profiles upgraded from early builds.
// Device access is denied below and the service has no audio hardware.
user_pref("media.peerconnection.enabled", true);
user_pref("media.navigator.enabled", true);
user_pref("media.hardware-video-decoding.enabled", false);
user_pref("accessibility.typeaheadfind.enablesound", false);
// Dispatch through the browser widget so taps also reach embedded pages
// hosted in a different content process.
user_pref("remote.events.async.mouse.enabled", true);
user_pref("ui.prefersReducedMotion", 1);
user_pref("ui.caretBlinkTime", 0);
user_pref("ui.systemUsesDarkTheme", 0);
user_pref("general.smoothScroll", false);
user_pref("image.animation_mode", "none");
user_pref("layout.css.scroll-behavior.enabled", false);
user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);
user_pref("browser.startup.page", 0);
user_pref("browser.startup.homepage", "about:blank");
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("browser.aboutwelcome.enabled", false);
user_pref("browser.newtabpage.enabled", false);
user_pref("browser.sessionstore.resume_from_crash", false);
user_pref("browser.tabs.warnOnClose", false);
user_pref("browser.tabs.warnOnCloseOtherTabs", false);
user_pref("browser.warnOnQuitShortcut", false);
// Reuse cacheable website assets between launches, within a 48 MiB budget.
user_pref("browser.cache.disk.enable", true);
user_pref("browser.cache.disk.smart_size.enabled", false);
user_pref("browser.cache.disk.capacity", 49152);
user_pref("browser.cache.memory.capacity", 16384);
// Free unused decoded pages sooner. Keep room for the current spread,
// the compositor and the JPEG encoder under the tablet's memory limit.
user_pref("image.mem.surfacecache.max_size_kb", 131072);
user_pref("image.mem.surfacecache.min_expiration_ms", 10000);
user_pref("dom.ipc.processCount", 2);
user_pref("dom.ipc.processCount.webIsolated", 1);
user_pref("dom.ipc.processPrelaunch.enabled", false);
user_pref("network.prefetch-next", false);
user_pref("network.dns.disablePrefetch", true);
user_pref("network.http.speculative-parallel-limit", 0);
user_pref("network.captive-portal-service.enabled", false);
user_pref("network.connectivity-service.enabled", false);
user_pref("datareporting.policy.dataSubmissionEnabled", false);
user_pref("datareporting.healthreport.uploadEnabled", false);
user_pref("browser.discovery.enabled", false);
user_pref("toolkit.telemetry.enabled", false);
user_pref("signon.rememberSignons", true);
user_pref("signon.autofillForms", true);
user_pref("signon.autofillForms.http", false);
user_pref("signon.capture.inputChanges.enabled", false);
user_pref("permissions.default.desktop-notification", 2);
user_pref("permissions.default.geo", 2);
user_pref("permissions.default.camera", 2);
user_pref("permissions.default.microphone", 2);
user_pref("webgl.disabled", true);

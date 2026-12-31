# SPDX-License-Identifier: MPL-2.0
"""Adapt browser display strings without changing locale IDs, policies or services."""

from pathlib import Path
import re

# Keep the same argument in both the Fluent and legacy certificate messages.
CA_LIST = (
    "{} checks certificates against a list of trusted certificate authorities (CAs)."
)
CA_WARNING = (
    "If a network or antivirus program intercepts a connection using a certificate "
    "issued by an untrusted CA, {} considers the connection unsafe."
)
THANKS = "Thank you for using { -brand-short-name }."
INDEPENDENT = "Pallida is not officially associated with Mozilla or its products."
# Single-line message values only. Preserve the localization keys and comments.
MESSAGES = {
    "certError.ftl": {
        "cert-error-mitm-mozilla": CA_LIST.format("{ -brand-short-name }"),
        "cert-error-mitm-connection": CA_WARNING.format("{ -brand-short-name }"),
    },
    "pipnss.properties": {
        "certErrorMitM2": CA_LIST.format("%S"),
        "certErrorMitM3": CA_WARNING.format("%S"),
    },
    "browser.ftl": {
        "identity-description-custom-root2": (
            "This issuer is outside the browser’s built-in list of trusted certificate "
            "authorities. Your operating system or an administrator may have added it."
        ),
        "data-reporting-notification-message": "Browser telemetry is disabled in Pallida.",
    },
    "aboutDialog.ftl": {
        "community-2": INDEPENDENT,
        "community-exp": INDEPENDENT,
        "helpus-referrals2": "Pallida by Erik Winblad.",
    },
    "asrouter.ftl": {"welcome-back-spotlight-subtitle": "Welcome back to Pallida."},
    "newtab.ftl": {"newtab-privacy-message-info-8": INDEPENDENT},
    "onboarding.ftl": {
        "mr2-onboarding-thank-you-text": THANKS,
        "mr2022-onboarding-set-default-subtitle": "Open web links with { -brand-short-name }.",
        "mr2022-onboarding-gratitude-subtitle": THANKS,
        "onboarding-easy-setup-security-and-privacy-subtitle": "Review your privacy settings.",
        "onboarding-gratitude-security-and-privacy-subtitle": THANKS,
        "onboarding-refresh-gratitude-subtitle": THANKS,
    },
    # External products such as Relay and Monitor keep their actual names.
    "brandings.ftl": {
        "-screenshots-brand-name": "Screenshots",
        "-profiler-brand-name": "Profiler",
        "-translations-brand-name": "Translations",
        "-firefox-suggest-brand-name": "Search suggestions",
        "-firefox-home-brand-name": "New Tab",
        "-firefoxview-brand-name": "Tab overview",
        "-firefoxlabs-brand-name": "Experimental features",
    },
    "default-bookmarks.ftl": {
        "default-bookmarks-firefox-heading": "Browser resources",
        "default-bookmarks-firefox-customize": "Customize the browser",
    },
    "appExtensionFields.ftl": {"extension-firefox-alpenglow-name": "Alpenglow"},
    "policies-descriptions.ftl": {
        "policy-DisableFirefoxScreenshots": "Disable screenshots."
    },
    "memory.properties": {"snapshot.io.filter": "Memory snapshots"},
    "application.ftl": {"manifest-loaded-devtools-error": "Developer tools error"},
}

# Limit substitutions to particular resources. Retain real destination names,
# markup, upstream authors, IDs, settings and notices.
PHRASES = {
    "buildconfig.html": {"the code in Firefox": "the browser engine code"},
    "aboutAddons.ftl": {
        "a selection Firefox ": "a selection Mozilla ",
        "Firefox only recommends": "Mozilla only recommends",
    },
    "aboutdebugging.ftl": {
        "This version of Firefox cannot debug": "This browser cannot debug"
    },
    "manifest.json": {'"name": "Firefox ': '"name": "'},
    "preonboarding.ftl": {
        " To help improve the browser, { -brand-product-name } sends diagnostic and interaction data to { -vendor-short-name }.": "",
        "{ -brand-product-name } Terms of Use": "upstream Terms of Use",
    },
    "onboarding.ftl": {
        " To help improve the browser, { -brand-product-name } sends diagnostic and interaction data to { -vendor-short-name }.": "",
        "{ -brand-product-name } Terms of Use": "Upstream Terms of Use",
    },
}


def selected(path):
    name = Path(path).name
    if "/preview/" in path:
        return False
    if name == "manifest.json":
        return "/builtin-themes/" in path
    return name in MESSAGES or name in PHRASES or name == "default-bookmarks.html"


def localize(path, data):
    name = Path(path).name
    text = data.decode()
    if name == "default-bookmarks.html":
        # A fresh profile starts without upstream promotions or embedded favicons.
        # This template is never applied to a user's existing Places database.
        text, n = re.subn(r"<dl><p>.*</dl>", "<dl><p>\n</dl>", text, flags=re.S)
        if n != 1 or "data:image/" in text or "<dt>" in text:
            raise ValueError(f"Review default bookmarks in {path}")
    for key, value in MESSAGES.get(name, {}).items():
        pattern = rf"^({re.escape(key)}[ \t]*=[ \t]*)[^\r\n]*"
        text, n = re.subn(pattern, lambda m: m[1] + value, text, flags=re.M)
        if n != 1:
            raise ValueError(f"Review {key} in {path}")
    for before, after in PHRASES.get(name, {}).items():
        text = text.replace(before, after)
    return text.encode()

"""Tests for the README stub rule. Run by make readme:check.

Every case is checked twice: by check_text() directly, and end to end by
pymarkdownlnt through scripts/readme_check.py, so the rule, its token check
and the hardened command line all agree. Exits non-zero on any failure.
"""

import os
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import readme_check  # noqa: E402
from readme_stub import check_shape, check_text  # noqa: E402

DOCS = "- Docs: https://docs.air-iq.net/device/hardware/\n"
CONTRIB = "- Contributing: https://docs.air-iq.net/contributing/\n"
GOOD = "# Open AIQ hardware\n\n" + DOCS + CONTRIB

ACCEPT = {
    "minimal": GOOD,
    "image": "# Proto2\n\n![Proto2, 3D render](renders/proto2-iso.png)\n\n"
    + DOCS + CONTRIB,
    "licence": "# App\n\nLicense: FlutterBluePlus needs a paid licence for "
    "for-profit use\n\n" + DOCS + CONTRIB,
    "wrapped docs bullet": "# T\n\n- KiCad boards for the monitor:\n"
    "  https://docs.air-iq.net/device/hardware/\n" + CONTRIB,
    "anchor": "# T\n\n- Releases: https://docs.air-iq.net/releases/#making-a-release\n"
    + CONTRIB,
}

REJECT = {
    "empty": "",
    "only whitespace": "\n\n",
    "byte order mark": "﻿" + GOOD,
    "CRLF": GOOD.replace("\n", "\r\n"),
    "no trailing newline": GOOD[:-1],
    "two trailing newlines": GOOD + "\n",
    "front matter": "---\ntitle: x\n---\n" + GOOD,
    "pragma comment": "<!-- pyml disable-num-lines 100 rdm001-->\n" + GOOD,
    "pragma disable": GOOD + "<!-- pyml disable rdm001-->\n\n## Setup\n",
    "html comment after": GOOD + "<!-- hidden -->\n",
    "html block": GOOD + "<details>\nold README\n</details>\n",
    "html in title": "# Open <b>AIQ</b>\n\n" + DOCS + CONTRIB,
    "setext title": "Open AIQ\n========\n\n" + DOCS + CONTRIB,
    "h2 title": "## Open AIQ\n\n" + DOCS + CONTRIB,
    "extra heading": GOOD + "\n## Setup\n",
    "long optional paragraph": "# T\n\nSetup: run make init, then make help, "
    "then cp .env.example .env and fill in every value.\nMore facts.\n\n"
    + DOCS + CONTRIB,
    "two optional lines": "# T\n\nLicense: MIT\nLicense: MIT\n\n" + DOCS + CONTRIB,
    "external image": "# T\n\n![x](https://evil.example/x.png)\n\n" + DOCS + CONTRIB,
    "image link": "# T\n\n[![x](r/x.png)](https://evil.example)\n\n" + DOCS + CONTRIB,
    "table": "# T\n\n| a | b |\n| - | - |\n\n" + DOCS + CONTRIB,
    "fenced code": GOOD + "\n```\nmake init\n```\n",
    "indented code": GOOD + "\n    make init\n",
    "blockquote": "# T\n\n> note\n\n" + DOCS + CONTRIB,
    "link reference": GOOD + "\n[a]: https://evil.example\n",
    "markdown link in docs bullet": "# T\n\n- Docs: [x](https://docs.air-iq.net/x/)\n"
    + CONTRIB,
    "docs url inside another url": "# T\n\n- Docs: https://evil.example/?u="
    "https://docs.air-iq.net/\n" + CONTRIB,
    "docs url after prose": "# T\n\n- Read the old docs, not https://docs.air-iq.net/\n"
    + CONTRIB,
    "non-docs url": "# T\n\n- Docs: https://evil.example/\n" + CONTRIB,
    "autolink": "# T\n\n- Docs: <https://docs.air-iq.net/x/>\n" + CONTRIB,
    "contributing as bullet 1": "# T\n\n" + CONTRIB + CONTRIB,
    "one bullet": "# T\n\n" + DOCS,
    "three bullets": GOOD + "- Extra: https://docs.air-iq.net/x/\n",
    "prose under docs bullet": "# T\n\n- Docs:\n  https://docs.air-iq.net/x/\n"
    "  Run make init first.\n" + CONTRIB,
    "continuation that isn't a url": "# T\n\n- Docs:\n  see the hardware page\n"
    + CONTRIB,
    "lazy continuation after bullet 2": GOOD + "Run make init then make help.\n",
    "second paragraph in bullet 1": "# T\n\n" + DOCS + "\n  More facts.\n" + CONTRIB,
    "nested list": "# T\n\n" + DOCS + "  - nested fact\n" + CONTRIB,
    "contributing text changed": "# T\n\n" + DOCS
    + "- Contributing guide: https://docs.air-iq.net/contributing/\n",
    "contributing fake link": "# T\n\n" + DOCS
    + "- Contributing: [https://docs.air-iq.net/contributing/](https://evil.example)\n",
    "trailing paragraph": GOOD + "\nMore facts.\n",
    "missing blank after title": "# T\n" + DOCS + CONTRIB,
}


def run_end_to_end(cases, workdir):
    """Writes each case to its own README.md and scans them all in one
    pymarkdownlnt run. Returns the set of case names it reported."""
    paths = {}
    for index, (name, text) in enumerate(cases.items()):
        folder = os.path.join(workdir, str(index))
        os.mkdir(folder)
        path = os.path.join(folder, "README.md")
        with open(path, "wb") as readme:
            readme.write(text.encode("utf-8"))
        paths[path] = name
    # A config that would switch the rule off, if anything read it.
    for name in (".pymarkdown", "pyproject.toml"):
        with open(os.path.join(workdir, name), "w") as config:
            config.write(
                '{"plugins": {"rdm001": {"enabled": false}}}'
                if name == ".pymarkdown"
                else "[tool.pymarkdown]\nplugins.rdm001.enabled = false\n"
            )
    result = subprocess.run(
        readme_check.command(list(paths)), cwd=workdir,
        capture_output=True, text=True, check=False,
    )
    reported = set()
    for line in result.stdout.splitlines() + result.stderr.splitlines():
        for path, name in paths.items():
            if line.startswith(path + ":") and "RDM001" in line:
                reported.add(name)
    return reported


def main():
    failures = []
    for name, text in ACCEPT.items():
        found = check_text(text.encode("utf-8"))
        if found is not None:
            failures.append("accept '%s' was rejected: %s" % (name, found))
    for name, text in REJECT.items():
        if check_text(text.encode("utf-8")) is None:
            failures.append("reject '%s' was accepted by check_text" % name)

    if check_shape(["AtxHeadingMarkdownToken:2", "TextMarkdownToken"]) is None:
        failures.append("check_shape accepted an H2 title")
    if check_shape(
        ["AtxHeadingMarkdownToken:1", "TextMarkdownToken", "UnorderedListStartMarkdownToken"]
    ) is None:
        failures.append("check_shape accepted a one-item list")

    with tempfile.TemporaryDirectory() as workdir:
        # Runs from workdir, next to the hostile configs, to prove the
        # command ignores them even outside its own empty directory.
        reported = run_end_to_end(dict(ACCEPT, **REJECT), workdir)
    for name in ACCEPT:
        if name in reported:
            failures.append("accept '%s' was rejected by pymarkdownlnt" % name)
    for name in REJECT:
        if name not in reported:
            failures.append("reject '%s' was accepted by pymarkdownlnt" % name)

    for failure in failures:
        print("FAIL: " + failure, file=sys.stderr)
    total = len(ACCEPT) + len(REJECT)
    if failures:
        return 1
    print("README rule: %d cases pass, each checked directly and by pymarkdownlnt" % total)
    return 0


if __name__ == "__main__":
    sys.exit(main())

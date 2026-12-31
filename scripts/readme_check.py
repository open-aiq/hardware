"""Runs the README stub rule (scripts/readme_stub.py) on every README.

Usage: python scripts/readme_check.py [README ...]
With no arguments it checks every README git knows about (tracked, or new
and not ignored), in any letter case, and fails if the root README.md is
missing.

pymarkdownlnt runs so nothing in the repo can switch the rule off:
- from an empty temporary directory, so no .pymarkdown or pyproject.toml
  config is picked up;
- with --strict-config and only RDM001 enabled;
- with inline pragmas (<!-- pyml disable ... -->) turned off.
"""

import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RULE = os.path.join(ROOT, "scripts", "readme_stub.py")
PYMARKDOWN = os.path.join(os.path.dirname(sys.executable), "pymarkdown")


def readmes():
    """Every README git sees: tracked, or untracked and not ignored.

    safe.directory is set for this one call because CI runs inside a
    container as a different user than the checkout's owner, and git
    refuses to read a repo it considers owned by someone else.
    """
    result = subprocess.run(
        [
            "git", "-c", "safe.directory=" + ROOT, "-C", ROOT, "ls-files",
            "--cached", "--others", "--exclude-standard", "--deduplicate",
            "--", ":(icase)readme.md", ":(icase)**/readme.md",
        ],
        check=False, capture_output=True, text=True,
    )
    if result.returncode != 0:
        sys.exit("git ls-files failed: " + result.stderr.strip())
    return sorted(
        os.path.join(ROOT, path) for path in result.stdout.split("\n") if path
    )


def command(paths):
    """The pymarkdownlnt command line: only RDM001, no pragmas."""
    return [
        PYMARKDOWN,
        "--strict-config",
        "--set", "plugins.selectively_enable_rules=$!True",
        "--set", "extensions.linter-pragmas.enabled=$!False",
        "--enable-rules", "rdm001",
        "--add-plugin", RULE,
        "scan",
    ] + [os.path.abspath(path) for path in paths]


def scan(paths):
    """Runs the rule on paths from an empty directory. Returns the exit code."""
    with tempfile.TemporaryDirectory() as empty:
        return subprocess.run(command(paths), cwd=empty, check=False).returncode


def main(args):
    paths = args or readmes()
    if not args and os.path.join(ROOT, "README.md") not in paths:
        print("README.md is missing at the repo root", file=sys.stderr)
        return 1
    missing = [path for path in paths if not os.path.isfile(path)]
    if missing:
        print("missing: " + ", ".join(missing), file=sys.stderr)
        return 1
    return 1 if scan(paths) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

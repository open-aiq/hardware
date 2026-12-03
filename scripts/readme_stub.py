"""pymarkdownlnt rule RDM001: a README is a link stub, nothing more.

Every Open AIQ README points at the docs site and holds no facts of its own,
so it can't drift from them. The only file this rule accepts is:

    # Title

    One optional line: a local image, or "License: ...".

    - <short label>: https://docs.air-iq.net/<page>/
    - Contributing: https://docs.air-iq.net/contributing/

The docs bullet may wrap once, onto a line holding only its URL, indented two
spaces. LF line endings, one trailing newline, nothing else.

Two independent checks must both pass:
- check_text() matches the raw file, line by line, against that grammar.
- The token check makes sure pymarkdown parses the file to exactly that
  shape too (heading, optional line, a two-item bullet list).

Run by scripts/readme_check.py (make readme:check), tested by
scripts/test_readme_stub.py.
"""

import re

from pymarkdown.plugin_manager.plugin_details import PluginDetailsV2
from pymarkdown.plugin_manager.rule_plugin import RulePlugin

RULE_ID = "RDM001"
DOCS = "https://docs.air-iq.net/"
CONTRIBUTING = DOCS + "contributing/"
CONTRIBUTING_LINE = "- Contributing: " + CONTRIBUTING

# The grammar. No pattern allows <, [, ] or (, so no HTML, links or link
# references can hide in a line.
TITLE = re.compile(r"# [A-Za-z0-9][A-Za-z0-9 :,.'&/-]{0,70}")
IMAGE = re.compile(
    r"!\[[A-Za-z0-9 :,.'&/-]{1,80}\]"
    r"\((?!/|[a-z]+:)[A-Za-z0-9._/-]+\.(?:png|jpe?g|svg|webp|gif)\)"
)
LICENSE = re.compile(r"License: [^<>\[\]()\n]{1,160}")
LABEL = r"[A-Za-z0-9][A-Za-z0-9 ,.'&/-]{0,70}"
URL = r"https://docs\.air-iq\.net/(?:[a-z0-9][a-z0-9-]*/)*(?:#[a-z0-9-]+)?"
DOCS_BULLET = re.compile(r"- " + LABEL + r": (" + URL + r")")
DOCS_BULLET_HEAD = re.compile(r"- " + LABEL + r":")
DOCS_BULLET_URL = re.compile(r"  (" + URL + r")")

# What pymarkdown must see, in order, once blank lines and end tokens are
# dropped.
SHAPE_HEAD = ["AtxHeadingMarkdownToken:1", "TextMarkdownToken"]
SHAPE_OPTIONAL = [
    ["ParagraphMarkdownToken", "ImageStartMarkdownToken"],
    ["ParagraphMarkdownToken", "TextMarkdownToken"],
]
SHAPE_LIST = [
    "UnorderedListStartMarkdownToken",
    "ParagraphMarkdownToken",
    "TextMarkdownToken",
    "NewListItemMarkdownToken",
    "ParagraphMarkdownToken",
    "TextMarkdownToken",
]
SKIPPED_TOKENS = {"BlankLineMarkdownToken", "EndMarkdownToken", "EndOfStreamToken"}


def check_text(raw):
    """Returns (line, problem) for the first way raw (bytes) breaks the stub
    grammar, or None if it fits."""
    if not raw.strip():
        return (1, "the README is empty")
    if raw.startswith(b"\xef\xbb\xbf"):
        return (1, "remove the byte order mark")
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        return (1, "the README must be UTF-8")
    if "\r" in text:
        return (text[: text.index("\r")].count("\n") + 1, "use LF line endings")
    if not text.endswith("\n") or text.endswith("\n\n"):
        return (text.count("\n") + 1, "end with exactly one newline")

    lines = text[:-1].split("\n")

    def line(i):
        return lines[i] if i < len(lines) else None

    if not TITLE.fullmatch(lines[0]):
        return (1, "start with one '# Title' line (plain text)")
    if line(1) != "":
        return (2, "leave one blank line after the title")
    i = 2
    optional = line(i)
    if optional is not None and (
        IMAGE.fullmatch(optional) or LICENSE.fullmatch(optional)
    ):
        if line(i + 1) != "":
            return (i + 2, "leave one blank line after the image or licence line")
        i += 2

    one_line = DOCS_BULLET.fullmatch(line(i) or "")
    wrapped = DOCS_BULLET_HEAD.fullmatch(line(i) or "") and DOCS_BULLET_URL.fullmatch(
        line(i + 1) or ""
    )
    if one_line:
        url = one_line.group(1)
        i += 1
    elif wrapped:
        url = DOCS_BULLET_URL.fullmatch(line(i + 1)).group(1)
        i += 2
    else:
        return (
            i + 1,
            "expected '- <label>: " + DOCS + "<page>/' (or an image or "
            "'License:' line before it)",
        )
    if url == CONTRIBUTING:
        return (i, "bullet 1 links a docs page; bullet 2 is Contributing")
    if line(i) != CONTRIBUTING_LINE:
        return (i + 1, "expected '" + CONTRIBUTING_LINE + "'")
    if len(lines) > i + 1:
        return (i + 2, "nothing may follow the Contributing bullet")
    return None


def check_shape(names):
    """Returns a problem if the token names (already filtered) aren't the
    stub's shape, or None."""
    if names[: len(SHAPE_HEAD)] != SHAPE_HEAD:
        return "pymarkdown doesn't see a single '# Title' first"
    rest = names[len(SHAPE_HEAD) :]
    for optional in SHAPE_OPTIONAL:
        if rest[: len(optional)] == optional:
            rest = rest[len(optional) :]
            break
    if rest != SHAPE_LIST:
        return "pymarkdown doesn't see exactly a title, one line and two bullets"
    return None


class ReadmeStub(RulePlugin):
    """Checks a README is exactly the link-stub template."""

    def __init__(self):
        super().__init__()
        self.__names = []

    def get_details(self):
        return PluginDetailsV2(
            plugin_name="readme-stub",
            plugin_id=RULE_ID,
            plugin_enabled_by_default=True,
            plugin_description="README must be the docs link stub",
            plugin_version="0.2.0",
            plugin_url="https://docs.air-iq.net/contributing/",
            plugin_configuration="",
        )

    def starting_new_file(self):
        self.__names = []

    def next_token(self, context, token):
        name = type(token).__name__
        if name in SKIPPED_TOKENS:
            return
        if name == "AtxHeadingMarkdownToken":
            name += ":" + str(token.hash_count)
        self.__names.append(name)

    def completed_file(self, context):
        with open(context.scan_file, "rb") as readme:
            found = check_text(readme.read())
        if found is None:
            problem = check_shape(self.__names)
            found = (1, problem) if problem else None
        if found is not None:
            line_number, problem = found
            details = self.get_details()
            context.add_triggered_rule(
                context.scan_file,
                line_number,
                1,
                details.plugin_id,
                details.plugin_name,
                details.plugin_description,
                problem,
                False,
            )

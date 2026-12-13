"""Check the published Pages tree, including links on nested language pages."""
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit


ROOT = Path(__file__).resolve().parents[2] / "site"


class Page(HTMLParser):
    def __init__(self, path):
        super().__init__()
        self.path = path
        self.ids = set()
        self.urls = []
        self.language = None
        self.switches = []
        self.feed(path.read_text(encoding="utf-8"))
        self.close()

    def handle_starttag(self, tag, attrs):
        values = dict(attrs)
        if tag == "html":
            self.language = values.get("lang")
        if "id" in values:
            assert values["id"] not in self.ids, (self.path, values["id"])
            self.ids.add(values["id"])
        for attr in ("href", "src"):
            if attr in values:
                self.urls.append(values[attr])
        if tag == "a" and "hreflang" in values:
            self.switches.append((values["hreflang"], values["href"]))


pages = {path: Page(path) for path in ROOT.rglob("*.html")}
for name in ("index.html", "support.html", "privacy.html"):
    for lang, other in (("ru", "en"), ("en", "ru")):
        path = ROOT / ("en" if lang == "en" else "") / name
        page = pages[path]
        assert page.language == lang, path
        target = ROOT / ("en" if other == "en" else "") / name
        assert any(code == other and (path.parent / link).resolve() == target
                   for code, link in page.switches), path

for path, page in pages.items():
    for url in page.urls:
        link = urlsplit(url)
        if link.scheme in ("https", "mailto"):
            continue
        dest = (path.parent / link.path).resolve() if link.path else path
        assert not link.scheme and not link.netloc, (path, url)
        assert dest.is_relative_to(ROOT) and dest.is_file(), (path, url)
        if link.fragment:
            assert link.fragment in pages[dest].ids, (path, url)
print(f"Verified {len(pages)} pages and {sum(len(p.urls) for p in pages.values())} references")

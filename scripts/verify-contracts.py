#!/usr/bin/env python3
"""Check that every component this repository ships has a contract document.

    python3 scripts/verify-contracts.py

Exit status: 0 every component is documented, 1 otherwise.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs" / "reference"

# The components this repository exports. Written once, here.
COMPONENTS = {
    "eutopia-token-meter": "pressure",
    "eutopia-compaction": "compaction",
}

# Backends the contract must describe, and the declarations each carries.
BACKENDS = {
    "basic": {"lossless": False, "auditable": True, "model-dependent": True},
    "lcm": {"lossless": True, "auditable": True, "model-dependent": False},
}

DOCUMENTS = sorted(set(COMPONENTS.values()) | {"backends"})

failures: list[str] = []
passes = 0


def check(name: str, ok: bool, detail: str = "") -> None:
    global passes
    if ok:
        passes += 1
        print(f"ok   {name}")
    else:
        failures.append(name)
        print(f"FAIL {name}" + (f"\n     {detail}" if detail else ""))


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_every_component_has_a_document() -> None:
    missing = []
    for component, doc in COMPONENTS.items():
        path = DOCS / f"{doc}.md"
        if not path.exists():
            missing.append(f"{component}: no {doc}.md")
        elif component not in read(path) and component not in read(ROOT / "README.md"):
            missing.append(f"{component}: named in neither {doc}.md nor README")
    check("every component is named in a document", not missing, "; ".join(missing))


def test_every_document_has_a_scope() -> None:
    missing = [d for d in DOCUMENTS
               if not re.search(r"^#{2,4} (Scope|范围)$", read(DOCS / f"{d}.md"), re.M)]
    check("every document states its scope", not missing, ", ".join(missing))


def test_scope_states_what_it_excludes() -> None:
    vague = []
    for d in DOCUMENTS:
        text = read(DOCS / f"{d}.md")
        m = re.search(r"^#{2,4} (Scope|范围)\n\n(.*?)(?=\n#{1,4} )", text, re.S | re.M)
        if not m:
            continue
        body = re.sub(r"\s+", " ", m.group(2))
        if not re.search(r"(\bdoes not\b|\bdo not\b|不)", body, re.I):
            vague.append(d)
    check("every scope states what the document does not cover", not vague, ", ".join(vague))


def test_every_backend_is_declared() -> None:
    """A backend with no declaration row is one a deployment cannot choose by."""
    text = read(DOCS / "backends.md")
    missing = [b for b in BACKENDS if b not in text]
    check("every shipped backend is described", not missing, ", ".join(missing))


def test_declarations_are_present() -> None:
    for declaration in ("lossless", "auditable", "model-dependent"):
        check(f"the {declaration} declaration is stated",
              declaration in read(DOCS / "backends.md").lower().replace(" ", "-")
              or declaration in read(DOCS / "compaction.md").lower())


def test_experimental_is_marked() -> None:
    """babeltele is experimental and not auditable; a reader must be told."""
    text = read(DOCS / "backends.md").lower()
    check("the experimental template is marked as such", "experimental" in text)
    check("its cost — not auditable — is stated", "not auditable" in text or "不可审计" in text)


def test_failure_changes_nothing() -> None:
    """AGENTS.md rule 4."""
    text = read(DOCS / "compaction.md").lower()
    check("compaction: a failure is stated to change nothing",
          "changes nothing" in text or "unchanged" in text or "保持不变" in text)


def test_meter_does_not_decide() -> None:
    """AGENTS.md rule 7."""
    text = read(DOCS / "pressure.md").lower()
    check("the meter is stated not to decide",
          "does not decide" in text or "不决定" in text or "carries no recommendation" in text)


def test_readme_lists_every_component() -> None:
    readme = read(ROOT / "README.md")
    missing = [c for c in COMPONENTS if c not in readme]
    check("the README names every component", not missing, ", ".join(missing))


def test_no_private_topology() -> None:
    pattern = re.compile(r"(astra-lab\.org|nb\.internal|10\.\d+\.\d+\.\d+|192\.168\.|\.kdbx|KeePass)")
    offenders = []
    for path in list(DOCS.glob("*.md")) + [ROOT / "README.md", ROOT / "AGENTS.md"]:
        for i, line in enumerate(read(path).splitlines(), 1):
            if pattern.search(line):
                offenders.append(f"{path.name}:{i}")
    check("committed content names no internal host or credential path",
          not offenders, ", ".join(offenders))


def main() -> int:
    tests = [v for k, v in sorted(globals().items()) if k.startswith("test_")]
    for t in tests:
        t()
    print(f"\npassed: {passes}  failed: {len(failures)}")
    if failures:
        print("\nfailures:")
        for f in failures:
            print(f"  {f}")
    return 0 if not failures else 1


if __name__ == "__main__":
    sys.exit(main())

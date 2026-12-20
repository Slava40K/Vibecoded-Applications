"""Lesen und Schreiben von Godot-Szenendateien (.tscn, Format 3) (Terrain-Builder).

:class:`SceneWriter` baut eine Szene Knoten für Knoten auf (**Builder**).
:class:`TscnDocument` liest eine vorhandene Szene, damit der Generator Knoten,
die anderen Agenten gehören (HUD, Spiellogik, Licht), unverändert übernehmen
kann; Verweise auf externe und interne Ressourcen werden dabei neu nummeriert.
"""
from __future__ import annotations

import math
import re


def fmt(v: float) -> str:
    """Zahl ohne überflüssige Nachkommastellen (höchstens 4)."""
    s = ("%.4f" % v).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def transform(x=0.0, y=0.0, z=0.0, rot_deg=0.0, scale=(1.0, 1.0, 1.0)) -> str:
    """Transform3D mit Drehung um Y (Grad) und Skalierung, als Szenentext."""
    t = math.radians(rot_deg)
    c, s = math.cos(t), math.sin(t)
    sx, sy, sz = scale
    rows = [c * sx, 0, s * sz, 0, sy, 0, -s * sx, 0, c * sz]
    return "Transform3D(%s)" % ", ".join(fmt(v) for v in rows + [x, y, z])


def facing_rot(fx: float, fz: float) -> float:
    """Drehung um Y (Grad), mit der die lokale −Z-Achse in Richtung (fx, fz) zeigt."""
    return math.degrees(math.atan2(-fx, -fz))


_SECTION = re.compile(r'^\[(gd_scene|ext_resource|sub_resource|node|connection|editable)\b(.*)\]\s*$')
_ATTR = re.compile(r'(\w+)=("(?:[^"\\]|\\.)*"|\[[^\]]*\]|[^\s\]]+)')
_REF = re.compile(r'(ExtResource|SubResource)\("([^"]+)"\)')


class TscnSection:
    """Ein Abschnitt einer .tscn-Datei: Kopfzeile, Attribute und Eigenschaftszeilen."""

    def __init__(self, kind: str, head: str, attrs: dict, body: list[str]):
        self.kind, self.head, self.attrs, self.body = kind, head, attrs, body

    @property
    def path(self) -> str:
        """Knotenpfad relativ zur Wurzel ("." für die Wurzel selbst)."""
        name = self.attrs.get("name", "").strip('"')
        parent = self.attrs.get("parent", None)
        if parent is None:
            return "."
        parent = parent.strip('"')
        return name if parent == "." else parent + "/" + name


class TscnDocument:
    """Lesender Zugriff auf eine vorhandene Szene."""

    def __init__(self, text: str):
        self.sections: list[TscnSection] = []
        cur = None
        for line in text.split("\n"):
            m = _SECTION.match(line)
            if m:
                cur = TscnSection(m.group(1), line, dict(_ATTR.findall(m.group(2))), [])
                self.sections.append(cur)
            elif cur is not None and line.strip():
                cur.body.append(line)
        self.ext = {s.attrs["id"].strip('"'): s for s in self.sections if s.kind == "ext_resource"}
        self.sub = {s.attrs["id"].strip('"'): s for s in self.sections if s.kind == "sub_resource"}

    @classmethod
    def load(cls, path: str) -> "TscnDocument":
        with open(path, encoding="utf-8") as fh:
            return cls(fh.read())

    def nodes(self) -> list[TscnSection]:
        return [s for s in self.sections if s.kind == "node"]

    def node(self, path: str) -> TscnSection | None:
        """Knoten mit genau diesem Pfad oder None."""
        for s in self.nodes():
            if s.path == path:
                return s
        return None

    def subtree(self, path: str) -> list[TscnSection]:
        """Knoten ``path`` und alle Nachkommen in Dateireihenfolge."""
        return [s for s in self.nodes() if s.path == path or s.path.startswith(path + "/")]

    def property(self, path: str, key: str) -> str | None:
        """Wert einer Eigenschaftszeile eines Knotens (Text) oder None."""
        n = self.node(path)
        if n:
            for line in n.body:
                if line.startswith(key + " = "):
                    return line[len(key) + 3:]
        return None


class SceneWriter:
    """Builder für eine neue .tscn-Datei."""

    def __init__(self):
        self.ext: list[tuple[str, str, str]] = []
        self.sub: list[str] = []
        self.nodes: list[str] = []
        self._ids = 0

    def add_ext(self, typ: str, path: str) -> str:
        """Externe Ressource anlegen (oder vorhandene wiederverwenden); liefert die Kennung."""
        for t, p, i in self.ext:
            if p == path:
                return i
        i = str(len(self.ext) + 1)
        self.ext.append((typ, path, i))
        return i

    def add_sub(self, typ: str, props: dict) -> str:
        """Interne Ressource anlegen; liefert die Kennung."""
        self._ids += 1
        i = "%s_%d" % (typ, self._ids)
        self.sub.append("\n".join(['[sub_resource type="%s" id="%s"]' % (typ, i)] + ["%s = %s" % kv for kv in props.items()]))
        return i

    def node(self, name, typ=None, parent=None, props=None, instance=None, groups=None):
        """Knoten anhängen. ``instance``: Kennung einer PackedScene-Ressource."""
        head = '[node name="%s"' % name
        if typ:
            head += ' type="%s"' % typ
        if parent is not None:
            head += ' parent="%s"' % parent
        if instance:
            head += ' instance=ExtResource("%s")' % instance
        if groups:
            head += " groups=[%s]" % ", ".join('"%s"' % g for g in groups)
        head += "]"
        self.nodes.append("\n".join([head] + ["%s = %s" % kv for kv in (props or {}).items()]))

    # ------------------------------------------------------------ Übernahme aus einer Vorlage
    def _remap(self, text: str, doc: TscnDocument, submap: dict) -> str:
        def repl(m):
            kind, rid = m.group(1), m.group(2)
            if kind == "ExtResource":
                e = doc.ext.get(rid)
                if e is None:
                    return m.group(0)
                return 'ExtResource("%s")' % self.add_ext(e.attrs["type"].strip('"'), e.attrs["path"].strip('"'))
            return 'SubResource("%s")' % self.copy_sub(doc, rid, submap)
        return _REF.sub(repl, text)

    def copy_sub(self, doc: TscnDocument, rid: str, submap: dict) -> str:
        """Interne Ressource (mit allem, worauf sie verweist) aus ``doc`` übernehmen."""
        if rid in submap:
            return submap[rid]
        s = doc.sub[rid]
        props = {}
        for line in s.body:
            k, _, v = line.partition(" = ")
            props[k] = self._remap(v, doc, submap)
        new = self.add_sub(s.attrs["type"].strip('"'), props)
        submap[rid] = new
        return new

    def copy_node(self, doc: TscnDocument, section: TscnSection, submap: dict):
        """Knoten unverändert (bis auf neu nummerierte Verweise) aus ``doc`` übernehmen."""
        head = self._remap(section.head, doc, submap)
        body = [self._remap(line, doc, submap) for line in section.body]
        self.nodes.append("\n".join([head] + body))

    def text(self) -> str:
        out = ["[gd_scene format=3]", ""]
        for t, p, i in self.ext:
            out.append('[ext_resource type="%s" path="%s" id="%s"]' % (t, p, i))
        if self.ext:
            out.append("")
        for s in self.sub:
            out += [s, ""]
        for n in self.nodes:
            out += [n, ""]
        return "\n".join(out)

    def save(self, path: str):
        with open(path, "w", newline="\n", encoding="utf-8") as fh:
            fh.write(self.text())

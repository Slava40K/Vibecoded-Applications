import math

def f(v):
    s = ("%.4f" % v).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s

def tf(x=0.0, y=0.0, z=0.0, rot_deg=0.0, scale=(1.0, 1.0, 1.0)):
    t = math.radians(rot_deg)
    c, s = math.cos(t), math.sin(t)
    sx, sy, sz = scale
    rows = [c * sx, 0, s * sz, 0, sy, 0, -s * sx, 0, c * sz]
    return "Transform3D(%s)" % ", ".join(f(v) for v in rows + [x, y, z])

def facing_rot(fx, fz):
    """Y-rotation (deg) so that local -Z points along (fx, fz)."""
    return math.degrees(math.atan2(-fx, -fz))

def color(r, g, b):
    return "Color(%s, %s, %s, 1)" % (f(r), f(g), f(b))

class Scene:
    def __init__(self):
        self.ext = []      # (type, path, id)
        self.sub = []      # text blocks
        self.nodes = []
        self._ids = 0
        self.mats = {}

    def nid(self, prefix):
        self._ids += 1
        return "%s_%d" % (prefix, self._ids)

    def add_ext(self, typ, path):
        for t, p, i in self.ext:
            if p == path:
                return i
        i = str(len(self.ext) + 1)
        self.ext.append((typ, path, i))
        return i

    def add_sub(self, typ, props):
        i = self.nid(typ)
        lines = ['[sub_resource type="%s" id="%s"]' % (typ, i)]
        for k, v in props.items():
            lines.append("%s = %s" % (k, v))
        self.sub.append("\n".join(lines))
        return i

    # Zusätzliche Parameter des Schmutz-Shaders für alle Materialien dieser Szene.
    grime_params = {}

    def mat(self, name, rgb):
        """Material mit dem Schmutz-Shader (assets/shaders/grime.gdshader)."""
        if name not in self.mats:
            shader = self.add_ext("Shader", "res://assets/shaders/grime.gdshader")
            props = {"shader": 'ExtResource("%s")' % shader, "shader_parameter/albedo": color(*rgb)}
            for k, v in self.grime_params.items():
                props["shader_parameter/" + k] = f(v)
            self.mats[name] = self.add_sub("ShaderMaterial", props)
        return self.mats[name]

    def node(self, name, typ=None, parent=None, props=None, instance=None, groups=None):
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
        lines = [head]
        for k, v in (props or {}).items():
            lines.append("%s = %s" % (k, v))
        self.nodes.append("\n".join(lines))

    def box(self, name, parent, size, pos, mat_name, rgb, collision=True, rot=0.0, visual=True):
        """Quader als Mesh und/oder Kollision. visual=False: nur die Kollision
        (das sichtbare Modell baut dann ein Visual-Knoten, siehe visual())."""
        if visual:
            mesh = self.add_sub("BoxMesh", {
                "material": 'SubResource("%s")' % self.mat(mat_name, rgb),
                "size": "Vector3(%s, %s, %s)" % tuple(f(v) for v in size)})
            self.node(name + "Mesh", "MeshInstance3D", parent, {
                "transform": tf(*pos, rot_deg=rot), "mesh": 'SubResource("%s")' % mesh})
        if collision:
            shape = self.add_sub("BoxShape3D", {
                "size": "Vector3(%s, %s, %s)" % tuple(f(v) for v in size)})
            self.node(name + "Col", "CollisionShape3D", parent, {
                "transform": tf(*pos, rot_deg=rot), "shape": 'SubResource("%s")' % shape})

    def visual(self, script_path, parent="."):
        """Knoten 'Visual': Sein Skript (scripts/graphics/props/*_visual.gd) baut
        das sichtbare Modell beim Start aus der Position des Bausteins."""
        script = self.add_ext("Script", script_path)
        self.node("Visual", "MeshInstance3D", parent, {"script": 'ExtResource("%s")' % script})

    def text(self):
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

    def save(self, path):
        with open(path, "w", newline="\n") as fh:
            fh.write(self.text())

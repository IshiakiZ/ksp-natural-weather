"""Unity 2019.4's ComputeShader objects written without Unity, for the bundles this workspace packs (session 614, 2026-12-28).

A ComputeShader asset is a list of variants, one for each graphics system; each holds its kernels (the compiled program, what
is bound where, how many cells a group has) and the values its programs read. Only Direct3D 11's here. The layout below is the
engine's own description of the class (any bundle built with layouts included carries it); raw_type() makes from it the bytes
that stand in a file's table of types, and
    python -I tools/unityshaders/compute.py <a bundle with a compute shader in it, built with 2019.4>
holds them against that bundle's, and reads and writes its compute shaders over again.
"""
import os, struct, sys
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "shaderpack"))
from unityfile import Writer, Reader, Bundle, Asset      # noqa: E402
import typetree                                          # noqa: E402

CLASS = 72
HASH = bytes.fromhex("1a95529ac2eb1a97cd9d2a4356bd722f")          # the layout's own hash, as 2019.4 has it
D3D11 = 2                                                         # the graphics system's number (targetRenderer)

# A line a member, two spaces a level: its type, its name, its size (-1: varies), its flags; "[]" after a type stands for
# Unity's vector (an array of the member below it), and "string" for its characters.
STRING = ("string", 1)
LAYOUT = """
ComputeShader Base -1 8000
  string m_Name -1 88001
  vector variants -1 8000 c000
    ComputeShaderVariant data -1 8000
      int targetRenderer 4 0
      int targetLevel 4 0
      vector kernels -1 8000 c000
        ComputeShaderKernel data -1 8000
          string name -1 8000
          vector cbs -1 8000 c000
            <resource>
          vector textures -1 8000 c000
            <resource>
          vector builtinSamplers -1 8000 4000
            ComputeShaderBuiltinSampler data 8 0
              unsigned~int sampler 4 0
              int bindPoint 4 0
          vector inBuffers -1 8000 c000
            <resource>
          vector outBuffers -1 8000 c000
            <resource>
          vector code -1 8001 4001
            UInt8 data 1 1
          staticvector threadGroupSize -1 0 0
            unsigned~int data 4 0
      vector constantBuffers -1 8000 c000
        ComputeShaderCB data -1 8000
          string name -1 8000
          int byteSize 4 0
          vector params -1 8000 c000
            ComputeShaderParam data -1 8000
              string name -1 8000
              int type 4 0
              int offset 4 0
              int arraySize 4 0
              int rowCount 4 0
              int colCount 4 0
      bool resourcesResolved 1 4000
"""
RESOURCE = ["ComputeShaderResource data -1 8000", "  string name -1 8000", "  string generatedName -1 8000", "  int bindPoint 4 0", "  int samplerBindPoint 4 0", "  int texDimension 4 0"]


def nodes():
    """(level, type, name, size, is an array, flags) for each node of the layout."""
    lines = []
    for l in LAYOUT.strip("\n").split("\n"):
        if l.strip() == "<resource>": lines += [l[:l.index("<")] + r for r in RESOURCE]
        else: lines.append(l)
    out, deeper = [], []                                          # deeper: the text levels whose members stand one lower (a vector's array)
    for l in lines:
        at = (len(l) - len(l.lstrip())) // 2
        p = l.split()
        deeper = [d for d in deeper if d < at]
        level = at + len(deeper)
        kind, name, size, flags = p[0].replace("~", " "), p[1], int(p[2]), int(p[3], 16)
        out.append((level, kind, name, size, 0, flags))
        if kind == "string":
            inner = (flags & 0x80000) | 1                        # (the characters: aligned after)
            out += [(level + 1, "Array", "Array", -1, 1, 0x4000 | inner), (level + 2, "int", "size", 4, 0, inner), (level + 2, "char", "data", 1, 0, inner)]
        elif len(p) > 4:
            inner = int(p[4], 16)
            out += [(level + 1, "Array", "Array", -1, 1, inner), (level + 2, "int", "size", 4, 0, inner & 1)]
            deeper.append(at)
    return out


def tree():
    """(the layout as a file's table of types has it, (how many nodes, how many bytes of names))."""
    at = {s: o for o, s in typetree.COMMON_AT.items()}
    names, where, body = bytearray(), {}, bytearray()

    def text(s):
        if s in at: return 0x80000000 | at[s]
        if s not in where:
            where[s] = len(names)
            names.extend(s.encode() + b"\0")
        return where[s]
    ns = nodes()
    for index, (level, kind, name, size, array, flags) in enumerate(ns):
        body += struct.pack("<HBBIIiiiQ", 1, level, array, text(kind), text(name), size, index, flags, 0)
    return bytes(body + names), (len(ns), len(names))


def raw_type():
    """The class's entry in a file's table of types, its layout included."""
    data, (n, chars) = tree()
    return struct.pack("<i?h", CLASS, False, -1) + HASH + struct.pack("<ii", n, chars) + data + struct.pack("<i", 0)


def root():
    data, counts = tree()
    return typetree.parse_tree(data, counts, 21)


def packed(name, code, buffers, bindings, threads, samplers, dims):
    """One compute shader with one kernel, "cs", for Direct3D 11, as its object's bytes. code: the program as Unity keeps one
    (d3d11.strip); buffers, bindings: windows.reflect's of the whole program; threads: a group's cells; samplers: {a sampler's
    name in the program: the texture whose own it is}; dims: {a texture's shape as reflected: 2 or 3}."""
    TEXTURE, SAMPLER, CBUFFER, WRITTEN = 2, 3, 0, 4                # (Direct3D's kinds of what is bound: D3D_SIT_TEXTURE, _SAMPLER, _CBUFFER, _UAV_RWTYPED)
    of = {}
    for b in bindings:
        if b["kind"] == SAMPLER: of[samplers.get(b["name"], b["name"][7:] if b["name"].startswith("sampler") else "")] = b["slot"]
    one = lambda n, slot, smp=-1, dim=-1: {"name": n, "generatedName": "", "bindPoint": slot, "samplerBindPoint": smp, "texDimension": dim}
    textures = [one(b["name"], b["slot"], of.pop(b["name"], -1), dims[b["shape"]]) for b in bindings if b["kind"] == TEXTURE]
    assert not of, "%s: samplers that go with no texture of it: %s" % (name, of)
    wrong = [b for b in bindings if b["kind"] not in (TEXTURE, SAMPLER, CBUFFER, WRITTEN)]
    assert not wrong, (name, wrong)
    groups = []
    for g in buffers:
        ps = []
        for v in g["values"]:
            if not v["used"]: continue
            assert v["type"] == 3 and v["class"] in (0, 1) and not v["elements"], (name, v)
            ps.append({"name": v["name"], "type": 0, "offset": v["offset"], "arraySize": 0, "rowCount": 1, "colCount": v["cols"]})
        groups.append({"name": g["name"], "byteSize": g["size"], "params": ps})
    kernel = {"name": "cs", "cbs": [one(b["name"], b["slot"]) for b in bindings if b["kind"] == CBUFFER], "textures": textures, "builtinSamplers": [], "inBuffers": [],
              "outBuffers": [one(b["name"], b["slot"], -1, dims[b["shape"]]) for b in bindings if b["kind"] == WRITTEN], "code": code, "threadGroupSize": list(threads)}
    value = {"m_Name": name, "variants": [{"targetRenderer": D3D11, "targetLevel": 0, "kernels": [kernel], "constantBuffers": groups, "resourcesResolved": True}]}
    w = Writer()
    typetree.write(root(), value, w)
    return bytes(w.b)


def main(path):
    bundle = Bundle(open(path, "rb").read())
    for name, data in bundle.files.items():
        if bundle.node_flags[name] != 4: continue
        asset = Asset(data)
        for t in asset.types:
            if t["class"] != CLASS: continue
            mine, counts = tree()
            assert t["hash"] == HASH and tuple(t["tree_counts"]) == counts, (t["hash"].hex(), t["tree_counts"], counts)
            for i in range(counts[0]):
                a, b = t["tree"][32 * i:32 * i + 32], mine[32 * i:32 * i + 32]
                if a != b: raise SystemExit("node %d differs: %s %s, ours %s" % (i, struct.unpack("<HBBIIiiiQ", a), nodes()[i], struct.unpack("<HBBIIiiiQ", b)))
            assert t["tree"] == mine and t["raw"] == raw_type(), "its names or its entry differ"
            print("the layout is Unity's own, byte for byte (%d nodes, %d bytes of names)" % counts)
        for obj in asset.objects:
            if obj["class"] != CLASS: continue
            was = asset.bytes_of(obj); value = typetree.read(root(), Reader(was)); w = Writer(); typetree.write(root(), value, w)
            assert bytes(w.b) == was, value["m_Name"]
            print("%s: read and written again the same, %d bytes" % (value["m_Name"], len(was)))


if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    main(sys.argv[1])

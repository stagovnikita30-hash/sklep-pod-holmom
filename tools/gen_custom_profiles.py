# Профили тел персонажей капитана (этап 9) из tools/custom_models.json → data/characters/profiles.json.
# python -I -X utf8 tools/gen_custom_profiles.py
# Пишет только записи c_* (свои старые профили hero/grunt/brute не трогает). Тело есть, только если Blender уже
# подготовил art/characters/custom/<id>/<id>.glb (tools/rig_custom_chars.py).
# Предметы в руках: "items" в custom_models.json — [{"src", "node", "slot", "scale"(доля роста), "rot", "pos"}];
# scale здесь — множитель к росту (предметы KayKit сделаны под рост ~2,8 их единиц: 0,36 × рост ≈ их масштаб в руке).
import io, json, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
cfg = json.load(open(os.path.join(ROOT, "tools", "custom_models.json"), encoding="utf8"))
path = os.path.join(ROOT, "data", "characters", "profiles.json")
NL = "\n"

KNIGHT = "res://assets/kaykit/adventurers/characters/Knight.glb"
SKEL = "res://assets/kaykit/skeletons/characters/Skeleton_Warrior.glb"


def dumps(v):
	return json.dumps(v, ensure_ascii=False, separators=(", ", ": "))


blocks = []
for cid, c in cfg["chars"].items():
	glb = os.path.join(ROOT, "art", "characters", "custom", cid, cid + ".glb")
	if not os.path.isfile(glb):
		continue
	h = float(c["h"])
	skeletal = c.get("anim", "") == "skeleton"
	src = [SKEL, KNIGHT] if skeletal else [KNIGHT, SKEL]
	items = []
	for it in c.get("items", []):
		d = dict(it)
		d["scale"] = round(float(it.get("scale", 0.36)) * h, 3)
		items.append(d)
	lines = ['  "%s": {' % cid,
		'    "name": %s,' % dumps(c["src"]),
		'    "role": %s,' % dumps(c.get("role", "")),
		'    "rig": "apose",',
		'    "glb": "res://art/characters/custom/%s/%s.glb",' % (cid, cid),
		'    "height": %s,' % dumps(h),
		'    "anim_sources": %s,' % dumps(src)]
	if items:
		lines.append('    "items": [')
		lines.append(("," + NL).join("      " + dumps(d) for d in items))
		lines.append("    ]")
	else:
		lines.append('    "items": []')
	lines.append("  }")
	blocks.append(NL.join(lines))

text = io.open(path, encoding="utf8").read().rstrip()
assert text.endswith("}")
i = text.find(NL + '  "c_')
head = text[:i].rstrip().rstrip(",") if i >= 0 else text[:-1].rstrip()
out = head + (("," + NL) + ("," + NL).join(blocks) if blocks else "") + NL + "}" + NL
json.loads(out)
with open(path, "w", encoding="utf8", newline=NL) as f:
	f.write(out)
print("profiles c_*:", len(blocks))

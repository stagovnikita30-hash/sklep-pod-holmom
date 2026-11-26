# Собирает tests/scenarios/boss.json — бой с Костяным воеводой: каждый удар, парирования, ярость, призыв,
# гибель героя в запертом зале и победа ударами героя. Воевода заморожен: удары выбирает сценарий.
# Запуск: python -I tools/gen_boss_scenario.py
import io
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
Y = 0.1
BOSS = "Воевода"

steps = []
t = 0.0


def step(dt, **kw):
    global t
    t = round(t + dt, 2)
    s = {"at": t}
    s.update(kw)
    steps.append(s)


def tp(x, z, yaw=0, dt=0.1):
    step(dt, teleport=[x, Y, z], yaw=yaw)


def boss(dt=0.02, **kw):
    step(dt, enemy=dict({"name": BOSS}, **kw))


def eb(dt=0.02, **state):
    step(dt, expect_enemy=dict({"name": BOSS}, **state))


def face_off(hero_z=-20.0, boss_z=-22.4):
    tp(0.0, hero_z, 0)
    boss(teleport=[0.0, Y, boss_z], face_player=True)


def walk(sec, **expect):
    step(0.05, hold=["move_forward"])
    step(sec, release=["move_forward"])
    if expect:
        step(0.1, expect=expect)


# ---------------------------------------------------------------- вход: зал запирается, воевода просыпается
step(0.2, freeze_all=True)
step(0.2, expect_game={"level": "crypt"})
walk(2.2, z_max=-16.5)
step(0.4, expect_enemy={"name": "Ворота-X", "open": False})
eb(awake=True, hp=60, phase=1)
step(0.1, shot="01_пробуждение")
step(1.4)

# ---------------------------------------------------------------- рубящий: два парирования подряд → ошеломлён, контратака
face_off()
boss(0.3, attack="chop", do="attack")
step(0.72, hold=["block"])
step(0.43, expect={"defense": "parry", "hp": 10})
eb(parried=1, state_not="stunned")
step(0.05, release=["block"])
step(1.4)
face_off()
boss(0.3, attack="chop", do="attack")
step(0.72, hold=["block"])
step(0.43, expect={"defense": "parry", "hp": 10})
eb(state="stunned")
step(0.02, shot="02_ошеломлён")
step(0.05, release=["block"])
step(0.15, press="attack")
step(0.1, expect={"attack": "counter"})
step(0.55)
eb(hp_max=59)
step(3.2)

# ---------------------------------------------------------------- круговой: парировать нельзя, щит держит
face_off()
boss(0.3, attack="spin", do="attack")
step(0.84, hold=["block"])
step(0.2, shot="03_круговой")
step(0.6, expect={"defense": "block", "hp": 10})
eb(state_not="stunned")
step(0.1, release=["block"])
step(1.6)

# ---------------------------------------------------------------- удар оземь: щит не держит; перекат сквозь кольцо спасает
face_off(-16.5)
step(0.05, hold=["block"])
boss(0.1, attack="slam", do="attack")
step(1.55, shot="04_кольцо")
step(0.45, expect={"defense": "hit", "hp": 8})
step(0.05, release=["block"])
step(1.6)
step(0.02, player={"hp": 10})
face_off(-16.3)
boss(0.1, attack="slam", do="attack")
step(1.25, press="roll")
step(0.8, expect={"defense": "dodged", "hp": 10})
step(1.6)

# ---------------------------------------------------------------- новые удары: размах (только щит), выпад и прыжок (парируются)
step(0.02, player={"hp": 10})
face_off()
boss(0.3, attack="slice", do="attack")
step(0.69, hold=["block"])
step(0.5, expect={"defense": "block", "hp": 10})
eb(state_not="stunned")
step(0.05, release=["block"])
step(1.6)
face_off(-20.0, -25.0)
boss(0.3, attack="thrust", do="attack")
step(0.74, hold=["block"])
step(0.45, expect={"defense": "parry", "hp": 10})
step(0.05, release=["block"])
eb(z_min=-23.5)
step(1.8)
face_off(-20.0, -28.0)
boss(0.3, attack="leap", do="attack")
step(0.99, hold=["block"])
step(0.5, expect={"defense": "parry", "hp": 10})
eb(z_min=-23.5)
step(0.02, shot="05а_прыжок")
step(0.05, release=["block"])
step(2.0)
face_off(-20.0, -28.0)
boss(0.3, attack="leap", do="attack")
step(1.6, expect={"defense": "hit", "hp": 7})
step(2.0)
step(0.02, player={"hp": 10})

# ---------------------------------------------------------------- ниже половины: ярость и призыв
face_off(-20.0, -21.8)
boss(hp=23)
step(0.1, press="attack")
step(0.6)
eb(phase=2, hp_max=22)
step(0.02, shot="05_ярость")
face_off()
boss(0.1, attack="summon", do="attack")
step(1.8, expect_enemy={"name": "Помощник-1", "state_not": "dead"})
step(0.02, expect_enemy={"name": "Помощник-2", "state_not": "dead"})
step(0.02, enemy={"name": "Помощник-1", "freeze": True})
step(0.02, enemy={"name": "Помощник-2", "freeze": True})
step(0.1, shot="06_призыв")
step(1.0)

# ---------------------------------------------------------------- гибель в запертом зале: бой начинается заново
step(0.02, player={"hp": 1})
face_off()
boss(0.1, attack="chop", do="attack")
step(1.4, expect={"state": "dead"})
step(3.0, expect={"state_not": "dead", "z_min": -13.0})
step(0.02, expect_enemy={"name": "Ворота-X", "open": True})
step(0.02, expect_gone="Помощник-1")
step(0.02, expect_gone="Помощник-2")
eb(awake=False, hp=60, phase=1)
step(0.02, expect_flag={"clear_X": False})
step(0.1, shot="07_после_гибели")

# ---------------------------------------------------------------- снова в зал; воевода сам: гонится, выбирает удары, не уходит из зала
tp(0.0, -11.2, 0)
walk(2.2, z_max=-16.5)
step(0.4, expect_enemy={"name": "Ворота-X", "open": False})
eb(awake=True)
step(0.02, player={"hp": 40})
tp(6.0, -20.0, 90)
boss(freeze=False)
step(10.0, shot="08_сам")
eb(x_min=-10.0, x_max=10.0, z_min=-34.0, z_max=-14.0)
step(0.02, expect={"hp_max": 38, "state_not": "dead"})
boss(freeze=True)
step(0.02, player={"hp": 10})
step(2.0)
face_off(-20.0, -21.8)
boss(hp=1)
step(0.1, press="attack")
step(1.0)
eb(state="dead")
step(2.0, expect_flag={"clear_X": True, "dead_Воевода": True})
step(0.02, expect_enemy={"name": "Ворота-R", "open": True})
step(0.02, expect_enemy={"name": "Ворота-X", "open": True})
step(0.1, shot="09_победа")
step(0.3, end=True)

path = os.path.join(ROOT, "tests", "scenarios", "boss.json")
with io.open(path, "w", encoding="utf-8", newline="\n") as f:
    f.write("{\n")
    f.write('  "_comment": %s,\n' % json.dumps(
        "Бой с воеводой (собрано tools/gen_boss_scenario.py — правь генератор): рубящий парируется, два парирования — "
        "ошеломлён; круговой только в щит; кольцо оземь щит не держит, перекат спасает; ярость и призыв; гибель героя "
        "возвращает бой в начало; победа ударом героя открывает ворота к награде.", ensure_ascii=False))
    f.write('  "level": "crypt",\n  "spawn": "boss",\n  "steps": [\n')
    f.write(",\n".join("    " + json.dumps(s, ensure_ascii=False) for s in steps))
    f.write("\n  ]\n}\n")
print("steps", len(steps), "time", t)

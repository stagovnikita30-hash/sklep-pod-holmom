# Собирает сценарии красивых снимков: tests/scenarios/photos_world.json и photos_crypt.json.
# Камера — свободная (обзорная), интерфейс спрятан, картинка чётче (scale). Боевые кадры — в момент искры/взмаха/кольца.
# Запуск: python -I tools/gen_photos.py; снимать в окне 1920×1080 (tools/shot_quiet.ps1 с --resolution 1920x1080).
import io
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


class Seq:
    def __init__(self):
        self.steps = []
        self.t = 0.0

    def at(self, dt, **kw):
        self.t = round(self.t + dt, 2)
        s = {"at": self.t}
        s.update(kw)
        self.steps.append(s)

    def cam(self, frm, to, fov=50, dt=0.05):
        self.at(dt, camera={"from": list(frm), "to": list(to), "fov": fov, "overview": False})

    def hero(self, x, y, z, yaw, dt=0.1):
        self.at(dt, teleport=[x, y, z], yaw=yaw)

    def shot(self, name, dt=0.05):
        self.at(dt, shot=name)


def save(name, level, seq, spawn=""):
    path = os.path.join(ROOT, "tests", "scenarios", name + ".json")
    doc = {"_comment": "Красивые снимки (собрано tools/gen_photos.py).", "level": level}
    if spawn:
        doc["spawn"] = spawn
    with io.open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("{\n")
        f.write('  "_comment": %s,\n' % json.dumps(doc["_comment"], ensure_ascii=False))
        f.write('  "level": "%s",\n' % level)
        if spawn:
            f.write('  "spawn": "%s",\n' % spawn)
        f.write('  "steps": [\n')
        f.write(",\n".join("    " + json.dumps(s, ensure_ascii=False) for s in seq.steps))
        f.write("\n  ]\n}\n")
    print(name, len(seq.steps), "шагов")


PHOTO = {"hud": False, "scale": 1.5}

# ---------------------------------------------------------------- мир
w = Seq()
w.at(0.2, freeze_all=True)
w.at(0.05, photo=PHOTO)
w.hero(0, 8.6, 12, 0)
w.cam((3.4, 9.25, 17.6), (-1.2, 10.4, -20), 55)
w.shot("01_деревня", 3.2)                      # ждём, пока уйдёт надпись и вырастет трава
# разговор со старостой у ратуши (окно разговора видно)
w.at(0.1, camera="hero")
w.hero(-6.9, 8.6, -10.0, 90)
w.at(0.5, press="interact")
w.at(0.6, look=[-120, 30])
w.shot("02_староста", 0.5)
w.hero(0, 0.8, -46.0, 0, 0.2)                   # уйти от старосты и дочитать разговор (рядом с ним E открыл бы его снова)
for _ in range(8):
    w.at(0.15, press="interact")
w.cam((7.6, 2.2, -50.5), (-0.5, 1.0, -60.5), 55)
w.shot("03_мост", 1.0)
w.hero(-100, 7.0, -132, 0)
w.cam((-103.5, 9.8, -128.0), (-100, 8.0, -151.5), 50)
w.shot("04_кладбище", 1.2)
w.hero(6.0, 9.6, -20, 180)
w.cam((8.0, 15.0, -22), (-40, 2.0, -110), 52)
w.shot("05_вид_с_обрыва", 1.2)
# лагерь: удар мечом по гоблину у костра
w.hero(83.0, 0.6, -16.4, 0)
w.at(0.05, enemy={"name": "Лесной-рубака-1", "teleport": [83.0, 0.2, -18.6], "face_player": True})
w.cam((76.6, 2.1, -12.4), (84.2, 1.0, -20.2), 44)
w.at(0.8, press="attack")
w.shot("06_лагерь", 0.42)
# замок за стеной и далёкие горы
w.cam((30.0, 22.0, 20.0), (66.0, 16.0, 42.0), 55)
w.shot("07_замок", 1.2)
save("photos_world", "world", w)

# ---------------------------------------------------------------- склеп
c = Seq()
c.at(0.2, freeze_all=True)
c.at(0.05, photo=PHOTO)
c.at(0.05, enemy={"name": "Костяшка-1", "kill": True})
c.hero(0, 0.1, 17.0, 0)
c.cam((1.7, 1.05, 13.0), (-0.2, 1.45, 18.6), 55)
c.shot("07_вход_в_склеп", 3.2)
# парирование в зале: искра
c.hero(0, 0.1, 4.0, 0)
c.at(0.05, enemy={"name": "Рубака-1", "teleport": [0.0, 0.2, 2.25], "face_player": True})
c.cam((2.9, 1.25, 5.8), (-0.2, 1.3, 2.4), 50)
c.at(0.6, enemy={"name": "Рубака-1", "do": "attack"})
c.at(0.45, hold=["block"])
c.shot("08_парирование", 0.42)
c.at(0.2, release=["block"])
# огонь по факелу
c.at(0.05, enemy={"name": "Костяшка-2", "kill": True})
c.at(0.05, enemy={"name": "Костяшка-3", "kill": True})
c.hero(-19.2, 0.1, 6.4, 90, 0.6)
c.cam((-16.6, 1.75, 9.3), (-22.8, 1.3, 6.0), 50)
c.at(0.5, press="spell_1")
c.shot("09_огонь", 0.42)
c.shot("10_факел_горит", 1.2)
# воевода ждёт: широкий кадр из-за спины героя
c.hero(0, 0.1, -18.2, 0, 0.5)
c.at(0.05, enemy={"name": "Воевода", "teleport": [0.0, 0.2, -27.5], "face_player": True})
c.cam((1.3, 1.1, -15.3), (0.0, 2.3, -27.5), 55)
c.shot("11а_воевода_ждёт", 1.6)
# воевода: парирование
c.hero(0, 0.1, -20.0, 0, 0.3)
c.at(0.05, enemy={"name": "Воевода", "teleport": [0.0, 0.2, -22.45], "face_player": True})
c.cam((3.5, 0.95, -18.3), (-0.3, 2.1, -22.4), 48)
c.at(1.6, enemy={"name": "Воевода", "attack": "chop", "do": "attack"})
c.at(0.72, hold=["block"])
c.shot("11_воевода_парирование", 0.42)
c.at(0.2, release=["block"])
# прыжок воеводы
c.hero(0, 0.1, -19.0, 0, 2.0)
c.at(0.05, enemy={"name": "Воевода", "teleport": [0.0, 0.2, -28.0], "face_player": True})
c.cam((3.0, 1.45, -15.2), (-0.2, 2.8, -23.0), 58)
c.at(0.6, enemy={"name": "Воевода", "attack": "leap", "do": "attack"})
c.shot("12_прыжок_воеводы", 1.0)
# удар оземь: кольцо
c.hero(0, 0.1, -16.5, 0, 2.2)
c.at(0.05, enemy={"name": "Воевода", "teleport": [0.0, 0.2, -22.4], "face_player": True})
c.cam((-3.6, 4.6, -15.4), (0.0, 0.3, -21.2), 58)
c.at(0.6, enemy={"name": "Воевода", "attack": "slam", "do": "attack"})
c.shot("13_удар_оземь", 1.42)
# награда: портал и золотой сундук
c.hero(0.8, 0.1, -36.4, 0, 2.0)
c.cam((-2.7, 2.3, -34.6), (1.6, 1.1, -39.6), 55)
c.shot("14_награда", 1.0)
c.at(0.3, end=True)
save("photos_crypt", "crypt", c)

w.at(0.3, end=True)
save("photos_world", "world", w)

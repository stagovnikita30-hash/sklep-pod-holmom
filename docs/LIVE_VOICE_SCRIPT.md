# Реплики для живой записи

Записываете вы с друзьями — получится живее и разнообразнее синтеза, и это ваш собственный материал (правила джема разрешают).
Порядок для каждого персонажа: каждую реплику **2–3 раза подряд**, между дублями пауза **1,5 секунды**, в начале файла
2 секунды тишины. Формат WAV. Один файл — один персонаж (например `ogre.wav`).

Потом я обработаю (или вы сами — команда под каждым персонажем): шумоподавление, нарезка, лучший дубль, высота и эхо.
Первыми записываются реплики со звёздочкой (★) — они звучат чаще всего. Остальные — по желанию:
без записи игра покажет текст облачком и даст неречевой звук.

## Огр

Как: очень низко, медленно, тупо; говорит о себе в третьем лице. Можно с набитым ртом.

| файл | реплика |
|---|---|
| `ogre_alert_0` ★ | Огр видит малявку. |
| `ogre_hurt_0` ★ | Гр-р, больно! |
| `ogre_hurt_1` | Ай, мой живот! |
| `ogre_death_0` ★ | Огр… устал… |
| `ogre_taunt_0` | Огр хочет кушать. |
| `ogre_taunt_1` | Огр раздавит малявку. |
| `ogre_react_0` ★ | Огр не понял. Но огру больно. |
| `ogre_react_1` | Гр-р! Малявка колдует! |
| `ogre_react_2` | Огр запомнит. Огр плохо запоминает. |
| `ogre_react_3` | Ты щекотно колдуешь, малявка. |
| `ogre_react_4` | Огр злой. Огр очень злой. |
| `ogre_react_5` | Ой. Огр это почувствовал. |

Обработка (реплики в том же порядке, по 3 дубля):
```powershell
C:\UE\Tools\Hunyuan3D-2\.venv\Scripts\python.exe tools/process_takes.py ogre.wav --names=ogre_alert_0,ogre_hurt_0,ogre_hurt_1,ogre_death_0,ogre_taunt_0,ogre_taunt_1,ogre_react_0,ogre_react_1,ogre_react_2,ogre_react_3,ogre_react_4,ogre_react_5 --takes=3 --pitch=-4 --echo=0.2
```

## Гоблин

Как: высоко, быстро, визгливо и жадно, слегка шепеляво.

| файл | реплика |
|---|---|
| `goblin_alert_0` ★ | Вон он! Хватай! |
| `goblin_alert_1` | Колдунишка! Сюда! |
| `goblin_hurt_0` ★ | Ай! |
| `goblin_hurt_1` | Нечестно! |
| `goblin_hurt_2` | Мой шлем! Мои уши! |
| `goblin_death_0` ★ | Моё… золото… |
| `goblin_taunt_0` | Моё! Всё моё! |
| `goblin_taunt_1` | Карманы выворачивай, малец! |
| `goblin_react_0` ★ | Ай! Это нечестно, колдунишка! |
| `goblin_react_1` | Мои уши! Мои золотые уши! |
| `goblin_react_2` | Ты за это заплатишь! Монетками! |
| `goblin_react_3` | Эй! Я ещё даже не украл ничего! |
| `goblin_react_4` | Ну всё, малец, ты меня разозлил! |
| `goblin_react_5` | Больно! Где мой шлем… а, на мне. |

Обработка (реплики в том же порядке, по 3 дубля):
```powershell
C:\UE\Tools\Hunyuan3D-2\.venv\Scripts\python.exe tools/process_takes.py goblin.wav --names=goblin_alert_0,goblin_alert_1,goblin_hurt_0,goblin_hurt_1,goblin_hurt_2,goblin_death_0,goblin_taunt_0,goblin_taunt_1,goblin_react_0,goblin_react_1,goblin_react_2,goblin_react_3,goblin_react_4,goblin_react_5 --takes=3 --pitch=+3 --echo=0
```

## Гном-бородач

Как: басом, ворчливо, как прораб на стройке.

| файл | реплика |
|---|---|
| `gnome_alert_0` ★ | Бригада, колдун! |
| `gnome_hurt_0` ★ | Ай, борода! |
| `gnome_hurt_1` | Не дёргай бороду! |
| `gnome_death_0` ★ | Бригада… без меня… |
| `gnome_taunt_0` | Мы построим великана! |
| `gnome_taunt_1` | Бригада, за мной! |
| `gnome_react_0` ★ | Борода! Ты задел бороду! |
| `gnome_react_1` | Это была несущая борода! |
| `gnome_react_2` | Бригада, у нас колдун! |
| `gnome_react_3` | Великан подождёт. Сначала ты! |
| `gnome_react_4` | Ой-ой, кирка улетела! |
| `gnome_react_5` | Профсоюз гномов это так не оставит! |

Обработка (реплики в том же порядке, по 3 дубля):
```powershell
C:\UE\Tools\Hunyuan3D-2\.venv\Scripts\python.exe tools/process_takes.py gnome.wav --names=gnome_alert_0,gnome_hurt_0,gnome_hurt_1,gnome_death_0,gnome_taunt_0,gnome_taunt_1,gnome_react_0,gnome_react_1,gnome_react_2,gnome_react_3,gnome_react_4,gnome_react_5 --takes=3 --pitch=-2 --echo=0
```

## Бык-мужик

Как: низко, с рыком, коротко. «Му» — протяжно.

| файл | реплика |
|---|---|
| `bull_alert_0` ★ | Му! Вижу! |
| `bull_hurt_0` ★ | Мууу! |
| `bull_hurt_1` | Рога мои! |
| `bull_death_0` ★ | Му-у… |
| `bull_taunt_0` | Бык идёт! |
| `bull_taunt_1` | Сейчас забодаю! |
| `bull_react_0` ★ | Му-у! Это было больно! |
| `bull_react_1` | Бык злится, малец. Беги. |
| `bull_react_2` | Рога чешутся. От тебя. |
| `bull_react_3` | Кто так колдует? Му-у! |
| `bull_react_4` | Бык идёт за тобой! |
| `bull_react_5` | Ещё раз — и забодаю! |

Обработка (реплики в том же порядке, по 3 дубля):
```powershell
C:\UE\Tools\Hunyuan3D-2\.venv\Scripts\python.exe tools/process_takes.py bull.wav --names=bull_alert_0,bull_hurt_0,bull_hurt_1,bull_death_0,bull_taunt_0,bull_taunt_1,bull_react_0,bull_react_1,bull_react_2,bull_react_3,bull_react_4,bull_react_5 --takes=3 --pitch=-3 --echo=0.15
```

## Культист

Как: нервно, с хихиканьем, срывается с шёпота на крик.

| файл | реплика |
|---|---|
| `cultist_alert_0` ★ | Чужак! Братья, сюда! |
| `cultist_alert_1` | Еретик! Здесь! |
| `cultist_hurt_0` ★ | Не жги! Не жги! |
| `cultist_hurt_1` | Ай, святотатство! |
| `cultist_death_0` ★ | Шестой… палец… |
| `cultist_taunt_0` | Слушающий голоден! Ха-ха! |
| `cultist_taunt_1` | Шестой палец укажет путь! |
| `cultist_react_0` ★ | Слушающий видит тебя, еретик! |
| `cultist_react_1` | Ха-ха! Боль — это молитва! |
| `cultist_react_2` | Мой балахон! Святотатство! |
| `cultist_react_3` | Мы все уже мертвы, ха-ха-ха! |
| `cultist_react_4` | Шестой палец укажет на тебя! |
| `cultist_react_5` | Не верь тому, кто молчит! Хи-хи! |

Обработка (реплики в том же порядке, по 3 дубля):
```powershell
C:\UE\Tools\Hunyuan3D-2\.venv\Scripts\python.exe tools/process_takes.py cultist.wav --names=cultist_alert_0,cultist_alert_1,cultist_hurt_0,cultist_hurt_1,cultist_death_0,cultist_taunt_0,cultist_taunt_1,cultist_react_0,cultist_react_1,cultist_react_2,cultist_react_3,cultist_react_4,cultist_react_5 --takes=3 --pitch=0 --echo=0.25
```

## Грибной шаман

Как: старческим шёпотом, с кашлем.

| файл | реплика |
|---|---|
| `mushroom_alert_0` ★ | Кхе-кхе… чужой. |
| `mushroom_hurt_0` ★ | Не топчи грибницу! |
| `mushroom_hurt_1` | Мои шляпки! |
| `mushroom_death_0` ★ | Прорасту… снова… |
| `mushroom_react_0` ★ | Кхе! Споры в нос! |
| `mushroom_react_1` | Растопчешь — вырасту. |
| `mushroom_react_2` | Не мни грибницу! |
| `mushroom_react_3` | Прорасту сквозь тебя. |
| `mushroom_react_4` | Шляпка… моя шляпка… |
| `mushroom_react_5` | Сыро тут. Тебе понравится. |

Обработка (реплики в том же порядке, по 3 дубля):
```powershell
C:\UE\Tools\Hunyuan3D-2\.venv\Scripts\python.exe tools/process_takes.py mushroom.wav --names=mushroom_alert_0,mushroom_hurt_0,mushroom_hurt_1,mushroom_death_0,mushroom_react_0,mushroom_react_1,mushroom_react_2,mushroom_react_3,mushroom_react_4,mushroom_react_5 --takes=3 --pitch=-1 --echo=0.3
```

## Тёмный рыцарь

Как: низко, глухо, медленно, без эмоций — как из шлема.

| файл | реплика |
|---|---|
| `dark_knight_alert_0` ★ | Стой. |
| `dark_knight_hurt_0` ★ | Лат не пробить! |
| `dark_knight_death_0` ★ | Наконец… тишина. |
| `dark_knight_taunt_0` | На колени. |
| `dark_knight_taunt_1` | Не спеши. Я подожду. |
| `dark_knight_react_0` ★ | Ты лишь поцарапал латы. |
| `dark_knight_react_1` | Слабо. |
| `dark_knight_react_2` | Неплохо. Для ученика. |
| `dark_knight_react_3` | Встань на колени, и это кончится. |
| `dark_knight_react_4` | Запомню. |
| `dark_knight_react_5` | Моя очередь. |

Обработка (реплики в том же порядке, по 3 дубля):
```powershell
C:\UE\Tools\Hunyuan3D-2\.venv\Scripts\python.exe tools/process_takes.py dark_knight.wav --names=dark_knight_alert_0,dark_knight_hurt_0,dark_knight_death_0,dark_knight_taunt_0,dark_knight_taunt_1,dark_knight_react_0,dark_knight_react_1,dark_knight_react_2,dark_knight_react_3,dark_knight_react_4,dark_knight_react_5 --takes=3 --pitch=-2 --echo=0.35
```

## Ведьма

Как: молодая девушка: игриво, ласково-жутко, дразнит. С улыбкой в голосе.

| файл | реплика |
|---|---|
| `witch_alert_0` ★ | О, гости! Поиграем? |
| `witch_hurt_0` ★ | Как ты смеешь! |
| `witch_death_0` ★ | Проклинаю… тебя… |
| `witch_taunt_0` | Иди сюда, красавчик. Ближе. |
| `witch_react_0` ★ | Какой голосок! Оставлю себе. |
| `witch_react_1` | Ах ты, мелкий словоплёт… |
| `witch_react_2` | Верну втрое. |
| `witch_react_3` | Дрожишь? Правильно. |
| `witch_react_4` | Смешная магия. Детская. |
| `witch_react_5` | Будешь моей новой куклой. |

Обработка (реплики в том же порядке, по 3 дубля):
```powershell
C:\UE\Tools\Hunyuan3D-2\.venv\Scripts\python.exe tools/process_takes.py witch.wav --names=witch_alert_0,witch_hurt_0,witch_death_0,witch_taunt_0,witch_react_0,witch_react_1,witch_react_2,witch_react_3,witch_react_4,witch_react_5 --takes=3 --pitch=0 --echo=0.2
```

## Ледяная чародейка

Как: ровно, холодно, скучающе.

| файл | реплика |
|---|---|
| `ice_mage_alert_0` ★ | Нашла. |
| `ice_mage_hurt_0` ★ | Ай! Мои снежинки! |
| `ice_mage_death_0` ★ | Холодно… |
| `ice_mage_taunt_0` | Замёрзни! |
| `ice_mage_react_0` ★ | Холодно. Даже тебе холодно? |
| `ice_mage_react_1` | Ты растопишь только себя. |
| `ice_mage_react_2` | Глупо. И очень горячо. |
| `ice_mage_react_3` | Мои снежинки… ты за них ответишь. |
| `ice_mage_react_4` | Остынь. |
| `ice_mage_react_5` | Мне не больно. Мне скучно. |

Обработка (реплики в том же порядке, по 3 дубля):
```powershell
C:\UE\Tools\Hunyuan3D-2\.venv\Scripts\python.exe tools/process_takes.py ice_mage.wav --names=ice_mage_alert_0,ice_mage_hurt_0,ice_mage_death_0,ice_mage_taunt_0,ice_mage_react_0,ice_mage_react_1,ice_mage_react_2,ice_mage_react_3,ice_mage_react_4,ice_mage_react_5 --takes=3 --pitch=0 --echo=0.2
```

## Неречевые звуки (для всех врагов)

Пока у реплики нет записи, враг издаёт такой звук + текст облачком. Каждый звук 3 раза, пауза 1,5 с.
Мужские — один файл `cries_m.wav`, женские — `cries_f.wav`.

| файл | что | как |
|---|---|---|
| `cry_laugh` | злой смешок | «хе-хе-хе», мерзко, коротко (гоблин, культист) |
| `cry_squeal` | визг | высокий испуганный визг, 0,5 с (гоблин) |
| `cry_growl` | рык | низкое рычание горлом, 1 с (огр, бык) |
| `cry_grunt` | кряхтение | «хм!», «кх!» — усилие или досада (гном, рыцарь) |
| `cry_scream` | крик боли | короткое «а-а!» (культист) |
| `cry_gasp` | вдох, кашель | резкий вдох или кашель (грибной шаман) |
| `cry_death` | предсмертный | долгий стон-выдох, затухает |
| `cry_scream_g` | девичий крик | короткий испуганный (ведьма, чародейка, Альтушка) |
| `cry_hurt_g` | девичье «ай» | короткое, от боли |
| `cry_gasp_g` | девичий вздох | резкий вдох, удивление |
| `cry_death_g` | девичий предсмертный | стон-выдох |

```powershell
C:\UE\Tools\Hunyuan3D-2\.venv\Scripts\python.exe tools/process_takes.py cries_m.wav --names=cry_laugh,cry_squeal,cry_growl,cry_grunt,cry_scream,cry_gasp,cry_death --takes=3
C:\UE\Tools\Hunyuan3D-2\.venv\Scripts\python.exe tools/process_takes.py cries_f.wav --names=cry_scream_g,cry_hurt_g,cry_gasp_g,cry_death_g --takes=3
```

## Если записывать некогда: бесплатные CC0-звуки

Автоматически скачать нельзя: Kenney закрыт от программ (403), Freesound просит вход. Можно вручную:

| что | где | лицензия (проверено на странице) |
|---|---|---|
| рык огра | freesound.org/people/Volvion/sounds/609786/ «Huge Monster Growl» | Creative Commons 0 |
| визг/вопль существа | freesound.org/people/Joao_Janz/sounds/482364/ «Screeching Creature 1_4» | Creative Commons 0 |
| голоса бойцов (вскрики) | kenney.nl/assets/voiceover-pack-fighter (кнопка Download → Continue without donating) | CC0 |
| смех, «больно», «удивлён» | freesound.org/people/Volvion/packs/33593/ «Volvion's RPG Voices» | у каждого звука смотреть поле License — нужен Creative Commons 0 |

Скачанное положите в `audio_src/cc0/` и скажите мне — нарежу, подгоню громкость и впишу каждый файл в `docs/THIRD_PARTY.md`.

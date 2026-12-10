# Vavilon GUI

«Сектор Vavilon UI» — Da Hood скрипт для Roblox-экзекьюторов с полноценным GUI.

Весь код живёт в одном файле: **`main.lua`** (версия **v278**). Старые снимки
версий (`vavilon_v255.lua` … `vavilon_v278.lua`, `vavilon_galaxy_rig_fix.lua`)
удалены — самая новая версия всегда в `main.lua`.

## Вкладки GUI

| Вкладка | Содержимое |
|---|---|
| Combat | Silent Aim (FOV, wall check, prediction), Camlock, TriggerBot, Hitbox |
| Rage | Auto Target (ТП + авто-стрельба + спам-стомп, реталиация), Orbit / Strafe, Rapid Fire, Resolver |
| Shop | Авто-покупка оружия и патронов (Glock … Flamethrower) |
| Visuals | ESP, Hit Sounds, Hit Effect, World Visuals (fullbright и т.п.) |
| SkyBox | Смена неба |
| Misc | Speed / Jump / Spider, NoClip, Anti Stomp, Auto Target |
| Whitelist | Белый список / приоритетные игроки |
| Avatar | Аватар-настройки |
| Skin Changer | Свой движок скинов: клонирование меша + Weld по каталогу SkinModules, MountLearn (обучение реальных маунтов игры), текстурные скины (Galaxy, Inferno, Matrix, RedDeath, GoldGlory), звуки выстрелов из SkinAssets |
| Theme | Темы оформления |
| Settings | Поиск по настройкам, кейбинд меню, Layout Side/Top |
| Configs | Сохранение / загрузка конфигов |
| Session | Статистика сессии |

Плюс: тосты, горизонтальный Keybinds HUD с FPS/пингом, защита от переполнения
C-стека («storm breaker»: pcall-обёртки, бэкофф, реестр хуков
`getgenv().VAVILON_HOOKS`), совместимость с executor'ами (getgenv,
hookmetamethod, LPH_*), error-screen при ошибке загрузки.

## Что нового в v278

- Спам-стомп встроен в Auto Target (реальный спам ремоутов, быстрый отрыв).
- Убраны сворачиваемые секции — все секции раскрыты.
- Горизонтальный Keybinds HUD; FPS/пинг переехали в HUD.
- Orbit flight после килла убран (пост-килл ожидание снова прячет под карту).
- Реталиация: тот, кто стреляет в вас при вооружённом Auto Target, становится целью.

## История версий (кратко)

- **v273** — GeoMount: маунт длинных стволов из геометрии меша; re-inject guard
  (снятие мёртвого слоя хуков перед новой инъекцией); MountPos self-diag;
  обучение реальных маунтов игры.
- **v275** — переработанная вкладка Skin Changer: 5 текстурных скинов
  (Galaxy, Inferno, Matrix, RedDeath, GoldGlory).
- **v276** — Skin Changer переведён на «проверенный» маршрут
  (SkinModules / SkinAssets).
- **v277** — Auto Target усилен: агрессивный спам-стомп, реталиация, орбит-полёт.
- **v278** — текущая версия (см. выше).

Более ранние версии (v255–v273) содержали ~29 итераций «SKIN UNLOCK PASS» —
эксперименты по разблокировке скинов игры; итог: сервер проверяет владение, поэтому
работает только визуальный (клиентский) движок скинов.

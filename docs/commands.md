# Голосовые приказы · MVP

Одна законченная фраза даёт один словарь из четырёх строк. Текущую карту задаёт игра. Для строительства и способностей говорим «объект на место», для улучшения — «усиль место». Любой объект сочетается с любым слотом активной карты. Порядок строк таблицы примеров задаёт номера реплик.

## Слоты

Карта | ID | Допустимые формы
---|---|---
Переправа · river | bridge | мост, переправу, переправа
river | mill | мельница, мельницу, мельничку
river | ford | брод, отмель
river | hill | высота, высоту, холм
river | depot | склад, базу, база
river | gate | ворота, въезд
Порт · port | pier | причал, пирс
port | hangar | ангар, навес
port | beacon | маяк, вышку, вышка
port | crane | кран, подъёмник
port | dock | док, эллинг
port | fort | форт, бастион

## Словарь

Действие | ID | Допустимые формы
---|---|---
build | mg_nest | пулемёт, пулемётное гнездо
build | mortar | миномёт, миномётный расчёт
build | aa_gun | зенитку, зенитка, ПВО
build | at_gun | пушку, пушка, противотанковую пушку
build | radar_tower | радар, РЛС
ability | airstrike | авиаудар, авиацию
ability | artillery | залп, артиллерию
ability | emp_flare | импульс, ЭМИ
upgrade | — | усиль, улучши

Привести к нижнему регистру, заменить ё на е, пунктуацию на пробелы, схлопнуть пробелы и обрезать края. Сопоставлять всю строку по словарю. При неизвестной карте, чужом слоте, неоднозначности или неполной фразе вернуть none. Деньги, занятость и перезарядку проверяет игра.

## Сырая фраза → канонический JSON

№ | Фраза | JSON
---|---|---
1 | Пулемёт на мост | `{"action":"build","target":"bridge","tower_type":"mg_nest","ability_name":""}`
2 | Миномёт на мельницу | `{"action":"build","target":"mill","tower_type":"mortar","ability_name":""}`
3 | Зенитку на брод | `{"action":"build","target":"ford","tower_type":"aa_gun","ability_name":""}`
4 | Пушку на высоту | `{"action":"build","target":"hill","tower_type":"at_gun","ability_name":""}`
5 | Радар на склад | `{"action":"build","target":"depot","tower_type":"radar_tower","ability_name":""}`
6 | Усиль ворота | `{"action":"upgrade","target":"gate","tower_type":"","ability_name":""}`
7 | Авиаудар на причал | `{"action":"ability","target":"pier","tower_type":"","ability_name":"airstrike"}`
8 | Залп на ангар | `{"action":"ability","target":"hangar","tower_type":"","ability_name":"artillery"}`
9 | Импульс на маяк | `{"action":"ability","target":"beacon","tower_type":"","ability_name":"emp_flare"}`
10 | Усиль кран | `{"action":"upgrade","target":"crane","tower_type":"","ability_name":""}`
11 | Пулемёт на док | `{"action":"build","target":"dock","tower_type":"mg_nest","ability_name":""}`
12 | Пушку на форт | `{"action":"build","target":"fort","tower_type":"at_gun","ability_name":""}`
13 | Усиль мост | `{"action":"upgrade","target":"bridge","tower_type":"","ability_name":""}`
14 | Залп на брод | `{"action":"ability","target":"ford","tower_type":"","ability_name":"artillery"}`
15 | Импульс на ворота | `{"action":"ability","target":"gate","tower_type":"","ability_name":"emp_flare"}`
16 | Залп! | `{"action":"none","target":"","tower_type":"","ability_name":""}`

Примеры 7–12 относятся к port, остальные к river. Пустые поля обязательны. Для none игра сохраняет состояние, радио молчит.

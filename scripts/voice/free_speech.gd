extends RefCounted
## Flexible local interpretation of finalized Russian transcripts for the game.
## No command is inferred from arbitrary substrings: match an entire clause
## (or a full segmentation into clauses), then dispatch only canonical game IDs.

const FILLERS := ["ну","давай","давайте","пожалуйста","короче","значит","так","вот","э","эм","ээ","эээ","мм","ка","сейчас","ладно","окей","хорошо","типа","блин","наверное","сначала","сразу","побыстрее","поскорее","можешь","можете","попробуй","попробуйте","еще","подожди","секунду","секундочку","погоди","слушай","слушайте","бро","чувак","внимание","прямо","теперь","да","быстро","аккуратно","ага","угу","алло","ите","таки","ж","же","вообще","буквально","реально","впрямую","прошу","нужно","надо","срочно","немножко","такую","такой","такое","чуток","капельку","сделаем","пожалуй","хотелось","позволь","позвольте","плиз","будьте","добры","дружище"]
const BREAKS := ["и","а","потом","затем","далее","следом","дальше","плюс","заодно","попутно","вдобавок","|"]
const NEGATIVE := ["не","нет","нельзя","никогда","без","если","ли","вместо","почему","зачем","сказал","сказали","сказала","сказать","говорил","говорила","говорит","думал","думала","расскажи","представь","например","допустим","цитирую","опиши","объясни","написал","написала","написано","говорили","говорить","обсуждали","цитата","перескажи","упомянул","упомянула","упоминали","прочти","прочитайте","гипотетически","условно","вообрази","предположим","альтернатива","альтернативно","показывал","показывала","приведи","перечисли","как","кто","когда","куда","или","либо","просил","просила","просили","спросил","спросила","спросили","прочитал","прочитала","слышал","слышала","услышал","услышала","работает","работают","стоит","стоят","стоял","построен","построена","поставлен","установлен","установлена","размещен","размещена","выбран","выбрана","сломался","выглядит","выглядел"]
const EXCLUSIVE := ["снеси","снести","демонтируй","демонтировать","убери","подтверждаю","подтвердить","отмена","снос","сноса","продай","продать","продажу","удали","удалить","разбери","разобрать","отмени"]
const BUILD_VERBS := {
	"поставь":"build","построй":"build","ставь":"build","установи":"build",
	"поставить":"build","построить":"build","ставим":"build","строим":"build","строй":"build","стройте":"build","возведи":"build","сооруди":"build","создай":"build","поставим":"build","установим":"build","выставь":"build","расставь":"build","строить":"build","построим":"build","добавь":"build","установить":"build","размести":"build","сделай":"build","собери":"build","помести":"build",
	"вызови":"ability","дай":"ability","накрой":"ability","нанеси":"ability","вызвать":"ability","используй":"ability","применить":"ability","примени":"ability","задействуй":"ability","запусти способность":"ability","вызов":"ability",
}
# New natural wording is an exact vocabulary, not a larger fuzzy search.
# These verbs require literal object/target roles and never guess a cell.
const NATURAL_BUILD_VERBS := {
	"разверни":"build","развернуть":"build","развернем":"build","поставьте":"build","постройте":"build",
	"разместите":"build","разместить":"build","разместим":"build","установите":"build","возведем":"build",
	"создадим":"build","соберем":"build","поставлю":"build","установлю":"build","разместим башню":"build",
	"поставь одну":"build","поставь новую":"build","подготовь башню":"build","разверни башню":"build",
	"задействовать":"ability","применяй":"ability","используем":"ability","вызовем":"ability",
	"запроси":"ability","запросить":"ability","подай":"ability","дайте":"ability","вызовите":"ability",
	"вызывай":"ability","активируй поддержку":"ability","запроси поддержку":"ability","применим":"ability"
}
const NATURAL_TARGET_VERBS := {
	"повышение уровня":"upgrade","улучшение башни":"upgrade","улучшение":"upgrade","усиление башни":"upgrade",
	"поднимем уровень":"upgrade","повышай уровень":"upgrade","улучшай":"upgrade","повысь до следующего уровня":"upgrade",
	"доведи до следующего уровня":"upgrade","добавь улучшение":"upgrade","сделай на уровень выше":"upgrade",
	"усиль уровень":"upgrade","повысь уровень ветки":"upgrade","подними уровень ветки":"upgrade",
	"выделить":"select","отметь":"select","отметить":"select","выбери клетку":"select","выдели клетку":"select",
	"покажи клетку":"select","выбери ячейку":"select","выбери сектор":"select","поставь курсор":"select",
	"перенеси курсор":"select","перейди":"select","перейти":"select","сделай активной":"select",
	"переключись на клетку":"select","выбрать позицию":"select","отметь позицию":"select",
	"починить башню":"repair","восстанови позицию":"repair","восстановить позицию":"repair",
	"ремонтируй":"repair","отремонтировать":"repair","обслужи":"repair","восстанови прочность":"repair",
	"проведи ремонт":"repair","сделай ремонт":"repair","выполни ремонт":"repair",
	"измени приоритет":"target","выбери другой приоритет":"target","смени режим цели":"target",
	"измени режим цели":"target","переключить приоритет":"target","другой приоритет":"target",
	"переключи выбор цели":"target","поменяй цель":"target","поменяй приоритет":"target",
	"задействуй навык":"skill","запусти навык":"skill","запусти умение":"skill","запусти способность":"skill",
	"используй спецрежим":"skill","навык башни":"skill","включи особый навык":"skill",
	"задействуй способность":"skill","задействуй умение":"skill","применение навыка":"skill"
}
const TARGET_VERBS := {
	"прокачай":"upgrade","усиль":"upgrade","улучши":"upgrade","улучшить":"upgrade","усилить":"upgrade","прокачать":"upgrade","улучшим":"upgrade","прокачиваем":"upgrade","усилим":"upgrade","улучшаем":"upgrade","повысить уровень":"upgrade","повысь уровень":"upgrade","подними уровень":"upgrade","добавь уровень":"upgrade","сделай улучшение":"upgrade","сделай апгрейд":"upgrade","апгрейд":"upgrade","апгрейдни":"upgrade","обнови":"upgrade","обновить":"upgrade",
	"улучшение ветки":"upgrade","улучши ветку":"upgrade","улучшить ветку":"upgrade","прокачай ветку":"upgrade","прокачать ветку":"upgrade","повысить уровень ветки":"upgrade",
	"почини":"repair","починить":"repair","ремонт":"repair","подлатай":"repair","отремонтируй":"repair","восстанови":"repair","восстановить":"repair","восстанавливай":"repair",
	"активируй":"skill","активируй навык":"skill","включи навык":"skill","включи спецрежим":"skill","спецрежим":"skill","навык":"skill","прожми навык":"skill","используй навык":"skill","включи умение":"skill","активируй умение":"skill","включи способность":"skill","активируй способность":"skill","активировать способность":"skill","активировать навык":"skill","прожми умение":"skill","используй умение":"skill","примени навык":"skill","примени умение":"skill","применить навык":"skill","применить умение":"skill","используй особый навык":"skill","включи особую способность":"skill","способность башни":"skill","спец способность":"skill","суперспособность":"skill","включи суперспособность":"skill","активируй суперспособность":"skill",
	"выбери":"select","выбрать":"select","выбери башню":"select","выдели":"select","выдели башню":"select","выдели позицию":"select","выбери позицию":"select","покажи позицию":"select","переключись":"select",
	"смени цель":"target","сменить цель":"target","переключи цель":"target","смени приоритет":"target","сменить приоритет":"target","переключи приоритет":"target","переключи режим цели":"target",
	"мощность":"branch_power","мощь":"branch_power","выбери мощность":"branch_power","выбери мощь":"branch_power","ветка мощи":"branch_power","выбери ветку мощь":"branch_power","выбери ветку мощность":"branch_power","выбери ветку мощности":"branch_power","путь мощи":"branch_power","путь мощности":"branch_power",
	"скорострельность":"branch_speed","выбери скорострельность":"branch_speed","темп":"branch_speed","выбери темп":"branch_speed","ветка темпа":"branch_speed","выбери ветку темпа":"branch_speed","выбери ветку темп":"branch_speed","путь темпа":"branch_speed",
}
const OBJECT_ALIASES := {
	"элитка":"aa_gun","элитку":"aa_gun","ракетка":"aa_gun","ракетку":"aa_gun","пэ вэ о":"aa_gun","п ве о":"aa_gun",
	"зенит":"aa_gun","зенитную":"aa_gun","зенитная":"aa_gun","зенитную установку":"aa_gun","зенитную башню":"aa_gun","зенитная пушка":"aa_gun","зенитное орудие":"aa_gun","зенитная установка":"aa_gun","зенитная башня":"aa_gun","зенитную турель":"aa_gun","зенитный расчет":"aa_gun","башню пво":"aa_gun","пвошку":"aa_gun","пвошка":"aa_gun","зениточка":"aa_gun","зениточку":"aa_gun",
	"пулеметку":"mg_nest","пулимет":"mg_nest","полемет":"mg_nest","пулимету":"mg_nest","пулеметную башню":"mg_nest","пулеметчик":"mg_nest","пулеметчика":"mg_nest","пулеметное укрепление":"mg_nest","пулеметную турель":"mg_nest","пулеметную позицию":"mg_nest","пулеметную точку":"mg_nest",
	"минометчик":"mortar","минометчика":"mortar","минометную башню":"mortar","минометную установку":"mortar","минометную позицию":"mortar",
	"противотанковая пушка":"at_gun","противотанковая":"at_gun","противотанковую":"at_gun","башню с пушкой":"at_gun","пушечную башню":"at_gun","пушечную турель":"at_gun","противотанковое орудие":"at_gun",
	"эр эл эс":"radar_tower","р эл эс":"radar_tower","радиолокатор":"radar_tower","радиолокационную башню":"radar_tower","катушку":"tesla","катушка":"tesla","радарную башню":"radar_tower","башню радара":"radar_tower","радарную установку":"radar_tower","катушка теслы":"tesla","катушку теслы":"tesla","теслу башню":"tesla","тесла башню":"tesla","электробашню":"tesla",
	"снайперку":"sniper","снайперка":"sniper","снайперскую":"sniper","башню снайпера":"sniper","снайперскую позицию":"sniper","снайперскую вышку":"sniper",
	"пулеметный пост":"mg_nest","пулеметную установку":"mg_nest","пулеметная установка":"mg_nest","легкий пулемет":"mg_nest",
	"пулеметный модуль":"mg_nest","пулеметную вышку":"mg_nest","скорострельную башню":"mg_nest","скорострельная башня":"mg_nest",
	"минометное орудие":"mortar","минометную точку":"mortar","минометная башня":"mortar","минометную платформу":"mortar",
	"минометный пост":"mortar","минометный модуль":"mortar","минометную турель":"mortar",
	"противовоздушную башню":"aa_gun","противовоздушную установку":"aa_gun","зенитный модуль":"aa_gun","зенитную платформу":"aa_gun",
	"зенитный пост":"aa_gun","противовоздушная оборона":"aa_gun","противовоздушную оборону":"aa_gun","пво башню":"aa_gun",
	"тяжелую пушку":"at_gun","пушечный модуль":"at_gun","бронебойную башню":"at_gun","противотанковую турель":"at_gun",
	"пушечная установка":"at_gun","противотанковая установка":"at_gun","противотанковую установку":"at_gun",
	"радарную вышку":"radar_tower","радарная вышка":"radar_tower","радиолокационный пост":"radar_tower","радарный модуль":"radar_tower",
	"станцию радара":"radar_tower","радарный пост":"radar_tower","станцию обнаружения":"radar_tower","радиолокационную станцию":"radar_tower",
	"катушку тесла":"tesla","башню молний":"tesla","башня молний":"tesla","электрическую башню":"tesla","электрическую турель":"tesla",
	"электрический модуль":"tesla","электрическая башня":"tesla","башню теслы":"tesla","катушка тесла":"tesla",
	"снайперский пост":"sniper","снайперскую турель":"sniper","снайперский модуль":"sniper","башню меткого стрелка":"sniper",
	"снайперская башня":"sniper","снайперную башню":"sniper","снайперскую установку":"sniper",
	"пулеметная вышка":"mg_nest","минометная платформа":"mortar","минометная турель":"mortar","минометная точка":"mortar","зенитная платформа":"aa_gun","противовоздушная башня":"aa_gun","противовоздушная установка":"aa_gun","тяжелая пушка":"at_gun","противотанковая турель":"at_gun","бронебойная башня":"at_gun","станция обнаружения":"radar_tower","радиолокационная станция":"radar_tower","станция радара":"radar_tower","радарная установка":"radar_tower","электрическая турель":"tesla","башня теслы":"tesla","снайперская турель":"sniper","снайперская установка":"sniper","башня меткого стрелка":"sniper"
}
const ABILITY_ALIASES := {
	"авиа удар":"airstrike","авиа":"airstrike","авианалет":"airstrike","артобстрел":"artillery","электроимпульс":"emp_flare",
	"воздушная поддержка":"airstrike","воздушную поддержку":"airstrike","воздушный удар":"airstrike",
	"авиационная поддержка":"airstrike","авиационную поддержку":"airstrike","удар с воздуха":"airstrike",
	"артиллерийский залп":"artillery","артиллерийскую поддержку":"artillery","артиллерийская поддержка":"artillery",
	"поддержка артиллерии":"artillery","поддержку артиллерии":"artillery","артиллерийский обстрел":"artillery",
	"электромагнитный импульс":"emp_flare","эм импульс":"emp_flare","электромагнитную поддержку":"emp_flare","эмп":"emp_flare"
}
const EXTRA_TACTICS := {
	"ускорить":["speed","2"],"ускоряемся":["speed","2"],"в два раза быстрее":["speed","2"],"скорость два":["speed","2"],"скорость один":["speed","1"],"нормальная скорость":["speed","1"],"медленнее":["speed","1"],
	"остановись":["pause",""],"останови игру":["pause",""],"пауза пожалуйста":["pause",""],"возобнови":["resume",""],"продолжи":["resume",""],"продолжить игру":["resume",""],
	"покажи помощь":["help",""],"что можно сказать":["help",""],"закрой помощь":["close_help",""],"закрыть справку":["close_help",""],
	"карта противника":["rival_map","show"],"покажи карту противника":["rival_map","show"],"покажи карту врага":["rival_map","show"],"карта врага":["rival_map","show"],"карту врага":["rival_map","show"],"моя карта":["rival_map","hide"],"покажи мою карту":["rival_map","hide"],"своя карта":["rival_map","hide"],"на свою карту":["rival_map","hide"],"переключи карту":["rival_map","toggle"],
	"приказы противнику":["orders_tab","show"],"открой приказы":["orders_tab","show"],"открой вкладку приказов":["orders_tab","show"],"открой вкладку отправки":["orders_tab","show"],"закрой приказы":["orders_tab","hide"],"закрой вкладку приказов":["orders_tab","hide"],"переключи приказы":["orders_tab","toggle"],
	"ускорь игру":["speed","2"],"ускорить игру":["speed","2"],"сделай быстрее":["speed","2"],"ускорь время":["speed","2"],"включи двойную скорость":["speed","2"],"скорость два икс":["speed","2"],"скорость 2":["speed","2"],"скорость х2":["speed","2"],"скорость x2":["speed","2"],"скорость вдвое":["speed","2"],
	"замедли игру":["speed","1"],"обычный темп":["speed","1"],"нормальный темп":["speed","1"],"обычный режим скорости":["speed","1"],"верни обычную скорость":["speed","1"],"одинарная скорость":["speed","1"],"скорость один икс":["speed","1"],"скорость 1":["speed","1"],"скорость х1":["speed","1"],"скорость x1":["speed","1"],
	"поставь игру на паузу":["pause",""],"останови время":["pause",""],"остановить игру":["pause",""],"поставить на паузу":["pause",""],"приостанови игру":["pause",""],"стоп игра":["pause",""],"пауза на секунду":["pause",""],
	"возобнови игру":["resume",""],"продолжай игру":["resume",""],"снимай паузу":["resume",""],"убрать паузу":["resume",""],"вернись к игре":["resume",""],"возобновить игру":["resume",""],
	"открой помощь":["help",""],"открой справку":["help",""],"покажи справку":["help",""],"список команд":["help",""],"что говорить":["help",""],"какие есть команды":["help",""],"что сказать":["help",""],"закрой справку":["close_help",""],"сверни справку":["close_help",""],
	"карта ии":["rival_map","show"],"карта оппонента":["rival_map","show"],"карта соперника":["rival_map","show"],"покажи карту ии":["rival_map","show"],"покажи карту оппонента":["rival_map","show"],"покажи карту соперника":["rival_map","show"],"открой карту ии":["rival_map","show"],"открой карту противника":["rival_map","show"],"открой карту соперника":["rival_map","show"],"посмотреть карту врага":["rival_map","show"],"покажи поле соперника":["rival_map","show"],
	"на мою карту":["rival_map","hide"],"верни мою карту":["rival_map","hide"],"вернись на свою карту":["rival_map","hide"],"вернись на мою карту":["rival_map","hide"],"вернись к моей карте":["rival_map","hide"],"вернись к своей карте":["rival_map","hide"],"покажи свою карту":["rival_map","hide"],"закрой карту ии":["rival_map","hide"],"закрой карту противника":["rival_map","hide"],"переключить карту":["rival_map","toggle"],"сменить карту":["rival_map","toggle"],"поменяй карту":["rival_map","toggle"],
	"отряды":["orders_tab","show"],"список отрядов":["orders_tab","show"],"открой отряды":["orders_tab","show"],"покажи отряды":["orders_tab","show"],"открой список отрядов":["orders_tab","show"],"покажи список отрядов":["orders_tab","show"],"вкладка отрядов":["orders_tab","show"],"открой вкладку отрядов":["orders_tab","show"],"к башням":["orders_tab","hide"],"назад к башням":["orders_tab","hide"],"вернись к башням":["orders_tab","hide"],"вернись к управлению башнями":["orders_tab","hide"],"закрой отряды":["orders_tab","hide"],"закрой список отрядов":["orders_tab","hide"],"закрой вкладку отрядов":["orders_tab","hide"],
	"перезапусти бой":["restart",""],"перезапусти партию":["restart",""],"начать игру заново":["restart",""],"вернись в меню":["menu",""],"выйди в меню":["menu",""],"назад в меню":["menu",""],"выход в меню":["menu",""],"главное меню":["menu",""],
	"ускорить время":["speed","2"],"ускорение игры":["speed","2"],"включи быстрый режим":["speed","2"],
	"прибавь скорость":["speed","2"],"увеличь скорость":["speed","2"],"поставь двойную скорость":["speed","2"],
	"быстрый режим":["speed","2"],"удвой скорость":["speed","2"],"двойной темп":["speed","2"],
	"сбавь скорость":["speed","1"],"уменьши скорость":["speed","1"],"снизь скорость":["speed","1"],
	"верни нормальный темп":["speed","1"],"включи обычную скорость":["speed","1"],"верни обычный темп":["speed","1"],
	"медленный режим":["speed","1"],"одинарный темп":["speed","1"],
	"заморозь игру":["pause",""],"пауза игры":["pause",""],"останови симуляцию":["pause",""],
	"прерви игру":["pause",""],"сделай паузу":["pause",""],"приостановить игру":["pause",""],
	"останови бой":["pause",""],"включи паузу":["pause",""],
	"продолжим игру":["resume",""],"продолжи бой":["resume",""],"возобнови бой":["resume",""],
	"отключи паузу":["resume",""],"снять игру с паузы":["resume",""],"вернуть игру":["resume",""],
	"запусти время":["resume",""],"разморозь игру":["resume",""],
	"открой руководство":["help",""],"покажи руководство":["help",""],"открой подсказки":["help",""],
	"покажи подсказки":["help",""],"покажи голосовые команды":["help",""],"справочник команд":["help",""],
	"список голосовых команд":["help",""],"открой справочник":["help",""],"покажи управление":["help",""],
	"закрой руководство":["close_help",""],"закрой подсказки":["close_help",""],"убрать справку":["close_help",""],
	"сверни руководство":["close_help",""],"закрой справочник":["close_help",""],"закрыть подсказки":["close_help",""],
	"переключись на противника":["rival_map","show"],"перейди на карту противника":["rival_map","show"],
	"покажи поле противника":["rival_map","show"],"покажи чужую карту":["rival_map","show"],
	"открой поле соперника":["rival_map","show"],"перейти на карту соперника":["rival_map","show"],
	"покажи арену противника":["rival_map","show"],"открой карту оппонента":["rival_map","show"],
	"верни поле игрока":["rival_map","hide"],"перейди на свою карту":["rival_map","hide"],
	"покажи мое поле":["rival_map","hide"],"покажи собственную карту":["rival_map","hide"],
	"верни собственную карту":["rival_map","hide"],"назад на свою карту":["rival_map","hide"],
	"сменить сторону карты":["rival_map","toggle"],"переключись между картами":["rival_map","toggle"],
	"открой отправку отрядов":["orders_tab","show"],"меню отрядов":["orders_tab","show"],
	"покажи панель отрядов":["orders_tab","show"],"открой панель отправки":["orders_tab","show"],
	"перейди к отрядам":["orders_tab","show"],"покажи список отправки":["orders_tab","show"],
	"закрой панель отрядов":["orders_tab","hide"],"скрой панель отрядов":["orders_tab","hide"],
	"открой панель башен":["orders_tab","hide"],"покажи строительство":["orders_tab","hide"],
	"верни панель башен":["orders_tab","hide"],"перейди к стройке":["orders_tab","hide"],
	"переключи панель отрядов":["orders_tab","toggle"],
	"перезапустить матч":["restart",""],"начни матч заново":["restart",""],"повтори бой":["restart",""],
	"перезапусти этот бой":["restart",""],"перезапуск игры":["restart",""],"начать матч с начала":["restart",""],
	"открой главное меню":["menu",""],"уйди в меню":["menu",""],"возврат в меню":["menu",""],
	"закончить матч":["menu",""],"в главное меню":["menu",""],"вернуться на главный экран":["menu",""],
}
const WAVES := ["начни волну","начнем волну","начинаем волну","запускай волну","запусти волну","пускай волну","пускай следующую волну","давай следующую","следующую волну","следующая","следующую","новая волна","начни бой","запускаем волну","поехали","запускай","стартуй","начинай","погнали","погнали следующую","погнали волну","давай волну","давай начнем","начнем следующую волну","запусти следующую волну","запускай следующую волну","начинай следующую волну","пускай следующую","дай следующую волну","вперед следующая волна","следующий раунд","начни раунд","запусти раунд","начинай раунд","начнем раунд","старт раунда","старт волны","новый раунд","начнем следующий раунд","запусти следующий раунд","пора начинать волну","пора запускать волну","нажми старт","начать новую волну","запусти новую волну","начни новую волну","стартуй следующую волну",
	"пора следующую волну","начнем новый раунд","начать следующий раунд","старт следующей волны","включи следующую волну",
	"перейди к следующей волне","пускай новый раунд","запускай раунд","запускаем следующий раунд","начать сражение",
	"начинаем бой","включи волну","готов к волне","готов к следующей волне","я готов к волне","волну запускай",
	"следующую волну запусти","раунд начинай","запускай новую волну","новую волну начинай"]
const PREPS := ["на","у","к","около","возле","в","под","над","за"]
const UNIT_FORMS := {"пехоту":"I","пехота":"I","пехотинцев":"I","пехотинца":"I","отряд пехоты":"I","бтр":"B","бэтээр":"B","бетеэр":"B","бронетранспортер":"B","броневик":"B","дрон":"D","дрона":"D","танк":"T","бегун":"S","бегуна":"S","бегунов":"S","отряд бегунов":"S","тяжелый":"H","тяжелого":"H","тяжелых":"H","тяжелый отряд":"H","тень":"C","тени":"C","искру":"R","искра":"R","искры":"R","щит":"V","щита":"V","щиты":"V","мотылек":"M","мотылька":"M","мотыльков":"M",
	"пехотный отряд":"I","пехотную группу":"I","пехотную единицу":"I",
	"бронетранспорт":"B","бронетранспортера":"B","броневика":"B","отряд бтр":"B",
	"беспилотник":"D","беспилотника":"D","отряд дронов":"D","дронов":"D",
	"танковый отряд":"T","танки":"T","отряд танков":"T",
	"разведчика":"S","разведчиков":"S","отряд разведчиков":"S","быстрый отряд":"S",
	"тяжелую единицу":"H","тяжелую группу":"H","отряд тяжелых":"H",
	"призрак":"C","призрака":"C","призраков":"C","отряд тени":"C",
	"отряд искр":"R","отряд щитов":"V","щитовой отряд":"V","отряд мотыльков":"M"}
const SEND_VERBS := ["отправь","отправить","пошли","посылай","пошлем","отправим","отправляй","пошлите","пусти","запусти","выпусти","отправить отряд","отправь отряд","пошли отряд","вышли","высылай","направь","направить","выпускай","отправьте",
	"отправь сопернику","пошли сопернику","направь сопернику","отправь к сопернику","пошли к сопернику","выпусти отряд"]
const PLACE_ALIASES := {
	"river":{"мостик":"bridge","мостика":"bridge","мостике":"bridge","мостику":"bridge","старая мельница":"mill","старой мельницы":"mill","старой мельнице":"mill","вышка на холме":"hill","холмик":"hill","холмике":"hill","холмика":"hill","складик":"depot","складике":"depot","складика":"depot","складику":"depot","депо":"depot","вход":"gate","входе":"gate","входа":"gate","выход":"gate","выхода":"gate","выезде":"gate","выезд":"gate","выезда":"gate"},
	"port":{"причальчик":"pier","причальчике":"pier","причальчика":"pier","пирсик":"pier","пирсике":"pier","старый ангар":"hangar","старом ангаре":"hangar","старого ангара":"hangar","маячок":"beacon","маячке":"beacon","маячка":"beacon","башня маяка":"beacon","портовый кран":"crane","портового крана":"crane","портовом кране":"crane","доковый склад":"dock","докового склада":"dock","доковом складе":"dock","крепость":"fort","крепости":"fort","крепостью":"fort"}
}
# High-frequency STT substitution observed in the game. It is not a map
# name or a valid standalone command, only a correction inside a bounded
# object/location clause (and a short, explicit voice continuation).
const HEARD_PLACES := {"river":{"пост":"bridge","поста":"bridge","посту":"bridge","посте":"bridge","постом":"bridge"},"port":{}}
# A small Russian acoustic spelling approximation for the game's bounded
# vocabulary, not a general speech recognizer. Consonant devoicing/voicing,
# adjacent sibilants, reduced vowels, soft/hard signs and repeats account
# for several simultaneous spelling differences from one spoken word.
const SOUND_FOLD := {"б":"п","в":"ф","г":"к","д":"т","ж":"ш","з":"с","ч":"ш","щ":"ш","о":"а","я":"а","е":"и","э":"и","ы":"и","ю":"у"}
# Only full, benign game/UI phrases are eligible here. No fuzzy restart,
# menu, demolition, confirmation, support or final-directive phrases.
const SOUND_UI := {
	"покажи карту противника":"rival_map:show","покажи карту врага":"rival_map:show","открой карту соперника":"rival_map:show",
	"покажи мою карту":"rival_map:hide","верни свою карту":"rival_map:hide","переключи карту":"rival_map:toggle",
	"открой приказы":"orders_tab:show","закрой приказы":"orders_tab:hide","открой вкладку отрядов":"orders_tab:show",
	"покажи справку":"help:","закрой справку":"close_help:","начни волну":"wave:","запусти волну":"wave:","начать волну":"wave:",
	"поставь на паузу":"pause:","продолжай игру":"resume:","ускорь игру":"speed:2","замедли игру":"speed:1"
}
const CYRILLIC := "абвгдеёжзийклмнопрстуфхцчшщъыьэюя"
const SOUND_VOWELS := "аиу"
static var _sound_tables := {}
const REQUEST_LEADS := ["мне нужен","мне нужна","мне нужно","мне бы","мне хотелось","я хочу","хочу","нужен","нужна","можно","я бы хотел","я бы хотела","дайте мне","мне требуется","мне необходимо","я прошу","прошу вас","я хочу чтобы"]
# Literal player-visible branch names; keep the actual name, not a global
# path index. Gameplay resolves the name against the placed tower's PATHS.
const NAMED_BRANCHES := {
	"импульс":"импульс","импульса":"импульс","импульсу":"импульс",
	"метеор":"метеор","метеора":"метеор","метеору":"метеор",
	"призма":"призма","призму":"призма","призмы":"призма","призме":"призма",
	"титан":"титан","титана":"титан","титану":"титан",
	"маяк":"маяк","маяка":"маяк","маяку":"маяк",
	"молния":"молния","молнию":"молния","молнии":"молния",
	"фокус":"фокус","фокуса":"фокус","фокусу":"фокус",
	"шквал":"шквал","шквала":"шквал","шквалу":"шквал",
	"иней":"иней","инея":"иней","инею":"иней",
	"рой":"рой","роя":"рой","рою":"рой",
	"купол":"купол","купола":"купол","куполу":"купол",
	"полюс":"полюс","полюса":"полюс","полюсу":"полюс",
	"эхо":"эхо",
}
const GENERIC_BRANCHES := {
	"мощь":"branch_power","мощи":"branch_power","мощность":"branch_power","мощности":"branch_power","силу":"branch_power","сила":"branch_power","силы":"branch_power","урон":"branch_power","урона":"branch_power","на урон":"branch_power","на мощность":"branch_power","силовой":"branch_power","силовой путь":"branch_power",
	"темп":"branch_speed","темпа":"branch_speed","скорость":"branch_speed","скорости":"branch_speed","скорострельность":"branch_speed","на скорость":"branch_speed","охват":"branch_speed","охвата":"branch_speed","на темп":"branch_speed","на охват":"branch_speed","на скорострельность":"branch_speed","скоростной":"branch_speed","скоростной путь":"branch_speed"
}
const BRANCH_PREFIXES := [
	"выбери ветку ","выбрать ветку ","выбирай ветку ","возьми ветку ","выбираю ветку ",
	"выбери путь ","выбрать путь ","возьми путь ","выбираю путь ",
	"выбери специализацию ","выбрать специализацию ","выбираю специализацию ",
	"улучшение ветки ","улучши ветку ","улучшить ветку ","прокачай ветку ","прокачать ветку ",
	"назначь ветку ","назначить ветку ","выбираем ветку ","берем ветку ","возьми направление ","выбери направление ",
	"выбирай направление ","выбираю направление ","выбери ответвление ","выбирай специализацию ","развивай ветку ",
	"перейди на ветку ","перейти на ветку ","пойди по ветке ","путь развития ","направление развития ",
	"ветка ","ветку ","ветки ","путь ","специализация ","специализацию ","направление ","ответвление "
]
const BRANCH_MARKERS := ["ветка","ветки","ветку","ветке","путь","пути","специализация","специализации","специализацию","направление","направления","ответвление","ответвления"]
const SELECTED_UPGRADES := ["улучши выбранную башню","усиль выбранную башню","прокачай выбранную башню","улучшить выбранную башню","улучши эту башню","усиль эту башню","улучшение ветки","улучши ветку","улучшить ветку","прокачай ветку","прокачать ветку","улучши выделенную башню","усиль выделенную башню","подними уровень выбранной башни",
	"повысь уровень выбранной башни","улучшение выбранной башни","прокачай текущую башню","улучши выделенную",
	"повышение уровня выбранной башни","усиль эту башню","подними уровень этой башни"]
const SELECTED_TARGET := "@selected"
const CURRENT_SELECTION := ["сюда","здесь","на выбранную клетку","на выделенную клетку","на текущую клетку",
	"на эту клетку","в выбранную клетку","в выделенную клетку","выбранная клетка","выделенная клетка","текущая клетка",
	"выбранную клетку","выделенную клетку","текущую клетку","этой клетке","выбранной клетке","выделенной клетке",
	"на выбранной клетке","на выделенной клетке","на текущей клетке","на этой клетке","выбранной позиции","текущей позиции"]
# Player-visible branch skills. These names are independent from global
# support and branch selection. Gameplay checks the actual tower's skill.
const NAMED_SKILLS := {
	"вспышка":"вспышка","вспышку":"вспышка","шквал":"шквал",
	"метеорный круг":"метеорный круг","метеор ный круг":"метеорный круг","ледяное кольцо":"ледяное кольцо",
	"звездный луч":"звездный луч","перехват":"перехват",
	"титан":"титан","холодный след":"холодный след",
	"подсветка":"подсветка","подсветку":"подсветка",
	"теплый круг":"теплый круг","разряд":"разряд",
	"северное сияние":"северное сияние","точный выстрел":"точный выстрел",
	"тройное эхо":"тройное эхо"
}
const SKILL_PREFIXES := ["активируй навык ","активируй способность ","включи навык ","включи способность ","примени навык ","примени способность ","используй навык ","запусти способность ","запусти навык ","активируй ","включи ","примени ","используй ","навык ","способность ","задействуй навык ","задействуй способность ","прожми навык ","прожми умение ",
	"запусти умение ","используй умение ","включи умение ","задействуй умение ","активировать навык ",
	"применить навык ","запустить навык ","запусти ","задействуй ","прожми "]

const EXPLICIT_ANCHORS := ["поставь","построй","ставь","установи","строй","добавь","размести","возведи","сооруди","создай","выставь","расставь","сделай","собери","помести","вызови","дай","накрой","нанеси","примени","используй","улучши","усиль","прокачай","апгрейдни","повысь","подними","активируй","включи","выбери","выдели","смени","отправь","пошли","начни","запусти","начинай","покажи","закрой","открой","верни","вернись","останови","возобнови","продолжи","переключи","замедли","ускорь","разверни","разместим","установите","возведем","запроси","задействуй","отметь","перенеси","проведи","поменяй","назначь","выбираем","возьми","направь","вышли","выпускай","приостановить","разморозь"]

const LABELS := {
	"bridge":"мост","mill":"мельница","ford":"брод","hill":"высота","depot":"склад","gate":"ворота",
	"pier":"причал","hangar":"ангар","beacon":"маяк","crane":"кран","dock":"док","fort":"форт",
	"mg_nest":"Пулемёт","mortar":"Миномёт","aa_gun":"Зенитка","at_gun":"Пушка","radar_tower":"Радар","tesla":"Тесла","sniper":"Снайпер",
	"airstrike":"Авиаудар","artillery":"Залп","emp_flare":"Импульс","upgrade":"Улучшить","skill":"Навык",
	"select":"Выбрать","target":"Сменить режим","branch_power":"Ветка мощи","branch_speed":"Ветка темпа",
	"speed":"Скорость","pause":"Пауза","resume":"Продолжить","help":"Справка","close_help":"Закрыть справку",
	"restart":"Заново","menu":"Меню","send":"Отправить","I":"пехоту","B":"БТР","D":"дрон","T":"танк","S":"бегуна","H":"тяжёлого","C":"Тень","R":"Искру","V":"Щит","M":"Мотылька",
	"repair":"Ремонт","demolish":"Снос","confirm":"Подтвердить","cancel":"Отмена",
}
var _p: RefCounted
var _punct := RegEx.create_from_string("[,;.!?…\\n]+")
var _memo := {}
var _single_cache := {}
var _map := ""
var _short := false
var skipped := 0

func _init(parser: RefCounted) -> void:
	_p = parser


func interpret(raw: String, map_id: String, allow_short: bool = false) -> Array[Dictionary]:
	skipped = 0
	_map = _p.vocabulary(map_id)
	_short = allow_short
	_memo.clear()
	_single_cache.clear()
	var out: Array[Dictionary] = []
	if _map not in ["river","port"] or raw.length() > 450:
		return out
	var whole: String = _p.canonicalize_coordinates(_p.normalize(raw))
	if whole.is_empty():
		return out
	# Semantically sensitive game actions remain exact and exclusive. A chain
	# cannot create and confirm the same sale/demolition or trigger the finale.
	var maintenance: Dictionary = _p.maintenance(whole, map_id)
	if not maintenance.is_empty():
		out.append(_maintenance(maintenance))
		return out
	# Exact help questions are requests for guidance, not quoted orders.
	if whole in ["что говорить","что можно сказать","какие есть команды"]:
		out.append(_tactic("help",""))
		return out
	var tokens: PackedStringArray = whole.split(" ",false)
	if tokens.size() > 72:
		return out
	for word: String in tokens:
		if word in NEGATIVE or word in EXCLUSIVE:
			return out
	if has_negated_anchor(whole):
		return out
	# A complete command is preferred over punctuation boundaries (a speaker
	# may pause between the object and its location).
	var direct := _single(whole,"")
	if direct.is_empty():
		direct = _legacy_single(_clean(whole))
	if not direct.is_empty():
		out.append(direct)
		return out
	# Preserve punctuation and spoken connectors as possible clause boundaries.
	var marked: String = _punct.sub(raw, " \ue000 ", true)
	var clean: String = _p.normalize(marked)
	clean = _p.canonicalize_coordinates(clean.replace("\ue000"," | "))
	clean = " " + clean + " "
	for form: String in ["после этого","после того","после чего","а еще","и еще","потом уже","а следом","тогда уже","и вдобавок","и следом","после этого уже","вслед за этим","а затем","на следующем шаге"]:
		clean = clean.replace(" "+form+" "," затем ")
	var groups: Array[PackedStringArray] = []
	var group := PackedStringArray()
	var context := ""
	for word: String in clean.split(" ",false):
		if word in BREAKS:
			if not group.is_empty():
				groups.append(group)
				group = PackedStringArray()
		else:
			group.append(word)
	if not group.is_empty():
		groups.append(group)
	for words: PackedStringArray in groups:
		var prepared := _clean(" ".join(words))
		if prepared.is_empty():
			continue
		var parts := prepared.split(" ",false)
		_memo.clear()
		# As with an entire utterance, an exact complete clause between
		# explicit connectors takes priority over artificial segmentation.
		# E.g. «на D6 выбери ветку Молния» is one branch request, not
		# a separate select command followed by a selected-cell shortcut.
		var complete := _single(prepared,context)
		var result: Array = [complete] if not complete.is_empty() else _segment(parts,0,context)
		if result.is_empty():
			var legacy := _legacy_single(prepared)
			if not legacy.is_empty():
				result = [legacy]
		if result.is_empty():
			var extracted := _extract_explicit(parts,context)
			if not extracted.is_empty():
				result = [extracted]
				skipped += 1
		if result.is_empty():
			# If an unrecognized fragment still mentions a valid resource or
			# place, the sentence may be an ambiguous compound instruction.
			# Reject it rather than guessing which location the player meant.
			if _orphan(parts):
				return []
			skipped += 1
			continue
		for action: Dictionary in result:
			out.append(action)
			context = action.get("slot","")
			if out.size() > 8:
				return []
	# A menu/restart action changes the entire context; no compound execution.
	for action: Dictionary in out:
		if out.size() > 1 and action.kind == "tactic" and action.action in ["menu","restart"]:
			return []
	return out


func _clean(phrase: String) -> String:
	# Common conversational wrappers are removed, not arbitrary vocabulary.
	var padded := " " + phrase + " "
	for pair: Array in [[" для начала "," "],[" будь добр "," "],[" будь добра "," "],[" хочу чтобы ты "," "],[" в районе "," на "],[" рядом с "," у "],[" возле самого "," возле "],[" у самого "," у "],[" на самом "," на "],[" можешь ли "," можешь "],[" в общем то "," "],[" в общем "," "],[" в принципе "," "],[" по идее "," "],[" если можно "," "],[" можно пожалуйста "," "],[" будь любезен "," "],[" пожалуйста сделай так чтобы "," "],[" для меня "," "],[" на секундочку "," "],[" на секунду "," "],[" там же "," там "],[" на той же позиции "," там "],[" эту же башню "," эту башню "],[" ту же башню "," ту башню "],[" в том же месте "," там "],[" прямо возле "," возле "],[" рядом со "," у "],[" около самого "," около "],[" рядом с этой "," у "],[" на этой позиции "," на "],[" у этой позиции "," у "],[" для башни на "," на "],[" для башни в клетке "," на клетке "],[" для клетки "," на клетке "],[" будь добр поставь "," поставь "]]:
		padded = padded.replace(pair[0],pair[1])
	var kept := PackedStringArray()
	for word: String in padded.split(" ",false):
		if word not in FILLERS:
			kept.append(word)
	var cleaned := " ".join(kept)
	# Restrict bare conversational requests to a leading wrapper; do not
	# strip ordinary nouns/subjects from inside descriptions or quotes.
	for lead: String in REQUEST_LEADS:
		if cleaned.begins_with(lead+" "):
			return cleaned.trim_prefix(lead+" ").strip_edges()
	if cleaned.begins_with("мне ") and (phrase.begins_with("мне надо ") or phrase.begins_with("мне нужно ")):
		return cleaned.trim_prefix("мне ")
	return cleaned


func _segment(words: PackedStringArray, index: int, context: String) -> Array:
	if index >= words.size():
		return []
	var key := "%d:%s" % [index,context]
	if _memo.has(key):
		return _memo[key]
	var best: Array = []
	# Each match must consume a complete clause, and the remaining sequence
	# must also be recognized. Never search for command substrings in chatter.
	for end: int in range(mini(words.size(), index + 12), index, -1):
		var candidate := _single(" ".join(words.slice(index,end)),context)
		if candidate.is_empty():
			continue
		var rest: Array = []
		if end < words.size():
			rest = _segment(words,end,candidate.get("slot",""))
			if rest.is_empty():
				continue
		var result := [candidate] + rest
		if best.is_empty():
			best = result
		elif _signature(best) != _signature(result):
			_memo[key] = []
			return []
	_memo[key] = best
	return best


func _signature(actions: Array) -> String:
	var keys := PackedStringArray()
	for item: Dictionary in actions:
		keys.append(str(item.get("order",[])) + "/" + item.get("kind","") + "/" + item.get("action","") + "/" + item.get("arg",""))
	return ";".join(keys)


func _extract_explicit(words: PackedStringArray, context: String) -> Dictionary:
	# A more conversational transcript can contain unrelated words. Only
	# extract a clause with an explicit verb and no leftover game vocabulary.
	# Noun phrases mentioned in ordinary conversation are not commands.
	var found := {}
	if words.size() > 20:
		return {}
	for start: int in words.size():
		var marker := words[start]
		if marker not in EXPLICIT_ANCHORS:
			continue
		if _orphan(words.slice(0,start)):
			continue
		for end: int in range(mini(words.size(),start+12),start+1,-1):
			if _orphan(words.slice(end)):
				continue
			var action := _single(" ".join(words.slice(start,end)),context)
			# UI context changes and confirmations aren't extracted from chatter.
			if action.is_empty() or action.kind == "maintenance" or (action.kind == "tactic" and action.action in ["menu","restart"]):
				continue
			found[_signature([action])] = action
	return found.values()[0] if found.size() == 1 else {}


func _anchor_starts(value: String) -> bool:
	if _p.Coordinates.resembles(value):
		return true
	# Guard negations even when STT glues «не» to the following word.
	# Do not match arbitrary occurrences of the letters inside real words.
	for forms: Dictionary in [BUILD_VERBS,TARGET_VERBS,NATURAL_BUILD_VERBS,NATURAL_TARGET_VERBS,_p.FORMS["build"],_p.FORMS["ability"],OBJECT_ALIASES,ABILITY_ALIASES,_p.FORMS["river"],_p.FORMS["port"],HEARD_PLACES["river"]]:
		for form: String in forms:
			var compact_form := form.replace(" ", "")
			if value.begins_with(compact_form):
				return true
			# Glued «непастафь…» must not become a corrected affirmative.
			var reference := _sound_key(compact_form)
			if reference != "":
				for size: int in range(maxi(4,compact_form.length()-1),mini(value.length(),compact_form.length()+1)+1):
					if _sound_key(value.left(size)) == reference:
						return true
	return false


func has_negated_anchor(phrase: String) -> bool:
	var compact := phrase.replace(" ","")
	for word: String in phrase.split(" ",false):
		if word in ["не","нет","никогда","нельзя"]:
			return true
		if word.begins_with("не") and _anchor_starts(word.substr(2)):
			return true
	# A single glued token may place a negation after a verb or preposition;
	# look only at complete dictionary boundaries, not at free substrings.
	for prefix: String in BUILD_VERBS.keys()+NATURAL_BUILD_VERBS.keys():
		var marker := prefix.replace(" ","")+"не"
		if compact.begins_with(marker) and _anchor_starts(compact.substr(marker.length())):
			return true
	for prep: String in PREPS:
		var marker := prep+"не"
		var pos := compact.find(marker)
		if pos >= 0 and _anchor_starts(compact.substr(pos+marker.length())):
			return true
	return compact.begins_with("ненадо") or compact.begins_with("ненужно") or compact.begins_with("нельзя")


func _orphan(words: PackedStringArray) -> bool:
	var joined := " " + " ".join(words) + " "
	for forms: Dictionary in [NAMED_SKILLS,OBJECT_ALIASES,ABILITY_ALIASES,NATURAL_BUILD_VERBS,NATURAL_TARGET_VERBS,UNIT_FORMS]:
		for name: String in forms:
			if joined.contains(" "+name+" "):
				return true
	# Exact vocabulary alone is not an instruction, and an orphan following
	# a valid command often means the requested compound syntax is ambiguous.
	for word: String in words:
		if _p.Coordinates.resembles(word) or word in BRANCH_MARKERS:
			return true
		if _p.FORMS["river"].has(word) or _p.FORMS["port"].has(word) or word in ["волна","волну","бой","старт","приказы","навык","умение","команда","команды","башню","башня","башни","башне","позицию","позиции","меню","справка","справку","помощь","карта","карты","карту","отряды","отрядов"] or _p.FORMS["build"].has(word) or _p.FORMS["ability"].has(word) or PLACE_ALIASES["river"].has(word) or PLACE_ALIASES["port"].has(word) or OBJECT_ALIASES.has(word) or ABILITY_ALIASES.has(word) or BUILD_VERBS.has(word) or TARGET_VERBS.has(word) or NATURAL_BUILD_VERBS.has(word) or NATURAL_TARGET_VERBS.has(word) or word in SEND_VERBS or UNIT_FORMS.has(word) or HEARD_PLACES.get(_map,{}).has(word):
			return true
		# A sound-alike location/object/action left over is an ambiguity too,
		# e.g. «пулемёт на мост и склат», not a disposable filler.
		for forms: Dictionary in [_p.FORMS["river"],_p.FORMS["port"],_p.FORMS["build"],_p.FORMS["ability"],BUILD_VERBS,TARGET_VERBS]:
			if not _sound_candidates(word, forms).is_empty():
				return true
		# An unresolved glued «намост» is still game vocabulary. Do not
		# silently execute the other half of an ambiguous instruction.
		for prep: String in PREPS:
			if word.begins_with(prep) and word.length() > prep.length()+2:
				var place := word.trim_prefix(prep)
				if _slot(place,false) != "" or _heard_place(place) != "" or _sound_slot(place) != "":
					return true
	return false


func _legacy_single(phrase: String) -> Dictionary:
	# Keep the original compact-command grammar for anomalous recognizer
	# spacing and its established double-typo cases. Do this only once for
	# the *entire* clause, never for a sliding substring.
	var words := phrase.split(" ",false)
	if words.size() > 8:
		return {}
	for word: String in words:
		if word in BREAKS or word in NEGATIVE or word in EXCLUSIVE or word in BRANCH_MARKERS or _p.Coordinates.resembles(word):
			return {}
	var compact := phrase.replace(" ","")
	if compact.length() not in range(5,64):
		return {}
	compact = _p._canonical_order(compact,_map)
	if compact.is_empty():
		return {}
	var command: Dictionary = _p._match_order(compact,_map,_short)
	if command.is_empty():
		return {}
	return _order(command.action,command.target,command.tower_type+command.ability_name)


func _single(raw: String, context: String) -> Dictionary:
	var phrase := _clean(raw)
	var key := phrase + ":" + context
	if _single_cache.has(key):
		return _single_cache[key]
	var answer := _parse_single(phrase,context)
	_single_cache[key] = answer
	return answer


func _parse_single(phrase: String, context: String) -> Dictionary:
	if phrase.is_empty():
		return {}
	var words := phrase.split(" ",false)
	for word: String in words:
		if word in BREAKS or word in NEGATIVE or word in EXCLUSIVE:
			return {}
	var tactics: Array = _p.tactical(phrase,_map)
	if tactics.is_empty() and EXTRA_TACTICS.has(phrase):
		tactics = EXTRA_TACTICS[phrase]
	if not tactics.is_empty():
		return _tactic(tactics[0],tactics[1])
	if phrase.replace(" ","") in _p.WAVE_START or phrase in WAVES:
		return {"kind":"wave", "label":"Начать волну"}
	var repair: Dictionary = _p.maintenance(phrase,_map)
	if repair.get("action","") == "repair":
		return _maintenance(repair)
	for end: int in range(1,mini(4,words.size())):
		var verb := " ".join(words.slice(0,end))
		var unit := " ".join(words.slice(end))
		if verb in SEND_VERBS and UNIT_FORMS.has(unit):
			return _tactic("send",UNIT_FORMS[unit])
	# A complete named selection may omit the address only when the
	# already-highlighted game cell (or the explicit same-utterance context)
	# is intended. Generic «выбери ветку темпа» still needs a target.
	var branch := _named_branch(phrase)
	if branch.begins_with("branch_named:"):
		return _tactic(branch,context if context != "" else SELECTED_TARGET)
	if phrase in SELECTED_UPGRADES:
		return _tactic("upgrade_selected",context if context != "" else SELECTED_TARGET)
	if not _branch_intent(words):
		var named_skill := _named_skill_order(phrase,context)
		if not named_skill.is_empty():
			return named_skill
	var targeted := _target_order(words,context)
	if not targeted.is_empty():
		return targeted
	var reverse := _reverse_target_order(words,context)
	if not reverse.is_empty():
		return reverse
	# Unknown or malformed branch requests must never fall through to a
	# nearby ability, generic upgrade, or arbitrary fuzzy target verb.
	if _branch_intent(words):
		return {}
	var support := _short_support_order(phrase,context)
	if not support.is_empty():
		return support
	var object := _object_order(words)
	if not object.is_empty():
		return object
	var sound_ui := _sound_ui_order(phrase)
	if not sound_ui.is_empty():
		return sound_ui
	var sound_verb := _sound_verb_order(words)
	if not sound_verb.is_empty():
		return sound_verb
	return _compact_order(phrase)


func _sound_ui_order(phrase: String) -> Dictionary:
	if phrase.split(" ",false).size() < 2:
		return {}
	var guess := _sound_unique(phrase,SOUND_UI)
	if guess == "":
		return {}
	var parts := guess.split(":")
	var candidate := {"kind":"wave","label":"Начать волну"} if parts[0] == "wave" else _tactic(parts[0],parts[1])
	candidate["correction"] = _correction(phrase,candidate.label)
	return candidate


func _sound_verb_order(words: PackedStringArray) -> Dictionary:
	if words.size() < 3 or words.size() > 8:
		return {}
	var found := {}
	for i: int in words.size():
		# Verb must be at an established grammar boundary, not arbitrarily
		# located among object nouns or unrelated speech.
		if i != 0 and i != words.size()-1 and not (words[0] in PREPS and i >= 2 and i <= 4):
			continue
		if BUILD_VERBS.has(words[i]) or words[i].begins_with("не"):
			continue
		var guessed := _sound_unique(words[i],BUILD_VERBS)
		if guessed not in ["build","ability"]:
			continue
		var canonical := "поставь" if guessed == "build" else "вызови"
		var replacement := words.duplicate()
		replacement[i] = canonical
		var candidate := _object_order(replacement,true)
		if not candidate.is_empty():
			candidate["correction"] = _correction(words[i],canonical)
			found[_signature([candidate])] = candidate
	return found.values()[0] if found.size() == 1 else {}


func _reverse_target_order(words: PackedStringArray, context: String) -> Dictionary:
	# Common Russian target-first order: «мост улучши», «её прокачай».
	# The trailing action must be literal, never a fuzzy guess.
	var found := {}
	for split: int in range(1,mini(4,words.size())):
		var action_words := words.slice(split)
		var verb := " ".join(action_words)
		if _named_branch(verb) == "" and _lexeme(verb,TARGET_VERBS,NATURAL_TARGET_VERBS,false) == "":
			continue
		var candidate := _target_order(action_words + words.slice(0,split),context)
		if not candidate.is_empty():
			found[_signature([candidate])] = candidate
	return found.values()[0] if found.size() == 1 else {}


static func _branch_intent(words: PackedStringArray) -> bool:
	for word: String in words:
		if word in BRANCH_MARKERS:
			return true
	return false


static func _named_branch(phrase: String) -> String:
	for prefix: String in BRANCH_PREFIXES:
		if phrase.begins_with(prefix):
			var form := phrase.trim_prefix(prefix)
			if NAMED_BRANCHES.has(form):
				return "branch_named:" + NAMED_BRANCHES[form]
			if GENERIC_BRANCHES.has(form):
				return GENERIC_BRANCHES[form]
	return ""


func _selected_or_literal(place: String, context: String, grid_only := false) -> String:
	place = place.strip_edges()
	if place in CURRENT_SELECTION:
		return context if context != "" else SELECTED_TARGET
	for prep: String in PREPS:
		if place.begins_with(prep+" "):
			place = place.trim_prefix(prep+" ")
			break
	if place in CURRENT_SELECTION:
		return context if context != "" else SELECTED_TARGET
	return _p.Coordinates.resolve(place) if grid_only else _slot(place,false)


func _named_skill_order(phrase: String, context: String) -> Dictionary:
	var request := phrase
	var longest := ""
	for prefix: String in SKILL_PREFIXES:
		if request.begins_with(prefix) and prefix.length() > longest.length():
			longest = prefix
	if longest != "":
		request = request.trim_prefix(longest)
	var found := {}
	for form: String in NAMED_SKILLS:
		var action: String = "skill_named:" + NAMED_SKILLS[form]
		if request == form:
			var current := context if context != "" else SELECTED_TARGET
			found[str([action,current])] = _tactic(action,current)
		elif request.begins_with(form+" "):
			var target := _selected_or_literal(request.trim_prefix(form+" "),context)
			if target != "":
				found[str([action,target])] = _tactic(action,target)
		elif request.ends_with(" "+form):
			var tail := request.trim_suffix(" "+form)
			# Target-first «на B2 запусти навык Разряд» has an exact
			# verb at the established boundary, never arbitrary chatter.
			var longest_tail := ""
			for prefix: String in SKILL_PREFIXES:
				var verb := prefix.strip_edges()
				if tail.ends_with(" "+verb) and verb.length() > longest_tail.length():
					longest_tail = verb
			if longest_tail != "":
				tail = tail.trim_suffix(" "+longest_tail)
			var target := _selected_or_literal(tail,context)
			if target != "":
				found[str([action,target])] = _tactic(action,target)
	return found.values()[0] if found.size() == 1 else {}


func _support_match(found: Dictionary, ability: String, target: String) -> void:
	if target == "":
		return
	var candidate := _tactic("support_selected:"+ability,target) if target == SELECTED_TARGET else _order("ability",target,ability)
	found[str([ability,target])] = candidate


func _short_support_order(phrase: String, context: String) -> Dictionary:
	# «Залп», «Залп сюда», «Залп D6» all remain exact. Explicit
	# selected-cell wording is distinguishable from a missing/invalid cell.
	var forms: Dictionary = _p.FORMS["ability"].duplicate()
	forms.merge(ABILITY_ALIASES)
	var request := phrase
	var has_support_verb := false
	var verbs: Array = BUILD_VERBS.keys()+NATURAL_BUILD_VERBS.keys()+["включи","активируй","запусти","прожми"]
	# Longest exact prefix wins; «запроси поддержку» is one verb.
	var longest := ""
	for verb: String in verbs:
		if _build_verb(verb) not in ["","ability"]:
			continue
		if request.begins_with(verb+" ") and verb.length() > longest.length():
			longest = verb
	if longest != "":
		request = request.trim_prefix(longest+" ")
		has_support_verb = true
	var found := {}
	for form: String in forms:
		var ability: String = forms[form]
		if request == form or request.replace(" ","") == form.replace(" ",""):
			var current := context if context != "" else SELECTED_TARGET
			_support_match(found,ability,current)
		elif request.begins_with(form+" "):
			var tail := request.trim_prefix(form+" ")
			var explicit_place := false
			for prep: String in PREPS:
				if tail.begins_with(prep+" "):
					explicit_place = true
					break
			# Legacy unmarked landmarks without a verb remain
			# combat-phase shortcuts; grid cells always work.
			var target := _selected_or_literal(tail,context,not (has_support_verb or explicit_place))
			_support_match(found,ability,target)
		elif request.ends_with(" "+form):
			var tail := request.trim_suffix(" "+form)
			var target := _selected_or_literal(tail,context,true)
			_support_match(found,ability,target)
	return found.values()[0] if found.size() == 1 else {}


func _target_order(words: PackedStringArray, context: String) -> Dictionary:
	var found := {}
	for end: int in range(1,mini(8,words.size())):
		var verb := " ".join(words.slice(0,end))
		var tail := words.slice(end)
		if tail.size() > 1 and tail[0] in ["башню","башне","башни","позицию"]:
			tail.remove_at(0)
		if tail.size() > 1 and tail[0] in PREPS:
			tail.remove_at(0)
		if tail.size() > 1 and tail[0] == "этой" and tail[1] not in ["башне","башни","позиции"]:
			tail.remove_at(0)
		var place := " ".join(tail)
		if tail.size() > 3:
			continue
		var referent := place in ["ее","ей","его","ему","ту башню","эту башню","этой башне","той башне","этого объекта","там","эту","ту","предыдущую","последнюю"]
		var exact_slot := context if referent else _slot(place,false)
		# First use a literal action. Fuzz only when a literal position was
		# found; never guess both the action and the target at once.
		var action := _named_branch(verb)
		if action == "":
			action = _lexeme(verb,TARGET_VERBS,NATURAL_TARGET_VERBS,false)
		var exact_verb := action != ""
		if action == "" and exact_slot != "" and not _branch_intent(words):
			action = _lexeme(verb,TARGET_VERBS,{},true)
		if action == "" or (action == "repair" and not exact_verb) or (action == "skill" and not exact_verb and verb.contains(" ")):
			continue
		if _branch_intent(words) and not action.begins_with("branch_") and not (action == "upgrade" and (verb in TARGET_VERBS or verb in NATURAL_TARGET_VERBS) and verb.contains("ветк")):
			continue
		var slot := exact_slot
		if slot == "" and not referent and exact_verb and action != "repair" and not action.begins_with("branch_named:") and not _is_compact_exact(verb,NATURAL_TARGET_VERBS):
			slot = _slot(place,true)
		if slot == "":
			continue
		var candidate: Dictionary
		if slot == SELECTED_TARGET:
			# A preceding explicit selected-cell branch/skill retains
			# the visible selected cell, not a fictional grid identifier.
			if action == "upgrade":
				candidate = _tactic("upgrade_selected",SELECTED_TARGET)
			elif action.begins_with("branch_named:"):
				candidate = _tactic(action,SELECTED_TARGET)
			else:
				continue
		elif action in ["upgrade","skill"]:
			candidate = _order(action,slot,"")
		elif action == "repair":
			candidate = _maintenance({"action":"repair","slot_id":slot})
		else:
			candidate = _tactic(action,slot)
		var corrections := PackedStringArray()
		if not exact_verb:
			corrections.append(_correction(verb,LABELS.get(action,action)))
		if exact_slot == "" and not referent:
			corrections.append(_correction(place,_slot_label(slot)))
		if not corrections.is_empty():
			candidate["correction"] = ", ".join(corrections)
		var identity := str([action,slot])
		if not found.has(identity) or (not candidate.has("correction") and found[identity].has("correction")):
			found[identity] = candidate
	return found.values()[0] if found.size() == 1 else {}


static func _build_verb(phrase: String) -> String:
	return str(BUILD_VERBS.get(phrase,NATURAL_BUILD_VERBS.get(phrase,"")))


func _object_order(original: PackedStringArray, strict_roles := false) -> Dictionary:
	var words := original.duplicate()
	var family := ""
	# Exact command verb, one to four words at a valid phrase boundary.
	# New aliases require exact object and cell, but retain natural order.
	for count: int in range(mini(4,words.size()-2),0,-1):
		var verb := " ".join(words.slice(0,count))
		var kind := _build_verb(verb)
		if kind != "":
			family = kind
			strict_roles = strict_roles or NATURAL_BUILD_VERBS.has(verb)
			words = words.slice(count)
			break
	if family == "":
		for count: int in range(mini(4,words.size()-2),0,-1):
			var verb := " ".join(words.slice(words.size()-count))
			var kind := _build_verb(verb)
			if kind != "":
				family = kind
				strict_roles = strict_roles or NATURAL_BUILD_VERBS.has(verb)
				words = words.slice(0,words.size()-count)
				break
	if words.size() < 2:
		return {}
	var found := {}
	# "объект на место".
	for i: int in range(1, words.size()-1):
		if words[i] in PREPS:
			_offer(found," ".join(words.slice(0,i))," ".join(words.slice(i+1)),family,true,strict_roles)
	# "на место (поставь) объект".
	if words[0] in PREPS:
		for i: int in range(2,words.size()):
			var f := family
			var start := i
			var strict := strict_roles
			var invalid := false
			for count: int in range(mini(4,words.size()-i-1),0,-1):
				var verb := " ".join(words.slice(i,i+count))
				var kind := _build_verb(verb)
				if kind == "":
					continue
				if f != "" and f != kind:
					invalid = true
					break
				f = kind
				start = i+count
				strict = strict or NATURAL_BUILD_VERBS.has(verb)
				break
			if not invalid:
				_offer(found," ".join(words.slice(start))," ".join(words.slice(1,i)),f,true,strict)
	# With an explicit verb a preposition can be dropped, e.g.
	# "поставь зенитку мост". Bare ability shortcuts stay phase-limited.
	if family != "" or _short:
		var f := family if family != "" else "ability"
		for i: int in range(1,words.size()):
			_offer(found," ".join(words.slice(0,i))," ".join(words.slice(i)),f,false,strict_roles)
			if family != "":
				_offer(found," ".join(words.slice(i))," ".join(words.slice(0,i)),f,false,strict_roles)
	# Without a verb OR preposition require exactly a known building name
	# and a literal place (or the explicitly observed «пост» substitution).
	# This supports clipped game speech, not a fuzzy match on two nouns.
	if family == "" or family == "build":
		for i: int in range(1,words.size()):
			_offer_pair(found," ".join(words.slice(0,i))," ".join(words.slice(i)),strict_roles)
			_offer_pair(found," ".join(words.slice(i))," ".join(words.slice(0,i)),strict_roles)
	return found.values()[0] if found.size() == 1 else {}


func _offer_pair(found: Dictionary, object: String, place: String, strict_roles := false) -> void:
	if object.split(" ",false).size() > 4:
		return
	var id := _lexeme(object,_p.FORMS["build"],OBJECT_ALIASES,false)
	var slot := _slot(place,false)
	if slot == "" and not strict_roles:
		slot = _heard_place(place)
	if id == "" or slot == "":
		return
	var action := _order("build",slot,id)
	if _heard_place(place) != "":
		action["correction"] = "«%s» → «%s»" % [place,_slot_label(slot)]
	found[str(["build",slot,id])] = action


func _compact_order(phrase: String) -> Dictionary:
	# Vosk sometimes glues all words or a preposition to the next word.
	# Match an entire compact utterance against known objects, a literal
	# grammatical separator and a single map position. No substring search
	# in arbitrary speech; no new fuzzy ability/maintenance shortcuts.
	var text := phrase.replace(" ","")
	if text.length() not in range(5,64) or has_negated_anchor(phrase):
		return {}
	var candidates := {}
	for verb: String in TARGET_VERBS:
		var mark := verb.replace(" ", "")
		var possible := PackedStringArray()
		if text.begins_with(mark):
			possible.append(text.trim_prefix(mark))
		if text.ends_with(mark):
			possible.append(text.trim_suffix(mark))
		for place: String in possible:
			var cell: String = _p.Coordinates.resolve(place,false)
			if cell == "":
				for prep: String in PREPS:
					if place.begins_with(prep):
						cell = _p.Coordinates.resolve(place.trim_prefix(prep),false)
						if cell != "":
							break
			if cell != "":
				var candidate := _target_order(verb.split(" ",false)+PackedStringArray([cell]),"")
				if not candidate.is_empty():
					candidates[_signature([candidate])] = candidate
	var segments := [{"text":text,"family":"","verb_correction":""}]
	for verb: String in BUILD_VERBS:
		var compact_verb := verb.replace(" ","")
		if text.begins_with(compact_verb):
			segments.append({"text":text.trim_prefix(compact_verb),"family":BUILD_VERBS[verb],"verb_correction":""})
		elif text.ends_with(compact_verb):
			segments.append({"text":text.trim_suffix(compact_verb),"family":BUILD_VERBS[verb],"verb_correction":""})
	# A glued verb sound-alike is allowed only if both remaining game
	# components are literal. A wrong verb never unlocks fuzzy objects.
	for size: int in range(4,mini(15,text.length()-5)):
		var prefix := text.left(size)
		if prefix.begins_with("не") or _lexeme(prefix,BUILD_VERBS,{},false) != "":
			continue
		var family := _sound_unique(prefix,BUILD_VERBS)
		if family in ["build","ability"]:
			segments.append({"text":text.substr(size),"family":family,"verb_correction":_correction(prefix,"поставь" if family == "build" else "вызови")})
	for item: Dictionary in segments:
		var body: String = item.text
		var family: String = item.family
		var verb_correction: String = item.verb_correction
		for prep: String in PREPS:
			# object+preposition+place; only an exact object can justify a
			# compact correction of the location.
			var at := body.find(prep,3)
			while at >= 3 and at <= body.length()-prep.length()-2:
				var object := body.left(at)
				var place := body.substr(at+prep.length())
				_offer_compact(candidates,object,place,family,verb_correction)
				at = body.find(prep,at+1)
			if body.begins_with(prep):
				body = body.trim_prefix(prep)
				for end: int in range(2,body.length()-2):
					var place := body.left(end)
					var object := body.substr(end)
					_offer_compact(candidates,object,place,family,verb_correction)
					for verb: String in BUILD_VERBS:
						var compact_verb := verb.replace(" ","")
						if object.begins_with(compact_verb) and (family == "" or family == BUILD_VERBS[verb]):
							_offer_compact(candidates,object.trim_prefix(compact_verb),place,BUILD_VERBS[verb],verb_correction)
				body = prep+body
	return candidates.values()[0] if candidates.size() == 1 else {}


func _offer_compact(found: Dictionary, object: String, place: String, family: String, verb_correction := "") -> void:
	var families := [family] if family != "" else ["build","ability"]
	for kind: String in families:
		var aliases := OBJECT_ALIASES if kind == "build" else ABILITY_ALIASES
		var id := _lexeme(object,_p.FORMS[kind],aliases,false)
		var slot := _slot(place,false)
		var corrections := PackedStringArray()
		if verb_correction != "":
			if id == "" or slot == "":
				continue
			corrections.append(verb_correction)
		elif id != "" and slot == "":
			slot = _heard_place(place)
			if slot == "":
				slot = _sound_slot(place)
			if slot != "":
				corrections.append(_correction(place,_slot_label(slot)))
		elif id == "" and slot != "":
			id = _sound_unique(object,_p.FORMS[kind])
			if id != "":
				corrections.append(_correction(object,LABELS[id]))
		if id == "" or slot == "":
			continue
		var action := _order(kind,slot,id)
		if not corrections.is_empty():
			action["correction"] = ", ".join(corrections)
		found[str([kind,slot,id])] = action


func _offer(result: Dictionary, object: String, place: String, family: String, has_prep: bool, strict_roles := false) -> void:
	if object.is_empty() or place.is_empty():
		return
	var object_words := object.split(" ",false)
	if object_words.size() > 4:
		return
	var slot := _slot(place,has_prep and not strict_roles)
	if slot == "":
		return
	var exact_slot := _slot(place,false) != ""
	var families := [family] if family != "" else ["build","ability"]
	for kind: String in families:
		var aliases := OBJECT_ALIASES if kind == "build" else ABILITY_ALIASES
		var id := _lexeme(object,_p.FORMS[kind],aliases,exact_slot and not strict_roles)
		if id == "":
			continue
		var action := _order(kind,slot,id)
		var corrections := PackedStringArray()
		if not exact_slot:
			corrections.append(_correction(place,_slot_label(slot)))
		if _lexeme(object,_p.FORMS[kind],aliases,false) == "":
			corrections.append(_correction(object,LABELS[id]))
		if not corrections.is_empty():
			action["correction"] = ", ".join(corrections)
		result[str([kind,slot,id])] = action


func _heard_place(phrase: String) -> String:
	return HEARD_PLACES.get(_map,{}).get(phrase.replace(" ",""),"")


func _slot(phrase: String, fuzzy: bool) -> String:
	var coordinate: String = _p.Coordinates.resolve(phrase)
	if coordinate != "":
		return coordinate
	if _p.Coordinates.resembles(phrase):
		return ""
	if phrase.is_empty() or phrase.split(" ",false).size() > 3:
		return ""
	var other := "port" if _map == "river" else "river"
	if _lexeme(phrase,_p.FORMS[other],PLACE_ALIASES[other],false) != "" or HEARD_PLACES.get(other,{}).has(phrase.replace(" ","")):
		return ""
	var heard := _heard_place(phrase)
	if fuzzy and heard != "":
		return heard
	var literal := _lexeme(phrase,_p.FORMS[_map],PLACE_ALIASES[_map],false)
	if literal != "" or not fuzzy:
		return literal
	if not _sound_candidates(phrase,_p.FORMS[other]).is_empty():
		return ""
	return _lexeme(phrase,_p.FORMS[_map],PLACE_ALIASES[_map],true)


func _sound_slot(phrase: String) -> String:
	if _p.Coordinates.resembles(phrase):
		return ""
	var other := "port" if _map == "river" else "river"
	if _lexeme(phrase,_p.FORMS[other],PLACE_ALIASES[other],false) != "" or not _sound_candidates(phrase,_p.FORMS[other]).is_empty() or HEARD_PLACES.get(other,{}).has(phrase.replace(" ","")):
		return ""
	return _sound_unique(phrase,_p.FORMS[_map])


func _correction(heard: String, canonical: String) -> String:
	return "«%s» → «%s»" % [heard,canonical]


func _sound_key(value: String) -> String:
	var key := ""
	for letter: String in value.replace(" ",""):
		if letter not in CYRILLIC:
			return ""
		if letter in ["ь","ъ"]:
			continue
		var sound: String = SOUND_FOLD.get(letter,letter)
		if not key.ends_with(sound):
			key += sound
	key = key.replace("тш","ш")
	var consonants := 0
	var vowels := 0
	for letter: String in key:
		if letter in SOUND_VOWELS:
			vowels += 1
		else:
			consonants += 1
	return key if key.length() >= 4 and consonants >= 2 and vowels > 0 else ""


func _sound_candidates(value: String, forms: Dictionary) -> Dictionary:
	var key := _sound_key(value)
	if key == "":
		return {}
	# Index each finite canonical dictionary once. Do not iterate or
	# phonetic-fuzz the conversational alias table recursively.
	var cache_id := hash(forms)
	if not _sound_tables.has(cache_id) or _sound_tables[cache_id].source != forms:
		var index := {}
		for form: String in forms:
			var sound := _sound_key(form)
			if sound != "":
				if not index.has(sound):
					index[sound] = {}
				index[sound][forms[form]] = true
		_sound_tables[cache_id] = {"source":forms,"index":index}
	return _sound_tables[cache_id].index.get(key,{})


func _sound_unique(value: String, forms: Dictionary) -> String:
	var candidates := _sound_candidates(value,forms)
	return str(candidates.keys()[0]) if candidates.size() == 1 else ""


func _is_compact_exact(value: String, dictionary: Dictionary) -> bool:
	var compact := value.replace(" ","")
	for form: String in dictionary:
		if compact == form.replace(" ",""):
			return true
	return false


func _lexeme(phrase: String, forms: Dictionary, aliases: Dictionary, fuzzy: bool) -> String:
	if forms.has(phrase):
		return forms[phrase]
	if aliases.has(phrase):
		return aliases[phrase]
	# Vosk sometimes splits compounds, e.g. "зенит ка".
	var compact := phrase.replace(" ","")
	if compact.length() < 3:
		return ""
	for form: String in forms:
		if compact == form.replace(" ",""):
			return forms[form]
	for form: String in aliases:
		if compact == form.replace(" ",""):
			return aliases[form]
	if not fuzzy or compact.length() < 4:
		return ""
	# Compare only plausible words of similar length. One edit for short
	# names, two on longer words; do not fuzz aliases recursively.
	var budget := 2 if compact.length() >= 8 else 1
	var best := budget + 1
	var winners := {}
	for form: String in forms:
		var ref := form.replace(" ","")
		if ref.length() < 4 or absi(ref.length()-compact.length()) > budget:
			continue
		var cost: int = _p._distance(compact,ref)
		if cost == 2 and _adjacent_swap(compact,ref):
			cost = 1
		if cost > budget or cost > best:
			continue
		if cost < best:
			best = cost
			winners.clear()
		winners[forms[form]] = true
	var acoustic := _sound_candidates(phrase,forms)
	if acoustic.size() > 1:
		return ""
	if acoustic.size() == 1:
		var id: String = acoustic.keys()[0]
		return id if winners.is_empty() or winners.has(id) else ""
	return str(winners.keys()[0]) if winners.size() == 1 else ""


func _adjacent_swap(a: String,b: String) -> bool:
	if a.length() != b.length():
		return false
	var first := -1
	for i: int in a.length():
		if a[i] == b[i]:
			continue
		if first < 0:
			first = i
		elif i != first+1 or a[first] != b[i] or a[i] != b[first]:
			return false
		else:
			return a.substr(i+1) == b.substr(i+1)
	return false


func _slot_label(slot: String) -> String:
	return "выбранная клетка" if slot == SELECTED_TARGET else slot.to_upper() if _p.Coordinates.is_id(slot) else LABELS.get(slot,slot)


func _order(action: String, slot: String, id: String) -> Dictionary:
	return {"kind":"order","slot":slot,"order":{"action":action,"target":slot,"tower_type":id if action == "build" else "","ability_name":id if action == "ability" else ""},"label": LABELS.get(id if id != "" else action,action) + " · " + _slot_label(slot)}


func _tactic(action: String,arg: String) -> Dictionary:
	var label: String = LABELS.get(action,action)
	if action.begins_with("branch_named:"):
		label = "Ветка «%s»" % action.trim_prefix("branch_named:").capitalize()
	elif action == "upgrade_selected":
		label = "Улучшить"
	elif action.begins_with("skill_named:"):
		var skill := action.trim_prefix("skill_named:").replace("звездный","звёздный").replace("теплый","тёплый")
		label = "Навык «%s»" % (skill.left(1).to_upper()+skill.substr(1))
	elif action.begins_with("support_selected:"):
		label = LABELS.get(action.trim_prefix("support_selected:"),"Поддержка")
	if action == "rival_map":
		label = "Карта ИИ" if arg != "hide" else "Своя карта"
	elif action == "orders_tab":
		label = "Приказы" if arg != "hide" else "Закрыть приказы"
	elif action == "speed":
		label += " ×" + arg
	elif arg != "":
		label += " · " + _slot_label(arg)
	return {"kind":"tactic","action":action,"arg":arg,"slot":arg if action in ["select","target","branch_power","branch_speed","upgrade_selected"] or action.begins_with("branch_named:") or action.begins_with("skill_named:") or action.begins_with("support_selected:") else "", "label":label}


func _maintenance(request: Dictionary) -> Dictionary:
	var label: String = LABELS.get(request.action,request.action)
	if request.slot_id != "":
		label += " · " + _slot_label(request.slot_id)
	return {"kind":"maintenance","action":request.action,"arg":request.slot_id,"slot":request.slot_id,"label":label}

# Partial STT finals are never game commands by themselves. These helpers
# only describe a single bounded fragment; Voice owns the short hold timer.
func _fragment(raw: String, map_id: String, max_chars: int) -> String:
	_map = _p.vocabulary(map_id)
	if _map not in ["river","port"] or raw.length() > max_chars:
		return ""
	var normalized: String = _p.canonicalize_coordinates(_p.normalize(raw))
	if has_negated_anchor(normalized):
		return ""
	for word: String in normalized.split(" ",false):
		if word in NEGATIVE or word in EXCLUSIVE or word in BREAKS:
			return ""
	return _clean(normalized)


func _building_fragment(phrase: String) -> String:
	# Return the complete building name, including literal homophones,
	# never a fuzzy guess. Compact spelling is permitted only on exact
	# dictionary boundaries. A trailing preposition may be a Vosk cut.
	var compact := phrase.replace(" ","")
	if compact.is_empty() or compact.length() > 60:
		return ""
	var objects := [compact]
	for prep: String in PREPS:
		if compact.ends_with(prep) and compact.length() > prep.length()+2:
			objects.append(compact.trim_suffix(prep))
	for object: String in objects:
		if _lexeme(object,_p.FORMS["build"],OBJECT_ALIASES,false) != "":
			return object
		for verb: String in BUILD_VERBS.keys()+NATURAL_BUILD_VERBS.keys():
			if _build_verb(verb) != "build":
				continue
			var glued := verb.replace(" ","")
			if object.begins_with(glued) and _lexeme(object.trim_prefix(glued),_p.FORMS["build"],OBJECT_ALIASES,false) != "":
				return object.trim_prefix(glued)
	return ""


func incomplete_prefix(raw: String, map_id: String) -> String:
	var phrase := _fragment(raw,map_id,100)
	var words := phrase.split(" ",false)
	if phrase.is_empty() or words.is_empty() or words.size() > 6:
		return ""
	var building := _building_fragment(phrase)
	if building != "":
		# Both «поставь пулемёт» and just «пулемёт» can wait for
		# a second worker final. The object alone cannot spend anything.
		return building
	if words[-1] in PREPS:
		words.remove_at(words.size()-1)
	phrase = " ".join(words)
	if phrase in _p.Coordinates.MARKERS:
		return "выбери"
	# A single literal ability noun can wait for a target cell, but never
	# executes alone (or with an inferred/approximate second object).
	if _lexeme(phrase,_p.FORMS["ability"],ABILITY_ALIASES,false) != "":
		return phrase
	if phrase in ["улучши","усиль","прокачай","повысь уровень","подними уровень","включи навык","активируй навык","активируй способность","выбери","выбрать","выбери позицию","покажи позицию","почини","восстанови"] or (phrase.begins_with("выбери ветку ") and _named_branch(phrase) != ""):
		return phrase
	if NATURAL_TARGET_VERBS.get(phrase,"") in ["upgrade","select","repair","skill"]:
		return phrase
	for end: int in range(1,mini(3,words.size())):
		var verb := " ".join(words.slice(0,end))
		var kind := _build_verb(verb)
		if kind == "":
			continue
		var object := " ".join(words.slice(end))
		if _lexeme(object,_p.FORMS[kind],OBJECT_ALIASES if kind == "build" else ABILITY_ALIASES,false) != "":
			return phrase
	return ""


func continuation_object(raw: String, map_id: String) -> String:
	var phrase := _fragment(raw,map_id,100)
	# When a position came first, accept just a building name. An explicit
	# new request («поставь радар») begins a new clause instead of being
	# attached to a location from an earlier, possibly unrelated sentence.
	var object := phrase.replace(" ", "")
	return object if _lexeme(object,_p.FORMS["build"],OBJECT_ALIASES,false) != "" or (_lexeme(object,_p.FORMS["ability"],ABILITY_ALIASES,false) != "") else ""


func continuation_place(raw: String, map_id: String, heard := false, require_prep := false) -> String:
	var phrase := _fragment(raw,map_id,60)
	if phrase.is_empty():
		return ""
	var words := phrase.split(" ",false)
	var has_prep := words.size() > 1 and words[0] in PREPS
	if has_prep:
		words.remove_at(0)
	var place := " ".join(words)
	var cell: String = _p.Coordinates.resolve(place)
	if cell != "":
		return cell
	if (has_prep or not require_prep) and (_slot(place,false) != "" or (heard and (_heard_place(place) != "" or _sound_slot(place) != ""))):
		return place
	# A glued continuation such as «намост» or «напост» still has to
	# consume an exact preposition and known (or observed misheard) place.
	if has_prep:
		return ""
	var compact := phrase.replace(" ","")
	for prep: String in PREPS:
		if compact.begins_with(prep):
			place = compact.trim_prefix(prep)
			if _slot(place,false) != "" or (heard and (_heard_place(place) != "" or _sound_slot(place) != "")):
				return place
	return ""


func place_label(raw: String, map_id: String) -> String:
	_map = _p.vocabulary(map_id)
	if _map not in ["river","port"]:
		return ""
	var slot := _slot(raw,false)
	if slot == "":
		slot = _heard_place(raw)
	if slot == "":
		slot = _sound_slot(raw)
	return _slot_label(slot) if slot != "" else ""


func object_label(raw: String, map_id: String) -> String:
	_map = _p.vocabulary(map_id)
	var object := _building_fragment(_p.normalize(raw))
	var id := _lexeme(object,_p.FORMS["build"],OBJECT_ALIASES,false) if not object.is_empty() else ""
	return LABELS.get(id,"")

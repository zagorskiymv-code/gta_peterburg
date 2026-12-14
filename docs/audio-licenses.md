# Источники и лицензии аудио

Записи с Wikimedia Commons перечислены по игровым именам. Для CC BY при распространении сохраняются имя автора, название источника, ссылка, лицензия и описание правок. Записи и перечисленные адаптации CC BY-SA распространяются на исходной лицензии соответствующей записи. Public domain и CC0 приведены со ссылкой на происхождение. Музыкальное произведение и конкретная фонограмма учтены отдельно.

## Оригинальный материал проекта

| Ресурс | Автор и источник | Условия и обработка |
| --- | --- | --- |
| Копыта, лапы, ткань, упряжь, кузова, качение колёс, электрический привод, торможение, интерфейс, колокол и акустические слои | Оригинальный процедурный дизайн для проекта. [AudioSamples](../scripts/audio/audio_samples.gd), [AudioLibrary](../scripts/audio/audio_library.gd) | Внешние записи отсутствуют в процедурной части. Моно PCM 24 кГц, фиксированные seed, огибающие и фильтрация. |
| `wind.ogg`, `water.ogg`, `rain.ogg`, `rain_heavy.ogg` | Оригинальные процедурные стереофоны. [Генератор](../scripts/tools/render_audio_beds.gd) | Стерео 24 кГц, сведение двух каналов, огибающая стыка, Ogg Vorbis. |
| `salon.ogg`, `promenade.ogg`, `resolution.ogg` | Оригинальный вальсовый мотив и вариации. [Партитура и генератор](../scripts/tools/render_audio_score.py) | Синтез стереофортепиано 44,1 кГц, Ogg Vorbis. |

## Животные, город и шаги

| Файл в `resources/audio` | Автор и источник | Лицензия и изменения |
| --- | --- | --- |
| `ambience/city.ogg` | eguobyte, [Large Crowd Medium Distance Stereo](https://commons.wikimedia.org/wiki/File:360703_eguobyte_large-crowd-medium-distance-stereo.wav) и unfa, [Another Crowd](https://commons.wikimedia.org/wiki/File:211146_unfa_another-crowd.flac) | [CC0](https://creativecommons.org/publicdomain/zero/1.0/). Фильтрация, сведение и плавный стык двух записей, стерео Vorbis 32 кГц. [Генератор](../scripts/tools/render_city_bed.py). |
| `foley/heel.wav` | stephan, PDSounds, [Church, People Walking, Steps with Reverb](https://commons.wikimedia.org/wiki/File:Church_people_walking_steps_with_reverb.ogg) | Public domain. Восемь фрагментов с обрезанными отражениями. Основа всех банков `procedural/step_*.res`. |
| `foley/grit.wav` | Gravity Sound, [Footstep on Gravel](https://commons.wikimedia.org/wiki/File:Footstep_on_Gravel_(Gravity_Sound).mp3) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Фрагмент имеющейся в игре записи с фильтрацией для гравия, песка, грунта и травы. |
| `foley/snow.wav` | Lukas Beck, [Walking through snow](https://commons.wikimedia.org/wiki/File:Walking_through_snow.mp3) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Восемь шагов, фильтрация и сокращение затухания. Слой хруста для рыхлых и влажных поверхностей, снега и льда. |
| `foley/slow.wav`, `foley/fast.wav` | Work With Sounds / Museum of Municipal Engineering, [Lanz Bulldog HL 12](https://commons.wikimedia.org/wiki/File:WWS_TractorLanzBuldogHL12engineinoperation.ogg) и [Ursus C 342](https://commons.wikimedia.org/wiki/File:WWS_TractorUrsusC342engine.ogg) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Фрагменты от 163,028 и 10,011 с соответственно. Выделены циклы по 4096 отсчётов, изменены скорость и спектр. В банках `procedural/victoria_*.res` и `procedural/racer_*.res` они звучат вместе с синтезированными импульсами. |
| `animals/dog_1.ogg` | Amada44, [Barking of a dog](https://commons.wikimedia.org/wiki/File:Barking_of_a_dog.ogg) | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/). Исходный монофайл без изменений. |
| `animals/dog_2.ogg` | Amada44, [Barking of a dog 2](https://commons.wikimedia.org/wiki/File:Barking_of_a_dog_2.ogg) | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/). Исходный монофайл без изменений. |
| `animals/cat_1.ogg` | Heismark, [Meow of a pleading cat](https://commons.wikimedia.org/wiki/File:Meow_of_a_pleading_cat.oga) | Public domain. Монтаж одного мяуканья 0,25–1,65 с, сглаживание краёв, Vorbis. |
| `animals/cat_2.ogg` | George Miquilena, [Maullido de gata hembra joven](https://commons.wikimedia.org/wiki/File:Maullido_de_gata_hembra_joven.ogg) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Моно, сглаживание краёв, Vorbis. |
| `animals/purr.ogg` | Mysid, [Purring cat](https://commons.wikimedia.org/wiki/File:Purring_cat.oga) | Public domain. Отрывок 0,6–5,6 с, моно, сглаживание краёв, Vorbis. |
| `animals/horse_1.ogg` | Hü., [Wiehern](https://commons.wikimedia.org/wiki/File:Wiehern.ogg) | Public domain. Исходный файл без изменений. |
| `animals/horse_2.ogg` | A. Lemasson, K. Remeuf, M. Trabalon, F. Cuir, M. Hausberger, [звуковое приложение S2 к Mares Prefer the Voices of Highly Fertile Stallions](https://commons.wikimedia.org/wiki/File:Mares-Prefer-the-Voices-of-Highly-Fertile-Stallions-pone.0118468.s002.oga) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Отрывок 0,56–2,96 с, моно, сглаживание краёв, Vorbis. В источнике обозначен как высокочастотный акустический стимул. |
| `animals/gull_1.ogg` | avphillips, PDSounds №241, [Gull 1](https://commons.wikimedia.org/wiki/File:Gull_1.ogg) | Public domain. Первые 6 с, только звуковая дорожка, моно, сглаживание краёв, Vorbis. |
| `animals/gull_2.ogg` | avphillips, PDSounds №242, [Gull 2](https://commons.wikimedia.org/wiki/File:Gull_2.ogg) | Public domain. Только звуковая дорожка, моно, сглаживание краёв, Vorbis. |
| `animals/crow_1.ogg` | Oona Räisänen (Mysid), [Corvus cornix](https://commons.wikimedia.org/wiki/File:Corvus_cornix.ogg) | Public domain. Моно, сглаживание краёв, Vorbis. В оригинале слышны воробьи на фоне. |
| `animals/sparrow_1.ogg` | Gypsypkd, [House Sparrow](https://commons.wikimedia.org/wiki/File:House_Sparrow.ogg) | Public domain. Отрывок 0,45–5,25 с, моно, сглаживание краёв, Vorbis. |
| `animals/sparrow_2.ogg` | Joseph Sardin, [Passer domesticus tschilp call](https://commons.wikimedia.org/wiki/File:Joseph_Sardin_-_Passer_domesticus_tschilp_call.oga) | [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). Первые 3,2 с, моно, сглаживание краёв, Vorbis. |
| `animals/pigeon.ogg` | mary905, PDSounds, [Dove cooing](https://commons.wikimedia.org/wiki/File:Dove_cooing.ogg) | Public domain. Первые 5,5 с, только звуковая дорожка, моно, сглаживание краёв, Vorbis. |
| `ambience/neva_wave.ogg` | Luftrum, [Oceanwavescrushing](https://commons.wikimedia.org/wiki/File:Oceanwavescrushing.ogg), полевые волны Калуннборг-фьорда | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). 25-секундный отрывок с 20-й секунды, перекрытие 1 с в стык, стерео Vorbis. В игре используется как прибой Невы. |
| `world/ship_steam.ogg` | Michael32710, [Dampfpfeife des Raddampfers Kaiser Wilhelm](https://commons.wikimedia.org/wiki/File:2022-07-18_KaiserWilhelmPfeife.wav) | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Моно Vorbis, сглаживание краёв. Запись 2022 года используется как свисток условного судна за игровой границей. |
| `footsteps/gravel_recording.wav` | Gravity Sound, [Footstep on Gravel](https://commons.wikimedia.org/wiki/File:Footstep_on_Gravel_(Gravity_Sound).mp3) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Сведение в моно, декодирование в PCM WAV с исходной частотой 44,1 кГц. |

## Русская речь

| Файл в `resources/audio/voices` | Автор и источник | Лицензия и изменения |
| --- | --- | --- |
| `greeting_andrey.wav` | Andrey672, Lingua Libre, [«Добрый день!»](https://commons.wikimedia.org/wiki/File:LL-Q7737_(rus)-Andrey672-%D0%94%D0%BE%D0%B1%D1%80%D1%8B%D0%B9_%D0%B4%D0%B5%D0%BD%D1%8C!.wav) | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Моно, удаление низкочастотного гула и пауз, обработка динамики и выравнивание громкости. |
| `greeting_doctorandus.wav` | DoctorandusManhattan, Lingua Libre, [«добрый день»](https://commons.wikimedia.org/wiki/File:LL-Q7737_(rus)-DoctorandusManhattan-%D0%B4%D0%BE%D0%B1%D1%80%D1%8B%D0%B9_%D0%B4%D0%B5%D0%BD%D1%8C.wav) | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Моно, удаление низкочастотного гула и пауз, обработка динамики и выравнивание громкости. |
| `greeting_kerbush.wav` | Tatiana Kerbush, Lingua Libre, [«добрый день»](https://commons.wikimedia.org/wiki/File:LL-Q7737_(rus)-Tatiana_Kerbush-%D0%B4%D0%BE%D0%B1%D1%80%D1%8B%D0%B9_%D0%B4%D0%B5%D0%BD%D1%8C.wav) | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Моно, удаление низкочастотного гула и пауз, обработка динамики и выравнивание громкости. |
| `caution.ogg` | The Shtooka Project, диктор не указан в источнике, [«осторожно»](https://commons.wikimedia.org/wiki/File:Ru-%D0%BE%D1%81%D1%82%D0%BE%D1%80%D0%BE%D0%B6%D0%BD%D0%BE.ogg) | [CC BY 2.0 FR](https://creativecommons.org/licenses/by/2.0/fr/). Моно, удаление низкочастотного гула и пауз, обработка динамики и выравнивание громкости. |

## Музыка

| Файл в `resources/audio/music` | Произведение | Исполнение, лицензия и изменения |
| --- | --- | --- |
| `tchaikovsky_waltz.ogg` | П. И. Чайковский, вальс фа-диез минор, op. 40 №9, 1878. Ноты в общественном достоянии. | Kevin MacLeod / Incompetech, [Twelve Pieces for piano, Opus 40 (extract)](https://commons.wikimedia.org/wiki/File:Tchaikovsky,_Pyotr_Ilyich_-_Twelve_Pieces_for_piano,_Opus_40_(extract).ogg), [CC BY 2.0](https://creativecommons.org/licenses/by/2.0/). Начальный отрывок до 74 с, сглаживание краёв, стерео Vorbis. |
| `glinka_trio.ogg` | М. И. Глинка, «Патетическое трио» ре минор, 1832. Ноты в общественном достоянии. | William McColl (кларнет), Arthur Grossman (фагот), Stanley Chapple (фортепиано), коллекция Al Goldstein / Pandora Music, [Trio Pathetique](https://commons.wikimedia.org/wiki/File:Mikhail_Glinka_-_Trio_Pathetique.ogg), [CC BY-SA 2.0](https://creativecommons.org/licenses/by-sa/2.0/) через EFF Open Audio License. Первые 48 с, сглаживание краёв, стерео Vorbis. |
| `mussorgsky_promenade.ogg` | М. П. Мусоргский, «Картинки с выставки», 1874. Ноты в общественном достоянии. | Bernd Krueger, [Promenade – Gnomus](https://commons.wikimedia.org/wiki/File:Mussorgsky_Pictures_at_an_Exhibition_Part1.ogg), [CC BY-SA 2.0 DE](https://creativecommons.org/licenses/by-sa/2.0/de/). Цифровое фортепиано из MIDI. Первые 29 с, сглаживание краёв, стерео Vorbis. |

## Звуковые эффекты

Для кулачного боя использованы студийные записи **dklon**, [Super Foley Pack](https://opengameart.org/content/super-foley-pack) ([CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)). Из файлов `wrist_slaps.wav` и `chest_hit.wav` выделены отдельные шлепки и удары по груди. В `resources/audio/boxing/` они сведены в четыре варианта для каждой из групп `face`, `chest`, `abdomen` и `block`. Применены фильтрация, изменение скорости отдельных слоёв, выравнивание громкости и затухание. Моно PCM 16 бит, 44,1 кГц.

Для `resources/weapons/audio/revolver.wav` и `rifle.wav` использованы фрагменты театрального эффекта aradlaw, PDSounds №698, [Gunshots 8](https://commons.wikimedia.org/wiki/File:Gunshots_8.ogg), Public domain. В оригинале использованы лопающиеся воздушные шары. В игре добавлены синтезированные импульсы, фильтрация, короткие отражения и затухание. Моно PCM 44,1 кГц.

## Ранее существовавшие файлы

Остальные файлы `resources/weapons/audio/*.wav` сохранены побайтно. В исходной версии проекта происхождение и лицензия WAV не документированы. Для дальнейшего распространения этих исходных файлов требуется проверка у владельца репозитория.

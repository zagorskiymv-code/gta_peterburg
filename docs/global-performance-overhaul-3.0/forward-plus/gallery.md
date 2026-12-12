# Проверка изображения · Forward+

Это исходные PNG из [одного парного запуска Godot 4.7.2](https://github.com/zagorskiymv-code/gta_peterburg/actions/runs/48972275437), не эталонные иллюстрации и не рендер на дискретной видеокарте. Ни кадрирования, ни коррекции яркости. Для просмотра в полном размере нажмите на кадр. У каждой пары одна сцена, камера, шаг симуляции и настройки вывода. Движущиеся источники и асинхронная подготовка мира могут давать ненулевую разницу. Процент — доля пикселей, у которых хотя бы один RGB-канал изменился более чем на 8 из 255. [Все измерения по оригиналам](visual.json) · [Методика](performance.md).

### Невский проспект, плотная улица

| До | После |
|---|---|
| [![before](frames/streets-nevsky-1-before.png)](frames/streets-nevsky-1-before.png) | [![after](frames/streets-nevsky-1-after.png)](frames/streets-nevsky-1-after.png) |

640×360 · средняя абсолютная ошибка RGB: 0.01045/255; выше порога: 0.03342%.

### Дворцовая площадь, прохожие

| До | После |
|---|---|
| [![before](frames/streets-crowd-1-before.png)](frames/streets-crowd-1-before.png) | [![after](frames/streets-crowd-1-after.png)](frames/streets-crowd-1-after.png) |

640×360 · средняя абсолютная ошибка RGB: 0.02037/255; выше порога: 0.05859%.

### Исаакиевский собор

| До | После |
|---|---|
| [![before](frames/world-isaac-2-before.png)](frames/world-isaac-2-before.png) | [![after](frames/world-isaac-2-after.png)](frames/world-isaac-2-after.png) |

640×360 · пиксельно идентичны.

### Вход во двор, день

| До | После |
|---|---|
| [![before](frames/ap4-02_linden_gate_day-before.png)](frames/ap4-02_linden_gate_day-before.png) | [![after](frames/ap4-02_linden_gate_day-after.png)](frames/ap4-02_linden_gate_day-after.png) |

640×360 · средняя абсолютная ошибка RGB: 0.00018/255; выше порога: 0.00087%.

### Та же арка, ночь

| До | После |
|---|---|
| [![before](frames/ap4-03_linden_gate_night-before.png)](frames/ap4-03_linden_gate_night-before.png) | [![after](frames/ap4-03_linden_gate_night-after.png)](frames/ap4-03_linden_gate_night-after.png) |

640×360 · средняя абсолютная ошибка RGB: 0.00111/255; выше порога: 0.00347%.

### Та же арка, дождь

| До | После |
|---|---|
| [![before](frames/ap4-04_linden_gate_rain-before.png)](frames/ap4-04_linden_gate_rain-before.png) | [![after](frames/ap4-04_linden_gate_rain-after.png)](frames/ap4-04_linden_gate_rain-after.png) |

640×360 · средняя абсолютная ошибка RGB: 0.00689/255; выше порога: 0.01476%.

### Поворот в сумерках, кадр 45

| До | После |
|---|---|
| [![before](frames/motion-14_turn-045-before.png)](frames/motion-14_turn-045-before.png) | [![after](frames/motion-14_turn-045-after.png)](frames/motion-14_turn-045-after.png) |

640×360 · средняя абсолютная ошибка RGB: 0.00333/255; выше порога: 0.01128%.

### Дождь на набережной, кадр 45

| До | После |
|---|---|
| [![before](frames/motion-15_quay_wet-045-before.png)](frames/motion-15_quay_wet-045-before.png) | [![after](frames/motion-15_quay_wet-045-after.png)](frames/motion-15_quay_wet-045-after.png) |

640×360 · пиксельно идентичны.

### Проезд мимо фасадов, кадр 75

| До | После |
|---|---|
| [![before](frames/motion-17_drive_past-075-before.png)](frames/motion-17_drive_past-075-before.png) | [![after](frames/motion-17_drive_past-075-after.png)](frames/motion-17_drive_past-075-after.png) |

640×360 · средняя абсолютная ошибка RGB: 0.03134/255; выше порога: 0.06684%.

### Канал и отражения в дождь

| До | После |
|---|---|
| [![before](frames/life-04_canal_bridge_rain-before.png)](frames/life-04_canal_bridge_rain-before.png) | [![after](frames/life-04_canal_bridge_rain-after.png)](frames/life-04_canal_bridge_rain-after.png) |

640×360 · средняя абсолютная ошибка RGB: 0.00099/255; выше порога: 0.00217%.

### Заезд в городе, второй повтор

| До | После |
|---|---|
| [![before](frames/cars-drive-2-before.png)](frames/cars-drive-2-before.png) | [![after](frames/cars-drive-2-after.png)](frames/cars-drive-2-after.png) |

640×360 · средняя абсолютная ошибка RGB: 0.00832/255; выше порога: 0.02474%.

### Житель в движении

| До | После |
|---|---|
| [![before](frames/portraits-stride_Worker-before.png)](frames/portraits-stride_Worker-before.png) | [![after](frames/portraits-stride_Worker-after.png)](frames/portraits-stride_Worker-after.png) |

960×540 · пиксельно идентичны.

### Лошадь, экипаж и кучер

| До | После |
|---|---|
| [![before](frames/fleet-fleet-coach-before.png)](frames/fleet-fleet-coach-before.png) | [![after](frames/fleet-fleet-coach-after.png)](frames/fleet-fleet-coach-after.png) |

640×360 · пиксельно идентичны.

# desktop-audio-visualizer

Аудио-визуализатор для рабочего стола Plasma 6.

## Архитектура

- Wallpaper-плазмоид (KPackage)
- CAVA для FFT/spectrum данных
- MPRIS-монитор: визуализатор работает только при активном плеере
- Fullscreen-детект с плавным затуханием (fade multiplier)
- Canvas-рендеринг

## Требования

- `cava` (AUR)
- Plasma 6.x

## Установка (разработка)

```bash
kpackagetool6 --type Plasma/Wallpaper -i package/
```

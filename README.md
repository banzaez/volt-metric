# VoltMetric

Лёгкое macOS-приложение в строке меню для мониторинга потоков мощности в ваттах, анализа нагрузки процессов и диагностики аккумулятора MacBook через IOKit (`AppleSmartBattery`).

## Требования

- macOS 14.0+
- Xcode / Swift 6.0+ (`swift`, `xcrun actool`, `iconutil`, `codesign`)

## Сборка и запуск

```bash
# Собрать .app бандл (release + Assets.car + AppIcon.icns + ad-hoc подпись)
./scripts/build-app.sh

# Открыть собранное приложение
open build/VoltMetric.app
```

## Тесты

```bash
swift test
```
